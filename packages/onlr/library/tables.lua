-- What the table family's blocks do as the game runs (DESIGN 6.8): a built ira-script calls these, onlr_tables.item(list, 2,
-- "vector"), so a mistake, as an index past the list's end, is an error that names what the block needs. Each error is of the
-- line that called, level 2, whose block the engine and the editor name. kind is the kind of the pin that the item goes
-- into, when a wire decided one, and an item of another is an error too.

local nodes = require("onlr.library.node")

local tables = {}

local function numbers(value, ...)
  if type(value) ~= "table" then
    return false
  end
  for _, key in ipairs({ ... }) do
    if type(value[key]) ~= "number" then
      return false
    end
  end
  return true
end

-- Whether a value is of a kind of an ira-script's pins (wires.KINDS), by the kind.
local IS = {
  bool = function(value)
    return type(value) == "boolean"
  end,
  integer = function(value)
    return type(value) == "number" and value == math.floor(value)
  end,
  number = function(value)
    return type(value) == "number"
  end,
  string = function(value)
    return type(value) == "string"
  end,
  vector = function(value)
    return numbers(value, "x", "y")
  end,
  color = function(value)
    return numbers(value, 1, 2, 3)
  end,
  image = function(value)
    return type(value) == "userdata" and value.typeOf ~= nil and value:typeOf("Texture")
  end,
  node = nodes.isNode,
  table = function(value)
    return type(value) == "table"
  end,
}

-- The kinds as a message names them, as the editor's pins do.
local NAMES = { bool = "a toggle", integer = "a whole number", number = "a number", string = "a text", vector = "a vector",
  color = "a color", image = "an image", node = "a node", table = "a table" }

-- What a value is, as a message says it.
local function named(value)
  local kind = type(value)
  if value == nil then
    return "nothing"
  elseif kind == "number" then
    return ("the number %s"):format(tostring(value))
  elseif kind == "string" then
    return ("the text %q"):format(value)
  elseif kind == "boolean" then
    return ("the toggle %s"):format(tostring(value))
  elseif kind ~= "table" then
    return tostring(value)
  end
  for _, one in ipairs({ "node", "vector", "color" }) do
    if IS[one](value) then
      return NAMES[one]
    end
  end
  return "a table"
end

local function tableProblem(label, list)
  if type(list) ~= "table" then
    return ("%s needs a table, not %s"):format(label, named(list))
  end
end

local function indexProblem(label, list, index, last)
  local problem = tableProblem(label, list)
  if problem then
    return problem
  elseif IS.integer(index) and index >= 1 and index <= last then
    return nil
  elseif last == 0 then
    return ("%s got an empty table, which has no item %s"):format(label, tostring(index))
  end
  return ("%s needs an index from 1 to %d, not %s"):format(label, last, tostring(index))
end

local function kindProblem(label, what, value, kind)
  if kind and not IS[kind](value) then
    return ("%s gives %s, but %s is %s"):format(label, NAMES[kind], what, named(value))
  end
end

---Get Item: a list's item, from 1.
function tables.item(list, index, kind)
  local problem = indexProblem("Get Item", list, index, type(list) == "table" and #list or 0)
    or kindProblem("Get Item", "item " .. tostring(index), list[index], kind)
  if problem then
    error(problem, 2)
  end
  return list[index]
end

---Table Length: how many items a list has.
function tables.length(list)
  local problem = tableProblem("Table Length", list)
  if problem then
    error(problem, 2)
  end
  return #list
end

---Find: the index of a list's first item that is a value, or 0. A vector or a colour is one of the same numbers, as Equal
---compares them.
function tables.find(list, value, kind)
  local problem = tableProblem("Find Item", list)
  if problem then
    error(problem, 2)
  end
  for i = 1, #list do
    local item = list[i]
    if item == value then
      return i
    elseif kind == "vector" and IS.vector(item) and item.x == value.x and item.y == value.y then
      return i
    elseif kind == "color" and IS.color(item) and item[1] == value[1] and item[2] == value[2] and item[3] == value[3]
      and (item[4] or 1) == (value[4] or 1) then
      return i
    end
  end
  return 0
end

---Set Item: changes an item that the list has.
function tables.set(list, index, value)
  local problem = indexProblem("Set Item", list, index, type(list) == "table" and #list or 0)
  if problem then
    error(problem, 2)
  end
  list[index] = value
end

---Add Item: a new item at the list's end.
function tables.add(list, value)
  local problem = tableProblem("Add Item", list)
  if problem then
    error(problem, 2)
  end
  list[#list + 1] = value
end

---Insert Item: a new item at an index, which moves those from there on by one; one past the end adds it there.
function tables.insert(list, index, value)
  local problem = indexProblem("Insert Item", list, index, type(list) == "table" and #list + 1 or 0)
  if problem then
    error(problem, 2)
  end
  table.insert(list, index, value)
end

---Remove Item: takes an item out, which moves those after it back by one, and gives it.
function tables.remove(list, index, kind)
  local problem = indexProblem("Remove Item", list, index, type(list) == "table" and #list or 0)
    or kindProblem("Remove Item", "item " .. tostring(index), list[index], kind)
  if problem then
    error(problem, 2)
  end
  local item = table.remove(list, index)
  return item
end

---Get Field: what a table holds under a text key.
function tables.field(from, key, kind)
  local problem = tableProblem("Get Field", from)
  if not problem and from[key] == nil then
    problem = ("Get Field finds no field %q in the table"):format(tostring(key))
  end
  problem = problem or kindProblem("Get Field", "the field " .. tostring(key), from[key], kind)
  if problem then
    error(problem, 2)
  end
  return from[key]
end

---Has Field: whether a table holds something under a text key.
function tables.has(from, key)
  local problem = tableProblem("Has Field", from)
  if problem then
    error(problem, 2)
  end
  return from[key] ~= nil
end

---Set Field: puts a value under a text key, whether the table held one or not.
function tables.setField(from, key, value)
  local problem = tableProblem("Set Field", from)
  if problem then
    error(problem, 2)
  end
  from[key] = value
end

-- The iterators of For Each Item, one for each kind, so a loop makes no garbage.
local iterators = {}

local function iterator(kind)
  return function(list, index)
    index = index + 1
    local item = list[index]
    if item == nil then
      return nil
    end
    local problem = kindProblem("For Each Item", "item " .. index, item, kind)
    if problem then
      error(problem, 2)
    end
    return index, item
  end
end

---For Each Item: goes over a list as ipairs does, with each item's kind checked.
function tables.each(list, kind)
  local problem = tableProblem("For Each Item", list)
  if problem then
    error(problem, 2)
  end
  local key = kind or "any"
  iterators[key] = iterators[key] or iterator(kind)
  return iterators[key], list, 0
end

return tables
