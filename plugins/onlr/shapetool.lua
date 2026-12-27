-- The node view's Shape tool (DESIGN 13.3): the handles of the chosen nodes, what a drag of one changes, and the points of a list.
-- One chosen node has its handles in its own space. Several have one box around them, in the world, whose handles size them as one.

local project = require("project")
local resolve = require("resolve")
local runners = require("runners")
local tools = require("nodeviewtools")

local shapetool = {}

---A handle: a point of a property, a circle's radius, or the edges of a rectangle, in the space of what it is on.
---@class onlr.editor.Handle
---@field type string? the component's type; nil on a node's bounds, which it scales, and on the box around several nodes
---@field name string? the property of a point or a radius
---@field index integer? the point's place in a list
---@field middle number[]? a circle's middle, whose radius it sets
---@field edges {x: "l"|"r"|nil, y: "t"|"b"|nil}? the edges of rect that it moves
---@field rect number[]? the rectangle that it is on: its left, top, width and height
---@field values table<string, any>? the component's values, its defaults for those that it lacks
---@field x number
---@field y number

-- where a rectangle has its handles: at its corners and in the middle of its edges
local EDGES = { { "l", "t" }, { "r", "t" }, { "r", "b" }, { "l", "b" }, { "l" }, { "r" }, { nil, "t" }, { nil, "b" } }
-- how small a drag may make a rectangle, as a part of what it was at the press, so nothing is scaled to 0
local LEAST = 0.01

-- the component value that the inspector drags, which the chosen node's handles show until the release (DESIGN 13.4)
local inspected ---@type { file: string, type: string, name: string, value: any }?

---Sets or clears the component property value currently dragged in the inspector.
---@param file string?
---@param typeName string?
---@param name string?
---@param value any
function shapetool.setInspected(file, typeName, name, value)
  inspected = file and { file = file, type = typeName, name = name, value = value } or nil
end

-- A type's properties that are a size of what its components draw, by what the option handles calls each (DESIGN 6.2), while they show
-- with a component's values; and which size the type has, shown or not: "rect" for a width or a height, else "radius", or nil.
---@return table<string, table> sizes, "rect"|"radius"|nil sized
local function sizesOf(info, values)
  local sizes, sized = {}, nil
  for _, decl in ipairs(info and info.properties or {}) do
    local role = decl.options and decl.options.handles
    if type(role) == "string" then
      if role == "width" or role == "height" then
        sized = "rect"
      elseif role == "radius" then
        sized = sized or "radius"
      end
      if resolve.matchesWhen(decl.options.when, function(name)
        return values[name]
      end) then
        sizes[role] = decl
      end
    end
  end
  return sizes, sized
end

