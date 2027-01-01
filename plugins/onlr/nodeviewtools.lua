-- The node view's tools, gizmo, snapping, transform drags and tile painting (DESIGN 13.3, 13.10).
-- Holds the geometry and editing math shared by the node view's drawing, pointer input and panel; the Shape tool is shapetool.lua's.

local project = require("project")
local runners = require("runners")
local tile = require("tile")
local changes = require("runningchanges")
local viewicons = require("nodeviewicons")
local anchors = require("anchors")
local edits = require("projectedits")
local lineup = require("lineup")

local tools = {}

-- How long the Shape tool waits for a double click's second press before an empty click clears the choice: SDL's double click
-- time, half a second (OpenECS DESIGN 8).
tools.DOUBLE_CLICK = 0.5

-- The move tool's arrows: their length on the screen, and their colours (similar to Unity).
tools.HANDLE = 60
-- the axes are red and green in every theme (similar to Unity), so x and y read the same everywhere
tools.AXIS_X, tools.AXIS_Y = "#e06c75", "#98c379"
-- The square between the arrows: where it starts from the node's place, and its size.
tools.SQUARE, tools.SQUARE_SIZE = 10, 18
-- half a Shape handle's size, in the panel
tools.POINT = 5
tools.IDENTITY = { 1, 0, 0, 1, 0, 0 }

-- Whether a drag snaps: the project's Snap, which Ctrl held in the drag flips (similar to Unity) (DESIGN 13.3).
function tools.snapping(flip)
  local on = project.setting("snap") == true
  if flip then
    return not on
  end
  return on
end

-- The grid's cell along an axis, "x" or "y": its size times that axis's multiplier (DESIGN 13.3).
function tools.cell(axis)
  local size = (project.setting("grid") or 32) * (project.setting(axis == "y" and "gridY" or "gridX") or 1)
  return size > 0 and size or 32
end

-- Snaps a value along an axis, "x" when left out, to the grid's cell while the drag snaps.
function tools.snap(value, flip, axis)
  if tools.snapping(flip) then
    local size = tools.cell(axis)
    return math.floor(value / size + 0.5) * size
  end
  return value
end

-- A value on the nearest step, which is never 0, so a scale that snaps never flattens its node.
local function onStep(value, step)
  local snapped = math.floor(value / step + 0.5) * step
  if snapped == 0 then
    return value < 0 and -step or step
  end
  return snapped
end

---A place without the digits that a sum of fractions adds.
---@param value number
---@return number
function tools.round(value)
  return math.floor(value * 1000 + 0.5) / 1000
end

function tools.nodeToWorld(node, x, y)
  local p = node.place
  return p[1] * x + p[3] * y + p[5], p[2] * x + p[4] * y + p[6]
end

function tools.worldToNode(place, x, y)
  local a, b, c, d = place[1], place[2], place[3], place[4]
  local det = a * d - b * c
  if det == 0 then
    return 0, 0
  end
  x, y = x - place[5], y - place[6]
  return (d * x - c * y) / det, (a * y - b * x) / det
end

-- The middle of a node's bounds in the world, or its place for a node without bounds.
local function boundsMiddle(node)
  local r = node.rect
  if r then
    return tools.nodeToWorld(node, r[1] + r[3] / 2, r[2] + r[4] / 2)
  end
  return node.place[5], node.place[6]
end

-- What the view has of a node that the tools change, or nil: an instance whose base does not load stays as it is (DESIGN 13.6).
---@param self onlr.editor.View
---@param path string
---@return table?
function tools.placedOf(self, path)
  local node = not self.live and self.file and project.tree(self.file).index[path] or nil
  return not (node and node.broken) and self.byPath[path] or nil
end

---A node of the view: its file's, or what the running game sent of it, which comes for the chosen ones alone; nil for none, and for an
---instance whose base does not load, which the tools leave as it is (DESIGN 13.6).
---@param self onlr.editor.View
---@param path string
---@return table?
function tools.nodeOf(self, path)
  if not self.live then
    local node = project.tree(self.file).index[path]
    return node and not node.broken and node or nil
  end
  for _, node in ipairs(runners.running.values or {}) do
    if tostring(node.n) == path then
      return node
    end
  end
end

