-- The Preview panel (DESIGN 13.9): the ira-shader of the graph panel that had the focus last, drawn by the preview on a picture, a
-- checker until the user chooses an image of the project, at the panel's size. Its foot chooses the picture and pauses time. A graph
-- that does not build keeps its last picture, which the preview dims, with the error under it.

local ecs = require("ecs")
local ui = require("ui")
local draw = require("draw")
local ffi = require("ffi")
local buffer = require("string.buffer")
local project = require("project")
local runners = require("runners")
local graph = require("graph")

-- The height of the panel's foot, in layout units.
local FOOT = 36

---@class onlr.editor.ShaderPreview
---@field panel ecs.Panel
---@field id integer its number at the preview
---@field image string? the picture that the shader draws on, a path of the project; the checker when nil
---@field paused boolean time stands still
---@field time number the seconds of time that the last frame was drawn at
---@field picture draw.image? the last frame
---@field problem string? why the shader does not build
---@field asked string? what it asked of the preview last
---@field scale number
local Preview = {}
Preview.__index = Preview

function Preview.create(panel, saved)
  local self = setmetatable({ panel = panel, id = runners.newShaderView(), paused = false, time = 0, scale = 1 }, Preview)
  if type(saved) == "table" then
    self.image = type(saved.image) == "string" and saved.image or nil
    self.paused = saved.paused == true
    self.time = tonumber(saved.time) or 0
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

-- Asks the preview to draw the shader at the panel's size, on its picture, when any of them changed.
function Preview:ask(path, width, height)
  local key = table.concat({ path, width, height, self.image or "", tostring(self.paused) }, "|")
  if key == self.asked then
    return
  end
  local samePath = self.asked and self.asked:match("^[^|]*") == path
  self.asked = key
  if not samePath then
    self.problem = nil
  end
  runners.setShaderView(self.id, {
    kind = "shader", path = path, image = self.image, width = width, height = height, paused = self.paused, time = self.time,
  }, function(kind, message, block, size)
    self:onFrame(kind, message, block, size)
  end)
end

-- Opens the system's dialog for an image of the project to draw the shader on.
function Preview:choose()
  local folder = project.folder()
  ecs.dialog.show({ type = "openFile", filters = { { name = "Images", pattern = "png;jpg;jpeg;bmp;tga" } }, location = folder }, function(files)
    local path = files and files[1]
    if path and path:sub(1, #folder) == folder then
      self.image = path:sub(#folder + 1)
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
    return ui.column({ id = "root", grow = 1, padding = 16 }, {
      ui.text("Open an ira-shader in a graph panel: its preview shows here.", { color = "textDim", wrap = true }),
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
    rows[#rows + 1] = ui.text(self.problem, { id = "problem", color = "error", wrap = true, padding = 6 })
  end
  rows[#rows + 1] = ui.row({ id = "foot", height = FOOT, padding = 6, gap = 6, align = "center" }, {
    ui.text("On", { color = "textDim" }),
    ui.button(self.image and self.image:match("[^/]*$") or "Checker", { id = "image", tooltip = "Choose an image of the project to draw the shader on",
      onClick = function()
        self:choose()
      end }),
    self.image and ui.button("Checker", { id = "checker", tooltip = "Draw the shader on a checker", onClick = function()
      self.image = nil
      self.panel:redraw()
    end }) or false,
    ui.space({ grow = 1 }),
    ui.button({ ui.icon(self.paused and "play" or "pause") }, { id = "pause", tooltip = self.paused and "Play time" or "Pause time",
      onClick = function()
        self.paused = not self.paused
        self.panel:redraw()
      end }),
    ui.text(("%.1f s"):format(self.time), { id = "time", color = "textDim" }),
  })
  return ui.column({ id = "root", grow = 1 }, rows)
end

function Preview:saveState()
  return { image = self.image, paused = self.paused, time = self.time, problem = self.problem, shown = self.picture ~= nil }
end

function Preview:destroy()
  runners.setShaderView(self.id, nil)
  if self.picture then
    draw.freeImage(self.picture)
    self.picture = nil
  end
  ui.forget(self.panel)
end

ecs.panel.registerType(ui.panelType({
  name = "preview",
  title = "Preview",
  open = "onlr.showPreview",
  surface = "gpu",
  redrawOn = { "onlr.shaderGraph", "onlr.changed", "onlr.settings" },
  stateVersion = 1,
  create = Preview.create,
  view = Preview.view,
  saveState = Preview.saveState,
  destroy = Preview.destroy,
}))

return {}