-- The points of a component's shown properties whose option handles is true, each { name, points, list }.
local function pointsOf(info, values)
  local found = {}
  for _, decl in ipairs(info and info.properties or {}) do
    local value = values[decl.name]
    if decl.options and decl.options.handles == true and type(value) == "table" and resolve.matchesWhen(decl.options.when, function(name)
      return values[name]
    end) then
      found[#found + 1] = { name = decl.name, points = decl.kind == "list" and value or { value }, list = decl.kind == "list" }
    end
  end
  return found
end

-- The components of a node, in the order of their types' names, each { type, info, values }; the one that a drag changes, here or in the
-- inspector, with its values of now, which the history gets at the release.
---@param self onlr.editor.View
local function componentsOf(self, node, path)
  local list = {}
  for typeName, component in pairs(node.components) do
    local info = project.typeInfo(typeName)
    local values = resolve.withDefaults(component.values, info)
    local change = self.drag and self.drag.kind == "shape" and self.drag.changes[path]
    for name, value in pairs(change and change.values and change.values[typeName] or {}) do
      values[name] = value
    end
    if inspected and inspected.file == self.file and inspected.type == typeName then
      values[inspected.name] = inspected.value
    end
    list[#list + 1] = { type = typeName, info = info, values = values }
  end
  table.sort(list, function(a, b)
    return a.type < b.type
  end)
  return list
end

-- Adds the handles on a rectangle: on the edges that a drag may move, and at the corners between two of them.
local function onRect(handles, rect, across, down, typeName, values)
  local at = { l = rect[1], r = rect[1] + rect[3], t = rect[2], b = rect[2] + rect[4] }
  for _, e in ipairs(EDGES) do
    if (across or not e[1]) and (down or not e[2]) then
      handles[#handles + 1] = {
        type = typeName, values = values, edges = { x = e[1], y = e[2] }, rect = rect,
        x = e[1] and at[e[1]] or (at.l + at.r) / 2, y = e[2] and at[e[2]] or (at.t + at.b) / 2,
      }
    end
  end
end

-- The handles of the one chosen node, in its space, and its lists of points, to which a double click adds one. A component whose type
-- marks the sizes of what it draws has handles on those: the sides of its bounds, or the edge of a circle around their middle. A node
-- that shows something without a size, such as a sprite, has them on its bounds, which scale it, unless a component of it has a width or
-- a height: two rectangles would have their handles at one place.
local function nodeHandles(self, path)
  local placed = self.byPath[path]
  local node = placed and project.tree(self.file).index[path]
  if not node then
    return {}, {}
  end
  local handles, lists, onPoints = {}, {}, {}
  local scaled, ownRect = false, false
  for _, component in ipairs(componentsOf(self, node, path)) do
    local typeName, values = component.type, component.values
    local sizes, sized = sizesOf(component.info, values)
    local bounds = component.info ~= nil and component.info.bounds == true
    scaled, ownRect = scaled or bounds and not sized, ownRect or bounds and sized == "rect"
    local rect = bounds and (placed.parts and placed.parts[typeName] or placed.rect) or nil
    if rect and (sizes.width or sizes.height) then
      onRect(handles, rect, sizes.width ~= nil, sizes.height ~= nil, typeName, values)
    end
    if sizes.radius then
      local x, y = rect and rect[1] + rect[3] / 2 or 0, rect and rect[2] + rect[4] / 2 or 0
      handles[#handles + 1] = {
        type = typeName, name = sizes.radius.name, values = values, middle = { x, y }, x = x + (values[sizes.radius.name] or 0), y = y,
      }
    end
    for _, property in ipairs(pointsOf(component.info, values)) do
      for i, point in ipairs(property.points) do
        onPoints[#onPoints + 1] = {
          type = typeName, name = property.name, index = property.list and i or nil, values = values, x = point.x or 0, y = point.y or 0,
        }
      end
      if property.list then
        lists[#lists + 1] = { type = typeName, name = property.name, points = property.points }
      end
    end
  end
  if scaled and not ownRect and placed.rect then
    onRect(handles, placed.rect, true, true)
  end
  -- the points are drawn last, over the others, and take the press before them
  for _, h in ipairs(onPoints) do
    handles[#handles + 1] = h
  end
  return handles, lists, placed
end

---The box around the chosen nodes in the world, while they are more than one: its left, top, width and height, which a drag of its
---handles changes at once; nil for one node, or none.
---@param self onlr.editor.View
---@return number[]?
function shapetool.box(self)
  local d = self.drag
  if d and d.kind == "shape" and d.box then
    return d.box
  end
  if #self.chosen < 2 or not self.file or self.live then
    return nil
  end
  local x1, y1, x2, y2 = tools.selectionRect(self)
  return x1 and { x1, y1, x2 - x1, y2 - y1 } or nil
end

---The Shape tool's handles, the last drawn first under the pointer; the lists of points; and what they are placed in: the one chosen
---node, or the world for the box around several. A view of the running game has none, as the tool writes the node file.
---@param self onlr.editor.View
---@return onlr.editor.Handle[] handles, table[] lists, table? placed
function shapetool.handles(self)
  if self.live or not self.file then
    return {}, {}
  elseif #self.chosen == 1 then
    return nodeHandles(self, self.chosen[1])
  end
  local handles, box = {}, shapetool.box(self)
  if box then
    onRect(handles, box, box[3] > 0, box[4] > 0)
  end
  return handles, {}, { place = tools.IDENTITY }
end

---The Shape tool's handle under a point of the panel: the nearest, since a small node's handles are near each other, and of two as
---near, the one drawn last.
---@param self onlr.editor.View
---@return onlr.editor.Handle?
function shapetool.handleAt(self, sx, sy)
  if project.tool() ~= "shape" then
    return nil
  end
  local handles, _, placed = shapetool.handles(self)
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

---Whether two handles are one: the same point, edges or radius of the same component.
function shapetool.sameHandle(a, b)
  if not a or not b or a.type ~= b.type or a.name ~= b.name or a.index ~= b.index then
    return false
  end
  return (a.edges and a.edges.x) == (b.edges and b.edges.x) and (a.edges and a.edges.y) == (b.edges and b.edges.y)
end

---Where the handles are in the panel, by a name for each, for a test: "onlr.text:r" for the right edge of a text, "bounds:lt" for the left
---top corner of a node's bounds, "box:b" for the bottom of the box around several nodes, and "onlr.shape:points:2" for a point.
---@param self onlr.editor.View
---@return table<string, {x: number, y: number}>
function shapetool.places(self)
  local places = {}
  local handles, _, placed = shapetool.handles(self)
  for _, h in ipairs(handles) do
    local on = h.type or shapetool.box(self) and "box" or "bounds"
    local which = h.edges and (h.edges.x or "") .. (h.edges.y or "") or h.name .. (h.index and ":" .. h.index or "")
    local x, y = self:toScreen(tools.nodeToWorld(placed, h.x, h.y))
    places[on .. ":" .. which] = { x = x, y = y }
  end
  return places
end

-- Dragging a handle

-- A size that a property takes: between its least and its most, and never below one pixel, as 0 may mean another thing, such as a text
-- that does not break its lines; whole for an integer.
local function fitted(decl, value)
  local options = decl.options or {}
  value = math.max(value, options.min or 0, 1)
  value = math.min(value, options.max or value)
  return decl.kind == "integer" and math.floor(value + 0.5) or value
end

-- Whether the Shape tool sizes a node by its components' own sizes: each component that has bounds has one. A node with another, such as
-- a sprite, is scaled, so its picture and its shape stay together.
local function sizedNode(components)
  local any = false
  for _, component in ipairs(components) do
    if component.info and component.info.bounds then
      local _, sized = sizesOf(component.info, component.values)
      if not sized then
        return false
      end
      any = true
    end
  end
  return any
end

-- The sizes and points of a node's components, larger by a factor along each of the node's axes: a circle takes the smaller of the two,
-- so it stays in the box, and a size of 0, as a text's that fits its letters, stays.
local function grown(components, fx, fy)
  local values = {}
  for _, component in ipairs(components) do
    local had, new = component.values, {}
    local sizes, sized = sizesOf(component.info, had)
    for role, decl in pairs(sizes) do
      local value = had[decl.name]
      if role == "origin" then
        new[decl.name] = { x = value.x * fx, y = value.y * fy }
      elseif role == "x" or role == "y" then
        new[decl.name] = value * (role == "x" and fx or fy)
      elseif value > 0 then
        new[decl.name] = fitted(decl, value * (role == "width" and fx or role == "height" and fy or math.min(fx, fy)))
      end
    end
    for _, property in ipairs(sized and pointsOf(component.info, had) or {}) do
      local points = {}
      for i, point in ipairs(property.points) do
        points[i] = { x = point.x * fx, y = point.y * fy }
      end
      new[property.name] = property.list and points or points[1]
    end
    if next(new) then
      values[component.type] = new
    end
  end
  return next(values) and values or nil
end

-- The chosen nodes' paths, each after those of the nodes above it.
---@param self onlr.editor.View
---@return string[]
local function inOrder(self)
  local index, depth, paths = project.tree(self.file).index, {}, {}
  for i, path in ipairs(self.chosen) do
    local node, level = index[path], 0
    while node do
      node, level = node.parent, level + 1
    end
    depth[path], paths[i] = level, path
  end
  table.sort(paths, function(a, b)
    if depth[a] ~= depth[b] then
      return depth[a] < depth[b]
    end
    return a < b
  end)
  return paths
end

---Starts the drag of a handle, from where the chosen nodes are.
---@param self onlr.editor.View
---@param handle onlr.editor.Handle
function shapetool.start(self, handle)
  local index = project.tree(self.file).index
  local d = { kind = "shape", handle = handle, nodes = {}, changes = {} }
  local movedBy = {} -- the node, for each path that the drag moves, of the nodes of the box
  for _, path in ipairs(inOrder(self)) do
    local node, placed = index[path], self.byPath[path]
    if node and placed then
      -- the nearest node above it that is chosen too: one that is scaled carries this node with it, and one whose own sizes grow only
      -- moves it
      local above, holder = node.parent, nil
      while above and not holder do
        holder = movedBy[above.path]
        above = above.parent
      end
      local components = componentsOf(self, node, path)
      local n = {
        path = path, components = components, sized = sizedNode(components),
        -- a node that shows nothing and holds nothing, such as a place where enemies start, only moves
        scaled = placed.rect ~= nil or #node.children > 0,
        holder = holder, carried = holder ~= nil and (holder.carried or not holder.sized),
        place = { table.unpack(placed.place) }, posX = node.posX, posY = node.posY, rot = node.rot, sclX = node.sclX, sclY = node.sclY,
        parentPlace = node.parent and self.byPath[node.parent.path] and self.byPath[node.parent.path].place or tools.IDENTITY,
      }
      movedBy[path] = n
      if not n.carried then
        d.nodes[#d.nodes + 1] = n
      end
    end
  end
  d.box = #self.chosen > 1 and handle.rect or nil
  d.place = d.box and tools.IDENTITY or d.nodes[1] and d.nodes[1].place
  self.drag = d.place and d or nil
end

-- The rectangle that a drag of some edges to a point gives, as its left, top, width and height. An edge snaps to the grid, and stops
-- before the one across from it. Shift on a corner keeps the proportions: both sides grow by as much as the one that grew more.
-- fitW and fitH give the width and the height that the rectangle may have.
local function movedRect(rect, edges, x, y, ctrl, shift, fitW, fitH)
  local l, t, w, h = rect[1], rect[2], rect[3], rect[4]
  local r, b = l + w, t + h
  x, y = tools.snap(x, ctrl, "x"), tools.snap(y, ctrl, "y")
  local newW = edges.x == "l" and r - x or edges.x == "r" and x - l or w
  local newH = edges.y == "t" and b - y or edges.y == "b" and y - t or h
  if shift and edges.x and edges.y and w > 0 and h > 0 then
    local factor = math.max(newW / w, newH / h)
    newW, newH = w * factor, h * factor
  end
  newW, newH = edges.x and fitW(newW) or w, edges.y and fitH(newH) or h
  return edges.x == "l" and r - newW or l, edges.y == "t" and b - newH or t, newW, newH
end

-- A width or a height that scales what it is of: never flat.
local function scales(size)
  return function(new)
    return math.max(new, size * LEAST)
  end
end

-- The drag of one node's edges, in its space at the press. The node's own sizes change, or its scale when it has none; and its place, so
-- the edges across stay where they are, unless a property says where the rectangle lies from the node, as a shape's origin does.
local function sizeNode(d, x, y, ctrl, shift)
  local h, n, rect = d.handle, d.nodes[1], d.handle.rect --[[@as table]]
  local info = h.type and project.typeInfo(h.type)
  local sizes = info and sizesOf(info, h.values) or {}
  local fields, values = {}, {}
  -- how much larger the bounds are than a size, such as by a border; a size of 0 fits what it holds, so it starts from the bounds
  local function of(decl, size)
    local value = decl and h.values[decl.name] or 0
    return decl and value > 0 and size - value or 0
  end
  local overW, overH = of(sizes.width, rect[3]), of(sizes.height, rect[4])
  local function fit(decl, over, size)
    return decl and function(new)
      return fitted(decl, new - over) + over
    end or scales(size)
  end
  local l, t, w, tall = movedRect(rect, h.edges, x, y, ctrl, shift, fit(sizes.width, overW, rect[3]), fit(sizes.height, overH, rect[4]))
  local moved = { x = l - rect[1], y = t - rect[2] }
  if h.edges.x and sizes.width then
    values[sizes.width.name] = fitted(sizes.width, w - overW)
  elseif h.edges.x and rect[3] > 0 then
    fields.sclX = n.sclX * w / rect[3]
  end
  if h.edges.y and sizes.height then
    values[sizes.height.name] = fitted(sizes.height, tall - overH)
  elseif h.edges.y and rect[4] > 0 then
    fields.sclY = n.sclY * tall / rect[4]
  end
  -- The node's place stays as far along the rectangle as it was, so the place moves by what is left of the edges' move.
  local dx = l + (rect[3] > 0 and -rect[1] / rect[3] or 0) * w
  local dy = t + (rect[4] > 0 and -rect[2] / rect[4] or 0) * tall
  if sizes.origin then
    local origin = h.values[sizes.origin.name]
    values[sizes.origin.name] = { x = origin.x - moved.x, y = origin.y - moved.y }
    dx, dy = 0, 0
  end
  if sizes.x then
    values[sizes.x.name], dx = h.values[sizes.x.name] + moved.x, 0
  end
  if sizes.y then
    values[sizes.y.name], dy = h.values[sizes.y.name] + moved.y, 0
  end
  if dx ~= 0 or dy ~= 0 then
    local cos, sin = math.cos(n.rot), math.sin(n.rot)
    dx, dy = dx * n.sclX, dy * n.sclY
    fields.posX, fields.posY = n.posX + dx * cos - dy * sin, n.posY + dx * sin + dy * cos
  end
  d.changes[n.path] = { fields = fields, values = h.type and { [h.type] = values } or nil }
end

-- The drag of the box around several nodes: each keeps its place in it, and grows as it does. A node that is turned grows along its own
-- axes by as much as the box makes them longer.
local function sizeBox(d, x, y, ctrl, shift)
  local rect = d.handle.rect
  local l, t, w, h = movedRect(rect, d.handle.edges, x, y, ctrl, shift, scales(rect[3]), scales(rect[4]))
  d.box = { l, t, w, h }
  local kx, ky = rect[3] > 0 and w / rect[3] or 1, rect[4] > 0 and h / rect[4] or 1
  for _, n in ipairs(d.nodes) do
    local fromX, fromY = n.place[5], n.place[6]
    n.moveX, n.moveY = l + (fromX - rect[1]) * kx - fromX, t + (fromY - rect[2]) * ky - fromY
    -- a chosen node above it moves it along already
    local moveX, moveY = n.moveX - (n.holder and n.holder.moveX or 0), n.moveY - (n.holder and n.holder.moveY or 0)
    local p = n.parentPlace
    moveX, moveY = tools.worldToNode({ p[1], p[2], p[3], p[4], 0, 0 }, moveX, moveY)
    local ux, uy, vx, vy = tools.ownAxes(n)
    local fx, fy = math.sqrt((kx * ux) ^ 2 + (ky * uy) ^ 2), math.sqrt((kx * vx) ^ 2 + (ky * vy) ^ 2)
    local change = { fields = { posX = n.posX + moveX, posY = n.posY + moveY } }
    if n.sized then
      change.values = grown(n.components, fx, fy)
    elseif n.scaled then
      change.fields.sclX, change.fields.sclY = n.sclX * fx, n.sclY * fy
    end
    d.changes[n.path] = change
  end
end

-- The drag of a point, to the grid's nearest while it snaps, or of a circle's edge, in steps of the grid's width.
local function movePoint(d, x, y, ctrl)
  local h = d.handle
  local value
  if h.middle then
    local decl = sizesOf(project.typeInfo(h.type), h.values).radius
    value = fitted(decl, tools.snap(math.sqrt((x - h.middle[1]) ^ 2 + (y - h.middle[2]) ^ 2), ctrl, "x"))
  else
    value = { x = tools.snap(x, ctrl, "x"), y = tools.snap(y, ctrl, "y") }
  end
  if h.index then
    local list = {}
    for i, point in ipairs(h.values[h.name]) do
      list[i] = { x = point.x, y = point.y }
    end
    list[h.index] = value
    value = list
  end
  d.changes[d.nodes[1].path] = { values = { [h.type] = { [h.name] = value } } }
end

---The drag's step to a point of the panel, which the preview draws; the history gets it at the release.
---@param self onlr.editor.View
function shapetool.move(self, sx, sy, ctrl, shift)
  local d = self.drag --[[@as table]]
  local x, y = tools.worldToNode(d.place, self:toWorld(sx, sy))
  if d.box then
    sizeBox(d, x, y, ctrl, shift)
  elseif d.handle.edges then
    sizeNode(d, x, y, ctrl, shift)
  else
    movePoint(d, x, y, ctrl)
  end
  for path, change in pairs(d.changes) do
    runners.change(self.file, path, change.fields, change.values)
  end
end

---The drag's end: what it changed is one record of the history.
---@param self onlr.editor.View
---@param d table the drag
function shapetool.drop(self, d)
  if next(d.changes) then
    project.setNodes(self.file, d.changes, (d.handle.edges or d.handle.middle) and "Size" or "Move a point")
  end
end

-- The points of a list

-- A double click adds a point to a list: between the two neighbouring points whose line is under the pointer, or after the last, which
-- closes a polygon between its last corner and its first.
---@param self onlr.editor.View
function shapetool.addPoint(self, sx, sy, ctrl)
  local _, lists, placed = shapetool.handles(self)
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
  project.setValues(self.file, { self.chosen[1] }, list.type, { [list.name] = points }, "Add a point")
  self.point = { type = list.type, name = list.name, index = at }
  return true
end

-- Delete removes the point that the user clicked last.
---@param self onlr.editor.View
function shapetool.removePoint(self)
  local p = self.point
  local _, lists = shapetool.handles(self)
  for _, list in ipairs(lists) do
    if p and list.type == p.type and list.name == p.name and list.points[p.index] then
      local points = {}
      for i, point in ipairs(list.points) do
        if i ~= p.index then
          points[#points + 1] = { x = point.x, y = point.y }
        end
      end
      project.setValues(self.file, { self.chosen[1] }, list.type, { [list.name] = points }, "Remove a point")
      self.point = nil
      return true
    end
  end
  return false
end

return shapetool
