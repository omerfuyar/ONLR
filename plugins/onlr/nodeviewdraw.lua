-- The node view's GPU drawing and frame updates from the link (DESIGN 12.3, 12.4, 13.3, 13.9, 13.10).
-- Draws the grid, the preview frame texture, the window frame, node outlines, tool gizmos, tile previews and picker header.

local draw = require("draw")
local gpu = require("gpu")
local project = require("project")
local runners = require("runners")
local fields = require("fields")
local tile = require("tile")
local tools = require("nodeviewtools")

local viewdraw = {}

-- The height of the bar at the top of a node view with a dropdown, which holds it (DESIGN 13.9), in layout units.
viewdraw.HEADER = 32

-- Frees the view's last frame, which the graphics card holds.
---@param self onlr.editor.View
function viewdraw.dropImage(self)
  if self.image then
    self.image:free()
    self.image = nil
  end
end

-- The game's frame in the node view (DESIGN 13.3): the manifest's window, or, with an onlr.screen on the top node, the game's screen at the
-- size that it gives the game for that window. The size is onlr.screen's Screen.sizeFor, which runs in the game, found again here from
-- the top node's values and the type's defaults, as the editor runs no game code (DESIGN 11.10).
local function screenSize(mode, width, height, divide, windowWidth, windowHeight)
  local w, h = width, height
  if mode == "window" then
    w, h = windowWidth / math.max(1, divide), windowHeight / math.max(1, divide)
  elseif mode == "keepWidth" or (mode == "expand" and windowWidth * height < windowHeight * width) then
    h = width * windowHeight / windowWidth
  elseif mode == "keepHeight" or mode == "expand" then
    w = height * windowWidth / windowHeight
  end
  return math.max(1, math.floor(w + 0.5)), math.max(1, math.floor(h + 0.5))
end

---@return string name, number width, number height
local function gameFrame()
  local manifest = project.manifest()
  local window = manifest and type(manifest.window) == "table" and manifest.window or {}
  local ww, wh = tonumber(window.width) or 800, tonumber(window.height) or 600
  local top = manifest and type(manifest.topNode) == "string" and project.file(manifest.topNode) and project.tree(manifest.topNode).first
  local screen = top and top.components["onlr.screen"]
  if not screen then
    return "Window", ww, wh
  end
  local defaults = {}
  local info = project.typeInfo("onlr.screen")
  for _, decl in ipairs(info and info.properties or {}) do
    defaults[decl.name] = decl.default
  end
  local function value(name, fallback)
    local v = screen.values[name]
    if v == nil then
      v = defaults[name]
    end
    return v == nil and fallback or v
  end
  local w, h = screenSize(value("mode", "fixed"), tonumber(value("width", 320)) or 320, tonumber(value("height", 180)) or 180,
    tonumber(value("divide", 1)) or 1, ww, wh)
  return "Screen", w, h
end

-- A rectangle's edges, inside it, as draw.outline draws them; gpu fills only.
local function frameRect(surface, x, y, w, h, thickness, color)
  gpu.fill(surface, x, y, w, thickness, color)
  gpu.fill(surface, x, y + h - thickness, w, thickness, color)
  gpu.fill(surface, x, y + thickness, thickness, h - thickness * 2, color)
  gpu.fill(surface, x + w - thickness, y + thickness, thickness, h - thickness * 2, color)
end

-- A circle's edge, of 32 lines.
local function circle(surface, x, y, radius, thickness, color)
  local step = math.pi * 2 / 32
  for i = 0, 31 do
    local a, b = i * step, (i + 1) * step
    gpu.line(surface, x + math.cos(a) * radius, y + math.sin(a) * radius, x + math.cos(b) * radius, y + math.sin(b) * radius, thickness, color)
  end
end

local function outline(surface, view, node, color, thickness)
  local r = node.rect
  local left, top, right, bottom = r[1], r[2], r[1] + r[3], r[2] + r[4]
  local ax, ay = view:toScreen(tools.nodeToWorld(node, left, top))
  local bx, by = view:toScreen(tools.nodeToWorld(node, right, top))
  local cx, cy = view:toScreen(tools.nodeToWorld(node, right, bottom))
  local dx, dy = view:toScreen(tools.nodeToWorld(node, left, bottom))
  gpu.line(surface, ax, ay, bx, by, thickness, color)
  gpu.line(surface, bx, by, cx, cy, thickness, color)
  gpu.line(surface, cx, cy, dx, dy, thickness, color)
  gpu.line(surface, dx, dy, ax, ay, thickness, color)
end

