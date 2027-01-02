-- What a component type says to the editor alone, in the fields of its table whose names start with editor (DESIGN 6.5): editorIcon,
-- editorHolds and editorSets. The engine keeps those names free and reads none of them, so a game does not check them. The preview does,
-- as it answers what a type declares (DESIGN 12.5), and a wrong one is an error of the type in the editor.

local property = require("onlr.library.property")

local marks = {}

---@class onlr.Marks
---@field icon string? the icon that the node view shows for a node of it with nothing to see: a name, or an SVG file of the project
---@field holds boolean|string? whether its node takes what is put on it in the editor, or the choice property that says which way its
---nodes stand; nil for a type that says nothing
---@field sets {type: string, property: string, when: table<string, any>?}[]? what its components set of others

---@param info onlr.Type
---@return string?
local function iconOf(info)
  local icon = rawget(info.table, "editorIcon")
  if icon ~= nil and type(icon) ~= "string" then
    error(('%s: editorIcon is an icon\'s name, such as "onlr.sound", or an SVG file, such as "images/spawner.svg"'):format(info.file), 0)
  end
  return icon ~= "" and icon or nil
end

---@param info onlr.Type
---@param kinds table<string, string> the kind of each property
---@return boolean|string?
local function holdsOf(info, kinds)
  local holds = rawget(info.table, "editorHolds")
  if holds ~= nil and type(holds) ~= "boolean" and kinds[holds] ~= "choice" then
    error(('%s: editorHolds is true for a type that arranges the nodes under its own, or the name of its choice property that says "row" or "column"; false for one that holds none; or left out'):format(info.file), 0)
  end
  return holds
end

---@param info onlr.Type
---@param kinds table<string, string>
---@return {type: string, property: string, when: table<string, any>?}[]?
local function setsOf(info, kinds)
  local says = rawget(info.table, "editorSets")
  if says == nil then
    return nil
  end
  local out = {}
  for i, entry in ipairs(type(says) == "table" and says or {}) do
    if type(entry) ~= "table" or type(entry[1]) ~= "string" or type(entry[2]) ~= "string" then
      out = {}
      break
    end
    local why = entry.when ~= nil and property.validateWhen(entry.when, ("editorSets %s %s when"):format(entry[1], entry[2]), function(name)
      return kinds[name] ~= nil
    end)
    if why then
      error(("%s: %s"):format(info.file, why), 0)
    end
    out[i] = { type = entry[1], property = entry[2], when = entry.when }
  end
  if not out[1] then
    error(('%s: editorSets is a list of a type\'s name and its property\'s, such as { { "onlr.shape", "width", when = { fit = true } } }'):format(info.file), 0)
  end
  return out
end

---What a loaded type says to the editor. An error names the type's file and what is wrong.
---@param info onlr.Type
---@return onlr.Marks
function marks.of(info)
  local kinds = {}
  for _, p in ipairs(info.properties) do
    kinds[p.name] = p.decl.kind
  end
  return { icon = iconOf(info), holds = holdsOf(info, kinds), sets = setsOf(info, kinds) }
end

return marks
