-- Drawing a tree of nodes for a node view (DESIGN 12.3, 12.4 and 12.6): the order of drawing, the nodes' bounds, and a frame of
-- a view's place and zoom. The preview draws its views of node files with it, and the game its running tree, for a node view
-- that shows the running game.
---@diagnostic disable: invisible -- the engine reads the fields of its nodes that a script does not see

local part = ...

local onlr = require("onlr")
local window = require("onlr.library.window")

local treeview = {}

-- the engine's types that have a size of their own, by their names
local SIZED = {}
for _, size in ipairs(part("sizes")) do
  SIZED[size.type] = true
end

-- OpenECS's images hold a pixel as blue, green, red and alpha, and LÖVE as red, green, blue and alpha.
-- The view is drawn once more through this shader, so the graphics card swaps red and blue (DESIGN 12.4).
-- A canvas holds colours multiplied by their alpha, as gpu's textures do, so they stay so.
local swap
-- The draw that asks for each node's place, so it is worked out once a draw: counted down, as the game's own draws count up, so a
-- view of the running game never takes a place that the game worked out before its nodes moved (DESIGN 8.2).
local stamp = 0
-- How far past the view's edges, in the screen's pixels, a node still draws, for a shader that reads pixels beside its own (DESIGN 12.4).
local MARGIN = 64
-- The engine's groups that a node view draws as if there were none, so the nodes stay where they are edited. The picture of the game's
-- screen draws them as the game does, by their drawTree (DESIGN 6.5, 12.3).
local AS_IN_GAME = { ["onlr.camera.view"] = true, ["onlr.parallax"] = true }
-- How many times larger the picture of the game's screen is drawn on each side than it is sent, so a small one has smooth edges.
local FINER = 2

local function swapShader()
  return love.graphics.newShader([[
    vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords) {
      vec4 pixel = Texel(tex, texture_coords);
      return vec4(pixel.b, pixel.g, pixel.r, pixel.a);
    }
  ]])
end

