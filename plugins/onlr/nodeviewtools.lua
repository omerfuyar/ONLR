-- The node view's tools, handles, snapping, transform drags and tile painting (DESIGN 13.3, 13.10).
-- Holds the geometry and editing math shared by the node view's drawing, pointer input and panel.

local project = require("project")
local runners = require("runners")
local tile = require("tile")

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

-- the component value that the inspector drags, which the chosen node's handles show until the release (DESIGN 13.4)
local inspected ---@type { file: string, type: string, name: string, value: any }?

---Sets or clears the component property value currently dragged in the inspector.
---@param file string?
---@param typeName string?
---@param name string?
---@param value any
function tools.setInspected(file, typeName, name, value)
  inspected = file and { file = file, type = typeName, name = name, value = value } or nil
end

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

-- The middle of the rectangle in the world that holds every chosen node: their bounds' corners, or their places.
---@param self onlr.editor.View
function tools.selectionMiddle(self)
  local x1, y1, x2, y2
  local function add(x, y)
    x1, y1 = math.min(x1 or x, x), math.min(y1 or y, y)
    x2, y2 = math.max(x2 or x, x), math.max(y2 or y, y)
  end
  for _, path in ipairs(self.chosen) do
    local node = self.byPath[path]
    if node and node.rect then
      local r = node.rect
      add(tools.nodeToWorld(node, r[1], r[2]))
      add(tools.nodeToWorld(node, r[1] + r[3], r[2]))
      add(tools.nodeToWorld(node, r[1], r[2] + r[4]))
      add(tools.nodeToWorld(node, r[1] + r[3], r[2] + r[4]))
    elseif node then
      add(node.place[5], node.place[6])
    end
  end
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
    lead = lead or self.byPath[self.chosen[i]]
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

-- The nodes under a point of the view, the one that draws last first.
---@param self onlr.editor.View
function tools.hits(self, sx, sy)
  local wx, wy = self:toWorld(sx, sy)
  local found = {}
  for i = #self.nodes, 1, -1 do
    local node = self.nodes[i]
    local hit
    if self:isMarked("hidden", node.path) or self:isMarked("locked", node.path) then
      hit = false
    elseif node.rect then
      local x, y = tools.worldToNode(node.place, wx, wy)
      hit = x >= node.rect[1] and y >= node.rect[2] and x <= node.rect[1] + node.rect[3] and y <= node.rect[2] + node.rect[4]
    else
      -- A node without bounds shows as a marker at its place.
      local mx, my = self:toScreen(node.place[5], node.place[6])
      hit = math.abs(sx - mx) <= 7 and math.abs(sy - my) <= 7
    end
    if hit then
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

-- The Shape tool (DESIGN 13.3): handles of the one chosen node, in its own space. Each property that its type marks with the option
-- handles, a vector or a list of vectors, has one at each point; onlr.shape's rectangle has one at each corner and at each edge's
-- middle, and its circle one on its edge, to the right of its middle.

-- Whether a property shows by its option when, with the component's values (DESIGN 6.2), so a polygon's points have no handles
-- while the shape is a rectangle.
local function shownWith(decl, values)
  for other, wanted in pairs(decl.options and decl.options.when or {}) do
    local found = false
    for _, each in ipairs(type(wanted) == "table" and wanted or { wanted }) do
      found = found or each == values[other]
    end
    if not found then
      return false
    end
  end
  return true
end

---A handle of the Shape tool: a point of a property, an edge or a corner of a rectangle, or a circle's radius.
---@class onlr.editor.Handle
---@field type string the component's type
---@field name string? the property of a point
---@field index integer? the point's place in a list
---@field edges {x: "l"|"r"|nil, y: "t"|"b"|nil}? a rectangle's edges that it moves
---@field radius boolean? a circle's
---@field x number in the node's space
---@field y number
---@field values table the component's values, its defaults for those that it lacks
---@field scales boolean? the Shape tool's on a node's bounds, which scales the node
---@field rect number[]? the bounds that such a handle is on, in the node's space

