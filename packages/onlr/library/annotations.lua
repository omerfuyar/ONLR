-- The calls that a graph's list offers, read from LuaCATS annotations (DESIGN 6.8): LÖVE's definitions, the engine's files
-- and the project's own modules. The editor reads them, and a call's block keeps what it needs, its function and its pins
-- (blocks/call.lua), so a game and an export need no annotations. It requires nothing, so the editor loads it from the
-- engine, as it does wires.lua, and the samples test it in LÖVE.

local annotations = {}

---A function that a graph can call, as the list offers it and a call's block keeps it (DESIGN 6.8).
---@class onlr.Call
---@field code string what the built Lua calls: love.audio.play, onlr.tree.find, require("shared.maths").lerp; a method's name, play
---@field label string what the block's title shows: play, or Source:play for a method
---@field method boolean? called on an object, its first input: source:play()
---@field pure boolean? a value block, built before each flow block that needs it, as Add is; else a flow block
---@field inputs onlr.CallPin[]
---@field outputs onlr.CallPin[]

---A pin of a call: a parameter or a return value, of the kind that its type gives (annotations.kindOf).
---@class onlr.CallPin
---@field name string
---@field kind string
---@field optional boolean? a parameter that may be left out: without a wire or a value, the call passes nil
---@field choices string[]? the texts that an alias of texts allows, as love.FilterMode's "linear" and "nearest"

---A call as the list offers it: the call, and its place in the list's submenus.
---@class onlr.CallEntry
---@field call onlr.Call
---@field place string[] such as { "LÖVE", "audio", "Source" }

-- The kinds of LuaCATS's types that a graph's pins have; a type that is no kind of a graph's, as a table or a union, is a
-- "value", which joins any pin (wires.meet).
local KINDS = {
  number = "number",
  integer = "integer",
  string = "string",
  boolean = "bool",
  ["onlr.Node"] = "node",
  ["love.Image"] = "image",
}

-- LÖVE's functions that only compute, so are value blocks: love.math's that make no generator (DESIGN 6.8). LÖVE's functions
-- that read, by their names, get, is and has, are value blocks too.
local PURE = {
  ["love.math.noise"] = true,
  ["love.math.random"] = true,
  ["love.math.randomNormal"] = true,
  ["love.math.gammaToLinear"] = true,
  ["love.math.linearToGamma"] = true,
  ["love.math.colorFromBytes"] = true,
  ["love.math.colorToBytes"] = true,
  ["love.math.isConvex"] = true,
  ["love.math.triangulate"] = true,
}

-- A type's text at the start of a line, up to a space outside brackets: "fun(a: number):string" whole.
local function typeAt(text)
  local depth, i = 0, 1
  while i <= #text do
    local c = text:sub(i, i)
    if c == "(" or c == "<" or c == "{" or c == "[" then
      depth = depth + 1
    elseif c == ")" or c == ">" or c == "}" or c == "]" then
      depth = depth - 1
    elseif c:match("%s") and depth <= 0 then
      break
    end
    i = i + 1
  end
  return text:sub(1, i - 1), text:sub(i)
end

---The kind of a pin of a LuaCATS type, and whether it may be nil, and an alias's texts (DESIGN 6.8).
---@param type string such as "number", "love.Source", "string?", "number|string"
---@param classes table<string, boolean> the classes known, whose names are kinds of their own, which join only the same
---@param aliases table<string, string[]> the aliases of texts, by their names
---@return string kind
---@return boolean optional
---@return string[]? choices
function annotations.kindOf(type, classes, aliases)
  local optional = type:sub(-1) == "?"
  if optional then
    type = type:sub(1, -2)
  end
  if KINDS[type] or type:match("^`.*`$") then
    -- a generic's name in backticks is a text, the name of a type: findComponent("bump.world")
    return KINDS[type] or "string", optional
  elseif aliases[type] then
    return "string", optional, aliases[type]
  elseif classes[type] then
    return type, optional
  end
  return "value", optional
end