-- The components of a node that draw it and all under it as a group in the node view, each with the function that does, its
-- drawTreeEditor, in the node's order, the first outermost, as the game chains drawTree (DESIGN 6.5); nil when none does. With game, for
-- the picture of the game's screen, the engine's camera and parallax draw theirs as in the game.
local function groupOf(node, game)
  local list
  for _, r in ipairs(node._records) do
    local c = r.component
    local draws = r.enabled and not r.ungrouped and (c.drawTreeEditor or game and AS_IN_GAME[r.type.name] and c.drawTree)
    if draws then
      list = list or {}
      list[#list + 1] = { component = c, draws = draws }
    end
  end
  return list
end

---The nodes of a tree in the order of drawing: by z, and in the tree's order within one z (DESIGN 5). With groups, a node whose
---component draws a group stands for itself and all under it, with group set; inside lists a group's own nodes from its node.
---@param root onlr.Node
---@param groups boolean|"game"|nil "game" for those of the picture of the game's screen
---@param inside boolean?
function treeview.ordered(root, groups, inside)
  local list, seq = {}, 0
  local function walk(node, z, active, first)
    z = z + node._z
    active = active and node._active
    seq = seq + 1
    local group = groups and not (inside and first) and groupOf(node, groups == "game") or nil
    list[#list + 1] = { node = node, z = z, seq = seq, active = active, group = group }
    if not group then
      for _, child in ipairs(node._children) do
        walk(child, z, active, false)
      end
    end
  end
  local z = 0
  local above = root._parent
  while inside and above do
    z = z + above._z
    above = above._parent
  end
  walk(root, z, true, true)
  -- The walk gives the tree's order, so the nodes of each z are put together in it, and the zs in their order: a tree of thousands
  -- of nodes and a few zs is ordered in one pass, where a sort of them all took 3 ms of a view of the running game (DESIGN 12.6).
  local byZ, zs = {}, {}
  for _, entry in ipairs(list) do
    local same = byZ[entry.z]
    if not same then
      same = {}
      byZ[entry.z] = same
      zs[#zs + 1] = entry.z
    end
    same[#same + 1] = entry
  end
  if #zs < 2 then
    return list
  end
  table.sort(zs)
  local ordered = {}
  for _, at in ipairs(zs) do
    for _, entry in ipairs(byZ[at]) do
      ordered[#ordered + 1] = entry
    end
  end
  return ordered
end

---Notes on a node what went wrong with it, once; true the first time.
---@param node onlr.Node
---@param message string
function treeview.mark(node, message)
  node._errors = node._errors or {}
  for _, known in ipairs(node._errors) do
    if known == message then
      return false
    end
  end
  node._errors[#node._errors + 1] = message
  return true
end

---Calls loadEditor on a node's components, in the order that they load, so one finds those that it needs ready (DESIGN 6.5).
---A loadEditor that fails marks its node, as a drawEditor does, and the others go on.
---@param node onlr.Node
function treeview.loadEditor(node)
  for _, r in ipairs(node._records) do
    local c = r.component --[[@as table]]
    if c.loadEditor then
      local ok, err = pcall(c.loadEditor, c)
      if not ok then
        treeview.mark(node, tostring(err))
      end
    end
  end
end

-- What draws a component in a view: its drawEditor, or in a view of the running game, where its load has run, its draw, when it has no
-- drawEditor, so the view shows what a script draws (DESIGN 6.5, 12.6). nil for one that draws nothing there.
---@param r table the component's record
---@param running boolean?
---@return fun(self: onlr.Component, chosen: boolean)?
local function drawerOf(r, running)
  if not r.enabled then
    return nil
  end
  local c = r.component
  return c.drawEditor or running and r.drawn and c.draw or nil
end

-- Whether a component of a node draws in a view without bounds of its own, so nothing says where.
local function drawsAnywhere(node, running)
  for _, r in ipairs(node._records) do
    if not r.component.bounds and drawerOf(r, running) then
      return true
    end
  end
  return false
end

-- The rectangle of a node's bounds in its own space, all its components' together, as left, top, right and bottom, or nil for a node
-- with none; how many components have bounds, and how many of those have a size of their own. A bounds that fails marks the node. parts
-- gets the bounds of each component with a size, by its type.
local function rectOf(node, parts)
  local x1, y1, x2, y2
  local count, sized = 0, 0
  for _, r in ipairs(node._records) do
    local c = r.component
    if c.bounds then
      local ok, x, y, w, h = pcall(c.bounds, c)
      if ok and type(x) == "number" and type(h) == "number" then
        x1, y1 = math.min(x1 or x, x), math.min(y1 or y, y)
        x2, y2 = math.max(x2 or (x + w), x + w), math.max(y2 or (y + h), y + h)
        count = count + 1
        if SIZED[r.type.name] then
          sized = sized + 1
          if parts then
            parts[r.type.name] = { x, y, w, h }
          end
        end
      elseif not ok then
        treeview.mark(node, tostring(x))
      end
    end
  end
  return x1, y1, x2, y2, count, sized
end

-- The rectangle in the world around one of a node's own space, by the node's place, as left, top, right and bottom.
local function around(place, x1, y1, x2, y2)
  local a, b, c, d, tx, ty = place[1], place[2], place[3], place[4], place[5], place[6]
  local ax, ay = a * x1 + c * y1 + tx, b * x1 + d * y1 + ty
  local bx, by = a * x2 + c * y1 + tx, b * x2 + d * y1 + ty
  local cx, cy = a * x2 + c * y2 + tx, b * x2 + d * y2 + ty
  local dx, dy = a * x1 + c * y2 + tx, b * x1 + d * y2 + ty
  return math.min(ax, bx, cx, dx), math.min(ay, by, cy, dy), math.max(ax, bx, cx, dx), math.max(ay, by, cy, dy)
end

-- Whether a component of a node cuts what is under it at the node's bounds now, as a list that scrolls does (DESIGN 6.5).
local function cutsTree(node)
  for _, r in ipairs(node._records) do
    local c = r.component
    if r.enabled and c.cutsTree then
      local ok, cuts = pcall(c.cutsTree, c)
      if not ok then
        treeview.mark(node, tostring(cuts))
      elseif cuts == true then
        return true
      end
    end
  end
  return false
end

-- The rectangle of the world that the nodes above a node leave of it, as { left, top, right, bottom }; nil when none cuts it. known keeps the
-- answer for each node above.
---@param node onlr.Node
---@param known table<onlr.Node, number[]|false>
---@return number[]?
local function cutOf(node, known)
  local above = node._parent
  if not above then
    return nil
  end
  local cut = known[above]
  if cut == nil then
    cut = cutOf(above, known) or false
    local x1, y1, x2, y2
    if cutsTree(above) then
      x1, y1, x2, y2 = rectOf(above)
    end
    if x1 then
      local left, top, right, bottom = around({ above:_world() }, x1, y1, x2, y2)
      cut = cut and { math.max(cut[1], left), math.max(cut[2], top), math.min(cut[3], right), math.min(cut[4], bottom) } or { left, top, right, bottom }
    end
    known[above] = cut
  end
  return cut or nil
end

---Tells the components above a node that it was chosen, so a list scrolls to it (DESIGN 6.5). One that fails marks its node.
---@param node onlr.Node
function treeview.reveal(node)
  local above = node._parent
  while above do
    for _, r in ipairs(above._records) do
      local c = r.component --[[@as table]]
      if r.enabled and c.revealEditor then
        local ok, err = pcall(c.revealEditor, c, node)
        if not ok then
          treeview.mark(above, tostring(err))
        end
      end
    end
    above = above._parent
  end
end

---What a node's position counts from, and the node's own box where it is, both in its parent's space, while it has an onlr.anchor that is on
---(DESIGN 10): so the inspector leaves the node there as it gets another side (13.4). Asked after the node's place, which works them out.
---@param node onlr.Node
---@return { area: number[], box: number[] }?
function treeview.anchored(node)
  local anchor = node._anchor
  if anchor and anchor:isEnabled() and anchor._area then
    return { area = { unpack(anchor._area) }, box = { unpack(anchor._box) } }
  end
end

-- A node's bounds as the editor gets them: in its own space, with its place in the world and its own fields (DESIGN 12.3); as parts,
-- those of each component with a size of its own, which the Shape tool's handles are on (13.3), when another component has bounds too;
-- as sized, whether all that has bounds has such a size; as holds, whether a node without bounds draws something all the same, so the
-- node view shows no icon over it (13.3); as cuts, whether it cuts what is under it at its bounds (6.5); and as anchor, what its onlr.anchor
-- counts from.
local function boundsOf(node, active, idOf)
  local parts = {}
  local x1, y1, x2, y2, count, sized = rectOf(node, parts)
  local a, b, c, d, tx, ty = node:_world()
  return {
    path = idOf(node),
    name = node.name,
    parent = node._parent and idOf(node._parent),
    file = node._file,
    active = active,
    place = { a, b, c, d, tx, ty },
    rect = x1 and { x1, y1, x2 - x1, y2 - y1 },
    holds = not x1 and drawsAnywhere(node) or nil,
    cuts = x1 and cutsTree(node) or nil,
    parts = count > 1 and sized > 0 and parts or nil,
    sized = sized > 0 and sized == count or nil,
    errors = node._errors,
    anchor = treeview.anchored(node),
    posX = node.posX, posY = node.posY, rot = node.rot, sclX = node.sclX, sclY = node.sclY,
  }
end

---The bounds of each component of a running node that has a size of its own, by its type, as boundsOf gives them for a node of a file; nil
---for a node whose other components have none.
---@param node onlr.Node
---@return table<string, number[]>?
function treeview.partsOf(node)
  local parts = {}
  local _, _, _, _, count, sized = rectOf(node, parts)
  return count > 1 and sized > 0 and parts or nil
end

---Every node's bounds, in each node's own space, with its place in the world and its own fields (DESIGN 12.3), in the order of
---drawing, so the panel finds the one that draws last under the pointer.
---@param root onlr.Node
---@param idOf fun(node: onlr.Node): string what the editor knows a node by: its path of ids, or a running node's number
function treeview.bounds(root, idOf)
  local nodes = {}
  for _, entry in ipairs(treeview.ordered(root)) do
    nodes[#nodes + 1] = boundsOf(entry.node, entry.active, idOf)
  end
  return nodes
end

---The bounds of some nodes and of all under them, in no order, for the editor to put in place of what it has (DESIGN 12.3): after an
---edit of a node's own fields or values, only its bounds and the places of the nodes under it change.
---@param changed table<onlr.Node, boolean>
---@param idOf fun(node: onlr.Node): string
function treeview.boundsUnder(changed, idOf)
  local nodes, done = {}, {}
  local function walk(node, active)
    if done[node] then
      return
    end
    done[node] = true
    active = active and node._active
    nodes[#nodes + 1] = boundsOf(node, active, idOf)
    for _, child in ipairs(node._children) do
      walk(child, active)
    end
  end
  for node in pairs(changed) do
    local active, above = true, node._parent
    while above do
      active = active and above._active
      above = above._parent
    end
    walk(node, active)
  end
  return nodes
end

-- Where a node draws in the node view: its bounds (DESIGN 12.3), widened by any component's drawBounds() when it draws past its
-- selection bounds, as a rectangle in the world, and whether it draws marks, which draw wherever its bounds are; always, for a node
-- with no bounds, for a component whose drawBounds() returns nil (such as a world-space emitter), or for a component that draws
-- without bounds of its own (DESIGN 6.5, 12.4). It keeps the node's place and its selection bounds in its own space too, as the
-- editor gets them, and whether it draws something though it has no bounds.
local function extentOf(node, running)
  local x1, y1, x2, y2 = rectOf(node)
  local a, b, c, d, tx, ty = node:_world()
  local place = { a, b, c, d, tx, ty }
  local cx1, cy1, cx2, cy2 = x1, y1, x2, y2
  local always = (not x1) or nil
  local marks = false
  for _, r in ipairs(node._records) do
    local comp = r.component
    if r.enabled and comp.drawMarks then
      marks = true
    end
    if drawerOf(r, running) then
      if comp.drawBounds then
        local ok, dx, dy, dw, dh = pcall(comp.drawBounds, comp)
        if ok and type(dx) == "number" and type(dh) == "number" then
          cx1, cy1 = math.min(cx1 or dx, dx), math.min(cy1 or dy, dy)
          cx2, cy2 = math.max(cx2 or (dx + dw), dx + dw), math.max(cy2 or (dy + dh), dy + dh)
        elseif ok then
          always = true
        else
          treeview.mark(node, tostring(dx))
        end
      elseif not comp.bounds then
        always = true
      end
    end
  end
  if not cx1 then
    return { always = true, marks = marks, place = place, holds = drawsAnywhere(node, running) or nil }
  end
  local left, top, right, bottom = around(place, cx1, cy1, cx2, cy2)
  return {
    left = left, right = right, top = top, bottom = bottom, marks = marks, place = place,
    rect = x1 and { x1, y1, x2 - x1, y2 - y1 } or nil,
    holds = not x1 and drawsAnywhere(node, running) or nil,
    cuts = x1 and cutsTree(node) or nil,
    always = always,
  }
end

-- The rectangle of the world that a view shows, and past its edges as far as a node still draws, as left, top, right and bottom.
local function viewRect(view)
  local margin = MARGIN / view.zoom
  return view.x - margin, view.y - margin, view.x + view.width / view.zoom + margin, view.y + view.height / view.zoom + margin
end

---The nodes of a view of the running game whose bounds it sends (DESIGN 12.6): those whose bounds are in the view or near its edges,
---a node with no bounds by its place, and the chosen ones, in the order of drawing, then the nodes above them. Each node's place and
---rectangle go into a new view.extents, as { place = { a, b, c, d, tx, ty }, rect = { x, y, width, height }, holds = true for one without a
---rectangle that draws something, or that holds a node to see, cuts = true for one that cuts what is under it }, which the bounds are written from, and the draw that follows passes over the
---nodes out of the view by them, as the preview's do (DESIGN 12.4).
---@param view table x, y, zoom, width and height
---@param root onlr.Node
---@param chosen fun(node: onlr.Node): boolean
---@return onlr.Node[]
function treeview.boundsInView(view, root, chosen)
  local left, top, right, bottom = viewRect(view)
  local extents = setmetatable({}, { __mode = "k" })
  view.extents = extents
  local nodes, sentOf = {}, {}
  local function add(node)
    nodes[#nodes + 1], sentOf[node] = node, true
  end
  local ordered = treeview.ordered(root)
  for _, entry in ipairs(ordered) do
    local node = entry.node
    local extent = extentOf(node, view.running)
    extents[node] = extent
    local inside
    if not extent.rect then
      local x, y = extent.place[5], extent.place[6]
      inside = x >= left and x <= right and y >= top and y <= bottom
    else
      inside = extent.right >= left and extent.left <= right and extent.bottom >= top and extent.top <= bottom
    end
    if inside or chosen(node) then
      add(node)
    end
  end
  -- the nodes above them, out of the view, whose places a drag reads, and which say whether a node moves with its parent (13.3); last,
  -- as nothing of them is under the pointer
  for i = 1, #nodes do
    local above = nodes[i]._parent
    while above and not sentOf[above] do
      extents[above] = extents[above] or extentOf(above, view.running)
      add(above)
      above = above._parent
    end
  end
  -- which nodes hold one to see, wherever that one is: the walk up from each ends at a node that another marked already
  for _, entry in ipairs(ordered) do
    local extent = extents[entry.node]
    local above = (extent.rect or extent.holds) and entry.node._parent
    while above and extents[above] and not extents[above].holds do
      extents[above].holds = true
      above = above._parent
    end
  end
  return nodes
end

---A canvas of a view, with one pixel for each of the panel's, as the editor asks for its size in the panel's pixels. LÖVE makes one as
---dense as the game's window, which has several pixels for each unit on a scaled display with the manifest's highdpi (DESIGN 12.4).
---@param w integer
---@param h integer
---@return love.Canvas
function treeview.canvas(w, h)
  return love.graphics.newCanvas(w, h, { dpiscale = 1 })
end

-- A part of a colour, from 0 to 1, as a byte.
local function byte(value)
  return math.floor(math.min(math.max(value, 0), 1) * 255 + 0.5)
end

-- LÖVE's drawing state as a game starts with it. love.graphics.reset takes the default filter back too, which the manifest sets (DESIGN 3.2),
-- so what a component makes while it draws, such as a font or a canvas, is scaled as in the game.
local function fresh()
  local min, mag, anisotropy = love.graphics.getDefaultFilter()
  love.graphics.reset()
  love.graphics.setDefaultFilter(min, mag, anisotropy)
end

---The game's screen, as a frame tells it to the node view, which draws its frame (DESIGN 12.3, 13.3).
---@class onlr.GameScreen
---@field width number in the game's own pixels
---@field height number
---@field window { width: number, height: number } the window's size, which is another where a component scales the game into the window
---@field phone { x: number, y: number, scaleX: number, scaleY: number }? for a window that is a phone's screen: where its top left is among the
---game's pixels, and how many of those each of the phone's takes

---The game's screen, as it is now.
---@param on onlr.Phone? the phone that the game is on
---@return onlr.GameScreen
function treeview.screenOf(on)
  local width, height = onlr.getScreenSize()
  local windowWidth, windowHeight = window.size()
  local out = { width = width, height = height, window = { width = windowWidth, height = windowHeight } }
  local x, y, sx, sy = 0, 0, 1, 1
  local screen = onlr._getScreen()
  if screen and screen._place then
    x, y, sx, sy = screen:_place()
  elseif width ~= windowWidth or height ~= windowHeight then
    -- a component that does not say where the window shows the game, so nor is it known where the phone's edges are
    on = nil
  end
  if on and sx > 0 and sy > 0 then
    out.phone = { x = -x / sx, y = -y / sy, scaleX = 1 / sx, scaleY = 1 / sy }
  end
  return out
end

---Calls a function that draws, and gives whether it did, and what it gives: one that failed leaves LÖVE as it was before, and its error in
---place of that.
---@param draw function
---@return boolean ok, any result, any second
function treeview.guarded(draw, ...)
  local depth = love.graphics.getStackDepth()
  local ok, result, second = pcall(draw, ...)
  if not ok then
    while love.graphics.getStackDepth() > depth do
      love.graphics.pop()
    end
    love.graphics.setCanvas()
  end
  return ok, result, second
end

---The pixels of a canvas as a frame holds them, blue, green, red and alpha (DESIGN 12.4): into is a canvas that takes them, of the size that
---it is drawn at.
---@param canvas love.Canvas
---@param into love.Canvas
---@param scale number? 1 when it is left out
---@return love.ImageData pixels the caller releases them
function treeview.swapped(canvas, into, scale)
  swap = swap or swapShader()
  love.graphics.push("all")
  love.graphics.reset()
  love.graphics.setCanvas(into)
  love.graphics.clear(0, 0, 0, 0)
  love.graphics.setBlendMode("replace", "premultiplied")
  love.graphics.setShader(swap)
  love.graphics.draw(canvas, 0, 0, 0, scale or 1)
  love.graphics.pop()
  return into:newImageData()
end

---Draws a tree into a view's canvas, from the view's place and zoom, each node by its drawEditor, or its group by drawTreeEditor
---(DESIGN 6.5), then every node's drawMarks above them all. The view's overlays, which the
---node view's Overlays bar turns (DESIGN 13.3), leave out the marks when marks is false, and the groups when shaders is false, whose
---nodes then draw as if there were no group. All of LÖVE's drawing state is saved before and restored after, so a
---running game's own state stays as it set it.
---A view that sets running shows the running game: a component without drawEditor draws by its draw there, and what the game set once, such
---as a font, holds for the nodes, as in the game's own frames (DESIGN 12.6).
---@param view table x, y, zoom, width, height, overlays and running; it keeps its canvases
---@param root onlr.Node?
---A view that sets keepOrder keeps the order of drawing in view.orders, and draws from it until the view drops it (view.orders = nil),
---which the preview does when the order may have changed: so a pan of a view of thousands of nodes does not sort them again.
---A view that sets extents, a table with weak keys, draws only the nodes whose bounds are in the view, and keeps each node's rectangle
---in the world in it, which the view drops when the node's place or bounds may change, and those of the nodes under it (DESIGN 12.4).
---Chosen nodes, nodes with no bounds, the nodes that a group's drawTreeEditor draws and every node's marks always draw.
---A view that sets game is a picture of the game's screen: over the game's background, through the engine's cameras, and into a canvas
---FINER times as large on each side (DESIGN 12.3).
---@param hidden (fun(node: onlr.Node): boolean)? a node that the user hid, which draws nothing, nor the nodes under it; nil for none
---@param chosen fun(node: onlr.Node): boolean
---@return boolean failed a component failed, for the first time
function treeview.render(view, root, hidden, chosen)
  local w, h = view.width, view.height
  local finer = view.game and FINER or 1
  if not view.canvas or view.canvas:getWidth() ~= w * finer or view.canvas:getHeight() ~= h * finer then
    view.canvas = treeview.canvas(w * finer, h * finer)
    if view.game then
      -- whatever the game's default filter is, each pixel sent is the middle of those drawn
      view.canvas:setFilter("linear", "linear")
    end
  end
  -- the colour behind the project's nodes, which the editor fills the screen's frame with (DESIGN 13.3)
  local red, green, blue = love.graphics.getBackgroundColor()
  view.background = ("#%02x%02x%02x"):format(byte(red), byte(green), byte(blue))

  -- the view's canvas and place; with a stencil, as the window and every group's canvas have one, which a draw may use
  local function place()
    love.graphics.setCanvas({ view.canvas, stencil = true })
    love.graphics.origin()
    love.graphics.scale(view.zoom * finer)
    love.graphics.translate(-view.x, -view.y)
  end
  local outer = love.graphics.getStackDepth()
  love.graphics.push("all")
  if view.running then
    -- what cuts the drawing goes by the window's pixels, not the view's
    love.graphics.setScissor()
    love.graphics.setStencilTest()
  else
    fresh()
  end
  place()
  if view.game then
    love.graphics.clear(red, green, blue, 1)
  else
    love.graphics.clear(0, 0, 0, 0)
  end
  local failed = false
  stamp = stamp - 1
  -- the world's rectangle that the view shows, and its margin
  local extents = view.extents
  local left, top, right, bottom = viewRect(view)
  local overlays = view.overlays or {}
  local marked = {} -- the nodes whose marks draw above every node, in the order of drawing
  local arranged ---@type table<onlr.Node, boolean>? the nodes of which a drawEditor moved others
  local ghosting = false -- while the ghost draws, whose nodes show no marks
  local grouped = 0 -- how many groups' drawTreeEditor draw the nodes now, which then draw whether they are in the view or not
  local drawList
  -- the order of drawing of the tree, and of each group's own nodes, kept by a view that keeps it
  local orders = view.keepOrder and (view.orders or { inside = {} }) or nil
  view.orders = orders
  local groups = view.game and "game" or true
  local function orderedOf(node, inside)
    if not orders then
      return treeview.ordered(node, groups, inside)
    elseif inside then
      orders.inside[node] = orders.inside[node] or treeview.ordered(node, groups, true)
      return orders.inside[node]
    end
    orders.top = orders.top or treeview.ordered(node, groups)
    return orders.top
  end
  -- Draws a node's components, or its group through the group's functions, which draw the group's nodes in their order. A node
  -- out of the view draws only its marks.
  local function drawEntry(entry, out)
    local node = entry.node
    local isHidden = false
    if hidden then
      local above = node
      while above and not isHidden do
        isHidden = hidden(above)
        above = above._parent
      end
    end
    if not entry.active or isHidden then
      return
    end
    local group = entry.group
    if group and overlays.shaders == false then
      -- what cuts its nodes is no shader
      group = cutsTree(node) and group or nil
      if not group then
        drawList(orderedOf(node, true))
        return
      end
    end
    if group then
      -- All of LÖVE's drawing state is saved before drawTreeEditor and restored after, as for drawEditor (DESIGN 6.5).
      local depth = love.graphics.getStackDepth()
      love.graphics.push("all")
      -- a group may draw its nodes elsewhere, or many times, so they all draw; each function draws the next one inside it
      local fn = function()
        grouped = grouped + 1
        drawList(orderedOf(node, true))
        grouped = grouped - 1
      end
      for i = #group, 1, -1 do
        local inner, own = fn, group[i]
        fn = function()
          own.draws(own.component, inner)
        end
      end
      local ok, err = pcall(fn)
      while love.graphics.getStackDepth() > depth do
        love.graphics.pop()
      end
      if not ok and treeview.mark(node, tostring(err)) then
        failed = true
      end
      return
    end
    local transform, isChosen = nil, false
    for _, r in ipairs(node._records) do
      local c = r.component
      if r.enabled and c.drawMarks and overlays.marks ~= false and not ghosting then
        marked[#marked + 1] = node
      end
      local drawer = not out and drawerOf(r, view.running)
      if drawer then
        -- All of LÖVE's drawing state is saved before each drawEditor or draw and restored after (DESIGN 6.5).
        local depth = love.graphics.getStackDepth()
        love.graphics.push("all")
        if not transform then
          transform, isChosen = node:_drawTransform(stamp), chosen(node)
        end
        love.graphics.applyTransform(transform)
        local ok, err = pcall(drawer, c, isChosen)
        while love.graphics.getStackDepth() > depth do
          love.graphics.pop()
        end
        if not ok and treeview.mark(node, tostring(err)) then
          failed = true
        elseif ok and err == true then
          -- it moved nodes under its own, as a layout does (DESIGN 6.5)
          arranged = arranged or {}
          arranged[node] = true
        end
      end
    end
  end
  -- Draws a list of entries, but not the nodes out of the view, by where they draw, which the view keeps (DESIGN 12.4): so a view of a
  -- part of a large level asks little of the rest. A group, which stands for the nodes under it, always draws.
  function drawList(list)
    local culls = extents and grouped == 0 and not ghosting
    for _, entry in ipairs(list) do
      local out = false
      if culls and entry.active and not entry.group then
        local node = entry.node
        local extent = extents[node]
        if not extent then
          extent = extentOf(node)
          extents[node] = extent
        end
        out = not extent.always and (extent.right < left or extent.left > right or extent.bottom < top or extent.top > bottom)
          and not chosen(node)
      end
      if not out then
        drawEntry(entry, false)
      elseif extents[entry.node].marks then
        drawEntry(entry, true)
      end
    end
  end
  drawList(root and orderedOf(root, false) or {})
  -- the ghost of files dragged over the node view, as their drop adds them under the first node: drawn whole on a canvas of its own, then
  -- half seen over the nodes, so its own parts do not show through each other (DESIGN 13.3)
  if view.ghost and root then
    if not view.ghostCanvas or view.ghostCanvas:getWidth() ~= w or view.ghostCanvas:getHeight() ~= h then
      view.ghostCanvas = treeview.canvas(w, h)
    end
    love.graphics.push("all")
    love.graphics.setCanvas({ view.ghostCanvas, stencil = true })
    love.graphics.clear(0, 0, 0, 0)
    love.graphics.applyTransform(root:_drawTransform())
    ghosting = true
    drawList(treeview.ordered(view.ghost, true))
    ghosting = false
    love.graphics.pop()
    love.graphics.push("all")
    love.graphics.origin()
    love.graphics.setBlendMode("alpha", "premultiplied")
    love.graphics.setColor(0.5, 0.5, 0.5, 0.5)
    love.graphics.draw(view.ghostCanvas)
    love.graphics.pop()
  end
  -- each node's marks, as a camera's frame, above every node and outside every group, so no shader shades them (DESIGN 6.5), and with
  -- LÖVE's own font and line, whatever the running game set; cut where a node above cuts the node
  fresh()
  place()
  local done, cuts = {}, {}
  for _, node in ipairs(marked) do
    if not done[node] then
      done[node] = true
      local cut = cutOf(node, cuts)
      for _, r in ipairs(node._records) do
        local c = r.component
        if r.enabled and c.drawMarks then
          local depth = love.graphics.getStackDepth()
          love.graphics.push("all")
          if cut then
            local zoom = view.zoom * finer
            local x, y = math.floor((cut[1] - view.x) * zoom), math.floor((cut[2] - view.y) * zoom)
            love.graphics.setScissor(x, y, math.max(0, math.ceil((cut[3] - view.x) * zoom) - x), math.max(0, math.ceil((cut[4] - view.y) * zoom) - y))
          end
          love.graphics.applyTransform(node:_drawTransform())
          local ok, err = pcall(c.drawMarks, c, chosen(node))
          while love.graphics.getStackDepth() > depth do
            love.graphics.pop()
          end
          if not ok and treeview.mark(node, tostring(err)) then
            failed = true
          end
        end
      end
    end
  end

  view.arranged = arranged
  if arranged then
    -- a layout that what it holds fits into no more, or again, draws as a group, or as none (DESIGN 5)
    view.orders = nil
  end
  while love.graphics.getStackDepth() > outer do
    love.graphics.pop()
  end
  return failed
end

---Draws a tree as treeview.render does, and gives its pixels for a frame.
---@param view table
---@param root onlr.Node?
---@param hidden (fun(node: onlr.Node): boolean)?
---@param chosen fun(node: onlr.Node): boolean
---@return love.ImageData? pixels nil for a view of no size; the caller sends them, through memory or the link, and releases them (DESIGN 12.4)
---@return boolean failed
function treeview.draw(view, root, hidden, chosen)
  local w, h = view.width, view.height
  if w < 1 or h < 1 then
    return nil, false
  end
  local failed = treeview.render(view, root, hidden, chosen)
  if not view.swapped or view.swapped:getWidth() ~= w or view.swapped:getHeight() ~= h then
    view.swapped = treeview.canvas(w, h)
  end
  return treeview.swapped(view.canvas, view.swapped, view.game and 1 / FINER or 1), failed
end

return treeview
