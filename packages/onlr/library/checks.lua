-- What a node file may hold (DESIGN 5, 6.2): a node's fields, and a value of each kind of property, with how an error says what is
-- wrong with one. The file knows nothing of LÖVE, so the editor checks what its services write by the same rules (DESIGN 13.1).

local checks = {}

---How many layers a project may have, one for each bit of the masks that they become (DESIGN 7.2).
checks.LAYERS = 16

---How many letters must be added, taken out, changed or swapped with the next to turn one text into another.
---@param a string
---@param b string
---@return integer
function checks.distance(a, b)
  local before, last, row = {}, {}, {}
  for j = 0, #b do
    last[j] = j
  end
  for i = 1, #a do
    row = { [0] = i }
    for j = 1, #b do
      local cost = a:byte(i) == b:byte(j) and 0 or 1
      row[j] = math.min(last[j] + 1, row[j - 1] + 1, last[j - 1] + cost)
      if i > 1 and j > 1 and a:byte(i) == b:byte(j - 1) and a:byte(i - 1) == b:byte(j) then
        row[j] = math.min(row[j], before[j - 2] + 1)
      end
    end
    before, last = last, row
  end
  return last[#b]
end

---The names closest to a name (case-insensitive Damerau-Levenshtein), in their order.
---@param name string
---@param names string[]
---@return string[]
function checks.closest(name, names)
  local own = name:lower()
  local most = #own <= 3 and 1 or 2
  local near, best = {}, most + 1
  for _, each in ipairs(names) do
    local d = checks.distance(own, each:lower())
    if d < best then
      near, best = {}, d
    end
    if d == best and d <= most then
      near[#near + 1] = each
    end
  end
  table.sort(near)
  return near
end

---The end of an error about a name that is none, such as ": did you mean radius?", or an empty text when too many names, or none, are meant.
---@param found string[] the names that may be meant
---@return string
function checks.meant(found)
  return #found > 0 and #found <= 3 and (": did you mean %s?"):format(table.concat(found, " or ")) or ""
end

---The same, for a name that is none of the names.
---@param name any
---@param names string[]
---@return string
function checks.hint(name, names)
  return checks.meant(checks.closest(tostring(name), names))
end

---A value as an error names it, such as the text "many".
---@param value any
---@return string
function checks.told(value)
  if type(value) == "string" then
    return ('the text "%s"'):format(#value > 40 and value:sub(1, 40) .. "..." or value)
  elseif type(value) == "number" then
    return "the number " .. value
  end
  return type(value) == "table" and "a table" or tostring(value)
end

---@param v any
---@return boolean
function checks.isNumber(v)
  return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
local isNumber = checks.isNumber

---Whether a value is a table of the items 1, 2, 3 and so on alone, or an empty one.
---@param v any
---@return boolean
function checks.isList(v)
  if type(v) ~= "table" then
    return false
  end
  local n = #v
  for k in pairs(v) do
    if type(k) ~= "number" or k < 1 or k > n or k % 1 ~= 0 then
      return false
    end
  end
  return true
end
local isList = checks.isList

local function isTexts(v)
  if not isList(v) then
    return false
  end
  for i = 1, #v do
    if type(v[i]) ~= "string" or v[i] == "" then
      return false
    end
  end
  return true
end

local function isNodes(v)
  if not isList(v) then
    return false
  end
  for i = 1, #v do
    if type(v[i]) ~= "table" then
      return false
    end
  end
  return true
end

local function isTable(v)
  return type(v) == "table"
end

-- A node's fields: what each takes, and what an error says that it is.
local FIELDS = {
  name = { function(v) return type(v) == "string" end, "a text" },
  posX = { isNumber, "a number" }, posY = { isNumber, "a number" }, rot = { isNumber, "a number" },
  sclX = { isNumber, "a number" }, sclY = { isNumber, "a number" }, z = { isNumber, "a number" },
  active = { function(v) return type(v) == "boolean" end, "true or false" },
  tags = { isTexts, "a list of texts, none of them empty" },
  componentOrder = { isTexts, "a list of texts, none of them empty" },
  components = { isTable, "a table of components" },
  children = { isNodes, "a list of nodes" },
}

---What is wrong with a value of a node's field, such as "field posX must be a number, not a table"; nil when nothing is, or the name is no field.
---@param field string
---@param value any
---@return string?
function checks.field(field, value)
  local rule = FIELDS[field]
  if rule and not rule[1](value) then
    local lists = type(value) == "table" and rule[2]:find("^a list") -- the list holds what it must not
    return ("field %s must be %s"):format(field, rule[2]) .. (lists and "" or ", not " .. checks.told(value))
  end
end

local LUA_TYPES = {
  bool = "boolean", integer = "number", number = "number", string = "string", choice = "string",
  color = "table", vector = "table", vector3 = "table", list = "table", group = "table", values = "table", curve = "table", gradient = "table",
}

-- What each kind takes, as an error says it.
local TAKES = {
  bool = "true or false", integer = "a whole number", number = "a number", string = "a text", choice = "one of its choices, a text",
  color = "a color, such as { 1, 0.5, 0, 1 }", vector = "a vector, such as { x = 0, y = 0 }",
  vector3 = "a vector, such as { x = 0, y = 0, z = 0 }", list = "a list", group = "a table of its fields",
  values = "a table of a shader's values", curve = "a curve's list of two points or more", gradient = "a gradient's table of two stops or more",
  image = "a file path, a text", shader = "a file path, a text", tileset = "a file path, a text", file = "a file path, a text",
  nodeFile = "a file path, a text", node = "a node id, a text", component = "a node id, a text",
  sound = "a sound's path, or { path, stream }", font = "{ path, size }",
}

-- The kinds that may have no value: a file, a node or a component that nothing chose; a font without one is LÖVE's own.
local MAY_LACK = { image = true, shader = true, tileset = true, sound = true, font = true, file = true, nodeFile = true, node = true, component = true }

---Whether a value of a kind that names a file, a node or a component names none. A node file leaves such a value out, or writes an empty text,
---which takes away what an instance's base names (DESIGN 9). Never so for the other kinds, such as a number or a text.
---@param kind string
---@param value any
---@return boolean
function checks.isNone(kind, value)
  return (value == nil or value == "") and MAY_LACK[kind] == true
end

local function takes(kind, value)
  return ("it takes %s, not %s"):format(TAKES[kind], checks.told(value))
end

-- The first name that a table holds and is none of the names.
local function otherKey(t, names)
  for k in pairs(t) do
    if not names[k] then
      return tostring(k)
    end
  end
end

local VECTOR = { x = true, y = true }
local VECTOR3 = { x = true, y = true, z = true }
local SOUND = { path = true, stream = true }
local FONT = { path = true, size = true }
local POINT = { x = true, y = true, blend = true, slope = true }
local POINT_BLENDS = { smooth = true, linear = true, steps = true }
local GRADIENT = { stops = true, blend = true }
local STOP = { position = true, color = true }
local STOP_BLENDS = { smooth = true, steps = true }

local function isColor(v)
  if not isList(v) or (#v ~= 3 and #v ~= 4) then
    return false
  end
  for i = 1, #v do
    if not isNumber(v[i]) then
      return false
    end
  end
  return true
end

local function pointProblem(point)
  if type(point) ~= "table" or not isNumber(point.x) or not isNumber(point.y) then
    return "a point needs the numbers x and y"
  end
  local other = otherKey(point, POINT)
  if other then
    return "a point has only x, y, blend and slope, not " .. other
  elseif point.blend ~= nil and not POINT_BLENDS[point.blend] then
    return ('a point\'s blend is "smooth", "linear" or "steps", not %s'):format(checks.told(point.blend))
  elseif point.slope ~= nil and not isNumber(point.slope) then
    return ("a point's slope is a number, not %s"):format(checks.told(point.slope))
  end
end

local function stopProblem(stop)
  if type(stop) ~= "table" or not isNumber(stop.position) or not isColor(stop.color) then
    return "a stop needs a position, a number, and a color"
  end
  local other = otherKey(stop, STOP)
  if other then
    return "a stop has only position and color, not " .. other
  end
end

-- The problem of the first item that has one, and the item's place, such as "[2]".
local function firstProblem(list, problemOf)
  for i, item in ipairs(list) do
    local problem = problemOf(item)
    if problem then
      return problem, "[" .. i .. "]"
    end
  end
end

-- What each kind's value must be beside its Lua type: gives the problem and where in the value it is.
---@type table<string, fun(value: any, decl: table): string?, string?>
local PROBLEMS = {
  number = function(value)
    return not isNumber(value) and takes("number", value) or nil
  end,
  integer = function(value)
    return (not isNumber(value) or value % 1 ~= 0) and takes("integer", value) or nil
  end,
  choice = function(value, decl)
    for _, choice in ipairs(decl.options.choices) do
      if value == choice then
        return nil
      end
    end
    return ('"%s" is not one of its choices (%s)'):format(value, table.concat(decl.options.choices, ", "))
  end,
  list = function(value)
    return not isList(value) and takes("list", value) or nil
  end,
  color = function(value)
    return not isColor(value) and takes("color", value) or nil
  end,
  vector = function(value)
    local other = otherKey(value, VECTOR)
    if other then
      return "a vector has only x and y, not " .. other
    end
    return not (isNumber(value.x) and isNumber(value.y)) and takes("vector", value) or nil
  end,
  vector3 = function(value)
    local other = otherKey(value, VECTOR3)
    if other then
      return "a vector3 has only x, y and z, not " .. other
    end
    return not (isNumber(value.x) and isNumber(value.y) and isNumber(value.z)) and takes("vector3", value) or nil
  end,
  curve = function(value)
    if not isList(value) or #value < 2 then
      return takes("curve", value)
    end
    return firstProblem(value, pointProblem)
  end,
  gradient = function(value)
    local other = otherKey(value, GRADIENT)
    if other then
      return "a gradient has only stops and blend, not " .. other
    elseif value.blend ~= nil and not STOP_BLENDS[value.blend] then
      return ('a gradient\'s blend is "smooth" or "steps", not %s'):format(checks.told(value.blend))
    elseif not isList(value.stops) or #value.stops < 2 then
      return takes("gradient", value)
    end
    local problem, at = firstProblem(value.stops, stopProblem)
    return problem, at and ".stops" .. at
  end,
  sound = function(value)
    if type(value) == "string" then
      return nil
    elseif type(value) ~= "table" then
      return takes("sound", value)
    end
    local other = otherKey(value, SOUND)
    if other then
      return "a sound has only path and stream, not " .. other
    elseif value.path ~= nil and type(value.path) ~= "string" then
      return ("a sound's path is a text, not %s"):format(checks.told(value.path))
    elseif value.stream ~= nil and type(value.stream) ~= "boolean" then
      return ("a sound's stream is true or false, not %s"):format(checks.told(value.stream))
    end
  end,
  font = function(value)
    if type(value) ~= "table" then
      return takes("font", value)
    end
    local other = otherKey(value, FONT)
    if other then
      return "a font has only path and size, not " .. other
    elseif value.path ~= nil and type(value.path) ~= "string" then
      return ("a font's path is a text, not %s"):format(checks.told(value.path))
    elseif value.size ~= nil and (not isNumber(value.size) or value.size <= 0) then
      return ("a font's size is a number over 0, not %s"):format(checks.told(value.size))
    end
  end,
}
for _, kind in ipairs({ "image", "shader", "tileset", "file", "nodeFile", "node", "component" }) do
  PROBLEMS[kind] = function(value)
    return type(value) ~= "string" and takes(kind, value) or nil
  end
end

---What is wrong with a value that a node file gives a property, and where in the value, such as ".stops[2]"; nil when nothing is. The
---items of a list, the fields of a group and a shader's values are values of their own, which the caller checks.
---@param decl table an onlr.Declaration, or the editor's copy of one
---@param value any
---@return string? problem
---@return string? at
function checks.value(decl, value)
  local kind = decl.kind
  local luaType = LUA_TYPES[kind]
  if luaType and type(value) ~= luaType then
    return takes(kind, value)
  end
  local problemOf = PROBLEMS[kind]
  if problemOf then
    return problemOf(value, decl)
  end
end

---What is wrong with one of a shader's values: a number, true or false, an image's path, or a table, such as a vector's list or a gradient.
---@param value any
---@return string?
function checks.shaderValue(value)
  if type(value) ~= "string" and type(value) ~= "boolean" and type(value) ~= "table" and not isNumber(value) then
    return ("a shader's value cannot be %s"):format(checks.told(value))
  end
end

return checks
