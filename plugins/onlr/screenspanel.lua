-- The Screens panel (DESIGN 13.16): the node file that the panels show as the game draws it on every screen of the Game bar's list, in small live
-- pictures, so the author sees at once on which screen an interface breaks. A click on one makes it the screen of the node views and of Play
-- (screens.lua), and shows the whole of it in the node view beside the panel. The preview draws the pictures (runner/gamescreen.lua).

local ecs = require("ecs")
local ui = require("ui")
local draw = require("draw")
local ffi = require("ffi")
local buffer = require("string.buffer")
local project = require("project")
local fields = require("fields")
local runners = require("runners")
local screens = require("screens")
local nodeview = require("nodeview")
local shared = require("shared")

local STYLES = ui.styles()

-- How high the pictures are at least and at most, the room around the panel's contents and around each picture, between the pictures, and
-- between one and its name, in layout units.
local LEAST, MOST, EDGE, PAD, GAP, NAME = 72, 480, 8, 6, 6, 4

---A screen in the panel, with how wide its name is, in layout units, and its picture's size in pixels.
---@class onlr.editor.ShownScreen
---@field screen onlr.editor.Screen
---@field chosen boolean
---@field name number
---@field width integer
---@field height integer

---@class onlr.editor.Screens
---@field panel ecs.Panel
---@field id integer its number at the preview
---@field asked string? what it asked of the preview last
---@field images table<string, draw.image> the last picture of each screen, by its key
---@field pixels table<string, string.buffer> where each one's pixels are put together, kept for the next
---@field failed boolean? whether the node file did not load, which its node view says
---@field shownScreens { key: string, width: integer, height: integer }[] the screens as the last show had them, for a test
local Screens = {}
Screens.__index = Screens

function Screens.create(panel)
  return setmetatable({ panel = panel, id = runners.newViewId(), images = {}, pixels = {}, shownScreens = {} }, Screens)
end

function Screens:dropImages()
  for _, image in pairs(self.images) do
    draw.freeImage(image)
  end
  self.images = {}
end

-- Asks the preview for no pictures any more, as while nobody sees them.
function Screens:close()
  self.asked = nil
  runners.setPictures(self.id, nil)
end

-- Takes the pictures out of a frame of the preview, which holds them all side by side (DESIGN 12.3).
function Screens:onFrame(message, block, size)
  self.panel:redraw()
  if not message.width then
    self.failed = true
    return
  end
  local width, height = message.width, message.height
  if not block or size ~= width * height * 4 then
    return
  end
  self.failed = nil
  local pixels = ffi.cast("uint8_t *", block)
  for _, place in ipairs(message.pictures) do
    if place.width >= 1 and place.height >= 1 and place.x >= 0 and place.y >= 0 and place.x + place.width <= width and place.y + place.height <= height then
      local own = self.pixels[place.key] or buffer.new(place.width * place.height * 4)
      self.pixels[place.key] = own
      own:reset()
      for row = place.y, place.y + place.height - 1 do
        own:putcdata(pixels + (row * width + place.x) * 4, place.width * 4)
      end
      local image = self.images[place.key]
      local w, h = 0, 0
      if image then
        w, h = draw.imageSize(image)
      end
      if image and w == place.width and h == place.height then
        draw.setImagePixels(image, own)
      else
        if image then
          draw.freeImage(image)
        end
        self.images[place.key] = draw.newImage(place.width, place.height, own)
      end
    end
  end
end

-- The screens of the panel, the chosen one on its side while Turn is on; their pictures have no size yet.
---@param scale number the surface's
---@return onlr.editor.ShownScreen[]
local function shownScreens(scale)
  local list = screens.list()
  local chosen, shown = screens.index(list), {}
  local _, note = fields.textSizes()
  for i, screen in ipairs(list) do
    screen = i == chosen and screens.turned() and screens.turn(screen) or screen
    shown[i] = { screen = screen, chosen = i == chosen, name = math.ceil((draw.font("ui"):measure(screen.label, note, scale))), width = 0, height = 0 }
  end
  return shown
end

-- The height at which the pictures fill a room of the panel, all of one height, in lines as they fit beside each other.
---@param shown onlr.editor.ShownScreen[]
---@param width number
---@param height number
---@return number
local function fittingHeight(shown, width, height)
  local _, note = fields.textSizes()
  local below = NAME + math.ceil(note * 1.5) + 2 * PAD
  for high = MOST, LEAST, -2 do
    local lines, across = 1, 0
    for _, each in ipairs(shown) do
      local wide = math.max(math.ceil(high * each.screen.width / each.screen.height), each.name) + 2 * PAD
      if across > 0 and across + GAP + wide > width then
        lines, across = lines + 1, 0
      end
      across = across + (across > 0 and GAP or 0) + wide
    end
    if across <= width and lines * (high + below) + (lines - 1) * GAP <= height then
      return high
    end
  end
  return LEAST
end

