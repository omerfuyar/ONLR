-- What uses a file of the project, or a package (DESIGN 13.7), found by projectuses.lua: the row Used by, in the inspector and the Packages
-- panel, counts the places, and Show uses, there and in the files panel's menu, lists them in a menu, each of which goes to its place.

local ecs = require("ecs")
local ui = require("ui")
local files = require("files")
local console = require("console")
local project = require("project")
local nodeview = require("nodeview")
local shared = require("shared")

local usedby = {}

local LIMIT = 200 -- the most places that the menu lists, as the search's results

-- the files that LÖVE, the engine and the editor look for by their names, which nothing of the project needs to name
local ROOTS = { ["main.lua"] = true, ["conf.lua"] = true, ["manifest.lua"] = true }

-- What was found for the files asked about since the project changed last, so a panel that draws often finds it once.
---@type table<string, onlr.editor.Use[]>
local found = {}
for _, name in ipairs({ "onlr.opened", "onlr.closed", "onlr.changed", "onlr.types", "onlr.disk", "onlr.renamed", "files.changed" }) do
  ecs.event.subscribe(name, function()
    found = {}
  end)
end

local function usesOf(path)
  found[path] = found[path] or project.usesOf(path)
  return found[path]
end

---Goes to a place of the project, such as one that uses a file or that the search found: the node, chosen in a node view, the block in a graph
---panel, the script's line in the code editor, or the file where it is edited.
---@param use onlr.editor.Use
function usedby.open(use)
  if use.node then
    nodeview.showNodes(use.file, { use.node })
  elseif use.block then
    ecs.service.get("onlr.showBlock")(use.file, use.block)
  elseif use.line then
    console.open(use.file, use.line)
  else
    shared.openFile(use.file)
  end
end

---Opens a menu at the pointer of every place that uses a file, or a file in a folder, under the files that they are in; a click on one goes
---there.
---@param panel ecs.Panel
---@param path string
function usedby.show(panel, path)
  local list = usesOf(path)
  local entries, file, labels = {}, nil, {}
  for i, use in ipairs(list) do
    if i > LIMIT then
      entries[#entries + 1] = { label = ("… and %d more"):format(#list - LIMIT), enabled = false }
      break
    end
    if use.file ~= file then
      file, labels = use.file, {}
      entries[#entries + 1] = { label = file, heading = true }
      for _, block in ipairs(shared.graphBlocks(file)) do
        labels[block.id] = block.inside and ("%s \u{203A} %s"):format(block.inside, block.label) or block.label
      end
    end
    entries[#entries + 1] = { label = use.name or labels[use.block] or use.block, tooltip = use.how, onClick = function()
      usedby.open(use)
    end }
  end
  if not entries[1] then
    entries[1] = { label = "Nothing found that uses " .. path:match("[^/]*$"), enabled = false }
  end
  panel:openMenu(entries)
end

---The row of how many places use a file, or a file in a folder, with Show uses, or nothing for one that LÖVE or the editor finds by its name.
---@param panel ecs.Panel
---@param path string
---@return ui.Element?
function usedby.row(panel, path)
  if ROOTS[path] or path:match("^packages/[^/]+/manifest%.lua$") then
    return nil
  end
  local list = usesOf(path)
  return ui.property("Used by",
    { tooltip = "The nodes, graph blocks, tilesets and script lines that name it. A path that a script builds from parts is not found." }, {
      ui.text(#list == 0 and "Nothing found" or ("%d place%s"):format(#list, #list == 1 and "" or "s"), { grow = 1 }),
      #list > 0 and ui.button("Show uses", { id = "showUses", tooltip = "List them, to go to each", onClick = function()
        usedby.show(panel, path)
      end }) or false,
    })
end

-- the files panel's menu has it too, for a file or a folder (OpenECS-std DESIGN 29)
files.setMenuEntry("Show uses", "List what names it: nodes, graph blocks, tilesets and script lines", function(path, panel)
  usedby.show(panel, path)
end)

return usedby
