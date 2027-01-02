-- The Sheet panel over a sprite that plays no animations (DESIGN 13.14): a click takes a picture of the sheet as the sprite's part, its quad,
-- a drag beside the pictures a box, the part's edges drag, and a picture that is dragged onto the node view or the hierarchy becomes a node.
-- animationpanels.lua holds the panel, and the sprite's image on ui's canvas; cut.lua finds the pictures.

local ui = require("ui")
local gpu = require("gpu")
local console = require("console")
local project = require("project")
local services = require("services")
local fields = require("fields")
local rows = require("inspectorrows")
local animation = require("animationstate")
local cut = require("cut")

local STYLES = ui.styles()
local SPRITE = "onlr.sprite"
-- how near a press finds an edge of the part, and how far it moves before it drags, in layout units
local EDGE, THRESHOLD = 5, 5
-- the least size of a cell on the screen whose lines show
local SMALL = 4

local pick = {}

---What the user chose in the panel's row, which its session keeps: whether clicks take cells, each image's cells, the empty pixels kept around
---a picture, and whether a picked part gets its origin in its middle.
---@class onlr.editor.PickOptions
---@field grid table<string, boolean> by the image's path
---@field cells table<string, onlr.editor.CutGrid> by the image's path
---@field space integer
---@field middle boolean

---@param saved any what the session kept
---@return onlr.editor.PickOptions
function pick.restore(saved)
  saved = type(saved) == "table" and saved or {}
  return {
    grid = type(saved.grid) == "table" and saved.grid or {}, cells = type(saved.cells) == "table" and saved.cells or {},
    space = type(saved.space) == "number" and saved.space or 0, middle = saved.middle == true,
  }
end

---The panel over a node without a sprite.
---@param node onlr.editor.Node
---@return ui.Element
function pick.nothing(node)
  return fields.empty(("%s has no sprite."):format(node.name ~= "" and node.name or "The node"), {
    label = "Add sprite", id = "addSprite", tooltip = "Add onlr.sprite to the node", onClick = function()
      services.addComponent(animation.state.file, animation.state.path, SPRITE)
    end,
  })
end

-- The part that the shown node's sprite draws; the whole image when its quad has no size, or an Aseprite file's first frame (DESIGN 6.9).
---@return onlr.editor.Cut
local function partOf(self)
  local values = self.sprite.values
  local q = type(values.quad) == "table" and values.quad or {}
  local w, h = tonumber(q.width) or 0, tonumber(q.height) or 0
  if w > 0 and h > 0 then
    return { x = tonumber(q.x) or 0, y = tonumber(q.y) or 0, width = w, height = h }
  end
  local drawing = self.image.drawing
  return { x = 0, y = 0, width = drawing and drawing.width or self.image.width, height = drawing and drawing.height or self.image.height }
end

-- The cells that clicks take, which over an Aseprite file with frames are the frames; nil while they take pictures.
---@return onlr.editor.CutGrid?
local function gridOf(self)
  local drawing = self.image.drawing
  if drawing and drawing.count > 1 then
    return { width = drawing.width, height = drawing.height, gap = drawing.spacing }
  end
  return self.options.grid[self.path] and self.options.cells[self.path] or nil
end

-- The pictures of the image, which are looked for once, as the image stays until its file changes.
local function picturesOf(image)
  image.pictures = image.pictures or cut.pictures(image.raw, image.width, image.height)
  return image.pictures
end

-- What a click at a point of the image takes: a picture, with the room that stays around it, or a cell; nil where nothing is.
---@return onlr.editor.Cut? rect
---@return boolean? carried whether a drag from there takes it along: not an empty cell, nor an image that is one picture, where a drag draws a box
local function pictureAt(self, x, y)
  local image, grid = self.image, gridOf(self)
  if grid then
    local cell = cut.cellAt(grid, x, y, image.width, image.height)
    return cell, cell ~= nil and cut.shows(image.raw, image.width, cell)
  end
  local found = cut.at(picturesOf(image), x, y)
  if not found then
    return nil
  end
  return cut.spaced(found, self.options.space, image.width, image.height), not cut.isWhole(found, image.width, image.height)
end

-- The box of a drag, on whole cells while there is a grid.
---@return onlr.editor.Cut?
local function boxOf(self, drag)
  local image, grid = self.image, gridOf(self)
  if not grid then
    return cut.between(drag.fromX, drag.fromY, drag.toX, drag.toY, image.width, image.height)
  end
  local from, to = cut.cellAt(grid, drag.fromX, drag.fromY, image.width, image.height), cut.cellAt(grid, drag.toX, drag.toY, image.width, image.height)
  drag.last = to or drag.last
  return from and drag.last and cut.joined(from, drag.last) or nil