---Reads the calls of a file's annotations (DESIGN 6.8): each function with ---@param and ---@return lines before it, of a table
---that the file names, as love.audio.play, of the table that the file returns, which module names, or a method of a class,
---function Source:play. A function whose name starts with _ is the file's own, and one marked ---@deprecated is left out.
---@param text string the file's Lua
---@param options {module: string?, place: string[], classes: table<string, boolean>, aliases: table<string, string[]>, love: boolean?}
---module is what the built Lua calls the table that the file returns, such as onlr.tree; place the submenus of its functions,
---to which a method adds its class's name; classes and aliases are every file's, which annotations.scan gathers first; love
---marks LÖVE's own functions that read, get, is and has, as pure
---@return onlr.CallEntry[]
function annotations.read(text, options)
  local entries = {}
  local doc = {}
  local locals = {} -- the class of each local table: local Source = {} after ---@class love.Source
  local returned = text:match("\nreturn%s+([%a_][%w_]*)%s*$") or text:match("\nreturn%s+([%a_][%w_]*)%s*\n%s*$")
  local shorts = {} -- the classes that the file declares, by the last part of their names: Source for love.Source
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    local tag = line:match("^%-%-%-%s*(.*)$")
    if tag then
      local class = tag:match("^@class%s+([%w_%.]+)")
      if class then
        shorts[class:match("([%w_]+)$")] = class
      end
      doc[#doc + 1] = tag
    else
      -- a class's table is a local of its last name: local Source = {} after ---@class love.Source
      local name = line:match("^local%s+([%a_][%w_]*)%s*=%s*{")
      if name and shorts[name] then
        locals[name] = shorts[name]
      end
      local owner, sep, fn, args = line:match("^function%s+([%w_%.]+)([%.:])([%a_][%w_]*)%s*%(([^)]*)%)")
      if owner and not fn:match("^_") and not owner:match("[%.:]_") then
        local entry = annotations.entry(doc, owner, sep == ":", fn, args, returned, locals, options)
        if entry then
          entries[#entries + 1] = entry
        end
      end
      doc = {}
    end
  end
  return entries
end

---One function's call, from its doc's lines, or nil when the graph cannot call it: it is deprecated, or of a table that is
---neither the file's module, a class nor a global's path such as love.audio.
---@return onlr.CallEntry?
function annotations.entry(doc, owner, isMethod, fn, args, returned, locals, options)
  local params, returns, pure = {}, {}, false
  for _, tag in ipairs(doc) do
    if tag:match("^@deprecated") then
      return nil
    elseif tag:match("^@pure") then
      pure = true
    end
    local name, rest = tag:match("^@param%s+([%a_][%w_]*%??)%s+(.*)$")
    if name then
      local type = typeAt(rest)
      if name:sub(-1) == "?" then
        name, type = name:sub(1, -2), type .. "?"
      end
      params[name] = type
    end
    local rest = tag:match("^@return%s+(.*)$")
    -- one or more values: ---@return number x, number y
    while rest do
      local type, after = typeAt(rest)
      local rname = after:match("^%s+([%a_][%w_]*)")
      returns[#returns + 1] = { type = type:gsub(",$", ""), name = rname }
      rest = after:match("^%s*[%a_][%w_]*%s*,%s*(.+)$") or (type:sub(-1) == "," and after:match("^%s*(.+)$")) or nil
      if rest and rest:match("^#") then
        rest = nil
      end
    end
  end
  local place, code, object = {}, nil, nil
  for i, part in ipairs(options.place) do
    place[i] = part
  end
  local label = fn
  local class = locals[owner]
  if isMethod then
    class = class or (options.classes[owner] and owner)
    if not class then
      return nil
    end
    local short = class:match("([%w_]+)$")
    place[#place + 1] = short
    label = short .. ":" .. fn
    code = fn
    object = { name = short:sub(1, 1):lower() .. short:sub(2), kind = (annotations.kindOf(class, options.classes, options.aliases)) }
  elseif owner == returned and options.module then
    code = options.module .. "." .. fn
  elseif owner:match("^love[%.%w_]*$") then
    code = owner .. "." .. fn
  else
    return nil
  end
  local call = { code = code, label = label, method = isMethod or nil, inputs = {}, outputs = {} }
  if object then
    call.inputs[1] = object
  end
  for arg in args:gmatch("[^,%s]+") do
    if arg ~= "..." and arg ~= "self" then
      local kind, optional, choices = annotations.kindOf(params[arg] or "any", options.classes, options.aliases)
      call.inputs[#call.inputs + 1] = { name = arg, kind = kind, optional = optional or nil, choices = choices }
    end
  end
  for i, r in ipairs(returns) do
    local kind = annotations.kindOf(r.type, options.classes, options.aliases)
    local name = r.name or (#returns == 1 and "result" or "result" .. i)
    call.outputs[#call.outputs + 1] = { name = name, kind = kind }
  end
  if options.love then
    local full = isMethod and fn or code
    pure = pure or PURE[full] or fn:match("^get%u") ~= nil or fn:match("^is%u") ~= nil or fn:match("^has%u") ~= nil
  end
  -- a value block gives a value, so a function that gives none is a flow block however it is marked
  call.pure = (pure and call.outputs[1] ~= nil) or nil
  return { call = call, place = place }
end

---The classes and the aliases of texts that a file declares, added to the lists given, which annotations.read takes.
---@param text string
---@param classes table<string, boolean>
---@param aliases table<string, string[]>
function annotations.scan(text, classes, aliases)
  local alias
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    local class = line:match("^%-%-%-@class%s+([%w_%.]+)")
    if class then
      classes[class] = true
    end
    local name = line:match("^%-%-%-@alias%s+([%w_%.]+)%s*$")
    if name then
      alias = { name = name, texts = {} }
    elseif alias then
      local text = line:match("^%-%-%-|%s*[\"']([^\"']*)[\"']")
      if text then
        alias.texts[#alias.texts + 1] = text
      elseif not line:match("^%-%-%-") then
        if alias.texts[1] then
          aliases[alias.name] = alias.texts
        end
        alias = nil
      end
    end
  end
end

return annotations
