-- The node view's GPU drawing and frame updates from the link (DESIGN 12.3, 12.4, 13.3, 13.9, 13.10).
-- Draws the grid, the preview frame texture, the window frame, node outlines, tool gizmos, tile previews and picker header.

local ecs = require("ecs")
local ffi = require("ffi")
local draw = require("draw")
local gpu = require("gpu")
local project = require("project")
local runners = require("runners")
local screens = require("screens")
local fields = require("fields")
local tile = require("tile")
local tools = require("nodeviewtools")
local shapetool = require("shapetool")
local viewicons = require("nodeviewicons")

local viewdraw = {}

-- The height of the bar at the top of a node view with a dropdown, which holds it (DESIGN 13.9), in layout units.
viewdraw.HEADER = 32

-- The picture of the game's screen while a camera is chosen, at the view's bottom right (DESIGN 13.3): the most that it takes of the
-- view's width and height, and in layout units, the least room that makes one, how far it stays from the view's edges, and its frame's
-- breadth and its title's height around it.
local PICTURE_WIDTH, PICTURE_HEIGHT, PICTURE_LEAST = 0.3, 0.4, 80
local PICTURE_EDGE, PICTURE_FRAME, PICTURE_TITLE = 12, 4, 20

-- The colours of what a phone hides of the game's screen, of the bar at its bottom, and of the line around what it leaves free.
local PHONE, PHONE_BAR, PHONE_FREE = "#000000a0", "#8c8c8cd9", "#8c8c8cb0"

-- Frees the view's last frame, its picture of the game's screen, and its tile stamp vertex buffer on the graphics card.
---@param self onlr.editor.View
function viewdraw.dropImages(self)
  for _, name in ipairs({ "image", "cameraImage", "stampBuffer" }) do
    if self[name] then
      self[name]:free()
      self[name] = nil
    end
  end
end

-- Lets go what the view has of a file or of the running game: its frame, its nodes with where each is among them, and its error. A frame
-- of the game's that was on its way names nodes that the view then has no more, and it asks for all of them again (DESIGN 12.6).
---@param self onlr.editor.View
function viewdraw.empty(self)
  self:dropImages()
  self.frame, self.nodes, self.byPath, self.indexOf, self.error = nil, {}, {}, {}, nil
end

---The most pixels of the panel that the picture of the game's screen may take of a view, which the preview fits the screen into; nil with
---the Marks off, as it goes with the camera's frame, and in a view too small to read one in (DESIGN 13.3).
---@param self onlr.editor.View
---@return { width: integer, height: integer }?
function viewdraw.pictureRoom(self)
  local width, height = self.width * PICTURE_WIDTH, self.height * PICTURE_HEIGHT
  if not self:shows("marks") or width < PICTURE_LEAST or height < PICTURE_LEAST then
    return nil
  end
  return { width = math.floor(width * self.scale), height = math.floor(height * self.scale) }
end

---Where the picture of the game's screen is in a view, in layout units, without its title and its edge; nil while there is none.
---@param self onlr.editor.View
---@return number? x, number y, number width, number height
function viewdraw.pictureRect(self)
  if not self.cameraImage or self.live then
    return nil, 0, 0, 0
  end
  local width, height = self.cameraImage:size()
  -- on whole pixels, so each of the picture's is one of the panel's
  local x = math.floor((self.width - PICTURE_EDGE) * self.scale - width) / self.scale
  local y = math.floor((self.height - PICTURE_EDGE) * self.scale - height) / self.scale
  return x, y, width / self.scale, height / self.scale
end

-- The box around the picture of the game's screen: its title above it, and its frame.
local function pictureBox(x, y, width, height)
  return x - PICTURE_FRAME, y - PICTURE_TITLE, width + 2 * PICTURE_FRAME, height + PICTURE_TITLE + PICTURE_FRAME
end

