-- Which component of a node gives a property of another one its value, as its type's editorSets says (DESIGN 6.5): an onlr.anchor that stretches a
-- shape, or a suit.layout with Fit. The inspector shows such a value as it is and does not let it change (13.4), and the Shape tool has no handle
-- for it (13.3).

local format = require("format")
local project = require("project")
local resolve = require("resolve")

local setby = {}

-- A condition's value in words, such as on for a switch.
local function valueInWords(value)
  if type(value) == "boolean" then
    return value and "on" or "off"
  end
  return tostring(value)
end

-- What sets a property of one node's component, or nil.
---@param node table of its node file's tree, or as the running game sent it
---@param live boolean?
---@param what string
---@return string?
local function whyOf(node, typeName, name, live, what)
  local names = {}
  for owner in pairs(node.components) do
    names[#names + 1] = owner
  end
  table.sort(names)
  for _, owner in ipairs(names) do
    local info = project.typeInfo(owner)
    for _, set in ipairs(info and info.sets or {}) do
      if set.type == typeName and set.property == name then
        local component = node.components[owner]
        local values = resolve.withDefaults(live and component or component.values, info)
        if values.enabled ~= false and resolve.matchesWhen(set.when, function(other) return values[other] end) then
          local property = next(set.when or {})
          return ("%s sets %s"):format(owner, what) .. (property and (": %s is %s"):format(format.words(property), valueInWords(values[property])) or "")
        end
      end
    end
  end
end

---What the inspector says of a property that other components of the nodes set; nil for one that a node of them has of its own.
---@param nodes table[]
---@param typeName string
---@param name string
---@param live boolean?
---@param what string? what it is for the text; "it" when left out
---@return string?
function setby.why(nodes, typeName, name, live, what)
  local first
  for _, node in ipairs(nodes) do
    local why = whyOf(node, typeName, name, live, what or "it")
    if not why then
      return nil
    end
    first = first or why
  end
  return first
end

return setby