end

-- The values that a sprite gets for a part: its quad, none for the whole image, and its origin when it goes to the middle.
---@param rect onlr.editor.Cut
---@return { quad: table, origin: table? }
local function valuesFor(self, rect)
  local whole = cut.isWhole(rect, self.image.width, self.image.height)
  return {
    quad = whole and { x = 0, y = 0, width = 0, height = 0 } or { x = rect.x, y = rect.y, width = rect.width, height = rect.height },
    -- on a whole pixel, so a picture of an odd size stays sharp
    origin = self.options.middle and { x = math.floor(rect.width / 2), y = math.floor(rect.height / 2) } or nil,
  }
end

-- The shown node, and the other chosen nodes whose sprites show the same image, which get the part with it.
local function pathsOf(self)
  local file, path = animation.state.file, animation.state.path
  local chosen, paths = project.chosen(), { path }
  local index = project.tree(file).index
  for _, other in ipairs(chosen.file == file and chosen.paths or {}) do
    local sprite = index[other] and index[other].components[SPRITE]
    if other ~= path and sprite and sprite.values.image == self.path then
      paths[#paths + 1] = other
    end
  end
  return file, paths
end

-- Gives the sprites a part, as one change of the history.
---@param rect onlr.editor.Cut
local function take(self, rect)
  local file, paths = pathsOf(self)
  local values = valuesFor(self, rect)
  for name in pairs(values) do
    if rows.hasLockedAtOrInside(file, paths, SPRITE .. "." .. name) then
      console.add(("%s of the sprite is locked in the inspector, so its part does not change."):format(name == "quad" and "Quad" or "Origin"), "warn", nil, "onlr")
      return
    end
  end
  project.setValues(file, paths, SPRITE, values, "Change Part")
end

-- The row under the image

-- Draws the panel again, as an option changed.
local function changed(self)
  self.panel:redraw()
end

---@return ui.Element
function pick.row(self)
  local options, path, grid = self.options, self.path, gridOf(self)
  -- an Aseprite file's frames are of its own size
  local framed = self.image.drawing ~= nil and self.image.drawing.count > 1
  local part = self.drag and self.drag.rect or partOf(self)
  local function size(name, tooltip, least)
    return grid and not framed and ui.number(grid[name], { id = name, width = 48, min = least, step = 1, digits = 0, unit = "px", tooltip = tooltip, onSubmit = function(value)
      if value then
        grid[name] = math.max(least, math.floor(value))
        changed(self)
      end
    end })
  end
  return ui.row({ id = "foot", padding = 4, gap = 8, align = "center", wrap = true }, {
    ui.text(("Click a %s, or drag it onto the node view. Drag beside it to draw a box."):format(framed and "frame" or grid and "cell" or "picture"),
      { grow = 1, style = STYLES.note, wrap = true, tooltip = "Hold Shift to draw a box from anywhere" }),
    ui.text(("%d × %d"):format(part.width, part.height), { style = STYLES.note, tooltip = ("The size of the shown part in pixels, at %d, %d"):format(part.x, part.y) }),
    not framed and ui.toggle(grid ~= nil, { id = "grid", label = "Grid", tooltip = "Take cells of one size instead of single pictures", onChange = function(on)
      -- the cells start as large as the part that shows, as it is most likely one of them
      local now = partOf(self)
      local whole = cut.isWhole(now, self.image.width, self.image.height)
      options.grid[path] = on or nil
      options.cells[path] = options.cells[path] or { width = whole and 16 or now.width, height = whole and 16 or now.height, gap = 0 }
      changed(self)
    end }) or false,
    size("width", "Cell width", 1) or false,
    grid and not framed and ui.text("×", { color = "textDim" }) or false,
    size("height", "Cell height", 1) or false,
    grid and not framed and ui.text("Gap", { color = "textDim" }) or false,
    size("gap", "Empty pixels between cells", 0) or false,
    not grid and ui.text("Space", { color = "textDim" }) or false,
    not grid and ui.number(options.space, { id = "space", width = 48, min = 0, step = 1, digits = 0, unit = "px", tooltip = "Empty pixels to keep around a picture",
      onSubmit = function(value)
        options.space = math.max(0, math.floor(value or 0))
        changed(self)
      end }) or false,
    ui.toggle(options.middle, { id = "middle", label = "Origin in middle", tooltip = "Also set the origin to the middle of the part, so the sprite turns around it",
      onChange = function(on)
        options.middle = on
        changed(self)
      end }),
  })
end

-- The image

---Draws what the mode shows over the image: the grid, the part, and what a click or the drag takes.
---@param surface ecs.Surface
function pick.draw(self, surface)
  local z, image, grid = self.room.zoom, self.image, gridOf(self)
  local function place(rect)
    local x, y = self:toPanel(rect.x, rect.y)
    return x, y, rect.width * z, rect.height * z
  end
  if grid and math.min(grid.width, grid.height) * z >= SMALL then
    local columns, rowCount = cut.cells(grid, image.width, image.height)
    local r = self.room
    for row = 0, rowCount - 1 do
      for column = 0, columns - 1 do
        local x, y, w, h = place(cut.cell(grid, column, row))
        if x < r.x + r.width and x + w > r.x and y < r.y + r.height and y + h > r.y then
          gpu.outline(surface, x, y, w, h, 1, "#80808066")
        end
      end
    end
  end
  local drag = self.drag
  local x, y, w, h = place(drag and drag.kind == "edge" and drag.rect or partOf(self))
  gpu.outline(surface, x - 2, y - 2, w + 4, h + 4, 2, "accent")
  local lit = drag and drag.kind == "box" and drag.rect or not drag and not self.edges and self.over or nil
  if lit then
    x, y, w, h = place(lit)
    gpu.fill(surface, x, y, w, h, "drop")
  end
end

-- The edges of the part near a point of the image, which a drag moves.
local function edgesAt(self, x, y)
  return cut.edgesAt(partOf(self), x, y, EDGE / self.room.zoom)
end

local function cursorOf(edges)
  return not edges and "default" or edges.x and edges.y and "move" or edges.x and "resizeX" or "resizeY"
end

---The panel's events over the image, but those that move and zoom it, which are ui's. Gives whether it took one.
---@param event ecs.PanelEvent
---@param x number the pointer's place in the panel, in layout units
---@param y number
---@return boolean
function pick.event(self, event, x, y)
  local kind, image = event.type, self.image
  local px, py = self:toImage(x, y)
  local inside = self:isInside(x, y)
  if kind == "pointerDown" and event.button == 1 and inside then
    local edges = not event.shift and edgesAt(self, px, py)
    local found, carried = pictureAt(self, px, py)
    self.drag = { startX = x, startY = y, fromX = px, fromY = py, toX = px, toY = py, part = partOf(self), edges = edges or nil, found = found,
      carried = carried and not event.shift }
  elseif kind == "pointerDown" and event.button == 3 and inside then
    local framed = image.drawing ~= nil and image.drawing.count > 1
    self.panel:openMenu({ { label = framed and "Show first frame" or "Show whole image", enabled = self.sprite.values.quad ~= nil, onClick = function()
      take(self, { x = 0, y = 0, width = image.width, height = image.height })
    end } })
  elseif kind == "pointerMove" and self.drag then
    local drag = self.drag
    if not drag.kind and math.max(math.abs(x - drag.startX), math.abs(y - drag.startY)) < THRESHOLD then
      return true
    end
    if not drag.kind and not drag.edges and drag.carried then
      local values = valuesFor(self, drag.found)
      self.drag, self.over = nil, nil
      self.panel:startDrag("onlr.picture", { image = self.path, quad = values.quad, origin = values.origin })
      self.panel:redraw()
      return true
    end
    drag.kind = drag.edges and "edge" or "box"
    drag.toX, drag.toY = px, py
    if drag.edges then
      drag.rect = cut.stretched(drag.part, drag.edges, px, py, image.width, image.height, gridOf(self))
    else
      drag.rect = boxOf(self, drag)
    end
  elseif kind == "pointerMove" then
    self.edges = inside and edgesAt(self, px, py) or nil
    self.over = inside and pictureAt(self, px, py) or nil
    self.panel.cursor = cursorOf(self.edges)
  elseif kind == "pointerLeave" then
    self.over, self.edges = nil, nil
  elseif kind == "pointerUp" and self.drag then
    local drag = self.drag
    self.drag = nil
    if drag.kind and drag.rect then
      take(self, drag.rect)
    elseif not drag.kind and drag.found then
      take(self, drag.found)
    end
  else
    return false
  end
  self.panel:redraw()
  return true
end

---What a test reads of the mode: the pictures or the cells that clicks take and the part, as places in the panel in layout units.
function pick.testState(self)
  local function place(rect)
    local x, y = self:toPanel(rect.x, rect.y)
    return { x = x, y = y, width = rect.width * self.room.zoom, height = rect.height * self.room.zoom }
  end
  local pictures = {}
  for i, rect in ipairs(gridOf(self) and {} or picturesOf(self.image)) do
    pictures[i] = place(rect)
  end
  return { pictures = pictures, part = place(partOf(self)), image = place({ x = 0, y = 0, width = self.image.width, height = self.image.height }),
    rects = fields.rects(self.panel, { "grid", "width", "height", "gap", "space", "middle" }) }
end

return pick
