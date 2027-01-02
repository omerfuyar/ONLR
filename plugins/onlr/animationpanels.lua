-- The panels of the Animation workspace (DESIGN 13.14). Sheet shows the image that the chosen node's sprite shows, cut by the grid of its
-- onlr.animation (DESIGN 10.3): a click or a drag over its frames adds them to the chosen
-- animation. Over a sprite without animations it picks the part that the sprite shows, as sheetpick.lua does. Frames holds the component's animations, and the chosen one's frames in time, as wide as each shows, with a picture that plays.
-- animationstate.lua holds what both show, and the edits.

local ecs = require("ecs")
local ui = require("ui")
local draw = require("draw")
local gpu = require("gpu")
local shared = require("shared")
local project = require("project")
local fields = require("fields")
local drawn = require("drawn")
local nodeview = require("nodeview")
local animation = require("animationstate")
local model = require("animationmodel")
local pick = require("sheetpick")

local STYLES = ui.styles()
local state = animation.state

-- the greatest zoom at which a sheet shows whole, and the least size of a frame on the screen whose lines show
local FIT, SMALL = 8, 4
-- how near a press finds a frame's right edge, and how far it moves before it drags the frame
local EDGE, THRESHOLD = 5, 5
-- the least time that a drag gives a frame, which is also its step
local STEP = 0.01
-- how often the picture looks whether its next frame came, in seconds
local TICK = 0.02

local focused ---@type onlr.editor.SheetPanel|onlr.editor.FramesPanel?
nodeview.useDiagram(function()
  -- while Sheet picks a sprite's part, the keys act on the nodes, but for Escape, which ends its drag
  return focused and (not focused.sprite or focused.drag) and animation.actions or nil
end)

-- Escape ends a drag in the focused panel, and changes nothing.
function animation.actions.cancelDrag()
  if focused and focused.drag then
    focused.drag = nil
    focused.panel:redraw()
    return true
  end
  return false
end

-- Follows a panel's focus, for the keys (nodeview.lua).
local function follows(self, event)
  if event.type == "focused" then
    focused = self
  elseif event.type == "unfocused" and focused == self then
    focused = nil
  end
end

local function nothing(panel)
  return ui.column({ id = "root", grow = 1, padding = 8 }, {
    drawn.nothing(drawn.ANIMATION, state.file, state.path, { choose = "Choose a node with a sprite in the hierarchy.",
      lacks = "has no sprite animations.", add = "Add animations" }),
  })
end

-- What Ctrl and a key do, read here after ui, so a field that is edited keeps them for its text, as in a graph.
local CTRL = { A = "selectAll", C = "copyChosen", V = "paste", D = "duplicateChosen" }

-- The keys of both panels that are no bindings.
local function keyDown(event)
  local action = event.ctrl and not event.shift and not event.alt and CTRL[event.key]
  if action then
    animation.actions[action](animation.actions)
  elseif event.ctrl or event.alt or event.shift then
    return false
  elseif event.key == "Space" then
    animation.play(not state.playing)
  elseif event.key == "Left" or event.key == "Right" then
    animation.step(event.key == "Left" and -1 or 1)
  else
    return false
  end
  return true
end

-- Draws one frame of the sheet inside a rectangle, whole and in its middle.
local function drawFrame(surface, image, grid, frame, x, y, width, height)
  local fx, fy, fw, fh = model.cell(grid, frame.column, frame.row)
  local z = math.min(width / fw, height / fh)
  -- whole steps keep the pixels square
  z = z >= 1 and math.floor(z) or z
  local w, h = fw * z, fh * z
  local left, top = math.floor(x + (width - w) / 2), math.floor(y + (height - h) / 2)
  gpu.clip(surface, left, top, w, h, function()
    gpu.image(surface, image.texture, left - fx * z, top - fy * z, image.width * z, image.height * z)
  end)
end

-- Sheet

---@class onlr.editor.SheetPanel
---@field panel ecs.Panel
---@field room any the ui.Room of the canvas, as it was drawn, or nil
---@field drag table?
---@field over { column: integer, row: integer }|onlr.editor.Cut|nil the frame under the pointer, or the picture
---@field image any the image that it shows, with its texture, and its path
---@field path string?
---@field sprite table? the sprite's component while it picks its part, as its node has no animations
---@field options onlr.editor.PickOptions
---@field picks boolean? whether the last show was of a sprite's part
---@field edges table? the edges of the part that the pointer is at
local Sheet = {}
Sheet.__index = Sheet