---Whether a place of a view is on the box of the picture of the game's screen, which hides the nodes under it.
---@param self onlr.editor.View
---@param x number
---@param y number
---@return boolean
function viewdraw.onPicture(self, x, y)
  local left, top, width, height = viewdraw.pictureRect(self)
  if not left then
    return false
  end
  left, top, width, height = pictureBox(left, top, width, height)
  return x >= left and y >= top and x <= left + width and y <= top + height
end

-- Draws the picture of the game's screen in its box, above the nodes.
---@param self onlr.editor.View
local function drawPicture(self, surface)
  local x, y, width, height = viewdraw.pictureRect(self)
  if not x then
    return
  end
  local left, top, boxWidth, boxHeight = pictureBox(x, y, width, height)
  gpu.rounded(surface, left, top, boxWidth, boxHeight, PICTURE_FRAME, "panel")
  gpu.roundedOutline(surface, left, top, boxWidth, boxHeight, PICTURE_FRAME, 1, "frame")
  gpu.text(surface, draw.font("ui"), "Camera", x, top + 2, select(2, fields.textSizes()), "textDim")
  gpu.image(surface, self.cameraImage, x, y, width, height)
end

-- The rectangle of the game's screen in a view, in layout units, as the last frame says it (DESIGN 12.3); nil before one came, and where the
-- view does not show it.
---@param self onlr.editor.View
---@return number? x, number y, number width, number height
local function gameFrame(self)
  local screen = self.screen
  if not screen or not self:shows("frame") or not (self.file or self.live) then
    return nil, 0, 0, 0
  end
  local x, y = self:toScreen(0, 0)
  return x, y, screen.width * self.zoom, screen.height * self.zoom
end

-- What the phone hides of the game's screen, seen through, so a node under the notch can still be worked on, and a line around the part that
-- the phone leaves free, which an onlr.anchor keeps to (DESIGN 13.3, 14.3).
---@param self onlr.editor.View
local function drawPhone(surface, self)
  local x, y, width, height = gameFrame(self)
  local on = self.screen and self.screen.phone
  if not x or not on then
    return
  end
  local phoneWidth, phoneHeight = self.screen.window.width, self.screen.window.height
  local of = screens.phones.of(phoneWidth, phoneHeight)
  if not of then
    return
  end
  -- the top left of the phone's screen in the view, and the layout units for each of its units
  local left, top = self:toScreen(on.x, on.y)
  local kx, ky = on.scaleX * self.zoom, on.scaleY * self.zoom
  local k = math.min(kx, ky)
  gpu.clip(surface, x, y, width, height, function()
    -- a frame around the phone's screen, whose inner edge has its round corners; so wide that it covers the corners' tips
    local wide = of.radius / 2 * k
    gpu.roundedOutline(surface, left - wide, top - wide, phoneWidth * kx + 2 * wide, phoneHeight * ky + 2 * wide, of.radius * k + wide, wide, PHONE)
    for _, p in ipairs(screens.phones.parts(of, phoneWidth, phoneHeight)) do
      gpu.rounded(surface, left + p.x * kx, top + p.y * ky, p.width * kx, p.height * ky, p.radius * k, p.bar and PHONE_BAR or PHONE)
    end
    local hidden = { screens.phones.insets(of, phoneWidth, phoneHeight) }
    gpu.outline(surface, left + hidden[1] * kx, top + hidden[2] * ky, (phoneWidth - hidden[1] - hidden[3]) * kx,
      (phoneHeight - hidden[2] - hidden[4]) * ky, 1, PHONE_FREE)
  end)
end

-- The lines of the grid that cross a rectangle of the view, stepX and stepY apart; an axis of no step has none.
local function gridLines(surface, self, stepX, stepY, left, top, right, bottom, color)
  local x0, y0 = self:toScreen(0, 0)
  if stepX > 0 then
    for x = left + (x0 - left) % stepX, right, stepX do
      gpu.fill(surface, x, top, 1, bottom - top, color)
    end
  end
  if stepY > 0 then
    for y = top + (y0 - top) % stepY, bottom, stepY do
      gpu.fill(surface, left, y, right - left, 1, color)
    end
  end
