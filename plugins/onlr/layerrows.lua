-- The project's layers, which manifest.lua declares (DESIGN 3.2, 7.2), and the dropdown of them that a property whose pick is "layer" is in
-- the inspector (DESIGN 13.4).

local ui = require("ui")
local project = require("project")

local layerrows = {}

---The project's layers in the order that its manifest declares them. A project that declares none has one, default, as in the engine.
---@return string[]
function layerrows.list()
  local manifest = project.folder() ~= "" and project.manifest() or nil
  local names = {}
  for _, name in ipairs(manifest and type(manifest.layers) == "table" and manifest.layers or {}) do
    if type(name) == "string" and name ~= "" then
      names[#names + 1] = name
    end
  end
  return #names > 0 and names or { "default" }
end

---The first layer that a property's value names and the manifest does not declare, which stops the game, at any depth of a list or a group;
---nil when there is none. An empty text names none where the property's default is empty.
---@param decl table the property's declaration
---@param value any
---@return string?
function layerrows.unknown(decl, value)
  if type(value) == "table" then
    for _, item in ipairs(decl.item and value or {}) do
      local found = layerrows.unknown(decl.item, item)
      if found then
        return found
      end
    end
    for _, field in ipairs(decl.fields or {}) do
      local found = layerrows.unknown(field, value[field.name])
      if found then
        return found
      end
    end
  elseif type(value) == "string" and decl.options and decl.options.pick == "layer" and (value ~= "" or decl.default ~= "") then
    for _, name in ipairs(layerrows.list()) do
      if name == value then
        return nil
      end
    end
    return value
  end
end

---The control of a text whose pick is "layer" (DESIGN 6.2): a dropdown of the project's layers, which shows its layer. One that the manifest
---does not declare, which stops the game, stands first, in red.
---@param id string
---@param value string? the layer, or nil when the chosen nodes' differ
---@param set fun(layer: string)
---@param none boolean? whether None stands in it, an empty text, as for a property whose default is empty
---@return ui.Element
function layerrows.pick(id, value, set, none)
  local names, labels = layerrows.list(), {}
  if none then
    table.insert(names, 1, "")
  end
  local selected = 0
  for i, name in ipairs(names) do
    if name == value then
      selected = i
    end
  end
  local unknown = value ~= nil and selected == 0
  if unknown then
    table.insert(names, 1, value)
    selected = 1
  end
  for i, name in ipairs(names) do
    labels[i] = name == "" and "None" or name
  end
  return ui.dropdown(selected, labels, { id = id, grow = 1, color = unknown and "error" or nil,
    tooltip = value == nil and "Selected nodes differ. Choose a layer"
      or unknown and (value == "" and "Choose a layer" or ("No layer in manifest.lua is named %s. Choose one"):format(value))
      or "Choose a layer from manifest.lua",
    onChange = function(i)
      set(names[i])
    end })
end

return layerrows
