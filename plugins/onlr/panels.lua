-- The panels of ONLR's own, apart from the node view (DESIGN 13.1): the node hierarchy, the inspector, the tools' bars,
-- the project settings, the search and the graph panel. Each shows the project that project.lua holds, and changes it through its functions.

local ecs = require("ecs")
local project = require("project")
local console = require("console")
local nodeview = require("nodeview")
local files = require("files")
local viewer = require("viewer")
local shared = require("shared")
local graph = require("graph")

require("hierarchy")
require("inspector")
require("tools")
require("settings")

-- What the project says shows in the console.
ecs.event.subscribe("onlr.said", function(_, text)
  console.add(text, "info", nil, "onlr")
end)

-- Save and the game's keys act on the whole project, so the preset binds them for the whole editor, and the core binds undo and
-- redo, which act on the project's history from every panel (DESIGN 13.1, 13.6).
-- Backspace deletes as Delete does, for a keyboard without Delete, as on a Mac (DESIGN 13.9)
ecs.key.bind("onlr.hierarchy", "Delete", "onlr.deleteChosen")
ecs.key.bind("onlr.hierarchy", "Backspace", "onlr.deleteChosen")
ecs.key.bind("onlr.hierarchy", "Ctrl+D", "onlr.duplicateChosen")
ecs.key.bind("onlr.hierarchy", "H", "onlr.hideChosen")
-- Escape ends a pick of a node in every panel of ONLR's, wherever the focus went while it waits (DESIGN 13.4)
ecs.key.bind("onlr", "Escape", "onlr.cancelPick")
ecs.key.bind("onlr.hierarchy", "L", "onlr.lockChosen")
ecs.key.bind("onlr.hierarchy", "Shift+A", "onlr.selectWithChildren")
-- F frames the nodes chosen in the hierarchy in their node view, as it does in the node view (DESIGN 13.4)
ecs.key.bind("onlr.hierarchy", "F", "onlr.frame")
-- the tools' keys work in the Transform bar that shows them, as in the node view
for key, name in pairs({ W = "onlr.toolMove", E = "onlr.toolTurn", R = "onlr.toolScale", T = "onlr.toolShape" }) do
  ecs.key.bind("onlr.transform", key, name)
end

-- The files panel shows the project's folder, and the editor says what its files are (DESIGN 13.7).
local function showFolder()
  files.setFolder(project.folder())
end

files.setHandlers({
  -- A click on a file shows it without opening it: in the asset viewer when one is open, and in the inspector.
  choose = function(path)
    viewer.show(project.folder() .. path)
    shared.chooseFile(path)
  end,
  -- A double click opens it where it is edited (shared.openFile)
  open = shared.openFile,
  kinds = {
    { label = "Node file", make = function(path)
      path = path:gsub("%.lua$", "") .. ".lua"
      if not path:match("^nodes/") then
        path = "nodes/" .. path:match("[^/]*$")
      end
      local ok, message = project.newNodeFile(path)
      if ok then
        nodeview.openFile(path)
      end
      return ok, message
    end },
    { label = "Script", make = function(path)
      path = path:gsub("%.lua$", "") .. ".lua"
      if not path:match("^components/") then
        path = "components/" .. path:match("[^/]*$")
      end
      return project.newScript(path)
    end },
    -- a graph in its kind's folder, which opens in a graph panel (DESIGN 13.9)
    { label = "Ira-Script", make = function(path)
      return graph.newFile("ira-scripts", path)
    end },
    { label = "Ira-Shader", make = function(path)
      return graph.newFile("ira-shaders", path)
    end },
  },
  -- A node dragged from the node hierarchy onto a folder is saved as a node file there, as its Save as node file does, under its name
  -- or a free one, and an instance takes its place; a folder outside nodes/ gives it to nodes/. When the dragged node is among the chosen
  -- ones, each chosen node that is not inside another is saved so, as one change (DESIGN 13.5).
  drops = {
    ["onlr.node"] = function(value, dir)
      local t = type(value) == "table" and project.tree(value.file)
      if not (t and t.index[value.path]) then
        return false, "The dragged node is not there any more."
      end
      local chosen = project.chosen()
      local paths = { value.path }
      if chosen.file == value.file then
        for _, path in ipairs(chosen.paths) do
          if path == value.path then
            paths = chosen.paths
          end
        end
      end
      local saved, newFiles, taken = {}, {}, {}
      for _, path in ipairs(paths) do
        local inside = false
        for _, other in ipairs(paths) do
          inside = inside or path:sub(1, #other + 1) == other .. "/"
        end
        local node = t.index[path]
        if node and not inside then
          saved[#saved + 1] = path
          newFiles[#newFiles + 1] = shared.freeNodeFile(node.name, dir, taken)
          taken[newFiles[#newFiles]] = true
        end
      end
      local ok, message = project.saveAsNodeFile(value.file, saved, newFiles)
      if ok then
        files.reveal(newFiles[1])
      end
      return ok, message
    end,
  },
  -- The grid's pictures tell a node file, a component's script, a shader, the manifest and a package from other files and folders; the
  -- files panel knows the rest by their endings, and images show as small pictures (DESIGN 13.7).
  icon = function(path, folder)
    if folder then
      return path:match("^packages/[^/]+$") and { icon = "folderPackage", color = "accent" } or nil
    elseif path:match("^nodes/.+%.lua$") then
      return { icon = "fileNode", color = "accent" }
    elseif path:match("^components/.+%.lua$") then
      return { icon = "fileCode", color = "#98c379" }
    elseif path:match("%.glsl$") or path:match("^ira%-shaders/.+%.lua$") then
      return { icon = "fileShader", color = "#c678dd" }
    elseif path:match("^ira%-scripts/.+%.lua$") then
      return { icon = "fileCode", color = "#56b6c2" }
    elseif path == "manifest.lua" then
      return { icon = "fileSettings" }
    end
  end,
  rename = project.renameFile,
  deleteNote = function(path)
    local users = project.usersOf(path)
    if #users > 0 then
      return "These files name it: " .. table.concat(users, ", ") .. "."
    end
  end,
})

-- Unlocked, the files panel follows what is chosen, as Unity's Project window does: the node file of the node view that has the
-- focus, or the base of a chosen instance (DESIGN 13.7); not the node that holds a graph, which the graph chose, so the files panel stays
-- at the graph's file.
ecs.event.subscribe("onlr.chosen", function(_, chosen)
  if not chosen.file or chosen.held then
    return
  end
  local path = chosen.file
  if #chosen.paths == 1 and project.file(chosen.file) then
    local node = project.tree(chosen.file).index[chosen.paths[1]]
    path = node and node.instanceOf or path
  end
  files.reveal(path)
end)

ecs.event.subscribe("onlr.opened", showFolder)
ecs.event.subscribe("onlr.closed", showFolder)
ecs.event.subscribe("onlr.disk", function(_, value)
  if value.kind == "asset" then
    viewer.reload(project.folder() .. value.path)
  end
end)
showFolder()
