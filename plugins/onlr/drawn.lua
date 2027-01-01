-- What the workspaces that draw a component's values share (DESIGN 13.13, 13.14, 13.17): States draws a state machine, Animation the animations
-- of a sheet's frames, and Sound a sound and the volumes of the kinds of sound. Each takes the first component of the chosen node whose type says that it can be drawn so (DESIGN 6.5), and without
-- one, offer to add it.

local fs = require("fs")
local project = require("project")
local shared = require("shared")
local fields = require("fields")
local services = require("services")

local drawn = {}

---What a type says for one of the workspaces: the field of the preview's answer of it, and the name in the type's file.
---@alias onlr.editor.Drawn { info: "states"|"animations"|"sounds"|"mixer", declares: string }

drawn.STATES = { info = "states", declares = "editorStates" }
drawn.ANIMATIONS = { info = "animations", declares = "editorAnimations" }
drawn.SOUNDS = { info = "sounds", declares = "editorSounds" }
drawn.MIXER = { info = "mixer", declares = "editorMixer" }

---@param file string?
---@param path string?
---@return onlr.editor.Node?
function drawn.nodeAt(file, path)
  local tree = file and shared.isThere(file, "node") and project.tree(file)
  return tree and tree.index and tree.index[path] or nil
end

---The first component of a node that a workspace draws, by its type's name, and what the preview answered of the type.
---@param node onlr.editor.Node?
---@param kind onlr.editor.Drawn
---@return string? typeName
---@return table? info
function drawn.componentOf(node, kind)
  local names = {}
  for name in pairs(node and node.components or {}) do
    names[#names + 1] = name
  end
  table.sort(names)
  for _, name in ipairs(names) do
    local info = project.typeInfo(name)
    if info and info[kind.info] then
      return name, info
    end
  end
end

---The chosen node that a workspace shows: the last chosen with a component that it draws, or else the first chosen; nil while none is.
---@param kind onlr.editor.Drawn
---@return string? file
---@return string? path
function drawn.chosen(kind)
  local chosen = project.chosen()
  if not chosen.file or #chosen.paths == 0 then
    return
  end
  local path = chosen.paths[1]
  for i = #chosen.paths, 1, -1 do
    path = drawn.componentOf(drawn.nodeAt(chosen.file, chosen.paths[i]), kind) and chosen.paths[i] or path
  end
  return chosen.file, path
end

-- The types that a workspace draws: the project's, and those of the packages that it lacks, each with its package, whose files say it as the
-- engine reads it (DESIGN 6.5, 11.2).
---@param kind onlr.editor.Drawn
---@return { name: string, package: string? }[]
local function typesOf(kind)
  local list = {}
  for _, name in ipairs(project.typeNames()) do
    local info = project.typeInfo(name)
    if info and info[kind.info] then
      list[#list + 1] = { name = name }
    end
  end
  for _, lacking in ipairs(#list == 0 and project.missingPackageTypes() or {}) do
    local text = fs.read(lacking.file)
    if text and text:find("%." .. kind.declares .. "%s*=%s*true") then
      list[#list + 1] = lacking
    end
  end
  return list
end

---A workspace's panel without what it draws: why there is none, and a button that adds it to the node.
---@param panel ecs.Panel
---@param kind onlr.editor.Drawn
---@param file string?
---@param path string?
---@param texts { choose: string, lacks: string, add: string, several: string } what to choose, what the node lacks, the button's label, and its
---tooltip when several types are there
---@return ui.Element
function drawn.nothing(panel, kind, file, path, texts)
  local node = drawn.nodeAt(file, path)
  if project.folder() == "" then
    return fields.noProject()
  elseif not (file and path and node) then
    return fields.empty(texts.choose)
  end
  local types = typesOf(kind)
  local function add(each)
    if each.package then
      project.addPackageComponent(file, { path }, each.name, each.package)
    else
      services.addComponent(file, path, each.name)
    end
  end
  return fields.empty(("%s %s"):format(node.name ~= "" and node.name or "The node", texts.lacks), types[1] and {
    label = texts.add, id = "add",
    tooltip = types[2] and texts.several
      or types[1].package and ("Add %s, which adds the %s package to the project"):format(types[1].name, types[1].package) or ("Add %s to the node"):format(types[1].name),
    onClick = function()
      if not types[2] then
        add(types[1])
        return
      end
      local entries = {}
      for i, each in ipairs(types) do
        entries[i] = { label = each.name, onClick = function() add(each) end }
      end
      panel:openMenu(entries)
    end,
  } or nil)
end

return drawn
