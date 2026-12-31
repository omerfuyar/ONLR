-- Reading and writing data files (DESIGN 4): the manifest, the node files and the graphs (DESIGN 6.8).
-- A file is read by running it in a sandbox, and written in one way only, so the same table always gives the same text.

local fs = require("fs")

local format = {}

-- The engine's reading of data files, from ONLR's engine beside the plugin, so a file loads in the editor as in the game.
local data = assert(loadfile(require("ecs").plugin.folder .. "../../packages/onlr/library/data.lua"))()

-- The version of the data files' format that this editor reads (DESIGN 17).
format.FORMAT = data.FORMAT

-- The order of a node's fields, and of the fields of an instance's change (DESIGN 5).
local NODE = { "format", "id", "instance", "name", "posX", "posY", "rot", "sclX", "sclY", "z", "active", "tags", "componentOrder", "components", "children" }
-- The order of a manifest's fields (DESIGN 3.2). LÖVE's other settings come between window and defaultFilter.
local MANIFEST_FIRST = { "format", "name", "id", "gameVersion", "loveVersion", "startNode", "topNode", "window" }
local MANIFEST_LAST = { "defaultFilter", "fixedRate", "layers", "collisions", "shadows", "packages", "exclude" }
local INSTANCE = { "base", "changes" }
-- The order of a graph's fields, of its properties' and of its blocks' (DESIGN 6.8).
local GRAPH = { "format", "description", "properties", "needs", "blocks" }
local GRAPH_PROPERTY = { "name", "kind", "default", "options" }
local BLOCK = { "id", "type", "x", "y", "inputs", "flow", "values" }

---A node's fields that a change of an instance may replace, with their defaults (DESIGN 5).
---@type table<string, any>
format.DEFAULTS = { posX = 0, posY = 0, rot = 0, sclX = 1, sclY = 1, z = 0, active = true, tags = {} }

local KEYWORDS = {}
for word in ([[and break do else elseif end false for function global goto if in local nil not or repeat return then true until while]]):gmatch("%a+") do
  KEYWORDS[word] = true
end

---Whether a text is a name in Lua, which a key is written as without brackets.
---@param text any
---@return boolean
function format.isName(text)
  return type(text) == "string" and text:match("^[%a_][%w_]*$") ~= nil and not KEYWORDS[text]
end

---A name in words, as the inspector shows a property: cellSize as "Cell size".
---@param name string
---@return string
function format.words(name)
  local text = name:gsub("(%l)(%u)", function(a, b)
    return a .. " " .. b:lower()
  end):gsub("_", " ")
  return text:sub(1, 1):upper() .. text:sub(2)
end

local buffer = require("string.buffer")

local function escape(c)
  if c == "\\" then
    return "\\\\"
  elseif c == '"' then
    return '\\"'
  elseif c == "\n" then
    return "\\n"
  end
  return ("\\%03d"):format(c:byte())
end

local function quote(text)
  if not text:find('[%c"\\]') then
    return '"' .. text .. '"'
  end
  return '"' .. text:gsub('[%c"\\]', escape) .. '"'
end

local function number(n)
  if n ~= n then
    return "0/0"
  elseif n == math.huge then
    return "math.huge"
  elseif n == -math.huge then
    return "-math.huge"
  elseif n == math.floor(n) and n >= -2 ^ 53 and n <= 2 ^ 53 then
    return ("%.0f"):format(n)
  end
  for digits = 15, 17 do
    local text = ("%%.%dg"):format(digits):format(n)
    if tonumber(text) == n then
      return text
    end
  end
  return ("%.17g"):format(n)
end

local function isList(t)
  local n = #t
  local count = 0
  for _ in pairs(t) do
    count = count + 1
  end
  return count == n and n > 0
end

local function byName(a, b)
  local ta, tb = type(a), type(b)
  if ta ~= tb then
    return ta == "number"
  end
  return a < b
end

local function set(list)
  local s = {}
  for _, key in ipairs(list) do
    s[key] = true
  end
  return s
end
local NODE_SET, INSTANCE_SET = set(NODE), set(INSTANCE)
local GRAPH_SET, GRAPH_PROPERTY_SET, BLOCK_SET = set(GRAPH), set(GRAPH_PROPERTY), set(BLOCK)
local MANIFEST_SET = set(MANIFEST_FIRST)
for _, key in ipairs(MANIFEST_LAST) do
  MANIFEST_SET[key] = true
end
local NONE = {}