-- A message's lines at a width, in layout units: each of its own lines, split between words where the next word does not fit, so a
-- long message is read whole in a narrow view (DESIGN 13.3). A word wider than the view keeps a line of its own.
---@param font draw.font
---@param text string
---@param size number
---@param width number
---@param scale number the surface's
---@return string[]
local function wrapped(font, text, size, width, scale)
  local lines = {}
  for own in (text .. "\n"):gmatch("(.-)\n") do
    local line = ""
    for gap, word in own:gmatch("(%s*)(%S+)") do
      if line ~= "" and font:measure(line .. gap .. word, size, scale) > width then
        lines[#lines + 1], line = line, word
      else
        line = line .. gap .. word
      end
    end
    lines[#lines + 1] = line
  end
  return lines
end

-- The tile tools' marks: the cells that a click would change, the stamp's tiles over them, and the rectangle of a drag, each cell's
-- outline in the accent (similar to Tiled).
---@param self onlr.editor.View
local function drawTiles(self, surface)
  local grid, placed, ts = self:tileTarget()
  if not grid or not placed or not ts then
    return
  end
  local d, hover = self.tileDrag, self.hoverCell
  local c0, r0, w, h
  local stamp = tile.stamp()
  if d and (d.tool == "rectangle" or d.tool == "pick") then
    c0, r0, w, h = tools.span(d.from, d.to)
  elseif hover then
    c0, r0 = hover[1], hover[2]
    w, h = 1, 1
    if stamp and tile.tool() == "brush" then
      w, h = stamp.width, stamp.height
    end
  else
    return
  end
  local tw, th = ts.tileWidth, ts.tileHeight
  local function corner(cc, rr)
    return self:toScreen(tools.nodeToWorld(placed, (cc - 1) * tw, (rr - 1) * th))
  end
  -- the stamp's tiles, drawn where the grid is neither turned nor flipped, as the image's tiles are straight rectangles
  local p = placed.place
  if stamp and tile.tool() == "brush" and not d and stamp.tileset == grid.tileset and p[2] == 0 and p[3] == 0 and p[1] > 0 and p[4] > 0 then
    local t = ts.texture
    for i, word in ipairs(stamp.cells) do
      local n = tile.split(word)
      if n > 0 and n <= ts.count then
        local cc, rr = c0 + (i - 1) % stamp.width, r0 + math.floor((i - 1) / stamp.width)
        local x, y = corner(cc, rr)
        local x2, y2 = corner(cc + 1, rr + 1)
        local sx, sy = tile.tileRect(ts, n)
        local kx, ky = (x2 - x) / tw, (y2 - y) / th
        gpu.clip(surface, x, y, x2 - x, y2 - y, function()
          gpu.imageTransformed(surface, t.texture, x - sx * kx, y - sy * ky, t.width * kx, t.height * ky, 0, "#ffffff")
        end)
      end
    end
  end
  local ax, ay = corner(c0, r0)
  local bx, by = corner(c0 + w, r0)
  local cx, cy = corner(c0 + w, r0 + h)
  local dx, dy = corner(c0, r0 + h)
  for _, l in ipairs({ { ax, ay, bx, by }, { bx, by, cx, cy }, { cx, cy, dx, dy }, { dx, dy, ax, ay } }) do
    gpu.line(surface, l[1], l[2], l[3], l[4], 2, "accent")
  end
end

-- The bar at the top of a view with a dropdown, which chooses what it shows (DESIGN 13.9): its title, Follow Node workspace and the file, or the
-- file of its own, and an arrow, as a dropdown looks.
---@param self onlr.editor.View
local function drawPicker(self, surface, w)
  local HEADER = viewdraw.HEADER
  gpu.fill(surface, 0, 0, w, HEADER, "tabRow")
  local box = math.min(w - 12, 360)
  gpu.fill(surface, 6, 4, box, HEADER - 8, self.pickerHover and "buttonHover" or "button")
  frameRect(surface, 6, 4, box, HEADER - 8, 1, "frame")
  local name = self.file or "No node file"
  local text = self.follow and ("Follow Node workspace · " .. name) or name
  local font = draw.font("ui")
  gpu.text(surface, font, text, 14, 9, (fields.textSizes()), "text")
  -- the arrow of a dropdown, a small triangle that points down
  local ax, ay = 6 + box - 18, HEADER / 2 - 2
  for i = 0, 4 do
    gpu.fill(surface, ax + i, ay + i, 9 - i * 2, 1, "textDim")
  end
end

---@param self onlr.editor.View
---@param surface any
---@param picking onlr.editor.Picking?
function viewdraw.draw(self, surface, picking)
  local w, h = surface.width / surface.scale, surface.height / surface.scale
  if w ~= self.width or h ~= self.height or surface.scale ~= self.scale then
    self.width, self.height, self.scale = w, h, surface.scale
    self:sync()
  end
  gpu.clear(surface, "background")

  -- The panel draws a whole picture only: the grid, the outlines and the handles from the place and zoom of the frame
  -- that it has, not from where the view wants to be, so nothing shows that the frame does not hold yet (DESIGN 12.4).
  local wantX, wantY, wantZoom = self.x, self.y, self.zoom
  if (self.file or self.live) and self.image and self.frame and not self.error and (self.live or not runners.down) then
    self.x, self.y, self.zoom = self.frame.x, self.frame.y, self.frame.zoom
  end

  -- The grid, at the cell where nodes snap, on each axis whose lines are far enough apart to be told from each other (DESIGN 13.3).
  local stepX, stepY = tools.cell("x") * self.zoom, tools.cell("y") * self.zoom
  if not self:shows("grid") then
    stepX, stepY = 0, 0
  end
  if stepX >= 8 then
    for x = (-self.x * self.zoom) % stepX, w, stepX do
      gpu.fill(surface, x, 0, 1, h, "tab")
    end
  end
  if stepY >= 8 then
    for y = (-self.y * self.zoom) % stepY, h, stepY do
      gpu.fill(surface, 0, y, w, 1, "tab")
    end
  end

  -- The last frame, placed by where it was drawn from, so it follows the view until the next one comes.
  local f = self.frame
  if self.image and f then
    local ratio = self.zoom / f.zoom
    local x, y = self:toScreen(f.x, f.y)
    gpu.image(surface, self.image, x, y, f.width * ratio, f.height * ratio)
  end

  -- The window's frame: where the nodes that no camera holds show, such as a score, named above its top left; with an onlr.screen on the
  -- top node, the game's screen in its place, at the size that it gives the game for the manifest's window (DESIGN 13.3, 11.10).
  local x0, y0 = self:toScreen(0, 0)
  if self:shows("frame") then
    local name, fw, fh = gameFrame()
    frameRect(surface, x0, y0, fw * self.zoom, fh * self.zoom, 1, "textDim")
    gpu.text(surface, draw.font("ui"), ("%s %d × %d"):format(name, fw, fh), x0, y0 - 16, select(2, fields.textSizes()), "textDim")
  end

  -- the handles and the outlines go with the gizmos, though a drag on them still works; a node that failed keeps its red outline
  local gizmos = self:shows("gizmos")
  self:isChosen("")
  local chosenSet = self.chosenSet
  for _, node in ipairs(self.nodes) do
    local chosen = chosenSet[node.path] == true
    local color = node.errors and "error" or chosen and "accent" or nil
    if node.rect and not color then
      -- a node with bounds that is neither chosen nor failed has no outline, so a view of thousands of nodes asks little of each
    elseif not gizmos and not node.errors then
      -- the gizmos are off
    elseif self:isMarked("hidden", node.path) then
      -- a hidden node draws nothing, not even its outline or its marker
    elseif node.rect then
      if color then
        outline(surface, self, node, color, chosen and 2 or 1)
      end
    else
      local x, y = self:toScreen(node.place[5], node.place[6])
      frameRect(surface, x - 4, y - 4, 8, 8, 1, color or "textDim")
    end
  end

  -- The one gizmo of the chosen nodes, at the pivot's place (DESIGN 13.3).
  local tool = project.tool()
  local gx, gy, lead = self:gizmo()
  if gx and lead and gizmos then
    local x, y = self:toScreen(gx, gy)
    if tool == "move" then
      -- the arrows along the world's x and y, which a drag moves along their axis alone (similar to Unity); y grows down, as in LÖVE
      local axis = self.drag and self.drag.kind == "tool" and (self.drag.shiftAxis or self.drag.axis)
      local xColor, yColor = axis == "x" and "accent" or tools.AXIS_X, axis == "y" and "accent" or tools.AXIS_Y
      -- the axis that a move keeps to, by its arrow or by Shift, a line across the view through the gizmo (similar to Blender)
      if axis == "x" then
        gpu.fill(surface, 0, y, w, 1, tools.AXIS_X)
      elseif axis == "y" then
        gpu.fill(surface, x, 0, 1, h, tools.AXIS_Y)
      end
      gpu.line(surface, x, y, x + tools.HANDLE, y, 2, xColor)
      gpu.line(surface, x + tools.HANDLE, y, x + tools.HANDLE - 8, y - 5, 2, xColor)
      gpu.line(surface, x + tools.HANDLE, y, x + tools.HANDLE - 8, y + 5, 2, xColor)
      gpu.line(surface, x, y, x, y + tools.HANDLE, 2, yColor)
      gpu.line(surface, x, y + tools.HANDLE, x - 5, y + tools.HANDLE - 8, 2, yColor)
      gpu.line(surface, x, y + tools.HANDLE, x + 5, y + tools.HANDLE - 8, 2, yColor)
      -- the square between them moves on both axes, above whatever node is under it
      if axis == "both" then
        gpu.fill(surface, x + tools.SQUARE, y + tools.SQUARE, tools.SQUARE_SIZE, tools.SQUARE_SIZE, "accent")
      end
      frameRect(surface, x + tools.SQUARE, y + tools.SQUARE, tools.SQUARE_SIZE, tools.SQUARE_SIZE, 2, "accent")
    elseif tool == "turn" then
      circle(surface, x, y, 14, 2, "accent")
      local ox, oy = self:toScreen(lead.place[5], lead.place[6])
      local ax, ay = self:toScreen(tools.nodeToWorld(lead, 1, 0))
      local length = math.max(1e-6, math.sqrt((ax - ox) ^ 2 + (ay - oy) ^ 2))
      gpu.line(surface, x, y, x + (ax - ox) / length * 14, y + (ay - oy) / length * 14, 2, "accent")
    elseif tool == "scale" then
      -- a grip along each of the leading node's own axes scales that axis alone (similar to Unity); the square scales both
      local axis = self.drag and self.drag.kind == "tool" and self.drag.axis
      local ux, uy, vx, vy = tools.ownAxes(lead)
      for _, grip in ipairs({ { "x", ux, uy, tools.AXIS_X }, { "y", vx, vy, tools.AXIS_Y } }) do
        local color = axis == grip[1] and "accent" or grip[4]
        local ex, ey = x + grip[2] * tools.HANDLE, y + grip[3] * tools.HANDLE
        gpu.line(surface, x + grip[2] * 14, y + grip[3] * 14, ex, ey, 2, color)
        gpu.fill(surface, ex - 5, ey - 5, 10, 10, color)
      end
      if axis == "both" then
        gpu.fill(surface, x - 12, y - 12, 24, 24, "accent")
      end
      frameRect(surface, x - 12, y - 12, 24, 24, 2, "accent")
      gpu.fill(surface, x + 8, y + 8, 8, 8, "accent")
    end
  end

  -- The Shape tool's handles: squares, filled while dragged and for the point that Delete removes. A list's points are joined in their
  -- order, so a path shows; a polygon's outline is the shape's own.
  if tool == "shape" and gizmos then
    local handles, lists, placed = self:toolHandles()
    for _, list in ipairs(lists) do
      for i = 2, #list.points do
        local a, b = list.points[i - 1], list.points[i]
        local ax, ay = self:toScreen(tools.nodeToWorld(placed, a.x or 0, a.y or 0))
        local bx, by = self:toScreen(tools.nodeToWorld(placed, b.x or 0, b.y or 0))
        gpu.line(surface, ax, ay, bx, by, 1, "textDim")
      end
    end
    local dragged = self.drag and self.drag.kind == "handle" and self.drag.handle
    for _, h in ipairs(handles) do
      local x, y = self:toScreen(tools.nodeToWorld(placed, h.x, h.y))
      if tools.sameHandle(h, dragged) or h.index and tools.sameHandle(h, self.point) then
        gpu.fill(surface, x - tools.POINT, y - tools.POINT, tools.POINT * 2, tools.POINT * 2, "accent")
      else
        gpu.fill(surface, x - tools.POINT, y - tools.POINT, tools.POINT * 2, tools.POINT * 2, "background")
      end
      frameRect(surface, x - tools.POINT, y - tools.POINT, tools.POINT * 2, tools.POINT * 2, 1, "accent")
    end
  end

  local d = self.drag
  if d and d.kind == "rectangle" then
    local x, y = math.min(d.startX, d.x), math.min(d.startY, d.y)
    frameRect(surface, x, y, math.abs(d.x - d.startX), math.abs(d.y - d.startY), 1, "accent")
  end
  drawTiles(self, surface)

  self.x, self.y, self.zoom = wantX, wantY, wantZoom

  if picking and self.file == picking.file then
    gpu.text(surface, draw.font("ui"), ("Click the node for %s, here or in the node hierarchy. Escape ends it."):format(picking.label), 12, h - 22, fields.textSizes(), "accent")
  end

  if self.live then
    gpu.text(surface, draw.font("ui"), "The running game. A change here is gone at Stop.", 12, h - 22, fields.textSizes(), "accent")
  end

  local message = self.error or (not self.live and runners.down) or nil
  if self.file and not self.live and runners.loveMissing() then
    -- with no LÖVE, the preview cannot draw the nodes (DESIGN 15.2)
    message = "The nodes show once LÖVE is downloaded: the Game bar's button downloads it."
  end
  if not self.file and not self.live then
    message = project.folder() == "" and "No project is open." or "No node file is open."
  end
  if self.picker then
    drawPicker(self, surface, w)
  end
  if message then
    local font = draw.font("ui")
    local y = self.picker and viewdraw.HEADER + 12 or 12
    local lines = wrapped(font, message, (fields.textSizes()), w - 24, surface.scale)
    -- a view of a file may show its screen's frame and marks here, which would run through the text
    if self.file then
      gpu.fill(surface, 0, y - 6, w, #lines * 18 + 10, "panel")
    end
    for _, line in ipairs(lines) do
      gpu.text(surface, font, line, 12, y, (fields.textSizes()), self.file and "error" or "textDim")
      y = y + 18
    end
  end
  if self.externalDrop then
    frameRect(surface, 1, 1, w - 2, h - 2, 3, "accent")
    local font = draw.font("ui")
    local bannerH = 28
    local bannerY = h - bannerH - 12
    local bannerW = math.max(120, w - 24)
    gpu.fill(surface, 12, bannerY, bannerW, bannerH, "panel")
    frameRect(surface, 12, bannerY, bannerW, bannerH, 1, "accent")
    gpu.text(surface, font, "Drop images to copy into images/ and add sprites", 22, bannerY + 7, (fields.textSizes()), "accent")
  end
end

-- Applies a frame, bounds or error message from the preview or running game to one view.
---@param view onlr.editor.View
function viewdraw.applyMessage(view, kind, message, block, size)
  if kind == "frame" then
    -- gpu copies exactly 4 bytes for each pixel from where the block lies, so a block of another size is not read.
    if not block or type(message.width) ~= "number" or type(message.height) ~= "number" or size ~= message.width * message.height * 4 then
      return
    end
    if view.image then
      local iw, ih = view.image:size()
      if iw ~= message.width or ih ~= message.height then
        view:dropImage()
      end
    end
    local failure
    if view.image then
      local _, why = view.image:update(block)
      failure = why
    else
      view.image, failure = gpu.texture(message.width, message.height, block)
    end
    -- Without a graphics card that gpu can use, the view says so in place of the nodes.
    if failure and failure ~= "" then
      view.error = "The node view cannot show the frame: " .. failure
      view.panel:redraw()
      return
    end
    -- The frame says where it was drawn from, which is not where the view is now while the user moves it.
    view.frame = {
      x = message.x, y = message.y, zoom = message.zoom / view.scale,
      width = message.width / view.scale, height = message.height / view.scale,
    }
    view.error = nil
    view.panel:redraw()
  elseif kind == "bounds" and message.order then
    -- a view of the running game: the nodes whose bounds changed, and the order of all of them, as it changed (DESIGN 12.6)
    for _, node in ipairs(message.changed or {}) do
      view.byPath[node.path] = node
    end
    local nodes, byPath, indexOf, missing = {}, {}, {}, false
    for _, path in ipairs(message.order) do
      local node = view.byPath[path]
      if node then
        nodes[#nodes + 1] = node
        byPath[path], indexOf[path] = node, #nodes
      else
        missing = true
      end
    end
    view.nodes, view.byPath, view.indexOf = nodes, byPath, indexOf
    if missing then
      view:sync(true)
    end
    view.panel:redraw()
  elseif kind == "bounds" and message.changed then
    -- after an edit, the bounds of the edited nodes and of those under them, each in place of what the view had (DESIGN 12.3); in a
    -- view of the running game, those that moved (12.6)
    local missing = false
    for _, node in ipairs(message.changed) do
      local at = view.indexOf[node.path]
      if at then
        view.nodes[at], view.byPath[node.path] = node, node
      else
        missing = true
      end
    end
    if missing and view.live then
      view:sync(true)
    end
    view.panel:redraw()
  elseif kind == "bounds" then
    view.nodes = message.nodes or {}
    view.byPath, view.indexOf = {}, {}
    for i, node in ipairs(view.nodes) do
      view.byPath[node.path], view.indexOf[node.path] = node, i
    end
    if view.frameNext and #view.nodes > 0 then
      view.frameNext = nil
      view:fit()
    end
    view.panel:redraw()
  elseif kind == "error" then
    view.error = tostring(message.message)
    view:dropImage()
    view.nodes, view.byPath, view.indexOf = {}, {}, {}
    view.panel:redraw()
  end
end

return viewdraw