end

-- The grid's colour on the project's background: a little lighter than a dark one, and a little darker than a light one, as a theme's
-- colour may stand out of it, or not show at all.
---@param background string "#rrggbb"
---@return string
local function gridOn(background)
  local parts, light = {}, 0
  for i = 1, 3 do
    parts[i] = tonumber(background:sub(i * 2, i * 2 + 1), 16)
    light = light + parts[i] / 3
  end
  local target = light < 128 and 255 or 0
  for i = 1, 3 do
    parts[i] = math.floor(parts[i] + (target - parts[i]) * 0.12 + 0.5)
  end
  return ("#%02x%02x%02x"):format(parts[1], parts[2], parts[3])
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

-- Where what is dragged over the view goes when it drops (DESIGN 13.3): the outline of a node that arranges what goes into it, with a line at the
-- place among its nodes, or the rectangle of a part whose package the project lacks, so that the preview cannot draw it.
---@param self onlr.editor.View
local function drawLanding(self, surface)
  local landing = self.landing
  if not landing then
    return
  end
  local holder, line, box = landing.holder, landing.line, landing.box
  if holder and holder.rect then
    outline(surface, self, holder, "accent", 2)
  end
  if holder and line then
    local ax, ay = self:toScreen(tools.nodeToWorld(holder, line[1], line[2]))
    local bx, by = self:toScreen(tools.nodeToWorld(holder, line[3], line[4]))
    gpu.line(surface, ax, ay, bx, by, 4, "accent")
  end
  local parent = self.byPath[landing.parent.path]
  if box then
    outline(surface, self, { place = parent and parent.place or tools.IDENTITY, rect = box }, "accent", 1)
  end
end

-- The thin lines of what a drag is in line with (DESIGN 13.3), which keep one pixel at any zoom.
---@param self onlr.editor.View
---@param lines number[][]? in the world: x1, y1, x2, y2
local function drawLines(self, surface, lines)
  for _, line in ipairs(lines or {}) do
    local ax, ay = self:toScreen(line[1], line[2])
    local bx, by = self:toScreen(line[3], line[4])
    gpu.fill(surface, ax, ay, math.max(1, bx - ax), math.max(1, by - ay), "info")
  end
end

-- A sentence about what the view does now, at its bottom left: the lines that do not fit go up.
local function drawNote(surface, sentence, w, h)
  local size = fields.textSizes()
  local text, height = fields.breakText(sentence, size, w - 24, surface.scale)
  gpu.text(surface, draw.font("ui"), text, 12, h - height - 6, size, "accent")
end

-- Textured quad pipeline for drawing tile stamp previews with full grid transform (rotation, flips, shear) and per-cell h/v/d flips
-- (DESIGN 13.10). Created once lazily; returns nil when OpenECS runs without a GPU shader device.
local stampPipeline, stampPipelineTried
local function getStampPipeline()
  if not stampPipelineTried then
    stampPipelineTried = true
    local vert = gpu.shader({
      stage = "vertex",
      glsl = [[
#version 450
layout(location = 0) in vec4 vert;
layout(location = 0) out vec2 uv;
void main() {
  gl_Position = vec4(vert.xy, 0.0, 1.0);
  uv = vert.zw;
}
]],
    })
    local frag = gpu.shader({
      stage = "fragment",
      glsl = [[
#version 450
layout(location = 0) in vec2 uv;
layout(location = 0) out vec4 color;
layout(set = 2, binding = 0) uniform sampler2D image;
void main() {
  color = texture(image, uv);
}
]],
    })
    if vert and frag then
      stampPipeline = gpu.pipeline({
        vertex = vert,
        fragment = frag,
        attributes = { "float4" },
        depth = false,
        cull = "none",
        blend = "premultiplied",
      })
    end
  end
  return stampPipeline