function Sheet.create(panel, saved)
  local self = setmetatable({ panel = panel, scale = 1 }, Sheet)
  self.options = pick.restore(type(saved) == "table" and saved.pick)
  return self
end

function Sheet:view(surface)
  self.scale, self.cells, self.image, self.sprite, self.room = surface.scale, nil, nil, nil, nil
  local sheet, node = animation.sheet()
  local image, path = animation.image(node)
  local sprite = node and node.components["onlr.sprite"]
  self.panel.title = path and ("Sheet: " .. path:match("[^/]*$")) or "Sheet"
  if not node then
    return nothing(self.panel)
  elseif not sprite then
    return ui.column({ id = "root", grow = 1, padding = 8 }, { pick.nothing(node) })
  elseif not image or not image.texture then
    return ui.column({ id = "root", grow = 1, padding = 8 }, {
      fields.empty(image and ("%s cannot be read: %s"):format(path, tostring(image.error)) or "Give the node's sprite an image in the inspector, such as a sheet of pictures."),
    })
  end
  if path ~= self.path or self.picks ~= (sheet == nil) then
    -- what was under the pointer is not there any more, and another image shows whole again
    if self.path and self.path ~= path then
      ui.fit(self.panel, "sheet")
    end
    self.path, self.picks, self.over, self.edges, self.drag = path, sheet == nil, nil, nil, nil
    self.panel.cursor = "default"
  end
  if not sheet then
    self.image, self.sprite = image, sprite
    return ui.column({ id = "root", grow = 1 }, { self:canvas(image), ui.separator(), pick.row(self) })
  end
  local columns, rows = model.cells(sheet.grid, image.width, image.height)
  self.image, self.grid, self.cells = image, sheet.grid, { columns = columns, rows = rows }
  local item = animation.item(sheet)
  local owner = animation.owner(sheet)
  return ui.column({ id = "root", grow = 1 }, {
    self:canvas(image),
    ui.separator(),
    ui.row({ padding = 4, gap = 8 }, {
      ui.text(owner and ("Draw frames and name tags in Aseprite. Each tag of %s is an animation."):format(owner)
        or columns * rows == 0 and "The grid's frames are larger than the image. Change Grid in the inspector."
        or ("Click a frame, or drag over several, to add them to %s."):format(item and item.name or "a new animation"), { grow = 1, style = STYLES.note }),
      ui.text(("%d × %d frames"):format(columns, rows), { style = STYLES.note, tooltip = "How many frames the grid cuts out of the image" }),
    }),
  })
end

-- The image on ui's canvas, which the wheel zooms and the middle button moves, with what the mode shows over it.
---@param image any
---@return ui.Element
function Sheet:canvas(image)
  return ui.canvas(nil, { id = "sheet", contentWidth = image.width, contentHeight = image.height, fitZoom = FIT, onDraw = function(surface, room)
    self.room = room
    local left, top = self:toPanel(0, 0)
    gpu.fill(surface, left, top, image.width * room.zoom, image.height * room.zoom, "field")
    gpu.image(surface, image.texture, left, top, image.width * room.zoom, image.height * room.zoom)
    if self.cells then
      self:drawFrames(surface)
    else
      pick.draw(self, surface)
    end
  end })
end

-- A point of the image as one of the panel's, in layout units, and back.
function Sheet:toPanel(x, y)
  local room = self.room
  return room.x + (x - room.left) * room.zoom, room.y + (y - room.top) * room.zoom
end

function Sheet:toImage(x, y)
  local room = self.room
  return (x - room.x) / room.zoom + room.left, (y - room.y) / room.zoom + room.top
end

-- Whether a point of the panel is on the canvas.
function Sheet:isInside(x, y)
  local room = self.room
  return x >= room.x and x < room.x + room.width and y >= room.y and y < room.y + room.height
end

function Sheet:cellAt(x, y)
  local px, py = self:toImage(x, y)
  return model.cellAt(self.grid, self.cells.columns, self.cells.rows, px, py)
end