-- The handles of the one chosen node, and its lists of points, to which a double click adds one. Nothing while more are chosen.
---@param self onlr.editor.View
---@return onlr.editor.Handle[] handles, table[] lists, table? placed, string? path
function tools.shapeHandles(self)
  local path = #self.chosen == 1 and self.chosen[1] or nil
  local placed = path and self.byPath[path]
  local node = placed and self.file and project.tree(self.file).index[path]
  if not node then
    return {}, {}
  end
  local handles, lists = {}, {}
  local typeNames = {}
  for typeName in pairs(node.components) do
    typeNames[#typeNames + 1] = typeName
  end
  table.sort(typeNames)
  for _, typeName in ipairs(typeNames) do
    local info = project.typeInfo(typeName)
    local own = node.components[typeName].values or {}
    local values = {}
    for _, decl in ipairs(info and info.properties or {}) do
      local value = own[decl.name]
      if value == nil then
        value = decl.default
      end
      values[decl.name] = value
    end
    -- while a handle is dragged, its component's handles show the dragged values, which the history gets at the release
    local d = self.drag
    if d and d.kind == "handle" and d.handle.type == typeName then
      for name, value in pairs(d.changed) do
        values[name] = value
      end
    end
    -- and while the inspector drags one of its values (DESIGN 13.4)
    if inspected and inspected.file == self.file and inspected.type == typeName then
      values[inspected.name] = inspected.value
    end
    for _, decl in ipairs(info and info.properties or {}) do
      local value = values[decl.name]
      if decl.options and decl.options.handles and type(value) == "table" and shownWith(decl, values) then
        if decl.kind == "vector" then
          handles[#handles + 1] = { type = typeName, name = decl.name, x = value.x or 0, y = value.y or 0, values = values }
        elseif decl.kind == "list" then
          for i, point in ipairs(value) do
            handles[#handles + 1] = { type = typeName, name = decl.name, index = i, x = point.x or 0, y = point.y or 0, values = values }
          end
          lists[#lists + 1] = { type = typeName, name = decl.name, points = value, values = values }
        end
      end
    end
    local origin = type(values.origin) == "table" and values.origin or { x = 0, y = 0 }
    if typeName == "onlr.shape" and values.kind == "rectangle" then
      local l, t = -origin.x, -origin.y
      local at = { l = l, r = l + (values.width or 0), t = t, b = t + (values.height or 0) }
      for _, e in ipairs({ { "l", "t" }, { "r", "t" }, { "r", "b" }, { "l", "b" }, { "l" }, { "r" }, { nil, "t" }, { nil, "b" } }) do
        handles[#handles + 1] = {
          type = typeName, edges = { x = e[1], y = e[2] }, values = values,
          x = e[1] and at[e[1]] or (at.l + at.r) / 2, y = e[2] and at[e[2]] or (at.t + at.b) / 2,
        }
      end
    elseif typeName == "onlr.shape" and values.kind == "circle" then
      handles[#handles + 1] = { type = typeName, radius = true, x = -origin.x + (values.radius or 0), y = -origin.y, values = values }
    end
  end
  return handles, lists, placed, path
end

-- The Shape tool (DESIGN 13.3): the handles of the one chosen node, the last drawn first. A node with onlr.shape uses only the
-- shape's own handles (even while a polygon has no points yet, so stale bounds never catch a double click); a node without one has
-- handles at its bounds' corners and edges' middles too, which scale it, under its points.
---@param self onlr.editor.View
---@return onlr.editor.Handle[] handles, table[] lists, table? placed, string? path
function tools.toolHandles(self)
  local all, lists, placed, path = self:shapeHandles()
  if not placed then
    return {}, {}
  end
  local node = self.file and path and project.tree(self.file).index[path]
  if node and node.components["onlr.shape"] ~= nil then
    return all, lists, placed, path
  end
  for _, h in ipairs(all) do
    if h.type == "onlr.shape" then
      return all, lists, placed, path
    end
  end
  local handles = {}
  if placed.rect then
    local r = placed.rect
    local at = { l = r[1], r = r[1] + r[3], t = r[2], b = r[2] + r[4] }
    for _, e in ipairs({ { "l", "t" }, { "r", "t" }, { "r", "b" }, { "l", "b" }, { "l" }, { "r" }, { nil, "t" }, { nil, "b" } }) do
      handles[#handles + 1] = {
        type = "", scales = true, edges = { x = e[1], y = e[2] }, values = {}, rect = r,
        x = e[1] and at[e[1]] or (at.l + at.r) / 2, y = e[2] and at[e[2]] or (at.t + at.b) / 2,
      }
    end
  end
  for _, h in ipairs(all) do
    handles[#handles + 1] = h
  end
  return handles, lists, placed, path
end

-- The Shape tool's handle under a point of the panel: the nearest, since a small node's handles are near each other, and of two as
-- near, the one drawn last.
---@param self onlr.editor.View
---@return onlr.editor.Handle?
function tools.toolHandleAt(self, sx, sy)
  if project.tool() ~= "shape" then
    return nil
  end
  local handles, _, placed = self:toolHandles()
  local best, distance
  for _, h in ipairs(handles) do
    local x, y = self:toScreen(tools.nodeToWorld(placed, h.x, h.y))
    local far = math.max(math.abs(sx - x), math.abs(sy - y))
    if far <= tools.POINT + 3 and (not distance or far <= distance) then
      best, distance = h, far
    end
  end
  return best
end

-- Whether two handles are one: the same point, edges or radius of the same component.
function tools.sameHandle(a, b)
  if not a or not b or a.type ~= b.type or a.name ~= b.name or a.index ~= b.index or a.radius ~= b.radius then
    return false
  end
  return (a.edges and a.edges.x) == (b.edges and b.edges.x) and (a.edges and a.edges.y) == (b.edges and b.edges.y)
end

-- Dragging the chosen nodes with the tool

---@param self onlr.editor.View
function tools.startToolDrag(self, sx, sy)
  -- in the running game, the places that the game sent with the bounds; in a node file, the file's own
  local index = self.live and self.byPath or project.tree(self.file).index
  local nodes = {}
  for _, path in ipairs(self.chosen) do
    local node, placed = index[path], self.byPath[path]
    -- A node whose parent is dragged too moves with it.
    local carried = false
    if self.live then
      local parent = placed and placed.parent and self.byPath[placed.parent]
      while parent do
        carried = carried or self:isChosen(parent.path)
        parent = parent.parent and self.byPath[parent.parent]
      end
    else
      local parent = node and node.parent
      while parent do
        carried = carried or self:isChosen(parent.path)
        parent = parent.parent
      end
    end
    if node and placed and not carried then
      local parentPlace = placed.parent and self.byPath[placed.parent] and self.byPath[placed.parent].place or tools.IDENTITY
      nodes[#nodes + 1] = {
        path = path, posX = node.posX, posY = node.posY, rot = node.rot, sclX = node.sclX, sclY = node.sclY,
        parentPlace = parentPlace, originX = placed.place[5], originY = placed.place[6],
      }
    end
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
    axes = { x = { ux, uy }, y = { vx, vy } }, lead = leading,
  }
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
  for _, n in ipairs(d.nodes) do
    local fields = {}
    local p = n.parentPlace
    local linear = { p[1], p[2], p[3], p[4], 0, 0 }
    -- Where the node's place goes in the world, from the pivot that it turns and scales around.
    local offX, offY = n.originX - n.pivotX, n.originY - n.pivotY
    local toX, toY
    if d.tool == "move" then
      toX, toY = axis ~= "y" and wx - d.startX or 0, axis ~= "x" and wy - d.startY or 0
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
    d.fields[n.path] = fields
    if self.live then
      for field, value in pairs(fields) do
        runners.set({ node = tonumber(n.path), field = field, value = value })
      end
    else
      runners.change(self.file, n.path, fields)
    end
  end
end

-- The Shape tool's drag: the values that a handle moved to a point of its node's space gives its component. A point snaps to the grid
-- cell in the node's space, and a radius in steps of the cell's width; a rectangle's edge stops at the edge across from it. Shift on a
-- corner keeps the proportions that the rectangle had at the press: both sides grow by as much as the one that grew more.
---@param h onlr.editor.Handle
function tools.handleValues(h, nx, ny, ctrl, shift)
  local v = h.values
  local origin = type(v.origin) == "table" and v.origin or { x = 0, y = 0 }
  if h.radius then
    return { radius = tools.snap(math.sqrt((nx + origin.x) ^ 2 + (ny + origin.y) ^ 2), ctrl, "x") }
  end
  nx, ny = tools.snap(nx, ctrl, "x"), tools.snap(ny, ctrl, "y")
  if h.edges then
    local l, t = -origin.x, -origin.y
    local r, b = l + (v.width or 0), t + (v.height or 0)
    if h.edges.x == "l" then
      l = math.min(nx, r)
    elseif h.edges.x == "r" then
      r = math.max(nx, l)
    end
    if h.edges.y == "t" then
      t = math.min(ny, b)
    elseif h.edges.y == "b" then
      b = math.max(ny, t)
    end
    local w, tall = v.width or 0, v.height or 0
    if shift and h.edges.x and h.edges.y and w > 0 and tall > 0 then
      local factor = math.max((r - l) / w, (b - t) / tall)
      if h.edges.x == "l" then
        l = r - w * factor
      else
        r = l + w * factor
      end
      if h.edges.y == "t" then
        t = b - tall * factor
      else
        b = t + tall * factor
      end
    end
    return { origin = { x = -l, y = -t }, width = r - l, height = b - t }
  elseif h.index then
    local list = {}
    for i, point in ipairs(v[h.name]) do
      list[i] = { x = point.x, y = point.y }
    end
    list[h.index] = { x = nx, y = ny }
    return { [h.name] = list }
  end
  return { [h.name] = { x = nx, y = ny } }
end

-- The Shape tool's drag on a node's bounds: the scale and place that put the dragged edges at a point of the node's space, as it
-- was at the press, while the edges across stay where they were. An edge stops just before the one across from it. Shift on a corner
-- scales both ways by the larger of the two, so the node keeps its proportions.
function tools.boundsFields(d, nx, ny, ctrl, shift)
  local h, r = d.handle, d.handle.rect
  local kx, ky, ax, ay = 1, 1, 0, 0
  if h.edges.x and r[3] > 0 then
    if h.edges.x == "r" then
      kx, ax = math.max(tools.snap(nx, ctrl) - r[1], r[3] / 100) / r[3], r[1]
    else
      kx, ax = math.max(r[1] + r[3] - tools.snap(nx, ctrl), r[3] / 100) / r[3], r[1] + r[3]
    end
  end
  if h.edges.y and r[4] > 0 then
    if h.edges.y == "b" then
      ky, ay = math.max(tools.snap(ny, ctrl, "y") - r[2], r[4] / 100) / r[4], r[2]
    else
      ky, ay = math.max(r[2] + r[4] - tools.snap(ny, ctrl, "y"), r[4] / 100) / r[4], r[2] + r[4]
    end
  end
  if shift and h.edges.x and h.edges.y and r[3] > 0 and r[4] > 0 then
    kx, ky = math.max(kx, ky), math.max(kx, ky)
  end
  -- the edge across, at ax and ay, stays: the place moves by what the new scale would move it, turned by the node's angle
  local lx, ly = d.sclX * ax * (1 - kx), d.sclY * ay * (1 - ky)
  local cos, sin = math.cos(d.rot), math.sin(d.rot)
  return {
    posX = d.posX + lx * cos - ly * sin, posY = d.posY + lx * sin + ly * cos, sclX = d.sclX * kx, sclY = d.sclY * ky,
  }
end

-- A double click with the Shape tool adds a point to a list: between the two neighbouring points whose line is under the pointer,
-- or after the last, which closes a polygon between its last corner and its first.
---@param self onlr.editor.View
function tools.addPoint(self, sx, sy, ctrl)
  local _, lists, placed, path = self:shapeHandles()
  if #lists == 0 or not placed then
    return false
  end
  local list, at = lists[1], #lists[1].points + 1
  for _, each in ipairs(lists) do
    for i = 2, #each.points do
      local ax, ay = self:toScreen(tools.nodeToWorld(placed, each.points[i - 1].x or 0, each.points[i - 1].y or 0))
      local bx, by = self:toScreen(tools.nodeToWorld(placed, each.points[i].x or 0, each.points[i].y or 0))
      local dx, dy = bx - ax, by - ay
      local length = dx * dx + dy * dy
      local f = length > 0 and math.max(0, math.min(1, ((sx - ax) * dx + (sy - ay) * dy) / length)) or 0
      if math.sqrt((ax + dx * f - sx) ^ 2 + (ay + dy * f - sy) ^ 2) <= 6 then
        list, at = each, i
      end
    end
  end
  local nx, ny = tools.worldToNode(placed.place, self:toWorld(sx, sy))
  local points = {}
  for i, point in ipairs(list.points) do
    points[i] = { x = point.x, y = point.y }
  end
  table.insert(points, at, { x = tools.snap(nx, ctrl, "x"), y = tools.snap(ny, ctrl, "y") })
  project.setValues(self.file, { path }, list.type, { [list.name] = points }, "Add a point")
  self.point = { type = list.type, name = list.name, index = at }
  return true
end

-- Delete with the Shape tool removes the point that the user clicked last.
---@param self onlr.editor.View
function tools.removePoint(self)
  local p = self.point
  local _, lists, _, path = self:shapeHandles()
  for _, list in ipairs(lists) do
    if p and list.type == p.type and list.name == p.name and list.points[p.index] then
      local points = {}
      for i, point in ipairs(list.points) do
        if i ~= p.index then
          points[#points + 1] = { x = point.x, y = point.y }
        end
      end
      project.setValues(self.file, { path }, list.type, { [list.name] = points }, "Remove a point")
      self.point = nil
      return true
    end
  end
  return false
end

-- Painting tiles (DESIGN 13.10)

-- Whether a view paints tiles: the Tile workspace's view, while a tile tool is chosen. The Node and Script workspaces' views never
-- paint; there a tile tool chooses as the move tool does, and E, R and F are the turn and scale tools and Frame.
function tools.paints(view)
  return tile.tool() ~= nil and view ~= nil and view.pickerKind == "tile"
end

-- The grid that the tile tools paint in this view, its node's bounds and its tileset, or nil: while it paints, the one chosen node of the
-- view's file with onlr.grid.
---@param self onlr.editor.View
function tools.tileTarget(self)
  if not tools.paints(self) or not self.file or self.live then
    return nil
  end
  local grid = tile.chosenGrid()
  if not grid or grid.file ~= self.file then
    return nil
  end
  local placed = self.byPath[grid.path]
  local ts = placed and tile.tileset(grid.tileset)
  if not ts then
    return nil
  end
  return grid, placed, ts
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

-- What a tool does at a cell while its stroke goes on: the Brush puts the stamp with its top left there, and Erase takes the tile.
---@param self onlr.editor.View
function tools.tileAct(self, c, r)
  local grid = tile.chosenGrid()
  if not grid then
    return
  end
  local t = tile.tool()
  local stamp = tile.stamp()
  if t == "brush" and stamp then
    tile.paint(grid, tile.stampCells(stamp, c, r), "Paint tiles")
  elseif t == "erase" then
    tile.paint(grid, { { c, r, "0" } }, "Erase tiles")
  end
end

-- The tile tools' pointer: a stroke of the Brush or Erase, a click of Fill, a drag of Rectangle or Pick, and Pick with a right drag at
-- every tool. The middle button and Alt still move the view, and a click with no grid chosen chooses as the move tool does.
---@param self onlr.editor.View
---@return boolean handled
function tools.tilePointer(self, event, x, y)
  local grid, placed, ts = self:tileTarget()
  if not grid or not placed or not ts then
    return false
  end
  local c, r = self:cellAt(placed, ts, x, y)
  local d = self.tileDrag
  if event.type == "pointerDown" and (event.button == 1 and not event.alt or event.button == 3) then
    tile.newStroke()
    local t = event.button == 3 and "pick" or tile.tool()
    self.tileDrag = { tool = t, from = { c, r }, to = { c, r } }
    if t == "fill" then
      tile.paint(grid, tile.fillCells(grid, c, r, tile.stamp()), "Fill tiles")
      self.tileDrag = nil
    elseif t == "brush" or t == "erase" then
      self:tileAct(c, r)
    end
  elseif event.type == "pointerMove" then
    -- the hovered cell shows at every move, and a move that is not a tile's stroke, such as the middle button's pan, goes on to the view
    self.hoverCell = { c, r }
    if not d then
      self.panel:redraw()
      return false
    end
    if d.to[1] ~= c or d.to[2] ~= r then
      d.to = { c, r }
      if d.tool == "brush" or d.tool == "erase" then
        self:tileAct(c, r)
      end
    end
  elseif event.type == "pointerUp" and d then
    self.tileDrag = nil
    local c0, r0, w, h = tools.span(d.from, d.to)
    if d.tool == "rectangle" then
      local stamp = tile.stamp()
      if stamp then
        tile.paint(grid, tile.stampCells(stamp, c0, r0, w, h), "Fill a rectangle")
      end
    elseif d.tool == "pick" then
      tile.setStamp(tile.pickStamp(grid, c0, r0, w, h))
    end
  else
    return false
  end
  self.panel:redraw()
  return true
end

return tools
