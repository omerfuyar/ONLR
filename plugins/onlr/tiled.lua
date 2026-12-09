-- Tiled's maps, as the editor writes them (DESIGN 11.7, 13.10): the text of Tiled's Lua export, its fields in Tiled's order and a tile
-- layer's data in rows of its width, so a map that the Tile workspace saves reads as one that Tiled exported, and a change of a tile is
-- a change of one row. Plain Lua, with no other module, so the tests load it too.

local tiled = {}

-- The order of each table's fields, as Tiled's Lua export writes them; a field that is not listed follows, by name.
local ORDER = {
  map = { "version", "luaversion", "tiledversion", "class", "orientation", "renderorder", "width", "height", "tilewidth", "tileheight",
    "nextlayerid", "nextobjectid", "properties", "tilesets", "layers" },
  tileset = { "name", "firstgid", "class", "tilewidth", "tileheight", "spacing", "margin", "columns", "image", "imagewidth", "imageheight",
    "objectalignment", "tilerendersize", "fillmode", "tileoffset", "grid", "properties", "wangsets", "tilecount", "tiles" },
  tile = { "id", "type", "properties", "objectGroup", "animation" },
  layer = { "type", "draworder", "x", "y", "width", "height", "id", "name", "class", "visible", "opacity", "offsetx", "offsety", "parallaxx",
    "parallaxy", "properties", "encoding", "data", "objects", "layers", "image" },
  object = { "id", "name", "type", "shape", "x", "y", "width", "height", "rotation", "gid", "visible", "polygon", "polyline", "text",
    "properties" },
  -- the small tables, written on one line
  frame = { "tileid", "duration" },
  grid = { "orientation", "width", "height" },
  point = { "x", "y" },
}

-- The kinds of small tables, which go on one line.
local SHORT = { frame = true, grid = true, point = true }

-- What each field of a kind holds: a list of another kind, or a table of one.
local INNER = {
  map = { tilesets = "tileset", layers = "layer" },
  tileset = { tiles = "tile", grid = "grid", tileoffset = "point" },
  tile = { objectGroup = "layer", animation = "frame" },
  layer = { objects = "object", layers = "layer" },
  object = { polygon = "point", polyline = "point" },
}

local function quote(s)
  return ('"%s"'):format(s:gsub('[%c"\\]', function(c)
    local named = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
    return named[c] or ("\\%03d"):format(c:byte())
  end))
end

local function number(n)
  if n % 1 == 0 and math.abs(n) < 2 ^ 53 then
    return ("%d"):format(n)
  end
  return (("%.17g"):format(n))
end

local function isName(key)
  return type(key) == "string" and key:match("^[%a_][%w_]*$") ~= nil
end

local function isList(t)
  local n = #t
  if n == 0 then
    return false
  end
  for k in pairs(t) do
    if type(k) ~= "number" then
      return false
    end
  end
  return true
end

local function keysOf(t, order)
  local keys, seen = {}, {}
  for _, k in ipairs(order or {}) do
    if t[k] ~= nil then
      keys[#keys + 1], seen[k] = k, true
    end
  end
  local rest = {}
  for k in pairs(t) do
    if not seen[k] then
      rest[#rest + 1] = k
    end
  end
  table.sort(rest, function(a, b)
    return tostring(a) < tostring(b)
  end)
  for _, k in ipairs(rest) do
    keys[#keys + 1] = k
  end
  return keys
end

local write

-- A small table on one line, as Tiled writes { x = 0, y = 0 }: one of numbers, texts and booleans, of at most four fields.
local function short(t)
  local n = 0
  for _, v in pairs(t) do
    n = n + 1
    if type(v) == "table" or n > 4 then
      return false
    end
  end
  return n > 0
end

write = function(out, value, indent, kind, width)
  local t = type(value)
  if t == "number" then
    out[#out + 1] = number(value)
  elseif t == "string" then
    out[#out + 1] = quote(value)
  elseif t == "boolean" then
    out[#out + 1] = tostring(value)
  elseif t ~= "table" then
    error("a map holds no " .. t, 0)
  elseif next(value) == nil then
    out[#out + 1] = "{}"
  elseif width and isList(value) then
    -- a tile layer's data: a row of its width on each line
    local inner = indent .. "  "
    out[#out + 1] = "{\n"
    for first = 1, #value, width do
      local row = {}
      for i = first, math.min(first + width - 1, #value) do
        row[#row + 1] = number(value[i])
      end
      out[#out + 1] = inner .. table.concat(row, ", ") .. ",\n"
    end
    out[#out + 1] = indent .. "}"
  elseif isList(value) then
    local inner = indent .. "  "
    out[#out + 1] = "{\n"
    for _, v in ipairs(value) do
      out[#out + 1] = inner
      write(out, v, inner, kind)
      out[#out + 1] = ",\n"
    end
    out[#out + 1] = indent .. "}"
  elseif (not kind or SHORT[kind]) and short(value) then
    local parts = {}
    for _, k in ipairs(keysOf(value, kind and ORDER[kind])) do
      local item = {}
      write(item, value[k], "")
      parts[#parts + 1] = (isName(k) and k or ("[" .. (type(k) == "string" and quote(k) or tostring(k)) .. "]")) .. " = " .. table.concat(item)
    end
    out[#out + 1] = "{ " .. table.concat(parts, ", ") .. " }"
  else
    local inner = indent .. "  "
    out[#out + 1] = "{\n"
    for _, k in ipairs(keysOf(value, kind and ORDER[kind])) do
      out[#out + 1] = inner .. (isName(k) and k or ("[" .. (type(k) == "string" and quote(k) or tostring(k)) .. "]")) .. " = "
      local sub = kind and INNER[kind] and INNER[kind][k]
      local rows = kind == "layer" and k == "data" and value.encoding ~= "base64" and value.width or nil
      write(out, value[k], inner, sub, rows)
      out[#out + 1] = ",\n"
    end
    out[#out + 1] = indent .. "}"
  end
end

---A map's text, as Tiled's Lua export writes it.
---@param map table the table that the file returns
---@return string
function tiled.write(map)
  local out = { "return " }
  write(out, map, "", "map")
  out[#out + 1] = "\n"
  return table.concat(out)
end

return tiled
