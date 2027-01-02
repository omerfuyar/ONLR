-- The Preview panel (DESIGN 13.9): the ira-shader of the graph panel that had the focus last, drawn by the preview on a picture, a
-- checker until the user chooses an image of the project, at the panel's size. Its foot chooses the picture and sets the graph's time,
-- which the blocks' pictures show too: it pauses it, sets it back to 0, takes typed seconds, and starts it again after a loop. A graph
-- that does not build keeps its last picture, which the preview dims, with the error under it.

local ecs = require("ecs")
local ui = require("ui")
local draw = require("draw")
local ffi = require("ffi")
local buffer = require("string.buffer")
local project = require("project")
local fields = require("fields")
local runners = require("runners")
local graph = require("graph")

-- The estimated minimum height of the panel's foot, in layout units (foot wraps in narrow panels).
local FOOT = 36
local STYLES = ui.styles()

-- The seconds after which time starts again at 0, at first, so it never grows without end (DESIGN 13.9).
local LOOP = 10

---@class onlr.editor.ShaderPreview
---@field panel ecs.Panel
---@field id integer its number at the preview
---@field image string? the picture that the shader draws on, a path of the project; the checker when nil
---@field paused boolean time stands still
---@field time number the seconds of time that the last frame was drawn at
---@field loop number the seconds after which time starts again at 0; 0 never
---@field clocked string? the graph and the settings that it gave the preview's clock last
---@field picture draw.image? the last frame
---@field problem string? why the shader does not build
---@field asked string? what it asked of the preview last
---@field scale number
local Preview = {}
Preview.__index = Preview

function Preview.create(panel, saved)
  local self = setmetatable({ panel = panel, id = runners.newShaderView(), paused = false, time = 0, loop = LOOP, scale = 1 }, Preview)
  if type(saved) == "table" then
    self.image = type(saved.image) == "string" and saved.image or nil
    self.paused = saved.paused == true
    self.time = tonumber(saved.time) or 0
    self.loop = math.max(0, tonumber(saved.loop) or LOOP)
  end
  return self
end

-- A frame of the preview, or the shader's error.
function Preview:onFrame(kind, message, block, size)
  if kind == "error" then
    self.problem = message.message and tostring(message.message) or nil
    self.panel:redraw()
    return
  end
  local w, h = message.width, message.height
  if not block or type(w) ~= "number" or type(h) ~= "number" or size ~= w * h * 4 then
    return
  end
  local sb = buffer.new()
  sb:set(ffi.cast("uint8_t*", block), size)
  local pw, ph = 0, 0
  if self.picture then
    pw, ph = draw.imageSize(self.picture)
  end
  if self.picture and pw == w and ph == h then
    draw.setImagePixels(self.picture, sb)
  else
    if self.picture then
      draw.freeImage(self.picture)
    end
    self.picture = draw.newImage(w, h, sb)
  end
  self.time = tonumber(message.time) or self.time
  self.panel:redraw()
end

-- Sets the graph's time in the preview, whose pictures all show it: whether it stands still and its loop, when they or the graph
-- changed, and seconds, when the user set them.
function Preview:clock(path, time)
  local key = table.concat({ path, tostring(self.paused), self.loop }, "|")
  if key == self.clocked and time == nil then
    return
  end
  self.clocked = key
  if time then
    self.time = time
  end
  runners.setShaderClock(path, { paused = self.paused, loop = self.loop, time = time })
end

-- Asks the preview to draw the shader at the panel's size, on its picture, when any of them changed.
function Preview:ask(path, width, height)
  self:clock(path)
  local key = table.concat({ path, width, height, self.image or "" }, "|")
  if key == self.asked then
    return
  end
  local samePath = self.asked and self.asked:match("^[^|]*") == path
  self.asked = key
  if not samePath then
    self.problem = nil
  end
  runners.setShaderView(self.id, {
    kind = "shader", path = path, image = self.image, width = width, height = height,
  }, function(kind, message, block, size)
    self:onFrame(kind, message, block, size)
  end)
end