-- Asks the preview to draw the pictures, side by side in one frame, when what they show or their sizes changed.
---@param path string
---@param shown onlr.editor.ShownScreen[]
function Screens:ask(path, shown)
  local parts, asked, across, high = { path }, {}, 0, 0
  for i, each in ipairs(shown) do
    local screen = each.screen
    asked[i] = {
      key = screen.key, x = across, y = 0, width = each.width, height = each.height,
      window = { width = screen.width, height = screen.height, phone = screen.phone },
    }
    parts[#parts + 1] = ("%s %dx%d %dx%d"):format(screen.key, screen.width, screen.height, each.width, each.height)
    across, high = across + each.width, math.max(high, each.height)
  end
  local key = table.concat(parts, "|")
  if key == self.asked then
    return
  end
  if self.path ~= path then
    self.path, self.failed = path, nil
    self:dropImages()
  end
  self.asked = key
  runners.setPictures(self.id, { path = path, width = across, height = high, screens = asked, listen = function(message, block, size)
    self:onFrame(message, block, size)
  end })
end

-- Makes a screen the one of the node views and of Play, as it stands in the panel, and shows the whole of it in the node view beside the panel.
---@param each onlr.editor.ShownScreen
function Screens:choose(each)
  if not each.chosen then
    screens.choose(each.screen.key)
    screens.setTurned(false)
  end
  nodeview.showScreen(self.panel.workspace)
end

-- What the panel says in place of the pictures, or nil.
---@param path string?
function Screens:note(path)
  if project.folder() == "" then
    return fields.noProject()
  elseif not path then
    return fields.empty("Open a node file to see it on every screen.")
  elseif runners.loveMissing() then
    return fields.empty("The screens show once LÖVE is downloaded: the Game bar's button downloads it.")
  elseif self.failed then
    return fields.empty("This node file has an error, which the Console tells.")
  end
end

function Screens:view(surface)
  local path = shared.file()
  self.shownScreens = {}
  local shown = path and shownScreens(surface.scale) or {}
  if path and not runners.loveMissing() then
    local high = fittingHeight(shown, surface.width / surface.scale - 2 * EDGE, surface.height / surface.scale - 2 * EDGE)
    for _, each in ipairs(shown) do
      each.height = math.floor(high * surface.scale)
      each.width = math.max(1, math.floor(high * surface.scale * each.screen.width / each.screen.height + 0.5))
    end
    self:ask(path, shown)
  elseif self.asked then
    self:close()
  end
  local note = self:note(path)
  if note then
    return ui.column({ id = "root", grow = 1, padding = EDGE }, { note })
  end
  local boxes = {}
  for i, each in ipairs(shown) do
    local screen, image = each.screen, self.images[each.screen.key]
    local width, height = each.width / surface.scale, each.height / surface.scale
    self.shownScreens[i] = { key = screen.key, width = screen.width, height = screen.height }
    boxes[i] = ui.column({
      id = "screen:" .. screen.key, padding = PAD, gap = NAME, align = "center", stretch = false,
      background = each.chosen and "selected" or nil, hoverBackground = not each.chosen and "hover" or nil,
      tooltip = each.chosen and "Show the whole screen in the node view" or "Use this screen in the node view and for Play",
      onClick = function()
        self:choose(each)
      end,
    }, {
      image and ui.image(image, { id = "picture:" .. screen.key, width = width, height = height })
        or ui.column({ id = "picture:" .. screen.key, width = width, height = height, background = "field" }, {}),
      ui.text(screen.label, { style = STYLES.note }),
    })
  end
  return ui.scroll({ id = "root", grow = 1, padding = EDGE }, { ui.row({ id = "screens", gap = GAP, wrap = true, align = "start" }, boxes) })
end

-- While nobody sees the panel, the preview draws nothing for it.
function Screens:event(event)
  if event.type == "hidden" then
    self:close()
  elseif event.type == "shown" then
    self.panel:redraw()
  end
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1): the screens in their order, which of them have a picture, where
-- each picture is, and why none shows
function Screens:testState()
  local ids, drawn = {}, {}
  for i, screen in ipairs(self.shownScreens) do
    ids[i] = "picture:" .. screen.key
    drawn[screen.key] = self.images[screen.key] ~= nil
  end
  return { screens = self.shownScreens, drawn = drawn, rects = fields.rects(self.panel, ids), failed = self.failed, asked = self.asked ~= nil }
end

function Screens:destroy()
  self:close()
  self:dropImages()
end

ecs.panel.registerType(ui.panelType({
  name = "screens",
  title = "Screens",
  category = "Node",
  open = "onlr.showScreens",
  surface = "gpu",
  redrawOn = { "onlr.opened", "onlr.closed", "onlr.chosen", "onlr.changed", "onlr.settings", "onlr.state" },
  create = Screens.create,
  view = Screens.view,
  event = Screens.event,
  testState = Screens.testState,
  destroy = Screens.destroy,
}))

return {}
