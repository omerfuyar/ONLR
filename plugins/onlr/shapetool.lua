-- The node view's Shape tool (DESIGN 13.3): the handles of the chosen nodes, what a drag of one changes, and the points of a list.
-- One chosen node has its handles in its own space. Several have one box around them, in the world, whose handles size them as one.

local format = require("format")
local project = require("project")
local resolve = require("resolve")
local runners = require("runners")
local tools = require("nodeviewtools")

local shapetool = {}

---A property that the tool drags, of a component or inside its groups (DESIGN 6.2).
---@class onlr.editor.Dragged
---@field decl table its declaration
---@field path string[] the names that lead to its value from the component's, such as "emission", "area" and "dx"
---@field name string the same with dots between
---@field value any
---@field on string|false|nil for points on another node: that node's path, or false while none is named

---An ellipse, or a rectangle by its halves, around the middle of a component's bounds: the properties of one group that make it.
---@class onlr.editor.Ellipse
---@field name string the group's path, with dots between; empty for a component's own properties
---@field radiusX onlr.editor.Dragged?
---@field radiusY onlr.editor.Dragged?
---@field angle onlr.editor.Dragged? how far it is turned

---A handle: a point of a property, a circle's radius, or the edges of a rectangle, in the space of what it is on.
---@class onlr.editor.Handle
---@field type string? the component's type; nil on a node's bounds, which it scales, and on the box around several nodes
---@field values table<string, any>? the component's values, its defaults for those that it lacks
---@field name string? the name of the point's or the radius's property, or of the ellipse
---@field property onlr.editor.Dragged? the point's property, or the radius's
---@field index integer? the point's place in a list
---@field middle number[]? a circle's middle, whose radius it sets
---@field edges {x: "l"|"r"|nil, y: "t"|"b"|nil}? the edges of rect that it moves
---@field rect number[]? the rectangle that it is on: its left, top, width and height
---@field sizes table<string, onlr.editor.Dragged>? the sizes that the rectangle has, by their roles; none for one that is scaled
---@field ellipse onlr.editor.Ellipse? the ellipse that the rectangle is around
---@field placed table what x and y are in: a node, or anything else with a place in the world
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

-- what the option handles calls the sizes of a rectangle
local OF_RECT = { width = true, height = true, radiusX = true, radiusY = true }