-- The rectangle in the world that holds every chosen node, their bounds' corners or their places, as left, top, right and bottom; nothing
-- when none is chosen.
---@param self onlr.editor.View
---@return number? left, number? top, number? right, number? bottom
function tools.selectionRect(self)
  local x1, y1, x2, y2
  for _, path in ipairs(self.chosen) do
    local node = tools.placedOf(self, path)
    if node then
      local l, t, r, b = lineup.around(node)
      x1, y1, x2, y2 = math.min(x1 or l, l), math.min(y1 or t, t), math.max(x2 or r, r), math.max(y2 or b, b)
    end
  end
  return x1, y1, x2, y2
end

-- The middle of the rectangle in the world that holds every chosen node.
---@param self onlr.editor.View
function tools.selectionMiddle(self)
  local x1, y1, x2, y2 = tools.selectionRect(self)
  if x1 then
    return (x1 + x2) / 2, (y1 + y2) / 2
  end
end

-- What the chosen nodes are, and their places, turns and scales in the node file, to tell whether anything changed them since a
-- turn. It reads the file, which a change writes at once, not the places that the preview sends back a frame later.
---@param self onlr.editor.View
function tools.placesKey(self)
  local index = self.live and self.byPath or project.file(self.file) and project.tree(self.file).index or {}
  local parts = {}
  for _, path in ipairs(self.chosen) do
    local n = index[path] or {}
    parts[#parts + 1] = ("%s %s %s %s %s %s"):format(path, n.posX, n.posY, n.rot, n.sclX, n.sclY)
  end
  return table.concat(parts, "\n")
end

-- The pivot that the chosen nodes turn and scale around, a setting of the project (DESIGN 13.3): each node's own place,
-- the middle of each node's bounds, or the middle of the whole choice.
function tools.pivotMode()
  local pivot = project.setting("pivot")
  return (pivot == "own" or pivot == "selection") and pivot or "bounds"
end

-- The one gizmo of the chosen nodes: its place in the world, and the node that leads, the one chosen last. It is at the lead's
-- place, the middle of the lead's bounds, or the middle of the choice, by the pivot.
---@param self onlr.editor.View
function tools.gizmo(self)
  local lead
  for i = #self.chosen, 1, -1 do
    lead = lead or tools.placedOf(self, self.chosen[i])
  end
  if not lead then
    return nil
  end
  local mode = tools.pivotMode()
  if mode == "own" then
    return lead.place[5], lead.place[6], lead
  elseif mode == "bounds" then
    local x, y = boundsMiddle(lead)
    return x, y, lead
  end
  -- A turn or a scale goes around the point it started from, and the gizmo stays there, though the box around the turned bounds
  -- changes; after it, the point is kept while the chosen nodes are where it left them, so a second turn goes around the same one.
  local d = self.drag
  if d and d.kind == "tool" and d.tool ~= "move" then
    return d.centerX, d.centerY, lead
  end
  local kept = self.keptPivot
  if kept and kept.key == self:placesKey() then
    return kept.x, kept.y, lead
  end
  self.keptPivot = nil
  local x, y = self:selectionMiddle()
  return x, y, lead
end

-- The directions of a node's own x and y in the world, of length 1, which the scale tool's grips follow (DESIGN 13.3); the world's
-- for an axis that a scale of 0 flattens.
function tools.ownAxes(node)
  local p = node.place
  local xl, yl = math.sqrt(p[1] ^ 2 + p[2] ^ 2), math.sqrt(p[3] ^ 2 + p[4] ^ 2)
  local ux, uy = 1, 0
  local vx, vy = 0, 1
  if xl > 1e-9 then
    ux, uy = p[1] / xl, p[2] / xl
  end
  if yl > 1e-9 then
    vx, vy = p[3] / yl, p[4] / yl
  end
  return ux, uy, vx, vy
end

-- The scale tool's grip on an axis: whether a point of the panel is on the line from the gizmo along the direction, or on its box.
local function onGrip(x, y, dx, dy, sx, sy)
  local along = (sx - x) * dx + (sy - y) * dy
  local across = math.abs((sx - x) * -dy + (sy - y) * dx)
  return along >= 14 and along <= tools.HANDLE + 6 and across <= 6
end

-- The nodes under a point of the view, as a click takes them: those by whose icons it is, which show above every node (DESIGN 13.3), then
-- the one that draws last first.
---@param self onlr.editor.View
function tools.hits(self, sx, sy)
  local wx, wy = self:toWorld(sx, sy)
  local found, markers = viewicons.iconsAt(self, sx, sy), viewicons.markers(self)
  for i = #self.nodes, 1, -1 do
    local node = self.nodes[i]
    local hit
    if self:isMarked("hidden", node.path) or self:isMarked("locked", node.path) then
      hit = false
    elseif node.rect then
      local x, y = tools.worldToNode(node.place, wx, wy)
      hit = x >= node.rect[1] and y >= node.rect[2] and x <= node.rect[1] + node.rect[3] and y <= node.rect[2] + node.rect[4]
    else
      -- a node that holds seen ones shows as a square at its place
      local marker = markers.of[node.path]
      hit = marker ~= nil and not marker.icon and viewicons.isAt(self, marker, sx, sy)
    end
    if hit and not self:isCut(node, wx, wy) then
      found[#found + 1] = node.path
    end
  end
  return found
end

-- The gizmo's handle under a point of the panel (DESIGN 13.3): the leading node's path and the axis, "x" or "y" for an arrow of the
-- move tool and the scale tool's grips, and "both" for the square between the arrows, the turn tool's ring or the scale tool's square; or nil.
---@param self onlr.editor.View
function tools.handleAt(self, sx, sy)
  local gx, gy, lead = self:gizmo()
  if not gx or not lead then
    return nil
  end
  local x, y = self:toScreen(gx, gy)
  local tool = project.tool()
  if tool == "move" then
    if sx >= x + tools.SQUARE and sx <= x + tools.SQUARE + tools.SQUARE_SIZE
      and sy >= y + tools.SQUARE and sy <= y + tools.SQUARE + tools.SQUARE_SIZE then
      return lead.path, "both"
    elseif math.abs(sy - y) <= 6 and sx >= x + 8 and sx <= x + tools.HANDLE + 4 then
      return lead.path, "x"
    elseif math.abs(sx - x) <= 6 and sy >= y + 8 and sy <= y + tools.HANDLE + 4 then
      return lead.path, "y"
    end
  elseif tool == "scale" then
    local ux, uy, vx, vy = tools.ownAxes(lead)
    if math.abs(sx - x) <= 12 and math.abs(sy - y) <= 12 then
      return lead.path, "both"
    elseif onGrip(x, y, ux, uy, sx, sy) then
      return lead.path, "x"
    elseif onGrip(x, y, vx, vy, sx, sy) then
      return lead.path, "y"
    end
  elseif tool == "turn" and math.abs(sx - x) <= 16 and math.abs(sy - y) <= 16 then
    return lead.path, "both"
  end
end

-- Dragging the chosen nodes with the tool

---What a view has of the node above one; nil for the top one.
---@param self onlr.editor.View
---@param placed table what the view has of the node
---@return table?
function tools.above(self, placed)
  return placed.parent and self.byPath[placed.parent]
end

---The node that puts a node of the view's file where it stands, as a row does, so that a drag does not say where it goes (DESIGN 6.5); nil for
---any other, and in the running game, which does not tell.
---@param self onlr.editor.View
---@param path string
---@return onlr.editor.Node?
function tools.arrangerOf(self, path)
  local node = not self.live and project.tree(self.file).index[path] or nil
  return node and node.parent and edits.holds(node.parent) and not anchors.sidesOf(node) and node.parent or nil
end

-- What a move of the chosen nodes lines up (DESIGN 13.3): nothing for one that is arranged, and not along a side that an anchor stretches,
-- whose drag changes the margin.
---@param self onlr.editor.View
---@return onlr.editor.LineUp?
local function lineUpOf(self, nodes)
  local paths = {}
  for i, n in ipairs(nodes) do
    if tools.arrangerOf(self, n.path) then
      return nil
    end
    paths[i] = n.path
  end
  local of = lineup.start(self, paths)
  for _, n in ipairs(of and nodes or {}) do
    ---@cast of -?
    of.x = (not n.sides or n.sides[1] ~= "stretch") and of.x or nil
    of.y = (not n.sides or n.sides[2] ~= "stretch") and of.y or nil
  end
  return of
end

---@param self onlr.editor.View
---@param axis "x"|"y"|"both"|nil the handle that is dragged; nil for a node
function tools.startToolDrag(self, sx, sy, axis)
  -- in the running game, the places that the game sent with the bounds; in a node file, the file's own
  local index = self.live and self.byPath or project.tree(self.file).index
  local nodes = {}
  for _, path in ipairs(self.chosen) do
    local node, placed = index[path], tools.placedOf(self, path)
    -- A node whose parent is dragged too moves with it.
    local carried, parent = false, placed and tools.above(self, placed)
    local above = parent
    while above do
      carried = carried or self:isChosen(above.path)
      above = tools.above(self, above)
    end
    if node and placed and not carried then
      nodes[#nodes + 1] = {
        sides = anchors.sidesOf(tools.nodeOf(self, path), self.live), box = anchors.boxOf(placed),
        path = path, n = self.live and tonumber(path) or nil, posX = node.posX, posY = node.posY, rot = node.rot, sclX = node.sclX, sclY = node.sclY,
        parentPlace = parent and parent.place or tools.IDENTITY, originX = placed.place[5], originY = placed.place[6],
      }
    end
  end
  if not nodes[1] then
    return
  end
  -- Each node turns and scales around its pivot, a setting of the project (DESIGN 13.3): its own place, the middle of its bounds, or
  -- the middle of the choice. The pointer's turn and distance are seen from the gizmo, so every node turns and scales by one amount.
  local mode = tools.pivotMode()
  local centerX, centerY = self:gizmo()
  for _, n in ipairs(nodes) do
    if mode == "own" then
      n.pivotX, n.pivotY = n.originX, n.originY
    elseif mode == "bounds" then
      n.pivotX, n.pivotY = boundsMiddle(self.byPath[n.path])
    else
      n.pivotX, n.pivotY = centerX, centerY
    end
  end
  local wx, wy = self:toWorld(sx, sy)
  local lead = select(3, self:gizmo())
  local ux, uy, vx, vy = 1, 0, 0, 1
  if lead then
    ux, uy, vx, vy = tools.ownAxes(lead)
  end
  -- the leading node, whose angle or scale lands on a step when the drag snaps; the others follow by the same amount
  local leading = nodes[1]
  for _, n in ipairs(nodes) do
    if lead and n.path == lead.path then
      leading = n
    end
  end
  self.drag = {
    kind = "tool", tool = project.tool() == "shape" and "move" or project.tool(), nodes = nodes, startX = wx, startY = wy, centerX = centerX, centerY = centerY, fields = {},
    axes = { x = { ux, uy }, y = { vx, vy } }, lead = leading, axis = axis,
  }
  local of = self.drag.tool == "move" and lineUpOf(self, nodes) or nil
  self.drag.lineUp, self.drag.freeX, self.drag.freeY = of, of and of.x, of and of.y
end

-- The lines of what the moved nodes are in line with where their fields put them (DESIGN 13.3); none when the grid moved them apart.
---@param self onlr.editor.View
---@param d table the drag
---@return number[][]?
local function linesOf(self, d)
  local x, y
  for _, n in ipairs(d.nodes) do
    local p, dx, dy = n.parentPlace, d.fields[n.path].posX - n.posX, d.fields[n.path].posY - n.posY
    local wx, wy = p[1] * dx + p[3] * dy, p[2] * dx + p[4] * dy
    if x and (math.abs(wx - x) > 0.01 or math.abs(wy - y) > 0.01) then
      return nil
    end
    x, y = x or wx, y or wy
  end
  local box = d.lineUp.box
  return lineup.lines(self, d.lineUp, box[1] + x, box[2] + y, box[3] + x, box[4] + y)
end

---@param self onlr.editor.View
function tools.toolDrag(self, sx, sy, ctrl, shift)
  local d = self.drag --[[@as table]]
  local wx, wy = self:toWorld(sx, sy)
  -- Shift keeps a move to the world's axis that the pointer went farther along (similar to Unity and Godot), with the middle square or a
  -- node too; the axis stays while Shift is held (similar to Blender), and a new press of Shift chooses again (DESIGN 13.3)
  local free = d.tool == "move" and (d.axis == nil or d.axis == "both")
  if not (shift and free) then
    d.shiftAxis = nil
  elseif not d.shiftAxis and (wx ~= d.startX or wy ~= d.startY) then
    d.shiftAxis = math.abs(wx - d.startX) >= math.abs(wy - d.startY) and "x" or "y"
  end
  local axis = d.shiftAxis or d.axis
  local cx, cy = d.centerX, d.centerY
  local angle = math.atan2(wy - cy, wx - cx) - math.atan2(d.startY - cy, d.startX - cx)
  local from = math.sqrt((d.startX - cx) ^ 2 + (d.startY - cy) ^ 2)
  local factor = from > 0 and math.sqrt((wx - cx) ^ 2 + (wy - cy) ^ 2) / from or 1
  -- a grip scales along the leading node's axis alone, by how far the pointer goes along it from the gizmo
  local u = (d.axis == "x" or d.axis == "y") and d.axes[d.axis]
  if u then
    local along = (d.startX - cx) * u[1] + (d.startY - cy) * u[2]
    factor = math.abs(along) > 1e-9 and ((wx - cx) * u[1] + (wy - cy) * u[2]) / along or 1
  end
  -- Snapping puts the leading node's angle, or its scale, on a step, and the others turn or scale by the same amount (DESIGN 13.3).
  local lead = d.lead
  if lead and tools.snapping(ctrl) then
    if d.tool == "turn" then
      local step = math.rad(project.setting("turnStep") or 15)
      if step > 0 then
        angle = math.floor((lead.rot + angle) / step + 0.5) * step - lead.rot
      end
    elseif d.tool == "scale" then
      local step = project.setting("scaleStep") or 0.1
      local scale = d.axis == "y" and lead.sclY or lead.sclX
      if step > 0 and scale ~= 0 then
        factor = onStep(scale * factor, step) / scale
      end
    end
  end
  -- how far a move goes in the world: with the pointer, and onto what is near in line while it does not snap to the grid (DESIGN 13.3)
  local overX, overY = axis ~= "y" and wx - d.startX or 0, axis ~= "x" and wy - d.startY or 0
  local of, pulled = d.lineUp, false
  if of then
    -- Shift can keep the move to one axis, and let it go again, while it goes on
    of.x, of.y = axis ~= "y" and d.freeX or nil, axis ~= "x" and d.freeY or nil
  end
  if of and not tools.snapping(ctrl) then
    local box = of.box
    local x, y = lineup.pull(self, of, box[1] + overX, box[2] + overY, box[3] + overX, box[4] + overY)
    overX, overY, pulled = overX + x, overY + y, x ~= 0 or y ~= 0
  end
  for _, n in ipairs(d.nodes) do
    local fields = {}
    local p = n.parentPlace
    local linear = { p[1], p[2], p[3], p[4], 0, 0 }
    -- Where the node's place goes in the world, from the pivot that it turns and scales around.
    local offX, offY = n.originX - n.pivotX, n.originY - n.pivotY
    local toX, toY
    if d.tool == "move" then
      toX, toY = overX, overY
    elseif d.tool == "turn" then
      local cos, sin = math.cos(angle), math.sin(angle)
      toX, toY = offX * cos - offY * sin - offX, offX * sin + offY * cos - offY
      fields.rot = n.rot + angle
    elseif u then
      -- each node scales its own x or y by the grip's amount
      local along = offX * u[1] + offY * u[2]
      toX, toY = (factor - 1) * along * u[1], (factor - 1) * along * u[2]
      fields.sclX = d.axis == "x" and n.sclX * factor or n.sclX
      fields.sclY = d.axis == "y" and n.sclY * factor or n.sclY
    else
      toX, toY = offX * factor - offX, offY * factor - offY
      fields.sclX, fields.sclY = n.sclX * factor, n.sclY * factor
    end
    -- The move in the world, as the node's parent sees it.
    local moveX, moveY = tools.worldToNode(linear, toX, toY)
    if d.tool == "move" and axis then
      -- with a handle, or Shift, only what moves snaps, so a node moved along one axis keeps its place on the other
      fields.posX = moveX ~= 0 and tools.snap(n.posX + moveX, ctrl, "x") or n.posX
      fields.posY = moveY ~= 0 and tools.snap(n.posY + moveY, ctrl, "y") or n.posY
    elseif d.tool == "move" then
      fields.posX, fields.posY = tools.snap(n.posX + moveX, ctrl, "x"), tools.snap(n.posY + moveY, ctrl, "y")
    elseif offX ~= 0 or offY ~= 0 then
      fields.posX, fields.posY = n.posX + moveX, n.posY + moveY
    end
    if d.tool ~= "move" then
      anchors.hold(n, fields)
    elseif pulled then
      fields.posX = fields.posX ~= n.posX and tools.round(fields.posX) or n.posX
      fields.posY = fields.posY ~= n.posY and tools.round(fields.posY) or n.posY
    end
    d.fields[n.path] = fields
    if self.live then
      changes.set("view", n, { fields = fields }, true)
    else
      runners.change(self.file, n.path, fields)
    end
  end
  d.lines = of and linesOf(self, d) or nil
end

-- Painting tiles (DESIGN 13.10)

-- Whether a view paints tiles: the Tile workspace's view, while a tile tool is chosen. The Node and Script workspaces' views never
-- paint; there a tile tool chooses as the move tool does, and E, R and F are the turn and scale tools and Frame.
function tools.paints(view)
  return tile.tool() ~= nil and view ~= nil and view.pickerKind == "tile"
end

-- The grids that the tile tools paint in this view, each with its node's bounds and tileset, or nil: while it paints, every chosen node
-- of the view's file with onlr.grid whose tileset loads (DESIGN 13.10).
---@param self onlr.editor.View
---@return { grid: onlr.editor.Grid, placed: table, ts: onlr.editor.Tileset }[]?
function tools.tileTargets(self)
  if not tools.paints(self) or not self.file or self.live then
    return nil
  end
  local targets = {}
  for _, grid in ipairs(tile.chosenGrids()) do
    if grid.file == self.file then
      local placed = self.byPath[grid.path]
      local ts = placed and tile.tileset(grid.tileset)
      if ts then
        targets[#targets + 1] = { grid = grid, placed = placed, ts = ts }
      end
    end
  end
  return #targets > 0 and targets or nil
end

-- The cell of a grid under a point of the view, its column and row from 1, inside the grid or not.
---@param self onlr.editor.View
function tools.cellAt(self, placed, ts, sx, sy)
  local lx, ly = tools.worldToNode(placed.place, self:toWorld(sx, sy))
  return math.floor(lx / ts.tileWidth) + 1, math.floor(ly / ts.tileHeight) + 1
end

-- The rectangle of cells from one cell to another, its top left and its size.
function tools.span(a, b)
  local c0, r0 = math.min(a[1], b[1]), math.min(a[2], b[2])
  return c0, r0, math.abs(a[1] - b[1]) + 1, math.abs(a[2] - b[2]) + 1
end

-- The cell of each target grid under a point of the view, keyed by node path.
local function cellsFor(self, targets, x, y)
  local at = {}
  for _, target in ipairs(targets) do
    local c, r = self:cellAt(target.placed, target.ts, x, y)
    at[target.grid.path] = { c, r }
  end
  return at
end

-- Picks one target grid for the Pick tool: the topmost drawn target with a non-empty tile under the pointer, else the topmost whose bounds
-- contain the cell, else the first target.
local function pickTarget(self, targets, at)
  local bestFilled, bestFilledIdx = nil, -1
  local bestInside, bestInsideIdx = nil, -1
  for _, target in ipairs(targets) do
    local path = target.grid.path
    local cell = at[path]
    local word = cell and tile.cellAt(target.grid, cell[1], cell[2])
    local idx = self.indexOf[path] or 0
    if word and word ~= "0" and idx > bestFilledIdx then
      bestFilled, bestFilledIdx = target, idx
    elseif word and idx > bestInsideIdx then
      bestInside, bestInsideIdx = target, idx
    end
  end
  return bestFilled or bestInside or targets[1]
end

-- What a tool does at each target's cell while its stroke goes on: Brush puts the stamp with its top left there, and Erase takes the tile,
-- across all chosen grids whose hovered cell moved since prev (DESIGN 13.10).
---@param self onlr.editor.View
function tools.tileAct(self, targets, at, prev)
  local t = tile.tool()
  local stamp = tile.stamp()
  if t ~= "erase" and (t ~= "brush" or not stamp) then
    return
  end
  local edits = {}
  for _, target in ipairs(targets) do
    local path = target.grid.path
    local cell = at[path]
    local old = prev and prev[path]
    if cell and (not old or old[1] ~= cell[1] or old[2] ~= cell[2]) then
      if t == "brush" then
        edits[#edits + 1] = { target.grid, tile.stampCells(stamp, cell[1], cell[2]) }
      else
        edits[#edits + 1] = { target.grid, { { cell[1], cell[2], "0" } } }
      end
    end
  end
  if #edits > 0 then
    tile.paintMany(edits, t == "brush" and "Paint tiles" or "Erase tiles", true)
  end
end

-- The tile tools' pointer: a stroke of the Brush or Erase, a click of Fill, a drag of Rectangle or Pick, and Pick with a right drag at
-- every tool, acting across all chosen grids at once. The middle button and Alt still move the view, and a click with no grid chosen
-- chooses as the move tool does (DESIGN 13.10).
---@param self onlr.editor.View
---@return boolean handled
function tools.tilePointer(self, event, x, y)
  local targets = self:tileTargets()
  if not targets then
    return false
  end
  local d = self.tileDrag
  if event.type == "pointerDown" and (event.button == 1 and not event.alt or event.button == 3) then
    tile.newStroke()
    local t = event.button == 3 and "pick" or tile.tool()
    local at = cellsFor(self, targets, x, y)
    if t == "fill" then
      local stamp = tile.stamp()
      local edits = {}
      for _, target in ipairs(targets) do
        local cell = at[target.grid.path]
        edits[#edits + 1] = { target.grid, tile.fillCells(target.grid, cell[1], cell[2], stamp) }
      end
      tile.paintMany(edits, "Fill tiles", false)
      self.tileDrag = nil
    elseif t == "pick" then
      local chosen = pickTarget(self, targets, at)
      local cell = at[chosen.grid.path]
      self.tileDrag = { tool = "pick", target = chosen.grid.path, from = { cell[1], cell[2] }, to = { cell[1], cell[2] } }
    elseif t == "rectangle" then
      self.tileDrag = { tool = "rectangle", from = at, to = at }
    elseif t == "brush" or t == "erase" then
      self.tileDrag = { tool = t, to = at }
      self:tileAct(targets, at, nil)
    end
  elseif event.type == "pointerMove" then
    -- the hovered cells show at every move, and a move that is not a tile's stroke, such as the middle button's pan, goes on to the view
    self.hoverPos = { x, y }
    if not d then
      self.panel:redraw()
      return false
    end
    if d.tool == "pick" then
      for _, target in ipairs(targets) do
        if target.grid.path == d.target then
          local c, r = self:cellAt(target.placed, target.ts, x, y)
          d.to = { c, r }
          break
        end
      end
    elseif d.tool == "rectangle" then
      d.to = cellsFor(self, targets, x, y)
    elseif d.tool == "brush" or d.tool == "erase" then
      local at = cellsFor(self, targets, x, y)
      self:tileAct(targets, at, d.to)
      d.to = at
    end
  elseif event.type == "pointerUp" and d then
    self.tileDrag = nil
    if d.tool == "rectangle" then
      local stamp = tile.stamp()
      if stamp then
        local edits = {}
        for _, target in ipairs(targets) do
          local from, to = d.from[target.grid.path], d.to[target.grid.path]
          if from and to then
            local c0, r0, w, h = tools.span(from, to)
            edits[#edits + 1] = { target.grid, tile.stampCells(stamp, c0, r0, w, h) }
          end
        end
        tile.paintMany(edits, "Fill a rectangle", false)
      end
    elseif d.tool == "pick" then
      local chosen = targets[1]
      for _, target in ipairs(targets) do
        if target.grid.path == d.target then
          chosen = target
          break
        end
      end
      local c0, r0, w, h = tools.span(d.from, d.to)
      tile.setStamp(tile.pickStamp(chosen.grid, c0, r0, w, h))
    end
  else
    return false
  end
  self.panel:redraw()
  return true
end

return tools