-- The frames of a dragged rectangle, row after row, as they are added.
local function dragged(drag)
  local list = {}
  for row = math.min(drag.from[2], drag.to[2]), math.max(drag.from[2], drag.to[2]) do
    for column = math.min(drag.from[1], drag.to[1]), math.max(drag.from[1], drag.to[1]) do
      list[#list + 1] = { column = column, row = row }
    end
  end
  return list
end

-- Draws the sheet's frames: their lines, the chosen animation's, and those that a click or the drag takes.
---@param surface ecs.Surface
function Sheet:drawFrames(surface)
  local grid, cells, room = self.grid, self.cells, self.room
  local font, _, note = draw.font("ui"), fields.textSizes()
  local function rect(column, row)
    local x, y, w, h = model.cell(grid, column, row)
    x, y = self:toPanel(x, y)
    return x, y, w * room.zoom, h * room.zoom
  end
  for row = 1, cells.rows do
    for column = 1, cells.columns do
      local x, y, w, h = rect(column, row)
      if w >= SMALL and h >= SMALL and x < room.x + room.width and x + w > room.x and y < room.y + room.height and y + h > room.y then
        gpu.outline(surface, x, y, w, h, 1, "#80808066")
      end
    end
  end
  -- the chosen animation's frames, each with its places in it, and its chosen frames brighter
  local _, frames = animation.item((animation.sheet()))
  local places, chosen = {}, {}
  for i, frame in ipairs(frames) do
    local key = frame.column .. "," .. frame.row
    places[key] = places[key] or { frame = frame }
    places[key][#places[key] + 1] = i
    chosen[key] = chosen[key] or state.chosen[i]
  end
  for key, place in pairs(places) do
    local x, y, w, h = rect(place.frame.column, place.frame.row)
    gpu.outline(surface, x, y, w, h, chosen[key] and 3 or 1, "accent")
    local text = table.concat(place, " ", 1, math.min(3, #place)) .. (#place > 3 and " …" or "")
    local width, height = font:measure(text, note, self.scale)
    if width + 6 <= w and height <= h then
      gpu.fill(surface, x, y, width + 6, height, "background")
      gpu.text(surface, font, text, x + 3, y, note, "text")
    end
  end
  for _, cell in ipairs(self.drag and dragged(self.drag) or { self.over }) do
    local x, y, w, h = rect(cell.column, cell.row)
    gpu.fill(surface, x, y, w, h, "drop")
  end
end

-- Chooses the chosen animation's frame that stands at a place of the sheet.
function Sheet:find(column, row)
  local _, frames = animation.item((animation.sheet()))
  for i, frame in ipairs(frames) do
    if frame.column == column and frame.row == row then
      animation.press(i)
      return
    end
  end
end

function Sheet:event(event)
  follows(self, event)
  local kind, x, y = event.type, (event.x or 0) / self.scale, (event.y or 0) / self.scale
  if kind == "keyDown" then
    if event.key == "F" and not event.ctrl and not event.alt and not event.shift then
      ui.fit(self.panel, "sheet")
      return true
    end
    return not self.sprite and keyDown(event)
  elseif not self.image or not self.room then
    return
  elseif self.sprite then
    return pick.event(self, event, x, y)
  elseif kind == "pointerDown" and event.button == 1 and self:isInside(x, y) then
    local column, row = self:cellAt(x, y)
    if not column then
      return
    end
    if animation.sheet().drawing then
      -- an Aseprite file's frames are where its tags have them, so a click finds one in the strip
      self:find(column, row)
    else
      self.drag = { from = { column, row }, to = { column, row } }
    end
  elseif kind == "pointerMove" then
    local column, row = self:cellAt(x, y)
    if self.drag and column then
      self.drag.to = { column, row }
    end
    local over = column and self:isInside(x, y) and { column = column, row = row } or nil
    if not self.drag and (over and over.column) == (self.over and self.over.column) and (over and over.row) == (self.over and self.over.row) then
      return
    end
    self.over = over
  elseif kind == "pointerLeave" then
    self.over = nil
  elseif kind == "pointerUp" and self.drag then
    local drag = assert(self.drag)
    self.drag = nil
    animation.addFrames(dragged(drag))
  else
    return
  end
  self.panel:redraw()
end

function Sheet:saveState()
  return { pick = self.options }
end

-- what a test reads of the panel: the middles of the sheet's frames, by their column and row, such as "2,1", in layout units; or what
-- sheetpick.lua shows
function Sheet:testState()
  if self.sprite and self.room then
    return pick.testState(self)
  end
  local cells = {}
  for row = 1, math.min(16, self.cells and self.room and self.cells.rows or 0) do
    for column = 1, math.min(16, self.cells.columns) do
      local x, y, w, h = model.cell(self.grid, column, row)
      x, y = self:toPanel(x + w / 2, y + h / 2)
      cells[column .. "," .. row] = { x = x, y = y }
    end
  end
  return { zoom = self.room and self.room.zoom, cells = cells, add = ui.rect(self.panel, "add") }
end

function Sheet:destroy()
  focused = focused ~= self and focused or nil
end

ecs.panel.registerType(ui.panelType({
  name = "sheet",
  title = "Sheet",
  category = "Animation",
  open = "onlr.showSheet",
  surface = "gpu",
  redrawOn = { "onlr.frames", "onlr.changed", "onlr.types", "onlr.disk", "onlr.renamed", "onlr.opened", "onlr.closed" },
  stateVersion = 1,
  create = Sheet.create, view = Sheet.view, event = Sheet.event,
  saveState = Sheet.saveState, testState = Sheet.testState, destroy = Sheet.destroy,
}))

-- Frames

---@class onlr.editor.FramesPanel
---@field panel ecs.Panel
---@field drag table? an edge that is dragged, or frames that move
---@field moving { from: integer, to: integer }? the frame whose mark is dragged, and the one that it is over
---@field room any the ui.Room of the strip, as it was drawn, or nil
---@field places { x: number, width: number }[] the strip's frames as they were drawn
local Frames = {}
Frames.__index = Frames

local seen = {} ---@type table<onlr.editor.FramesPanel, true> the Frames panels that show, for which the picture plays
local timer ---@type ecs.Timer?

-- Plays while a Frames panel shows, and stops otherwise, so nothing runs for a picture that no one sees.
local function keepTime()
  local wanted = state.playing and next(seen) ~= nil
  if wanted and not timer then
    timer = ecs.timer.start(TICK, true, function()
      animation.advance(TICK)
    end)
  elseif not wanted and timer then
    timer:stop()
    timer = nil
  end
end

function Frames.create(panel)
  animation.follow()
  return setmetatable({ panel = panel, scale = 1, places = {} }, Frames)
end

-- A time in seconds as the panel writes it: "0.6 s".
local function seconds(time)
  return ("%.4g s"):format(math.floor(time * 1000 + 0.5) / 1000)
end

-- The list of the component's animations; the one that the game plays first has the triangle, as a state machine's first state has.
function Frames:list(sheet)
  local nodes, first = {}, model.first(sheet)
  local owner = animation.owner(sheet)
  for i, item in ipairs(sheet.animations) do
    nodes[i] = { id = i, name = item.name, color = item.lost and "textDim" or nil, label = { ui.icon("play", { color = i == first and "accent" or "#00000000" }), " " .. item.name } }
  end
  return ui.column({ width = 190, padding = 4, gap = 4 }, {
    ui.tree(nodes, {
      id = "animations", grow = 1, selected = state.index, renaming = state.renaming and state.renaming.index or nil,
      onSelect = function(index)
        animation.chooseItem(index)
      end,
      onOpen = function(index)
        animation.chooseItem(index)
        animation.actions:renameChosen()
      end,
      onRename = function(_, name)
        return animation.named(name)
      end,
      onMenu = function(index)
        if index then
          animation.chooseItem(index)
        end
        self:itemMenu(sheet, index)
      end,
    }),
    ui.button("New animation", { id = "new", stretch = true, disabled = owner ~= nil,
      tooltip = owner and ("Each tag of %s is an animation. Add a tag in Aseprite"):format(owner) or "Add an animation without frames", onClick = function()
      animation.add(false)
    end }),
  })
end

function Frames:itemMenu(sheet, index)
  local owned, item = sheet.drawing ~= nil, sheet.animations[index]
  local entries = { { label = "New animation", enabled = not owned, onClick = function() animation.add(false) end } }
  if index then
    entries = {
      { label = "Play first", enabled = model.first(sheet) ~= index and not item.lost, tooltip = "Make this the animation that the game plays first", onClick = animation.playFirst },
      { label = "Rename", keys = "{onlr.renameNode}", enabled = not owned, onClick = function() animation.actions:renameChosen() end },
      { label = "Duplicate", keys = "Ctrl+D", enabled = not owned, onClick = function() animation.add(true) end },
      { line = true },
      { label = "Delete", keys = "{onlr.deleteChosen}", enabled = not owned or item.lost, onClick = function()
        state.onList = true
        animation.actions:deleteChosen()
      end },
      { line = true },
      entries[1],
    }
  end
  self.panel:openMenu(entries)
end

-- The menu of the chosen frames: their mark, one that the animations have or a new one, by the name that is typed, and their order.
function Frames:frameMenu(sheet, frames)
  local entries = {
    { label = "Mark as", named = true, tooltip = "Type a name, such as hit, then choose this; the node is told it when the frame shows", onClick = function()
      local name = (ecs.menu.search() or ""):match("^%s*(.-)%s*$")
      if name ~= "" then
        animation.setMark(name)
      else
        ui.edit(self.panel, "mark")
      end
    end },
  }
  local count, first = animation.count()
  local owned = sheet.drawing ~= nil
  local mark = first and frames[first] and frames[first].mark or ""
  for _, name in ipairs(model.marks(sheet)) do
    entries[#entries + 1] = { label = name, checked = name == mark, onClick = function() animation.setMark(name) end }
  end
  if mark ~= "" or count > 1 then
    entries[#entries + 1] = { label = "Remove mark", onClick = function() animation.setMark("") end }
  end
  entries[#entries + 1] = { line = true }
  entries[#entries + 1] = { label = "Reverse", enabled = count > 1 and not owned, tooltip = "Turn the order of the chosen frames round", onClick = animation.reverse }
  entries[#entries + 1] = { label = "Duplicate", keys = "Ctrl+D", enabled = not owned, onClick = function() animation.actions:duplicateChosen() end }
  entries[#entries + 1] = { label = "Copy", keys = "Ctrl+C", onClick = function() animation.actions:copyChosen() end }
  entries[#entries + 1] = { label = "Paste", keys = "Ctrl+V", enabled = state.copied ~= nil and not owned, onClick = function() animation.actions:paste() end }
  entries[#entries + 1] = { line = true }
  entries[#entries + 1] = { label = "Delete", keys = "{onlr.deleteChosen}", enabled = not owned, onClick = function() animation.actions:deleteChosen() end }
  self.panel:openMenu(entries)
end

-- The row over the strip: playing, the animation's loop and time, and the chosen frames' time and mark.
---@param owner string? the Aseprite file that holds the frames
function Frames:head(item, frames, owner)
  local count, first = animation.count()
  local _, path = animation.image(drawn.nodeAt(state.file, state.path), true)
  local frame = first and frames[first]
  local mixed, marks = false, false
  for i in pairs(state.chosen) do
    if frame and frames[i] then
      mixed, marks = mixed or frames[i].duration ~= frame.duration, marks or frames[i].mark ~= frame.mark
    end
  end
  local of = count > 1 and ("the %d chosen frames"):format(count) or "the chosen frame"
  return ui.row({ padding = 4, gap = 8, align = "center", wrap = true }, {
    ui.button({ ui.icon(state.playing and "pause" or "play") }, { id = "play", tooltip = state.playing and "Pause the picture" or "Play the picture", keys = "Space",
      onClick = function()
        animation.play(not state.playing)
      end }),
    ui.toggle(item.loop == true, { id = "loop", label = "Loop", tooltip = "Go back to the start at the end; without it, the animation stops on its last frame",
      onChange = animation.setLoop }),
    ui.text(("%d %s, %s"):format(#frames, #frames == 1 and "frame" or "frames", seconds(model.time(frames))), { id = "total", style = STYLES.note, grow = 1 }),
    ui.text("Time", { color = "textDim" }),
    ui.number(frame and not mixed and frame.duration or nil, { id = "time", width = 84, min = 0.001, step = 0.001, digits = 3, unit = "s", disabled = not frame or owner ~= nil,
      optional = mixed, placeholder = mixed and "Several" or nil, tooltip = owner and ("The times are those of %s. Change them in Aseprite"):format(owner)
        or frame and ("Seconds that %s shows"):format(of) or "Choose a frame to change its time",
      onSubmit = function(value)
        if value then
          animation.setTime(value)
        end
      end }),
    ui.text("Mark", { color = "textDim" }),
    ui.field(frame and not marks and frame.mark or "", { id = "mark", width = 110, disabled = not frame, placeholder = marks and "Several" or "None",
      tooltip = "Name sent to the node when the frame shows, such as hit", onSubmit = function(text)
        text = text:match("^%s*(.-)%s*$")
        if marks and text == "" then
          return
        end
        animation.setMark(text)
      end }),
    owner and path and ui.button("Open file", { id = "open", tooltip = ("Open %s in %s; what you save there shows here"):format(owner, shared.placeOf(path)), onClick = function()
      shared.openFile(path)
    end }) or false,
  })
end

function Frames:view(surface)
  self.surface, self.scale, self.frames, self.room, self.places = surface, surface.scale, nil, nil, {}
  local sheet, node = animation.sheet()
  self.panel.title = sheet and node and ("Frames: " .. node.name) or "Frames"
  if not sheet then
    return nothing(self.panel)
  end
  local item, frames, wrong = animation.item(sheet)
  local image, owner = animation.image(node), animation.owner(sheet)
  local body
  if not item then
    body = ui.column({ grow = 1, padding = 8 }, { fields.empty("Add an animation, or click a frame on the sheet to start one.") })
  elseif wrong then
    body = ui.column({ grow = 1, padding = 8 }, { ui.notice("warning", ("%s has frames that cannot be read: %s. Correct them in the inspector."):format(item.name, wrong)) })
  elseif item.lost then
    body = ui.column({ grow = 1, padding = 8 }, { ui.notice("info", ("%s has no tag named %s, so the game cannot play it. Give a tag this name in Aseprite, or delete it here. Until then its marks and Loop are kept.")
      :format(owner, item.name)) })
  else
    self.owned = owner ~= nil
    self.frames, self.grid, self.image = frames, sheet.grid, image and image.texture and image or nil
    body = ui.column({ grow = 1 }, {
      self:head(item, frames, owner),
      ui.separator(),
      frames[1] and self:strip(sheet, math.max(1, surface.height / surface.scale - 100)) or ui.column({ grow = 1, padding = 8 }, { fields.empty("Click frames on the sheet to add them.") }),
    })
  end
  local width = surface.width / surface.scale
  local shows = self.frames and frames[1] and self.image and width >= 560
  return ui.row({ id = "root", grow = 1 }, {
    self:list(sheet),
    ui.separator(),
    body,
    shows and ui.separator() or false,
    shows and ui.space({ id = "picture", grow = 0, stretch = true, width = math.min(220, math.floor(surface.height / surface.scale)) }) or false,
  })
end

-- A frame's time as the strip shows it: the one that a drag of its edge, or of a chosen frame's, would give it.
function Frames:timeOf(i)
  local drag = self.drag
  if drag and drag.kind == "edge" and (i == drag.index or state.chosen[drag.index] and state.chosen[i]) then
    return drag.duration
  end
  return self.frames[i].duration
end

-- When each frame starts, in seconds, and when the last one ends.
---@return number[] starts one more than the frames
function Frames:starts()
  local starts = { 0 }
  for i in ipairs(self.frames) do
    starts[i + 1] = starts[i] + self:timeOf(i)
  end
  return starts
end

-- The frame that shows at a time of the animation.
---@param starts number[]
---@param time number
---@return integer
local function frameAt(starts, time)
  local index = 1
  for i = 2, #starts - 1 do
    index = time >= starts[i] and i or index
  end
  return index
end

-- The frame whose start is the nearest to a time, where a dragged mark goes.
---@param starts number[]
---@param time number
---@return integer
local function nearestStart(starts, time)
  local index = 1
  for i = 2, #starts - 1 do
    index = math.abs(starts[i] - time) < math.abs(starts[index] - time) and i or index
  end
  return index
end

-- The frames on ui's strip of time, with a mark's flag where its frame starts.
---@param sheet onlr.editor.Sheet
---@param height number about how high the panel is
---@return ui.Element
function Frames:strip(sheet, height)
  local frames, starts, moving = self.frames, self:starts(), self.moving
  local marks, shortest = {}, math.huge
  for i, frame in ipairs(frames) do
    shortest = math.min(shortest, self:timeOf(i))
    if frame.mark ~= "" then
      marks[#marks + 1] = { id = i, at = starts[moving and moving.from == i and moving.to or i], label = frame.mark, color = "info",
        tooltip = "The node is told it when this frame shows" }
    end
  end
  return ui.timeline(marks, {
    id = "strip", grow = 1, length = starts[#starts], at = starts[math.min(state.shown, #frames)],
    -- a frame grows no wider than its picture needs
    fitZoom = math.max(48, height * sheet.grid.frameWidth / math.max(1, sheet.grid.frameHeight) * 1.2) / shortest,
    onDraw = function(surface, room)
      self:drawStrip(surface, room)
    end,
    onSeek = function(time)
      animation.scrub(frameAt(starts, time))
    end,
    -- a mark's id is its frame's number
    onSelect = function(mark) ---@cast mark integer
      animation.press(mark)
    end,
    onChange = function(mark, time) ---@cast mark integer
      self.moving = { from = mark, to = nearestStart(starts, time) }
    end,
    onSubmit = function(mark, time) ---@cast mark integer
      self.moving = nil
      animation.moveMark(mark, nearestStart(starts, time))
    end,
    onCancel = function()
      self.moving = nil
    end,
    onMenu = function(x, _, mark) ---@cast mark integer?
      local index = mark or self:at(x)
      if index then
        if not state.chosen[index] then
          animation.press(index)
        end
        self:frameMenu(sheet, frames)
      end
    end,
  })
end

-- Draws the frames in the strip's room, each as wide as it shows.
---@param surface ecs.Surface
---@param room ui.Room
function Frames:drawStrip(surface, room)
  local font, _, note = draw.font("ui"), fields.textSizes()
  local top, height, starts, drag = room.y + 2, room.height - 6, self:starts(), self.drag
  local widths = {}
  self.room = room
  for i in ipairs(self.frames) do
    widths[i] = (starts[i + 1] - starts[i]) * room.zoom
    self.places[i] = { x = room.x + (starts[i] - room.left) * room.zoom, width = widths[i] }
  end
  -- the pictures are of one size, the middle frame's, so one that shows longer is no larger; only a frame too narrow for it shrinks its own
  table.sort(widths)
  local usual = widths[math.ceil(#widths / 2)]
  for i, frame in ipairs(self.frames) do
    local x, width = self.places[i].x, self.places[i].width
    if x < room.x + room.width and x + width > room.x then
      gpu.fill(surface, x, top, math.max(1, width - 1), height, state.chosen[i] and "selected" or "field")
      if self.image and width >= 6 then
        gpu.clip(surface, x, top, width - 1, height, function()
          local across = math.min(width, usual)
          drawFrame(surface, self.image, self.grid, frame, x + 2 + (width - across) / 2, top + 2, across - 5, height - note - 10)
        end)
      end
      local text = seconds(self:timeOf(i))
      if font:measure(text, note, self.scale) + 6 <= width then
        gpu.text(surface, font, text, x + 4, top + height - note - 6, note, drag and drag.kind == "edge" and drag.index == i and "accent" or "textDim")
      end
      if state.chosen[i] then
        gpu.outline(surface, x, top, math.max(2, width - 1), height, 2, "accent")
      end
      if self.edge == i or drag and drag.kind == "edge" and drag.index == i then
        gpu.fill(surface, x + width - 3, top, 4, height, "accent")
      end
    end
  end
  if drag and drag.kind == "move" and drag.gap then
    local place = self.places[math.max(1, drag.gap)]
    gpu.fill(surface, place.x + (drag.gap > 0 and place.width or 0) - 2, room.y, 3, room.height, "accent")
  end
end

function Frames:afterShow()
  local surface = self.surface
  self.surface = nil
  if not (self.frames and self.frames[1]) then
    return
  end
  local p, shown = ui.rect(self.panel, "picture"), self.frames[state.shown]
  if p and shown and self.image then
    gpu.clip(surface, p.x, p.y, p.width, p.height, function()
      gpu.fill(surface, p.x, p.y, p.width, p.height, "field")
      drawFrame(surface, self.image, self.grid, shown, p.x + 8, p.y + 8, p.width - 16, p.height - 16)
    end)
  end
end

-- The frame at a place of the strip, and the one whose right edge is there.
function Frames:at(x)
  local index, edge
  for i, place in ipairs(self.places) do
    if x >= place.x and x < place.x + place.width then
      index = i
    end
    if not self.owned and math.abs(x - place.x - place.width) <= math.min(EDGE, place.width / 2) then
      edge = i
    end
  end
  return index, edge
end

-- Where frames that are dragged would land: after which frame.
function Frames:gapAt(x)
  local gap = 0
  for i, place in ipairs(self.places) do
    gap = x > place.x + place.width / 2 and i or gap
  end
  return gap
end

-- A press on the frames; the ruler and the marks take theirs themselves.
function Frames:press(event, x)
  local index, edge = self:at(x)
  if edge then
    self.drag = { kind = "edge", index = edge, from = self.places[edge].x, off = x - self.places[edge].x - self.places[edge].width, duration = self.frames[edge].duration }
  elseif index then
    local how = event.ctrl and "toggle" or event.shift and "range" or nil
    -- a press on one of several chosen frames keeps them, so a drag moves them all; the release chooses it alone
    local keeps = not how and state.chosen[index] and not self.owned
    if not keeps then
      animation.press(index, how)
    end
    self.drag = not how and not self.owned and { kind = "move", x = x, index = keeps and index or nil } or nil
  else
    animation.choose({})
  end
end

function Frames:move(x)
  local drag = assert(self.drag)
  if drag.kind == "edge" then
    drag.duration = math.max(STEP, math.floor((x - drag.off - drag.from) / self.room.zoom / STEP + 0.5) * STEP)
  elseif drag.gap or math.abs(x - drag.x) > THRESHOLD then
    drag.gap = self:gapAt(x)
  end
end

function Frames:release()
  local drag = assert(self.drag)
  self.drag = nil
  if drag.kind == "edge" and drag.duration ~= self.frames[drag.index].duration then
    -- as the drag showed it: 0.15, not 0.15000000000000002
    animation.setTime(math.floor(drag.duration * 1000 + 0.5) / 1000, not state.chosen[drag.index] and drag.index or nil)
  elseif drag.gap then
    animation.moveTo(drag.gap)
  elseif drag.index and drag.kind == "move" then
    animation.press(drag.index)
  end
end

-- a drag gets its moves and its release first, also over a button
function Frames:beforeEvent(event)
  if self.drag and self.frames and self.room and (event.type == "pointerMove" or event.type == "pointerUp") then
    if event.type == "pointerMove" then
      self:move(event.x / self.scale)
    else
      self:release()
    end
    self.panel:redraw()
    return true
  end
end

function Frames:event(event)
  follows(self, event)
  local kind, r = event.type, self.room
  local x, y = (event.x or 0) / self.scale, (event.y or 0) / self.scale
  if kind == "shown" or kind == "hidden" then
    seen[self] = kind == "shown" or nil
    keepTime()
    return
  elseif kind == "keyDown" then
    if event.key == "F" and not event.ctrl and not event.alt and not event.shift then
      ui.fit(self.panel, "strip")
      return true
    end
    return keyDown(event)
  elseif not (self.places[1] and r) then
    return
  end
  local inside = x >= r.x and x < r.x + r.width and y >= r.y and y < r.y + r.height
  if kind == "pointerDown" and event.button == 1 and inside then
    self:press(event, x)
  elseif kind == "pointerMove" or kind == "pointerLeave" then
    local _, edge = self:at(x)
    edge = kind == "pointerMove" and inside and edge or nil
    if edge == self.edge then
      return
    end
    self.edge = edge
  else
    return
  end
  self.panel:redraw()
end

-- what a test reads of the panel: its elements' rectangles, and its frames' places in the strip, in layout units
function Frames:testState()
  local rects, places = fields.rects(self.panel, { "add", "new", "play", "loop", "time", "mark", "open", "strip", "picture", "animations" }), {}
  for i, place in ipairs(self.places) do
    places[i] = { x = place.x, width = place.width, y = self.room.y + 20, ruler = rects.strip.y + 6, flag = fields.rects(self.panel, { "strip:" .. i })["strip:" .. i] }
  end
  for i in ipairs(select(1, animation.sheet()) and assert(animation.sheet()).animations or {}) do
    rects["animation" .. i] = fields.rects(self.panel, { "animations:" .. i })["animations:" .. i]
  end
  local chosen = {}
  for i in pairs(state.chosen) do
    chosen[#chosen + 1] = i
  end
  table.sort(chosen)
  return { rects = rects, frames = places, chosen = chosen, animation = state.index, shown = state.shown, playing = state.playing,
    renaming = state.renaming and state.renaming.index }
end

function Frames:destroy()
  focused = focused ~= self and focused or nil
  seen[self] = nil
  keepTime()
end

ecs.panel.registerType(ui.panelType({
  name = "frames",
  title = "Frames",
  category = "Animation",
  open = "onlr.showFrames",
  surface = "gpu",
  redrawOn = { "onlr.frames", "onlr.frameShown", "onlr.changed", "onlr.types", "onlr.disk", "onlr.renamed", "onlr.opened", "onlr.closed" },
  stateVersion = 1,
  create = Frames.create, view = Frames.view, afterShow = Frames.afterShow,
  beforeEvent = Frames.beforeEvent, event = Frames.event,
  testState = Frames.testState, destroy = Frames.destroy,
}))

ecs.event.subscribe("onlr.frames", keepTime)

for _, panel in ipairs({ "onlr.sheet", "onlr.frames" }) do
  ecs.key.bind(panel, "Delete", "onlr.deleteChosen")
  ecs.key.bind(panel, "Backspace", "onlr.deleteChosen")
  ecs.key.bind(panel, "F2", "onlr.renameNode")
end

local part = {}

part.functions = {
  openAnimations = { sig = "void(string file, string path)", doc = "Show the animations of a node in the Animation workspace", fn = function(file, path)
    part.open(file, path)
  end },
}

---Shows the animations of a node in the Animation workspace, where the node is chosen, so the inspector shows it beside them.
---@param file string
---@param path string
function part.open(file, path)
  shared.switchWorkspace("Animation")
  shared.show("onlr.frames")
  project.choose(file, { path })
end

---Opens the Animation workspace on the sheet of nodes' sprites, to pick their part (DESIGN 13.14).
---@param file string
---@param paths string[]
function part.openSheet(file, paths)
  shared.switchWorkspace("Animation")
  shared.show("onlr.sheet")
  project.choose(file, paths)
end

return part