-- Opens the system's dialog for an image to draw the shader on, one from outside the project copied into it first, after asking, as every
-- row of a file does. No code can close that dialog, so the panel may be gone when the answer comes, which then goes nowhere.
function Preview:choose()
  local folder = project.folder()
  ecs.dialog.show({ type = "openFile", filters = { { name = "Images", pattern = "png;jpg;jpeg;bmp;tga;aseprite;ase" } }, location = folder }, function(files)
    local path = not self.closed and files and files[1] and project.bringIn(files[1])
    if path then
      self.image = path
      self.panel:redraw()
    end
  end)
end

function Preview:view(surface)
  self.scale = surface.scale
  local path = graph.lastGraph("shader")
  if not path then
    if self.asked then
      runners.setShaderView(self.id, nil)
      self.asked = nil
    end
    return ui.column({ id = "root", grow = 1, padding = 8 }, {
      project.folder() == "" and fields.noProject() or fields.empty("Open an ira-shader from Files to preview it."),
    })
  end
  local width = math.max(1, math.floor(surface.width))
  local height = math.max(1, math.floor(surface.height - FOOT * self.scale))
  self:ask(path, width, height)
  local area = {}
  if self.picture then
    area[1] = ui.image(self.picture, { id = "picture", width = width / self.scale, height = height / self.scale })
  end
  local rows = {
    ui.column({ id = "area", grow = 1, align = "center" }, area),
  }
  if self.problem then
    rows[#rows + 1] = ui.notice("error", self.problem, { id = "problem", padding = 6 })
  end
  rows[#rows + 1] = ui.row({ id = "foot", style = STYLES.bar, padding = 6, gap = 6, align = "center", wrap = true }, {
    ui.text("On", { color = "textDim" }),
    ui.button(self.image and self.image:match("[^/]*$") or "Checker", { id = "image", tooltip = "Choose a test image from the project",
      onClick = function()
        self:choose()
      end }),
    self.image and ui.button("Checker", { id = "checker", tooltip = "Preview on a checkerboard background", onClick = function()
      self.image = nil
      self.panel:redraw()
    end }) or false,
    ui.space({ grow = 1 }),
    ui.button({ ui.icon(self.paused and "play" or "pause") }, { id = "pause", tooltip = self.paused and "Play time" or "Pause time",
      onClick = function()
        self.paused = not self.paused
        self.panel:redraw()
      end }),
    ui.button({ ui.icon("reset") }, { id = "reset", tooltip = "Set time back to 0", onClick = function()
      self:clock(path, 0)
      self.panel:redraw()
    end }),
    ui.number(math.floor(self.time * 10 + 0.5) / 10, { id = "time", width = 56, min = 0, step = 0.1, unit = "s",
      tooltip = "Current shader time in seconds", onSubmit = function(value)
        self:clock(path, value)
        self.panel:redraw()
      end }),
    ui.text("loop", { color = "textDim" }),
    ui.number(self.loop, { id = "loop", width = 56, min = 0, step = 1, unit = "s",
      tooltip = "Loop duration in seconds (0 plays continuously)", onSubmit = function(value)
        self.loop = math.max(0, value)
        self:clock(path)
        self.panel:redraw()
      end }),
  })
  return ui.column({ id = "root", grow = 1 }, rows)
end

-- what the panel reads back when it opens again (DESIGN 13.1)
function Preview:saveState()
  return { image = self.image, paused = self.paused, time = self.time, loop = self.loop }
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1)
function Preview:testState()
  return { image = self.image, paused = self.paused, time = self.time, loop = self.loop, problem = self.problem, shown = self.picture ~= nil,
    choose = ui.rect(self.panel, "image") }
end

function Preview:destroy()
  self.closed = true
  runners.setShaderView(self.id, nil)
  if self.picture then
    draw.freeImage(self.picture)
    self.picture = nil
  end
end

ecs.panel.registerType(ui.panelType({
  name = "preview",
  title = "Preview",
  category = "Graphs",
  open = "onlr.showPreview",
  surface = "gpu",
  redrawOn = { "onlr.shaderGraph", "onlr.changed", "onlr.settings" },
  stateVersion = 1,
  create = Preview.create,
  view = Preview.view,
  saveState = Preview.saveState, testState = Preview.testState,
  destroy = Preview.destroy,
}))

return {}