end

local function overlapsGrid(grid, c0, r0, w, h)
  return c0 <= grid.columns and c0 + w - 1 >= 1 and r0 <= grid.rows and r0 + h - 1 >= 1
end

-- Appends two triangles (6 vertices of ndcX, ndcY, u, v) per non-empty stamp cell onto verts, honouring both placed.place and cell h/v/d flips.
local function appendStampVerts(verts, self, placed, ts, stamp, c0, r0, sw, sh)
  local tw, th = ts.tileWidth, ts.tileHeight
  local t = ts.texture
  if not t or not t.texture or t.width < 1 or t.height < 1 or sw < 1 or sh < 1 then
    return
  end
  local invW, invH = 1 / t.width, 1 / t.height
  local invSw, invSh = 2 / sw, 2 / sh
  local function cornerNdc(cc, rr)
    local x, y = self:toScreen(tools.nodeToWorld(placed, (cc - 1) * tw, (rr - 1) * th))
    return x * invSw - 1, 1 - y * invSh
  end
  local function uvOf(sx, sy, lx, ly, fh, fv, fd)
    local px = fh and (1 - lx) or lx
    local py = fv and (1 - ly) or ly
    if fd then
      px, py = py, px
    end
    return (sx + px * tw) * invW, (sy + py * th) * invH
  end
  local nVerts = #verts
  for i, word in ipairs(stamp.cells) do
    local n, flips = tile.split(word)
    if n > 0 and n <= ts.count then
      local cc, rr = c0 + (i - 1) % stamp.width, r0 + math.floor((i - 1) / stamp.width)
      local ax, ay = cornerNdc(cc, rr)
      local bx, by = cornerNdc(cc + 1, rr)
      local cx, cy = cornerNdc(cc + 1, rr + 1)
      local dx, dy = cornerNdc(cc, rr + 1)
      local sx, sy = tile.tileRect(ts, n)
      local fh = flips:find("h", 1, true) ~= nil
      local fv = flips:find("v", 1, true) ~= nil
      local fd = flips:find("d", 1, true) ~= nil
      local au, av = uvOf(sx, sy, 0, 0, fh, fv, fd)
      local bu, bv = uvOf(sx, sy, 1, 0, fh, fv, fd)
      local cu, cv = uvOf(sx, sy, 1, 1, fh, fv, fd)
      local du, dv = uvOf(sx, sy, 0, 1, fh, fv, fd)
      -- triangle 1: A, B, C; triangle 2: A, C, D
      verts[nVerts + 1], verts[nVerts + 2], verts[nVerts + 3], verts[nVerts + 4] = ax, ay, au, av
      verts[nVerts + 5], verts[nVerts + 6], verts[nVerts + 7], verts[nVerts + 8] = bx, by, bu, bv
      verts[nVerts + 9], verts[nVerts + 10], verts[nVerts + 11], verts[nVerts + 12] = cx, cy, cu, cv
      verts[nVerts + 13], verts[nVerts + 14], verts[nVerts + 15], verts[nVerts + 16] = ax, ay, au, av
      verts[nVerts + 17], verts[nVerts + 18], verts[nVerts + 19], verts[nVerts + 20] = cx, cy, cu, cv
      verts[nVerts + 21], verts[nVerts + 22], verts[nVerts + 23], verts[nVerts + 24] = dx, dy, du, dv
      nVerts = nVerts + 24
    end
  end
end