-- Adds to a component what the tool drags of some of its properties, and of the groups in them, by what the option handles calls each
-- (DESIGN 6.2), so far as they show with its values: sizes, those of its bounds by their roles; radii, of its circles; ellipses, each of
-- one group's properties; and points. sized is which sizes the type has, shown or not: "rect" for a rectangle's, else "radius".
local function gather(component, decls, values, path, shown)
  local function valueOf(name)
    local value = values[name]
    for _, decl in ipairs(value == nil and decls or {}) do
      if decl.name == name then
        return decl.default
      end
    end
    return value
  end
  local function under(name)
    local at = format.copy(path)
    at[#at + 1] = name
    return at
  end
  local ellipse = {} ---@type table<string, onlr.editor.Dragged>
  for _, decl in ipairs(decls) do
    local options = decl.options or {}
    local role, value = options.handles, valueOf(decl.name)
    local shows = shown and type(value) == type(decl.default) and resolve.matchesWhen(options.when, valueOf)
    if decl.kind == "group" then
      gather(component, decl.fields or {}, type(value) == "table" and value or {}, under(decl.name), shows)
    elseif role ~= nil then
      local at = under(decl.name)
      local property = { decl = decl, path = at, name = table.concat(at, "."), value = value } ---@type onlr.editor.Dragged
      if OF_RECT[role] then
        component.sized = "rect"
      elseif role == "radius" then
        component.sized = component.sized or "radius"
      end
      component.shows = component.shows or shows
      if not shows then
        -- it has no handle now
      elseif role == true or type(role) == "table" then
        if role ~= true then
          property.on = valueOf(role.on) or false
        end
        component.points[#component.points + 1] = property
      elseif role == "radius" then
        component.radii[#component.radii + 1] = property
      elseif role == "radiusX" or role == "radiusY" or role == "angle" then
        ellipse[role] = property
      else
        component.sizes[role] = property
      end
    end
  end
  if ellipse.radiusX or ellipse.radiusY then
    component.ellipses[#component.ellipses + 1] = {
      name = table.concat(path, "."), radiusX = ellipse.radiusX, radiusY = ellipse.radiusY, angle = ellipse.angle,
    }
  end
end

-- Sets a dragged property in the values that a change gives a component: one inside a group with the whole group, as its component has it.
local function put(values, had, property, new)
  local path = property.path
  local holder = values
  for i = 1, #path - 1 do
    holder[path[i]] = holder[path[i]] or i == 1 and format.copy(had[path[1]]) or {}
    holder = holder[path[i]]
  end
  holder[path[#path]] = new
end

-- The points of a property: a list's, or the one of a vector.
local function pointsOf(property)
  if property.decl.kind == "list" then
    return property.value
  end
  return { property.value }
end

-- The components of a node, in the order of their types' names, each { type, info, values } with what the tool drags of it (gather); the one
-- that a drag changes, here or in the inspector, with its values of now, which the history gets at the release.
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
    local one = { type = typeName, info = info, values = values, sizes = {}, radii = {}, ellipses = {}, points = {} }
    gather(one, info and info.properties or {}, values, {}, true)
    -- one whose sizes all hide, and which has no point, is scaled as one without sizes, such as an emitter without an area
    if not one.shows then
      one.sized = nil
    end
    list[#list + 1] = one
  end
  table.sort(list, function(a, b)
    return a.type < b.type
  end)
  return list
end

-- Adds the handles on a rectangle: on the edges that a drag may move, and at the corners between two of them. component is the one whose
-- sizes they set, none where they scale; ellipse, the one of it that the rectangle is around.
local function onRect(handles, placed, rect, across, down, component, ellipse)
  local at = { l = rect[1], r = rect[1] + rect[3], t = rect[2], b = rect[2] + rect[4] }
  component = component or {}
  for _, e in ipairs(EDGES) do
    if (across or not e[1]) and (down or not e[2]) then
      handles[#handles + 1] = {
        type = component.type, values = component.values, sizes = component.sizes, ellipse = ellipse, name = ellipse and ellipse.name,
        placed = placed, edges = { x = e[1], y = e[2] }, rect = rect,
        x = e[1] and at[e[1]] or (at.l + at.r) / 2, y = e[2] and at[e[2]] or (at.t + at.b) / 2,
      }
    end
  end
end

-- Adds the handles of an ellipse around a point of a node, on the rectangle around it, in a space with that point in its middle, turned by
-- its angle. One of no size yet has its corner alone, which opens it both ways. The rectangle of a turned one goes to frames, which are
-- drawn, as the node's outline is a straight one.
local function onEllipse(handles, frames, placed, x, y, component, ellipse)
  local across, down = ellipse.radiusX, ellipse.radiusY
  local w, h = across and across.value or 0, down and down.value or 0
  local angle = ellipse.angle and ellipse.angle.value or 0
  local p, cos, sin = placed.place, math.cos(angle), math.sin(angle)
  local space = { place = {
    p[1] * cos + p[3] * sin, p[2] * cos + p[4] * sin, p[3] * cos - p[1] * sin, p[4] * cos - p[2] * sin, tools.nodeToWorld(placed, x, y),
  } }
  local around = {}
  onRect(around, space, { -w, -h, w * 2, h * 2 }, across ~= nil, down ~= nil, component, ellipse)
  for _, handle in ipairs(around) do
    if w > 0 or h > 0 or not (across and down) or handle.edges.x == "r" and handle.edges.y == "b" then
      handles[#handles + 1] = handle
    end
  end
  if angle ~= 0 and w > 0 and h > 0 then
    frames[#frames + 1] = {
      placed = space, points = { { x = -w, y = -h }, { x = w, y = -h }, { x = w, y = h }, { x = -w, y = h }, { x = -w, y = -h } },
    }
  end
end

-- The handles of the one chosen node, in its space, and its lists of points, to which a double click adds one. A component whose type
-- marks the sizes of what it draws has handles on those: the sides of its bounds, or a circle's edge and the rectangle around an ellipse,
-- both around the middle of its bounds. A node that shows something without a size, such as a sprite, has them on its bounds, which scale
-- it, unless a component of it has a width or a height: two rectangles would have their handles at one place.
---@return onlr.editor.Handle[] handles, table[] lists, table[] frames
local function nodeHandles(self, path)
  local placed = self.byPath[path]
  local node = placed and project.tree(self.file).index[path]
  if not node then
    return {}, {}, {}
  end
  local handles, lists, frames, onPoints = {}, {}, {}, {}
  local scaled, ownRect = false, false
  for _, component in ipairs(componentsOf(self, node, path)) do
    local typeName, values, sizes = component.type, component.values, component.sizes
    local bounds = component.info ~= nil and component.info.bounds == true
    scaled, ownRect = scaled or bounds and not component.sized, ownRect or bounds and component.sized == "rect"
    local rect = bounds and (placed.parts and placed.parts[typeName] or placed.rect) or nil
    local x, y = rect and rect[1] + rect[3] / 2 or 0, rect and rect[2] + rect[4] / 2 or 0
    if rect and (sizes.width or sizes.height) then
      onRect(handles, placed, rect, sizes.width ~= nil, sizes.height ~= nil, component)
    end
    for _, ellipse in ipairs(component.ellipses) do
      onEllipse(handles, frames, placed, x, y, component, ellipse)
    end
    for _, radius in ipairs(component.radii) do
      handles[#handles + 1] = {
        type = typeName, name = radius.name, property = radius, values = values, placed = placed, middle = { x, y }, x = x + radius.value, y = y,
      }
    end
    for _, property in ipairs(component.points) do
      -- a point on another node has its handle there, while the view shows that node
      local on = placed
      if property.on ~= nil then
        on = property.on and self.byPath[property.on]
      end
      local points = on and pointsOf(property) or {}
      for i, point in ipairs(points) do
        onPoints[#onPoints + 1] = {
          type = typeName, name = property.name, property = property, index = property.decl.kind == "list" and i or nil, values = values,
          placed = on, x = point.x or 0, y = point.y or 0,
        }
      end
      if on and property.decl.kind == "list" then
        lists[#lists + 1] = { type = typeName, property = property, values = values, points = points, placed = on }
      end
    end
  end
  if scaled and not ownRect and placed.rect then
    onRect(handles, placed, placed.rect, true, true)
  end
  -- the points are drawn last, over the others, and take the press before them
  for _, h in ipairs(onPoints) do
    handles[#handles + 1] = h
  end
  return handles, lists, frames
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

---The Shape tool's handles, the last drawn first under the pointer; the lists of points; and the rectangles of handles that are turned in
---their node. A list and a rectangle have points, and are placed as a handle is. A view of the running game has none, as the tool writes
---the node file.
---@param self onlr.editor.View
---@return onlr.editor.Handle[] handles, table[] lists, table[] frames
function shapetool.handles(self)
  if self.live or not self.file then
    return {}, {}, {}
  elseif #self.chosen == 1 then
    return nodeHandles(self, self.chosen[1])
  end
  local handles, box = {}, shapetool.box(self)
  if box then
    onRect(handles, { place = tools.IDENTITY }, box, box[3] > 0, box[4] > 0)
  end
  return handles, {}, {}
end

---The Shape tool's handle under a point of the panel: the nearest, since a small node's handles are near each other, and of two as
---near, the one drawn last.
---@param self onlr.editor.View
---@return onlr.editor.Handle?
function shapetool.handleAt(self, sx, sy)
  if project.tool() ~= "shape" then
    return nil
  end
  local best, distance
  for _, h in ipairs((shapetool.handles(self))) do
    local x, y = self:toScreen(tools.nodeToWorld(h.placed, h.x, h.y))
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
---top corner of a node's bounds, "box:b" for the bottom of the box around several nodes, "onlr.shape:points:2" for a point, and
---"particles.emitter:emission.area:r" for the right edge of an ellipse in a group.
---@param self onlr.editor.View
---@return table<string, {x: number, y: number}>
function shapetool.places(self)
  local places = {}
  for _, h in ipairs((shapetool.handles(self))) do
    local name = h.type or shapetool.box(self) and "box" or "bounds"
    name = name .. (h.name and h.name ~= "" and ":" .. h.name or "")
    name = name .. (h.edges and ":" .. (h.edges.x or "") .. (h.edges.y or "") or h.index and ":" .. h.index or "")
    local x, y = self:toScreen(tools.nodeToWorld(h.placed, h.x, h.y))
    places[name] = { x = x, y = y }
  end
  return places
end

-- Dragging a handle

-- A size that a property takes: between its least and its most, and never below one pixel, or least, as 0 may mean another thing, such as
-- a text that does not break its lines; whole for an integer.
local function fitted(decl, value, least)
  local options = decl.options or {}
  value = math.max(value, options.min or 0, least or 1)
  value = math.min(value, options.max or value)
  return decl.kind == "integer" and math.floor(value + 0.5) or value
end

-- Whether the Shape tool sizes a node by its components' own sizes: each component that has bounds has one. A node with another, such as
-- a sprite, is scaled, so its picture and its shape stay together.
local function sizedNode(components)
  local any = false
  for _, component in ipairs(components) do
    if component.info and component.info.bounds then
      if not component.sized then
        return false
      end
      any = true
    end
  end
  return any
end

-- How much longer a direction gets, a unit of x and y, as what holds it grows by a factor along each axis.
local function longer(fx, fy, x, y)
  return math.sqrt((fx * x) ^ 2 + (fy * y) ^ 2)
end

-- The sizes and points of a node's components, larger by a factor along each of the node's axes: a circle takes the smaller of the two,
-- so it stays in the box, an ellipse grows along its own, and a size of 0, as a text's that fits its letters, stays. A point on another
-- node stays too.
local function grown(components, fx, fy)
  local values = {}
  for _, component in ipairs(components) do
    local new = {}
    local function grow(property, factor)
      if property and property.value > 0 then
        put(new, component.values, property, fitted(property.decl, property.value * factor))
      end
    end
    local sizes = component.sizes
    grow(sizes.width, fx)
    grow(sizes.height, fy)
    for role, factor in pairs({ x = fx, y = fy }) do
      if sizes[role] then
        put(new, component.values, sizes[role], sizes[role].value * factor)
      end
    end
    if sizes.origin then
      put(new, component.values, sizes.origin, { x = sizes.origin.value.x * fx, y = sizes.origin.value.y * fy })
    end
    for _, radius in ipairs(component.radii) do
      grow(radius, math.min(fx, fy))
    end
    for _, ellipse in ipairs(component.ellipses) do
      local angle = ellipse.angle and ellipse.angle.value or 0
      grow(ellipse.radiusX, longer(fx, fy, math.cos(angle), math.sin(angle)))
      grow(ellipse.radiusY, longer(fx, fy, -math.sin(angle), math.cos(angle)))
    end
    for _, property in ipairs(component.sized and component.points or {}) do
      if property.on == nil then
        local points = {}
        for i, point in ipairs(pointsOf(property)) do
          points[i] = { x = point.x * fx, y = point.y * fy }
        end
        put(new, component.values, property, property.decl.kind == "list" and points or points[1])
      end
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
  d.place = { table.unpack(handle.placed.place) }
  self.drag = d.nodes[1] and d or nil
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
  local sizes = h.sizes or {}
  local fields, values = {}, {}
  -- how much larger the bounds are than a size, such as by a border; a size of 0 fits what it holds, so it starts from the bounds
  local function of(property, size)
    return property and property.value > 0 and size - property.value or 0
  end
  local overW, overH = of(sizes.width, rect[3]), of(sizes.height, rect[4])
  local function fit(property, over, size)
    return property and function(new)
      return fitted(property.decl, new - over) + over
    end or scales(size)
  end
  local l, t, w, tall = movedRect(rect, h.edges, x, y, ctrl, shift, fit(sizes.width, overW, rect[3]), fit(sizes.height, overH, rect[4]))
  local moved = { x = l - rect[1], y = t - rect[2] }
  if h.edges.x and sizes.width then
    put(values, h.values, sizes.width, fitted(sizes.width.decl, w - overW))
  elseif h.edges.x and rect[3] > 0 then
    fields.sclX = n.sclX * w / rect[3]
  end
  if h.edges.y and sizes.height then
    put(values, h.values, sizes.height, fitted(sizes.height.decl, tall - overH))
  elseif h.edges.y and rect[4] > 0 then
    fields.sclY = n.sclY * tall / rect[4]
  end
  -- The node's place stays as far along the rectangle as it was, so the place moves by what is left of the edges' move.
  local dx = l + (rect[3] > 0 and -rect[1] / rect[3] or 0) * w
  local dy = t + (rect[4] > 0 and -rect[2] / rect[4] or 0) * tall
  if sizes.origin then
    local origin = sizes.origin.value
    put(values, h.values, sizes.origin, { x = origin.x - moved.x, y = origin.y - moved.y })
    dx, dy = 0, 0
  end
  if sizes.x then
    put(values, h.values, sizes.x, sizes.x.value + moved.x)
    dx = 0
  end
  if sizes.y then
    put(values, h.values, sizes.y, sizes.y.value + moved.y)
    dy = 0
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
    local fx, fy = longer(kx, ky, ux, uy), longer(kx, ky, vx, vy)
    local change = { fields = { posX = n.posX + moveX, posY = n.posY + moveY } }
    if n.sized then
      change.values = grown(n.components, fx, fy)
    elseif n.scaled then
      change.fields.sclX, change.fields.sclY = n.sclX * fx, n.sclY * fy
    end
    d.changes[n.path] = change
  end
end

-- The drag of an ellipse's edges, in its own space: those across go with them, as its middle stays, so it may be flat, but never less.
-- Shift on a corner keeps its proportions.
local function sizeEllipse(d, x, y, ctrl, shift)
  local h, values = d.handle, {}
  local across, down = h.edges.x and h.ellipse.radiusX, h.edges.y and h.ellipse.radiusY
  local newX, newY = math.abs(tools.snap(x, ctrl, "x")), math.abs(tools.snap(y, ctrl, "y"))
  if shift and across and down and across.value > 0 and down.value > 0 then
    local factor = math.max(newX / across.value, newY / down.value)
    newX, newY = across.value * factor, down.value * factor
  end
  if across then
    put(values, h.values, across, fitted(across.decl, newX, 0))
  end
  if down then
    put(values, h.values, down, fitted(down.decl, newY, 0))
  end
  d.changes[d.nodes[1].path] = { values = { [h.type] = values } }
end

-- The drag of a point, to the grid's nearest while it snaps, or of a circle's edge, in steps of the grid's width.
local function movePoint(d, x, y, ctrl)
  local h, values = d.handle, {}
  local value
  if h.middle then
    value = fitted(h.property.decl, tools.snap(math.sqrt((x - h.middle[1]) ^ 2 + (y - h.middle[2]) ^ 2), ctrl, "x"))
  else
    value = { x = tools.snap(x, ctrl, "x"), y = tools.snap(y, ctrl, "y") }
  end
  if h.index then
    local list = format.copy(h.property.value)
    list[h.index] = value
    value = list
  end
  put(values, h.values, h.property, value)
  d.changes[d.nodes[1].path] = { values = { [h.type] = values } }
end

---The drag's step to a point of the panel, which the preview draws; the history gets it at the release.
---@param self onlr.editor.View
function shapetool.move(self, sx, sy, ctrl, shift)
  local d = self.drag --[[@as table]]
  local x, y = tools.worldToNode(d.place, self:toWorld(sx, sy))
  if d.box then
    sizeBox(d, x, y, ctrl, shift)
  elseif d.handle.ellipse then
    sizeEllipse(d, x, y, ctrl, shift)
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

-- Sets the points of a list of the chosen node, as one change.
local function setPoints(self, list, points, label)
  local values = {}
  put(values, list.values, list.property, points)
  project.setValues(self.file, { self.chosen[1] }, list.type, values, label)
end

-- A double click adds a point to a list: between the two neighbouring points whose line is under the pointer, or after the last, which
-- closes a polygon between its last corner and its first.
---@param self onlr.editor.View
function shapetool.addPoint(self, sx, sy, ctrl)
  local _, lists = shapetool.handles(self)
  if #lists == 0 then
    return false
  end
  local list, at = lists[1], #lists[1].points + 1
  for _, each in ipairs(lists) do
    for i = 2, #each.points do
      local ax, ay = self:toScreen(tools.nodeToWorld(each.placed, each.points[i - 1].x or 0, each.points[i - 1].y or 0))
      local bx, by = self:toScreen(tools.nodeToWorld(each.placed, each.points[i].x or 0, each.points[i].y or 0))
      local dx, dy = bx - ax, by - ay
      local length = dx * dx + dy * dy
      local f = length > 0 and math.max(0, math.min(1, ((sx - ax) * dx + (sy - ay) * dy) / length)) or 0
      if math.sqrt((ax + dx * f - sx) ^ 2 + (ay + dy * f - sy) ^ 2) <= 6 then
        list, at = each, i
      end
    end
  end
  local x, y = tools.worldToNode(list.placed.place, self:toWorld(sx, sy))
  local points = format.copy(list.points)
  table.insert(points, at, { x = tools.snap(x, ctrl, "x"), y = tools.snap(y, ctrl, "y") })
  setPoints(self, list, points, "Add a point")
  self.point = { type = list.type, name = list.property.name, index = at }
  return true
end

-- Delete removes the point that the user clicked last.
---@param self onlr.editor.View
function shapetool.removePoint(self)
  local p = self.point
  local _, lists = shapetool.handles(self)
  for _, list in ipairs(lists) do
    if p and list.type == p.type and list.property.name == p.name and list.points[p.index] then
      local points = format.copy(list.points)
      table.remove(points, p.index)
      setPoints(self, list, points, "Remove a point")
      self.point = nil
      return true
    end
  end
  return false
end

return shapetool
