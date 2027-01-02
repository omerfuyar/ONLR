-- What the workspaces that draw a component's values share (DESIGN 13.13, 13.14, 13.17): States draws a state machine, Animation the animations
-- of a sheet's frames, and Sound a sound and the volumes of the kinds of sound. Each shows the component of its type, one of the engine's own
-- (DESIGN 0.1), of the chosen node, and without one, offers to add it.

local project = require("project")
local shared = require("shared")
local fields = require("fields")
local services = require("services")

local drawn = {}

drawn.STATES = "onlr.states"
drawn.ANIMATION = "onlr.animation"
drawn.SOUND = "onlr.audio.source"
drawn.MIXER = "onlr.audio.mixer"

---@param file string?
---@param path string?
---@return onlr.editor.Node?
function drawn.nodeAt(file, path)
  local tree = file and shared.isThere(file, "node") and project.tree(file)
  return tree and tree.index and tree.index[path] or nil
end

---A node's component of a type, and what the preview answered of the type; nil when it has none, or the preview has not answered yet.
---@param node table? a node of a node file, or a running one
---@param typeName string
---@return table? component
---@return table? info
function drawn.componentOf(node, typeName)
  local component, info = node and node.components[typeName], project.typeInfo(typeName)
  if component and info then
    return component, info
  end
end

---The chosen node that a workspace shows: the last chosen with a component that it draws, or else the first chosen; nil while none is.
---@param typeName string
---@return string? file
---@return string? path
function drawn.chosen(typeName)
  local chosen = project.chosen()
  if not chosen.file or #chosen.paths == 0 then
    return
  end
  local path = chosen.paths[1]
  for i = #chosen.paths, 1, -1 do
    path = drawn.componentOf(drawn.nodeAt(chosen.file, chosen.paths[i]), typeName) and chosen.paths[i] or path
  end
  return chosen.file, path
end

---A workspace's panel without what it draws: why there is none, and a button that adds it to the node.
---@param typeName string
---@param file string?
---@param path string?
---@param texts { choose: string, lacks: string, add: string } what to choose, what the node lacks, and the button's label
---@return ui.Element
function drawn.nothing(typeName, file, path, texts)
  local node = drawn.nodeAt(file, path)
  if project.folder() == "" then
    return fields.noProject()
  elseif not (file and path and node) then
    return fields.empty(texts.choose)
  end
  return fields.empty(("%s %s"):format(node.name ~= "" and node.name or "The node", texts.lacks), {
    label = texts.add, id = "add", tooltip = ("Add %s to the node"):format(typeName), onClick = function()
      services.addComponent(file, path, typeName)
    end,
  })
end

return drawn
