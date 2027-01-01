-- The Parts panel (DESIGN 13.16): the ready nodes that the packages give, such as suit's button, each a picture with its name. A click adds one where
-- parts.lua says, and a drag puts it at its place, on a node view or in the node hierarchy.

local ecs = require("ecs")
local ui = require("ui")
local project = require("project")
local runners = require("runners")
local fields = require("fields")
local parts = require("parts")
local shared = require("shared")

local STYLES = ui.styles()

-- The size of a tile and of its picture, and the room between tiles: three of them fit beside each other in the UI workspace's side column.
local TILE, ICON, GAP = 76, 48, 4

---@class onlr.editor.Parts
---@field panel ecs.Panel
---@field tiles string[] the ids of the tiles that the last show built, for a test
local Parts = {}
Parts.__index = Parts

function Parts.create(panel)
  return setmetatable({ panel = panel, tiles = {} }, Parts)
end

-- The parts of a package, as tiles.
---@param file string the node file that they go into
---@param group onlr.editor.PartGroup
function Parts:tilesOf(file, group)
  local tiles = {}
  for i, part in ipairs(group.parts) do
    local id = ("part:%s.%s"):format(part.owner, part.name)
    self.tiles[#self.tiles + 1] = id
    tiles[i] = ui.column({ id = id, padding = 4, gap = 4, align = "center", tooltip = parts.tip(part) }, {
      ui.icon(part.icon, { width = ICON, height = ICON }),
      ui.text(part.name, { textScale = STYLES.note.textScale, maxLines = 2 }),
    })
  end
  return ui.list({
    id = "parts:" .. group.owner, columnWidth = TILE, gap = GAP,
    onClick = function(i)
      if group.parts[i] then
        parts.click(file, group.parts[i])
      end
    end,
    onDrag = function(i)
      local part = group.parts[i]
      if part then
        return "onlr.part", { owner = part.owner, name = part.name }
      end
    end,
  }, tiles)
end

function Parts:view()
  self.tiles = {}
  local file = shared.file()
  local groups = parts.groups()
  if project.folder() == "" then
    return ui.column({ id = "root", grow = 1, padding = 8 }, { fields.noProject() })
  elseif not file then
    return ui.column({ id = "root", grow = 1, padding = 8 }, { fields.empty("Open a node file to add parts to it.") })
  elseif shared.running and runners.running.playing then
    return ui.column({ id = "root", grow = 1, padding = 8 }, { fields.empty("This is the running game. Parts go into the node file.", {
      label = "Show node file", id = "showFile", onClick = function()
        shared.setRunning(false)
      end }) })
  elseif not groups[1] then
    return ui.column({ id = "root", grow = 1, padding = 8 }, { fields.empty("No package here has parts.") })
  end
  local children = { ui.text("Click to add, or drag to a place.", { style = STYLES.note }) }
  for _, group in ipairs(groups) do
    children[#children + 1] = ui.section(group.owner, { id = "package:" .. group.owner }, {
      group.lacking and ui.text("Not in the project. Its first part adds it.", { style = STYLES.note, wrap = true }) or false,
      group.older and fields.empty(("The project's %s is older and has no parts yet."):format(group.owner), {
        label = "Update", id = "update:" .. group.owner, tooltip = "Open Packages, which updates it", onClick = function()
          shared.show("onlr.packages")
        end,
      }) or self:tilesOf(file, group),
    })
  end
  return ui.scroll({ id = "root", grow = 1, padding = 8, gap = 8 }, children)
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1): where each part's tile is, by its package and its name
function Parts:testState()
  return { tiles = self.tiles, rects = fields.rects(self.panel, self.tiles), showFile = ui.rect(self.panel, "showFile") }
end

ecs.panel.registerType(ui.panelType({
  name = "parts",
  title = "Parts",
  category = "Node",
  open = "onlr.showParts",
  surface = "gpu",
  redrawOn = { "onlr.opened", "onlr.closed", "onlr.chosen", "onlr.changed", "onlr.packages", "onlr.disk", "onlr.shown" },
  create = Parts.create,
  view = Parts.view,
  testState = Parts.testState,
}))

return {}