-- The keys of a table in the order they are written: those of first, then the others by name, then those of last. seen holds
-- the keys of first and last.
local function ordered(t, first, last, seen)
  local keys, n = {}, 0
  for i = 1, #first do
    local key = first[i]
    if t[key] ~= nil then
      n = n + 1
      keys[n] = key
    end
  end
  local from = n + 1
  for key in pairs(t) do
    if not seen[key] then
      n = n + 1
      keys[n] = key
    end
  end
  if n - from > 0 then
    -- only the keys after first's are sorted
    local rest = {}
    for i = from, n do
      rest[#rest + 1] = keys[i]
    end
    table.sort(rest, byName)
    for i = 1, #rest do
      keys[from + i - 1] = rest[i]
    end
  end
  for i = 1, #last do
    local key = last[i]
    if t[key] ~= nil then
      n = n + 1
      keys[n] = key
    end
  end
  return keys
end

-- The keys that are names, as format.isName tells, which a table's keys are written as without brackets.
local names, nameCount = {}, 0
local function isName(key)
  local known = names[key]
  if known == nil then
    known = format.isName(key)
    if nameCount > 10000 then
      names, nameCount = {}, 0
    end
    names[key], nameCount = known, nameCount + 1
  end
  return known
end

-- The indents, by depth.
local INDENTS = setmetatable({}, {
  __index = function(t, depth)
    local text = ("  "):rep(depth)
    t[depth] = text
    return text
  end,
})

-- Writes a value. kind tells the order of a table's fields: "node", "instance", "changes", "children", "manifest", "graph", a list of
-- "properties" or "blocks", or nil.
local function write(out, value, depth, kind)
  local t = type(value)
  if t == "number" then
    out:put(number(value))
  elseif t == "string" then
    out:put(quote(value))
  elseif t == "boolean" then
    out:put(value and "true" or "false")
  elseif t ~= "table" then
    error("a data file holds no " .. t, 0)
  elseif next(value) == nil then
    out:put("{}")
  else
    local inner = INDENTS[depth + 1]
    out:put("{\n")
    if kind == "children" or kind == "properties" or kind == "blocks" or not kind and isList(value) then
      local sub = kind == "children" and "node" or kind == "properties" and "property" or kind == "blocks" and "block" or nil
      for _, item in ipairs(value) do
        out:put(inner)
        write(out, item, depth + 1, sub)
        out:put(",\n")
      end
    else
      local keys
      if kind == "node" then
        keys = ordered(value, NODE, NONE, NODE_SET)
      elseif kind == "manifest" then
        keys = ordered(value, MANIFEST_FIRST, MANIFEST_LAST, MANIFEST_SET)
      elseif kind == "instance" then
        keys = ordered(value, INSTANCE, NONE, INSTANCE_SET)
      elseif kind == "graph" then
        keys = ordered(value, GRAPH, NONE, GRAPH_SET)
      elseif kind == "property" then
        keys = ordered(value, GRAPH_PROPERTY, NONE, GRAPH_PROPERTY_SET)
      elseif kind == "block" then
        keys = ordered(value, BLOCK, NONE, BLOCK_SET)
      else
        keys = ordered(value, NONE, NONE, NONE)
      end
      for i = 1, #keys do
        local key = keys[i]
        out:put(inner)
        if kind ~= "changes" and isName(key) then
          out:put(key)
        else
          out:put("[")
          write(out, key, depth + 1)
          out:put("]")
        end
        out:put(" = ")
        local sub
        if kind == "node" then
          sub = key == "instance" and "instance" or key == "children" and "children" or nil
        elseif kind == "instance" then
          sub = key == "changes" and "changes" or nil
        elseif kind == "changes" then
          sub = "node"
        elseif kind == "graph" then
          sub = (key == "properties" or key == "blocks") and key or nil
        end
        local item = value[key]
        write(out, item, depth + 1, type(item) == "table" and sub or nil)
        out:put(",\n")
      end
    end
    out:put(INDENTS[depth], "}")
  end
end

local out = buffer.new()

---The text that the editor writes for a data file's table (DESIGN 4.2).
---@param t table the table that the file returns
---@param kind "node"|"manifest"|"graph"|"tileset"|"data" a node file, the project's manifest, a graph, a tileset, or another table, whose
---fields are in the order of their names
---@return string
function format.write(t, kind)
  out:reset()
  if kind == "node" then
    out:put("---@type onlr.NodeFile\n")
  elseif kind == "manifest" then
    out:put("---@type onlr.Project\n")
  elseif kind == "graph" then
    out:put("---@type onlr.Graph\n")
  elseif kind == "tileset" then
    out:put("---@type onlr.TilesetFile\n")
  end
  out:put("return ")
  local ok, err = pcall(write, out, t, 0, kind ~= "data" and kind ~= "tileset" and kind or nil)
  if not ok then
    out:reset()
    error(err, 0)
  end
  out:put("\n")
  return out:get()
end

---Runs a data file's text in its sandbox and gives the table that it returns, as the engine reads it (DESIGN 4.1).
---@param text string the file's Lua
---@param path string its path, which names it in the messages
---@param anyFormat boolean? a file of another tool, such as a map that Tiled exported as Lua, read without the check of ONLR's format
---@return table? t the table, or nil when the file does not load
---@return string? message why it does not load
function format.read(text, path, anyFormat)
  local ok, result = pcall(data.run, text, path, anyFormat)
  if not ok then
    return nil, tostring(result)
  end
  return result
end

-- The words of a data file; any other name is a field's, before its =, or code.
local WORDS = { ["return"] = true, ["true"] = true, ["false"] = true, ["nil"] = true }

---Whether a person wrote something into a file's text that the editor would lose, as it writes values alone (DESIGN 4.2): a comment, or code
---in place of a value. A text that differs only in its layout or its order, as an agent writes one, loses nothing.
---@param text string the file's text
---@param written string? what the editor writes for the same table
---@return boolean
function format.handwritten(text, written)
  text = text:gsub("\r\n", "\n")
  if text == written then
    return false
  end
  -- the first line, which gives a code editor the file's type, is the editor's own
  text = text:gsub("^%-%-%-@type [^\n]*", "")
  local at, plain = 1, {}
  while at <= #text do
    local c = text:sub(at, at)
    local level = text:match("^%[(=*)%[", at)
    if text:sub(at, at + 1) == "--" then
      return true
    elseif level then
      local _, last = text:find("]" .. level .. "]", at, true)
      plain[#plain + 1], at = '""', (last or #text) + 1
    elseif c == '"' or c == "'" then
      local last = at + 1
      while last <= #text and text:sub(last, last) ~= c do
        last = last + (text:sub(last, last) == "\\" and 2 or 1)
      end
      plain[#plain + 1], at = '""', last + 1
    else
      plain[#plain + 1], at = c, at + 1
    end
  end
  local rest = table.concat(plain):gsub("%d[eE][-+]%d", "0")
  -- what only an expression has: an operator, brackets, two texts joined, or a minus after a value
  if rest:find("[()+*/%%^#<>~:]") or rest:find("..", 1, true) or rest:find("==", 1, true) or rest:find('[%w_"}%]]%s*%-') then
    return true
  end
  -- a name that is no field's is a variable or a call
  for before, name, after in rest:gmatch("()([%a_][%w_]*)()") do
    if not WORDS[name] and not rest:match("^%s*=", after) and not rest:sub(before - 1, before - 1):match("%d") then
      return true
    end
  end
  return false
end

---A deep copy of a data file's table.
---@generic T
---@param value T
---@return T
function format.copy(value)
  if type(value) ~= "table" then
    return value
  end
  local c = {}
  for k, v in pairs(value) do
    c[k] = format.copy(v)
  end
  return c
end

---Whether two values of a data file are the same, table by table.
---@param a any
---@param b any
---@return boolean
function format.same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then
    return a == b
  end
  for k, v in pairs(a) do
    if not format.same(v, b[k]) then
      return false
    end
  end
  for k in pairs(b) do
    if a[k] == nil then
      return false
    end
  end
  return true
end

local CHARS = "abcdefghijklmnopqrstuvwxyz0123456789"

-- LuaJIT's random numbers start with the same ones in every run, so two editors would give two nodes one id, which git then merges as one node.
-- Where the system put a table differs for runs of the same second.
math.randomseed(os.time() + (tonumber(tostring({}):match("0x(%x+)") or "0", 16) % 2 ^ 32) / 2 ^ 32)

---A new id for a node: six random characters, lowercase letters and digits (DESIGN 4.2).
---@param taken table<string, any> the ids that the file has
---@return string
function format.newId(taken)
  while true do
    local id = {}
    for i = 1, 6 do
      local n = math.random(#CHARS)
      id[i] = CHARS:sub(n, n)
    end
    local text = table.concat(id)
    if not taken[text] then
      return text
    end
  end
end

---Reads a whole file.
---@param path string
---@return string? text
function format.readFile(path)
  return (fs.read(path))
end

---Writes a whole file with fs, which writes beside the old one and renames over it, so it is never left half-written (DESIGN 4.2).
---@param path string
---@param text string
---@return boolean ok
---@return string? message
function format.writeFile(path, text)
  local ok, message = fs.write(path, text)
  return ok == true, message
end

---Lists a folder's entries, or none when the folder is not there, as a project's ira-scripts/ or the user's packages folder may not
---be: fs is not asked, so it does not warn of it in the console (DESIGN 13.11).
---@param path string
---@return fs.Entry[]
function format.list(path)
  return fs.info(path) and fs.list(path, "") or {}
end

return format