-- Fallback stamp preview when OpenECS has no GPU shader pipeline (upright unflipped grids only).
local function drawStampUpright(self, surface, placed, ts, stamp, c0, r0)
  local p = placed.place
  if p[2] ~= 0 or p[3] ~= 0 or p[1] <= 0 or p[4] <= 0 then
    return
  end
  local tw, th = ts.tileWidth, ts.tileHeight
  local t = ts.texture
  for i, word in ipairs(stamp.cells) do
    local n = tile.split(word)
    if n > 0 and n <= ts.count then
      local cc, rr = c0 + (i - 1) % stamp.width, r0 + math.floor((i - 1) / stamp.width)
      local x, y = self:toScreen(tools.nodeToWorld(placed, (cc - 1) * tw, (rr - 1) * th))
      local x2, y2 = self:toScreen(tools.nodeToWorld(placed, cc * tw, rr * th))
      local sx, sy = tile.tileRect(ts, n)
      local kx, ky = (x2 - x) / tw, (y2 - y) / th
      gpu.clip(surface, x, y, x2 - x, y2 - y, function()
        gpu.imageTransformed(surface, t.texture, x - sx * kx, y - sy * ky, t.width * kx, t.height * ky, 0, "#ffffff")
      end)
    end
  end
end

-- The tile tools' marks: the cells that a click would change, the stamp's tiles over them (including rotated/flipped grids and flipped
-- stamp cells), and the rectangle of a drag, across all chosen grids, each cell's outline in the accent (similar to Tiled, DESIGN 13.10).
---@param self onlr.editor.View
local function drawTiles(self, surface)
  local targets = self:tileTargets()
  if not targets then
    return
  end
  local d, hoverPos = self.tileDrag, self.hoverPos
  local stamp = tile.stamp()
  local tool = tile.tool()
  local sw, sh = surface.width / surface.scale, surface.height / surface.scale
  local pipeline = getStampPipeline()
  local verts, stampTexture = {}, nil
  local outlines = {}
  for _, target in ipairs(targets) do
    local grid, placed, ts = target.grid, target.placed, target.ts
    local c0, r0, w, h
    if d and d.tool == "pick" then
      if grid.path == d.target then
        c0, r0, w, h = tools.span(d.from, d.to)
      end
    elseif d and d.tool == "rectangle" then
      local from, to = d.from[grid.path], d.to[grid.path]
      if from and to then
        local rc0, rr0, rw, rh = tools.span(from, to)
        if #targets == 1 or overlapsGrid(grid, rc0, rr0, rw, rh) then
          c0, r0, w, h = rc0, rr0, rw, rh
        end
      end
    elseif not d and hoverPos then
      local hc0, hr0 = self:cellAt(placed, ts, hoverPos[1], hoverPos[2])
      local hw, hh = 1, 1
      if stamp and tool == "brush" then
        hw, hh = stamp.width, stamp.height
      end
      if #targets == 1 or overlapsGrid(grid, hc0, hr0, hw, hh) then
        c0, r0, w, h = hc0, hr0, hw, hh
      end
    end
    if c0 then
      if stamp and tool == "brush" and not d and stamp.tileset == grid.tileset then
        if pipeline then
          appendStampVerts(verts, self, placed, ts, stamp, c0, r0, sw, sh)
          stampTexture = ts.texture and ts.texture.texture or stampTexture
        else
          drawStampUpright(self, surface, placed, ts, stamp, c0, r0)
        end
      end
      outlines[#outlines + 1] = { placed = placed, ts = ts, c0 = c0, r0 = r0, w = w, h = h }
    end
  end
  if pipeline and stampTexture and #verts > 0 then
    local data = ffi.new("float[?]", #verts)
    for i = 1, #verts do
      data[i - 1] = verts[i]
    end
    if self.stampBuffer then
      self.stampBuffer:update(data)
    else
      self.stampBuffer = gpu.buffer("vertex", data)
    end
    if self.stampBuffer then
      gpu.draw(surface, pipeline, { vertices = self.stampBuffer, count = #verts / 4, texture = stampTexture })
    end
  end
  for _, o in ipairs(outlines) do
    local tw, th = o.ts.tileWidth, o.ts.tileHeight
    local function corner(cc, rr)
      return self:toScreen(tools.nodeToWorld(o.placed, (cc - 1) * tw, (rr - 1) * th))
    end
    local ax, ay = corner(o.c0, o.r0)
    local bx, by = corner(o.c0 + o.w, o.r0)
    local cx, cy = corner(o.c0 + o.w, o.r0 + o.h)
    local dx, dy = corner(o.c0, o.r0 + o.h)
    for _, l in ipairs({ { ax, ay, bx, by }, { bx, by, cx, cy }, { cx, cy, dx, dy }, { dx, dy, ax, ay } }) do
      gpu.line(surface, l[1], l[2], l[3], l[4], 2, "accent")
    end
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
  gpu.outline(surface, 6, 4, box, HEADER - 8, 1, "frame")
  local name = self.file or "No node file"
  local text = self.follow and ("Follow Node workspace · " .. name) or name
  -- a long path is cut before the arrow
  gpu.clip(surface, 6, 4, box - 24, HEADER - 8, function()
    gpu.text(surface, draw.font("ui"), text, 14, 9, (fields.textSizes()), "text")
  end)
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
  stepX = self:shows("grid") and stepX >= 8 and stepX or 0
  stepY = self:shows("grid") and stepY >= 8 and stepY or 0
  gridLines(surface, self, stepX, stepY, 0, 0, w, h, "tab")

  -- The window's frame: where the nodes that no camera holds show, such as a score, named above its top left; with an onlr.screen on the
  -- top node, the game's screen in its place, at the size that it gives the game for the chosen window (DESIGN 13.3, 11.10). The runner says
  -- it, the running game its own, as the window that Play gave it may have another size by now. It is filled with the project's background,
  -- LÖVE's black at first, so the nodes stand on what the player sees in every theme.
  local x0, y0, fw, fh = gameFrame(self)
  if x0 then
    local background = self.background or "#000000"
    local left, top = math.max(x0, 0), math.max(y0, 0)
    local right, bottom = math.min(x0 + fw, w), math.min(y0 + fh, h)
    if right > left and bottom > top then
      gpu.fill(surface, left, top, right - left, bottom - top, background)
      gridLines(surface, self, stepX, stepY, left, top, right, bottom, gridOn(background))
    end
  end

  -- The last frame, placed by where it was drawn from, so it follows the view until the next one comes.
  local f = self.frame
  if self.image and f then
    local ratio = self.zoom / f.zoom
    local x, y = self:toScreen(f.x, f.y)
    gpu.image(surface, self.image, x, y, f.width * ratio, f.height * ratio)
  end

  if x0 then
    drawPhone(surface, self)
    gpu.outline(surface, x0, y0, fw, fh, 1, "textDim")
    local screen = assert(self.screen)
    local scaled = screen.width ~= screen.window.width or screen.height ~= screen.window.height
    -- clear of the mark of a root node, whose middle is most often the frame's corner
    gpu.text(surface, draw.font("ui"), ("%s %d × %d"):format(scaled and "Screen" or "Window", screen.width, screen.height), x0, y0 - 20,
      select(2, fields.textSizes()), "textDim")
  end

  -- the handles and the outlines go with the gizmos, though a drag on them still works; a node that failed keeps its red outline
  local gizmos = self:shows("gizmos")
  self:isChosen("")
  local chosenSet = self.chosenSet
  for _, node in ipairs(self.nodes) do
    local chosen = chosenSet[node.path] == true
    -- a node with bounds that is neither chosen nor failed has no outline, so a view of thousands of nodes asks little of each; a hidden
    -- one draws nothing, not even its outline
    if node.rect and (node.errors or chosen and gizmos) and self:isSeen(node) then
      outline(surface, self, node, node.errors and "error" or "accent", chosen and 2 or 1)
    end
  end
  -- the nodes without bounds, by their icons
  viewicons.draw(self, surface, w, h)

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
      gpu.outline(surface, x + tools.SQUARE, y + tools.SQUARE, tools.SQUARE_SIZE, tools.SQUARE_SIZE, 2, "accent")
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
      gpu.outline(surface, x - 12, y - 12, 24, 24, 2, "accent")
      gpu.fill(surface, x + 8, y + 8, 8, 8, "accent")
    end
  end

  -- The Shape tool's handles: squares, filled while dragged and for the point that Delete removes, with the box around several nodes. A
  -- shape's points are joined in their order, so it shows where its outline does not, as while the marks are off.
  if tool == "shape" and gizmos then
    local handles, pointed = shapetool.handles(self)
    local box = shapetool.box(self)
    if box then
      local x, y = self:toScreen(box[1], box[2])
      gpu.outline(surface, x, y, box[3] * self.zoom, box[4] * self.zoom, 1, "accent")
    end
    local points, placed = pointed and pointed.values.points or {}, self.byPath[self.chosen[1]]
    for i = 2, #points do
      local ax, ay = self:toScreen(tools.nodeToWorld(placed, points[i - 1].x or 0, points[i - 1].y or 0))
      local bx, by = self:toScreen(tools.nodeToWorld(placed, points[i].x or 0, points[i].y or 0))
      gpu.line(surface, ax, ay, bx, by, 1, "textDim")
    end
    local dragged = self.drag and self.drag.kind == "shape" and self.drag.handle or nil
    for _, h in ipairs(handles) do
      local x, y = self:toScreen(tools.nodeToWorld(h.placed, h.x, h.y))
      if shapetool.sameHandle(h, dragged) or h.index and shapetool.sameHandle(h, self.point) then
        gpu.fill(surface, x - tools.POINT, y - tools.POINT, tools.POINT * 2, tools.POINT * 2, "accent")
      else
        gpu.fill(surface, x - tools.POINT, y - tools.POINT, tools.POINT * 2, tools.POINT * 2, "background")
      end
      gpu.outline(surface, x - tools.POINT, y - tools.POINT, tools.POINT * 2, tools.POINT * 2, 1, "accent")
    end
  end

  local d = self.drag
  if d and d.kind == "rectangle" then
    local x, y = math.min(d.startX, d.x), math.min(d.startY, d.y)
    gpu.outline(surface, x, y, math.abs(d.x - d.startX), math.abs(d.y - d.startY), 1, "accent")
  end
  drawTiles(self, surface)
  drawLanding(self, surface)
  drawLines(self, surface, d and d.lines or self.landing and self.landing.lines)
  viewicons.drawNames(self, surface, w, h)
  drawPicture(self, surface)

  self.x, self.y, self.zoom = wantX, wantY, wantZoom

  if picking and self.file == picking.file then
    -- beside the picture of the game's screen, as when a chosen camera's target is picked
    drawNote(surface, ecs.key.text(("Click the node for %s, here or in Node hierarchy. {onlr.cancelPick} ends it."):format(picking.label)),
      viewdraw.pictureRect(self) or w, h)
  end

  local sizeless = not self.live and not picking and shapetool.whyNone(self)
  if self.live then
    drawNote(surface, fields.RUNNING, w, h)
  elseif sizeless then
    drawNote(surface, sizeless .. ".", w, h)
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
    local y = self.picker and viewdraw.HEADER + 12 or 12
    local size = fields.textSizes()
    local text, height = fields.breakText(message, size, w - 24, surface.scale)
    -- a view of a file may show its screen's frame and marks here, which would run through the text
    if self.file then
      gpu.fill(surface, 0, y - 6, w, height + 12, "panel")
    end
    gpu.text(surface, draw.font("ui"), text, 12, y, size, self.file and "error" or "textDim")
  end
  if self.externalDrop then
    gpu.outline(surface, 1, 1, w - 2, h - 2, 3, "accent")
    local bannerW = math.max(24, w - 24)
    local size = fields.textSizes()
    local text, height = fields.breakText("Drop images to copy into images/ and add sprites", size, bannerW - 20, surface.scale)
    local bannerH = height + 14
    local bannerY = h - bannerH - 12
    gpu.fill(surface, 12, bannerY, bannerW, bannerH, "panel")
    gpu.outline(surface, 12, bannerY, bannerW, bannerH, 1, "accent")
    gpu.text(surface, draw.font("ui"), text, 22, bannerY + 7, size, "accent")
  end
end

-- Takes a message's pixels into a view's texture of that name, which is made anew for another size. Gives whether the message had
-- pixels, and why the graphics card did not take them.
---@param view onlr.editor.View
---@param name "image"|"cameraImage"
---@return boolean took, string? failure
local function takePixels(view, name, message, block, size)
  -- gpu copies exactly 4 bytes for each pixel from where the block lies, so a block of another size is not read.
  if not block or type(message.width) ~= "number" or type(message.height) ~= "number" or size ~= message.width * message.height * 4 then
    return false
  end
  local texture, failure = view[name], nil
  if texture then
    local width, height = texture:size()
    if width ~= message.width or height ~= message.height then
      texture:free()
      texture = nil
    end
  end
  if texture then
    local _, why = texture:update(block)
    failure = why
  else
    texture, failure = gpu.texture(message.width, message.height, block)
  end
  view[name] = texture
  return true, failure ~= "" and failure or nil
end

-- Applies a frame, a picture of the game's screen, bounds or an error message from the preview or running game to one view.
---@param view onlr.editor.View
function viewdraw.applyMessage(view, kind, message, block, size)
  if kind == "camera" then
    -- the picture of the game's screen, or none, as no chosen camera is on (DESIGN 13.3); one that the graphics card does not take shows
    -- none, as the frame's own message says why
    local took, failure = takePixels(view, "cameraImage", message, block, size)
    if (not took or failure) and view.cameraImage then
      view.cameraImage:free()
      view.cameraImage = nil
    end
    view.panel:redraw()
  elseif kind == "frame" then
    local took, failure = takePixels(view, "image", message, block, size)
    if not took then
      return
    end
    -- Without a graphics card that gpu can use, the view says so in place of the nodes.
    if failure then
      view.error = "The node view cannot show the frame: " .. failure
      view.panel:redraw()
      return
    end
    -- The frame says where it was drawn from, which is not where the view is now while the user moves it.
    view.frame = {
      x = message.x, y = message.y, zoom = message.zoom / view.scale,
      width = message.width / view.scale, height = message.height / view.scale,
    }
    if type(message.background) == "string" and message.background:find("^#%x%x%x%x%x%x$") then
      view.background = message.background
    end
    view.screen = type(message.screen) == "table" and message.screen or nil
    view.error = nil
    view.panel:redraw()
    -- the screen that the user chose in the Screens panel is here, so the view shows the whole of it (DESIGN 13.16)
    local wanted, window = view.screenNext and screens.chosen(), view.screen and view.screen.window
    if wanted and window and wanted.width == window.width and wanted.height == window.height then
      view.screenNext = nil
      view:fitScreen()
    end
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
        -- the icons of the nodes with nothing to see are found again only when one gets something to see, or has it no more (13.3)
        local old = view.nodes[at]
        if (old.rect == nil) ~= (node.rect == nil) or old.holds ~= node.holds or old.parent ~= node.parent then
          view.markers = nil
        end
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
  end
  if kind == "bounds" and view.live then
    -- the running game sends the parts of the chosen node's bounds each time, as they may change while the whole stays the same
    for _, path in ipairs(view.chosen) do
      if view.byPath[path] then
        view.byPath[path].parts = (message.parts or {})[path]
      end
    end
  elseif kind == "error" then
    view:empty()
    view.error = tostring(message.message)
    view.panel:redraw()
  end
end

return viewdraw
