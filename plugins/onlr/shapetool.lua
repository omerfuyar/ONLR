-- The node view's Shape tool (DESIGN 13.3): the handles of the chosen nodes, what a drag of one changes, and the points of a shape.
-- One chosen node has its handles in its own space. Several have one box around them, in the world, whose handles size them as one. In the
-- view of the running game, the tool changes the running node, and the inspector's Keep writes that into the node file (DESIGN 12.6).

local format = require("format")
local project = require("project")
local resolve = require("resolve")
local runners = require("runners")
local changes = require("runningchanges")
local tools = require("nodeviewtools")
local anchors = require("anchors")
local setby = require("setby")
local lineup = require("lineup")

-- the engine's types that have a size, with the properties that the tool drags, which the preview reads too
local SIZES = assert(loadfile(require("ecs").plugin.folder .. "runner/sizes.lua"))()

local shapetool = {}

---A component of the engine's with a size of its own, as onlr.shape (runner/sizes.lua).
---@class onlr.editor.Sized
---@field type string
---@field values table<string, any> the component's values, its defaults for those that it lacks
---@field decls table<string, table> the declarations of the properties that the tool drags, by their names, so far as they show with the
---values: a circle's radius, and not its width

---A handle: a point of a shape, a circle's radius, or the edges of a rectangle, in the space of what it is on.
---@class onlr.editor.Handle
---@field sized onlr.editor.Sized? the component that it sizes; nil on a node's bounds, which it scales, and on the box around several nodes
---@field name "radius"|"points"|nil the property of the radius or the point
---@field index integer? the point's place in the list
---@field middle number[]? a circle's middle, whose radius it sets
---@field edges {x: "l"|"r"|nil, y: "t"|"b"|nil}? the edges of rect that it moves
---@field rect number[]? the rectangle that it is on: its left, top, width and height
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

-- The components of a node that the tool sizes, in the order of SIZES; the one that a drag changes, here or in the inspector, with its
-- values of now, which the history gets at the release. The running game has them already.
---@param self onlr.editor.View
---@return onlr.editor.Sized[]
local function sizedOf(self, node, path)
  local list = {}
  for _, size in ipairs(SIZES) do
    local typeName = size.type
    local component, info = node.components[typeName], project.typeInfo(typeName)
    if component and info then
      local values, decls = resolve.withDefaults(self.live and component or component.values, info), {}
      local change = not self.live and self.drag and self.drag.kind == "shape" and self.drag.changes[path]
      for name, value in pairs(change and change.values and change.values[typeName] or {}) do
        values[name] = value
      end
      if not self.live and inspected and inspected.file == self.file and inspected.type == typeName then
        values[inspected.name] = inspected.value
      end
      for _, decl in ipairs(info.properties) do
        if size[decl.name] and resolve.matchesWhen((decl.options or {}).when, function(name) return values[name] end) then
          decls[decl.name] = decl
        end
      end
      list[#list + 1] = { type = typeName, values = values, decls = decls }
    end
  end
  return list
end

-- The bounds of a component of a node, in the node's space.
---@param placed table what the view has of the node
---@param sized onlr.editor.Sized
---@return number[]?
local function boundsOf(placed, sized)
  return placed.parts and placed.parts[sized.type] or placed.rect
end

-- The bounds of a component with other values, in place of those that it has.
---@param sized onlr.editor.Sized
---@param bounds number[] its bounds now
---@param values table<string, any> the other values alone
---@return number[]
local function boundsWith(sized, bounds, values)
  local decls, all = sized.decls, setmetatable({}, { __index = sized.values })
  for name, value in pairs(values) do
    all[name] = value
  end
  if decls.points then
    local x1, y1, x2, y2
    for _, point in ipairs(all.points) do
      local x, y = point.x or 0, point.y or 0
      x1, y1, x2, y2 = math.min(x1 or x, x), math.min(y1 or y, y), math.max(x2 or x, x), math.max(y2 or y, y)
    end
    return x1 and { x1, y1, x2 - x1, y2 - y1 } or bounds
  elseif decls.radius then
    return { -all.origin.x - all.radius, -all.origin.y - all.radius, all.radius * 2, all.radius * 2 }
  elseif decls.origin then
    return { -all.origin.x, -all.origin.y, all.width, all.height }
  end
  return { decls.x and all.x or bounds[1], decls.y and all.y or bounds[2], all.width > 0 and all.width or bounds[3], decls.height and all.height or bounds[4] }
end

-- Keeps an anchored node where a change of its components' values leaves it, as the side of its box that its position counts from moves with
-- them (DESIGN 10): adds its position to the change.
---@param n table the node as it was: its sides, its box, its components, its bounds, its place and its scale
---@param change { fields: table<string, number>?, values: table<string, table>? }
---@param values table<string, table>? the new values by type, each whole, when the change has a part of one
local function hold(n, change, values)
  if not n.sides then
    return
  end
  local box = n.box
  for _, sized in ipairs(n.list) do
    local new, bounds = (values or change.values or {})[sized.type], n.bounds[sized.type]
    if new and bounds then
      box = anchors.boxWith(box, bounds, boundsWith(sized, bounds, new))
    end
  end
  change.fields = change.fields or {}
  anchors.hold(n, change.fields, box)
end

-- Which sides of a node a drag sizes, of its component of a type: none that its onlr.anchor stretches along, and none that another component sets, as
-- a suit.layout with Fit does (DESIGN 13.3).
---@param self onlr.editor.View
---@param typeName string? nil for a node that is scaled
---@return boolean across, boolean down
local function freeSides(self, node, typeName)
  local sides = anchors.sidesOf(node, self.live) or {}
  local function isFree(i, name)
    return sides[i] ~= "stretch" and not (typeName and setby.why({ node }, typeName, name, self.live))
  end
  return isFree(1, "width"), isFree(2, "height")
end

-- What a node is as a drag begins, or before a change of its points.
---@param self onlr.editor.View
---@param node table
---@param placed table what the view has of it
local function held(self, node, placed)
  local list, bounds = sizedOf(self, node, placed.path), {}
  for _, sized in ipairs(list) do
    bounds[sized.type] = boundsOf(placed, sized)
  end
  local across, down = freeSides(self, node, list[1] and list[1].type)
  return {
    path = placed.path, node = node, list = list, bounds = bounds, sides = anchors.sidesOf(node, self.live), box = anchors.boxOf(placed),
    across = across, down = down,
    posX = node.posX, posY = node.posY, rot = node.rot, sclX = node.sclX, sclY = node.sclY,
  }
end

-- Adds the handles on a rectangle: on the edges that a drag may move, and at the corners between two of them. sized is the component whose
-- size they set, none where they scale.
local function onRect(handles, placed, rect, across, down, sized)
  local at = { l = rect[1], r = rect[1] + rect[3], t = rect[2], b = rect[2] + rect[4] }
  for _, e in ipairs(EDGES) do
    if (across or not e[1]) and (down or not e[2]) then
      handles[#handles + 1] = {
        sized = sized, placed = placed, edges = { x = e[1], y = e[2] }, rect = rect,
        x = e[1] and at[e[1]] or (at.l + at.r) / 2, y = e[2] and at[e[2]] or (at.t + at.b) / 2,
      }
    end
  end
end

-- The handles of the one chosen node, in its space, and its shape while it has points, to which a double click adds one. Of a component
-- with a size of its own, they set that size: the sides of its bounds, a circle's edge, or each point. A node with none, such as a
-- sprite's, has them on its bounds, which scale it.
---@return onlr.editor.Handle[] handles, onlr.editor.Sized? pointed
local function nodeHandles(self, path)
  local placed = self.byPath[path]
  local node = placed and tools.nodeOf(self, path)
  if not node then
    return {}
  end
  local handles, pointed = {}, nil
  local list = sizedOf(self, node, path)
  for _, sized in ipairs(list) do
    local decls, values = sized.decls, sized.values
    local rect = boundsOf(placed, sized)
    local across, down = freeSides(self, node, sized.type)
    if decls.width and rect then
      onRect(handles, placed, rect, across, down and decls.height ~= nil, sized)
    elseif decls.radius then
      local x, y = -values.origin.x, -values.origin.y
      handles[#handles + 1] = { sized = sized, name = "radius", placed = placed, middle = { x, y }, x = x + values.radius, y = y }
    elseif decls.points then
      pointed = sized
      for i, point in ipairs(values.points) do
        handles[#handles + 1] = { sized = sized, name = "points", index = i, placed = placed, x = point.x or 0, y = point.y or 0 }
      end
    end
  end
  if not list[1] and placed.rect then
    local across, down = freeSides(self, node)
    onRect(handles, placed, placed.rect, across, down)
  end
  return handles, pointed
end

---Why the one chosen node has no handles for its size, which another component sets whole, as a suit.layout with Fit does; nil when it has some.
---@param self onlr.editor.View
---@return string?
function shapetool.whyNone(self)
  local node = #self.chosen == 1 and project.tool() == "shape" and tools.nodeOf(self, self.chosen[1])
  if not node or not node.components["onlr.shape"] or (shapetool.handles(self))[1] then
    return nil
  end
  return setby.why({ node }, "onlr.shape", "width", self.live, "its size") or setby.why({ node }, "onlr.shape", "height", self.live, "its size")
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

---The Shape tool's handles, the last drawn first under the pointer, and the chosen node's shape while it has points.
---@param self onlr.editor.View
---@return onlr.editor.Handle[] handles, onlr.editor.Sized? pointed
function shapetool.handles(self)
  if not self.live and not self.file then
    return {}
  elseif #self.chosen == 1 then
    return nodeHandles(self, self.chosen[1])
  end
  local handles, box = {}, shapetool.box(self)
  if box then
    onRect(handles, { place = tools.IDENTITY }, box, box[3] > 0, box[4] > 0)
  end
  return handles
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
---@param a onlr.editor.Handle?
---@param b onlr.editor.Handle?
function shapetool.sameHandle(a, b)
  if not a or not b or (a.sized and a.sized.type) ~= (b.sized and b.sized.type) or a.name ~= b.name or a.index ~= b.index then
    return false
  end
  return (a.edges and a.edges.x) == (b.edges and b.edges.x) and (a.edges and a.edges.y) == (b.edges and b.edges.y)
end

---Where the handles are in the panel, by a name for each, for a test: "onlr.text:r" for the right edge of a text, "bounds:lt" for the left
---top corner of a node's bounds, "box:b" for the bottom of the box around several nodes, "onlr.shape:radius" for a circle's edge, and
---"onlr.shape:points:2" for a point.
---@param self onlr.editor.View
---@return table<string, {x: number, y: number}>
function shapetool.places(self)
  local places = {}
  for _, h in ipairs((shapetool.handles(self))) do
    local name = h.sized and h.sized.type or shapetool.box(self) and "box" or "bounds"
    name = name .. (h.name and ":" .. h.name or "")
    name = name .. (h.edges and ":" .. (h.edges.x or "") .. (h.edges.y or "") or h.index and ":" .. h.index or "")
    local x, y = self:toScreen(tools.nodeToWorld(h.placed, h.x, h.y))
    places[name] = { x = x, y = y }
  end
  return places
end

-- Dragging a handle

-- A size that a property takes: between its least and its most, and never below one pixel, as 0 may mean another thing, such as a text
-- that does not break its lines.
local function fitted(decl, value)
  local options = decl.options or {}
  return math.min(math.max(value, options.min or 0, 1), options.max or math.huge)
end

-- How much longer a direction gets, a unit of x and y, as what holds it grows by a factor along each axis.
local function longer(fx, fy, x, y)
  return math.sqrt((fx * x) ^ 2 + (fy * y) ^ 2)
end

-- The sizes and points of a node's components, larger by a factor along each of the node's axes: a circle takes the smaller of the two,
-- so it stays in the box, and a size of 0, as a text's that fits its letters, stays.
---@param list onlr.editor.Sized[]
local function grown(list, fx, fy)
  local values = {}
  for _, sized in ipairs(list) do
    local decls, had, new = sized.decls, sized.values, {}
    local function grow(name, factor)
      if decls[name] and had[name] > 0 then
        new[name] = fitted(decls[name], had[name] * factor)
      end
    end
    grow("width", fx)
    grow("height", fy)
    grow("radius", math.min(fx, fy))
    if decls.x then
      new.x, new.y = had.x * fx, had.y * fy
    end
    if decls.origin then
      -- a circle stays round, so its middle goes as far as its edge does
      local across, down = decls.radius and math.min(fx, fy) or fx, decls.radius and math.min(fx, fy) or fy
      new.origin = { x = had.origin.x * across, y = had.origin.y * down }
    end
    if decls.points then
      new.points = {}
      for i, point in ipairs(had.points) do
        new.points[i] = { x = (point.x or 0) * fx, y = (point.y or 0) * fy }
      end
    end
    values[sized.type] = next(new) and new or nil
  end
  return next(values) and values or nil
end

-- The chosen nodes' paths, each after those of the nodes above it.
---@param self onlr.editor.View
---@return string[]
local function inOrder(self)
  local depth, paths = {}, {}
  for i, path in ipairs(self.chosen) do
    local placed, level = self.byPath[path], 0 ---@type table?, integer
    while placed do
      placed, level = tools.above(self, placed), level + 1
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
  local d = { kind = "shape", handle = handle, nodes = {}, changes = {} }
  local movedBy = {} -- the node, for each path that the drag moves, of the nodes of the box
  for _, path in ipairs(inOrder(self)) do
    local node, placed = tools.nodeOf(self, path), self.byPath[path]
    if node and placed then
      -- the nearest node above it that is chosen too: one that is scaled carries this node with it, and one whose own sizes grow only
      -- moves it
      local parent = tools.above(self, placed)
      local above, holder = parent, nil
      while above and not holder do
        holder = movedBy[above.path]
        above = tools.above(self, above)
      end
      local n = held(self, node, placed)
      -- a node that shows more than its components with a size, such as a sprite beside its shape, is scaled, so they stay together
      n.sized = placed.sized == true
      -- a node that shows nothing and holds nothing, such as a place where enemies start, only moves
      n.scaled = placed.rect ~= nil or node.children ~= nil and #node.children > 0
      n.holder, n.carried = holder, holder ~= nil and (holder.carried or not holder.sized)
      n.place, n.parentPlace = { table.unpack(placed.place) }, parent and parent.place or tools.IDENTITY
      movedBy[path] = n
      if not n.carried then
        d.nodes[#d.nodes + 1] = n
      end
    end
  end
  d.box = #self.chosen > 1 and handle.rect or nil
  d.place = { table.unpack(handle.placed.place) }
  -- a drag that sets a component's values alone leaves the node's place to the running game, which may move it meanwhile
  local decls = handle.sized and handle.sized.decls or {}
  d.follows = handle.name ~= nil or decls.origin ~= nil or decls.x ~= nil
  -- the dragged edges go onto lines (DESIGN 13.3), but those of a node that is turned, which are along none
  local p, edges = d.place, handle.edges
  if edges and math.abs(p[2]) + math.abs(p[3]) < 1e-6 * (math.abs(p[1]) + math.abs(p[4])) then
    local paths = {}
    for path in pairs(movedBy) do
      paths[#paths + 1] = path
    end
    local of = lineup.start(self, paths)
    if of then
      -- a node that is scaled by less than 0 has its left edge at the right
      of.x = edges.x and ((edges.x == "l") == (p[1] > 0) and "l" or "r") or nil
      of.y = edges.y and ((edges.y == "t") == (p[4] > 0) and "t" or "b") or nil
      -- the others in its row make room for a node as it grows, so they are no place to go to
      for _, path in ipairs(paths) do
        local arranger = tools.arrangerOf(self, path)
        for _, other in ipairs(arranger and arranger.children or {}) do
          of.moving[other.path] = of.moving[other.path] or not anchors.sidesOf(other)
        end
      end
    end
    d.lineUp = of
  end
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

-- The drag of one node's edges, in its space at the press. The component's size changes, or the node's scale where it has none; and what
-- says where the rectangle lies, so the edges across stay where they are.
local function sizeNode(d, x, y, ctrl, shift)
  local h, n, rect = d.handle, d.nodes[1], d.handle.rect --[[@as table]]
  local decls, had = h.sized and h.sized.decls or {}, h.sized and h.sized.values or {}
  local fields, values = {}, {}
  local function fit(name, size)
    return decls[name] and function(new)
      return fitted(decls[name], new)
    end or scales(size)
  end
  local l, t, w, tall = movedRect(rect, h.edges, x, y, ctrl, shift, fit("width", rect[3]), fit("height", rect[4]))
  d.rect = { l, t, w, tall }
  if h.edges.x and decls.width then
    values.width = w
  elseif h.edges.x and rect[3] > 0 then
    fields.sclX = n.sclX * w / rect[3]
  end
  if h.edges.y and decls.height then
    values.height = tall
  elseif h.edges.y and rect[4] > 0 then
    fields.sclY = n.sclY * tall / rect[4]
  end
  if decls.origin then
    -- the node's place stays where it is in the shape
    values.origin = { x = had.origin.x - (l - rect[1]), y = had.origin.y - (t - rect[2]) }
  elseif decls.x then
    values.x, values.y = had.x + l - rect[1], had.y + t - rect[2]
  else
    -- the node's place stays as far along the rectangle as it was, so it moves by what is left of the edges' move
    local dx = (l + (rect[3] > 0 and -rect[1] / rect[3] or 0) * w) * n.sclX
    local dy = (t + (rect[4] > 0 and -rect[2] / rect[4] or 0) * tall) * n.sclY
    local cos, sin = math.cos(n.rot), math.sin(n.rot)
    fields.posX, fields.posY = n.posX + dx * cos - dy * sin, n.posY + dx * sin + dy * cos
  end
  d.changes[n.path] = { fields = fields, values = h.sized and { [h.sized.type] = values } or nil }
  hold(n, d.changes[n.path])
end

-- The drag of the box around several nodes: each keeps its place in it, and grows as it does. A node that is turned grows along its own
-- axes by as much as the box makes them longer.
local function sizeBox(d, x, y, ctrl, shift)
  local rect = d.handle.rect
  local l, t, w, h = movedRect(rect, d.handle.edges, x, y, ctrl, shift, scales(rect[3]), scales(rect[4]))
  d.box, d.rect = { l, t, w, h }, { l, t, w, h }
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
    -- a side that another component sets, such as an anchor that stretches it, grows with what that goes by
    fx, fy = n.across and fx or 1, n.down and fy or 1
    local change = { fields = { posX = n.posX + moveX, posY = n.posY + moveY } }
    if n.sized then
      change.values = grown(n.list, fx, fy)
    elseif n.scaled then
      change.fields.sclX, change.fields.sclY = n.sclX * fx, n.sclY * fy
    end
    d.changes[n.path] = change
    hold(n, change)
  end
end

-- The drag of a point, to the grid's nearest while it snaps, or of a circle's edge, in steps of the grid's width.
local function movePoint(d, x, y, ctrl, live)
  local h, n = d.handle, d.nodes[1]
  local value, whole
  if h.middle then
    value = fitted(h.sized.decls.radius, tools.snap(math.sqrt((x - h.middle[1]) ^ 2 + (y - h.middle[2]) ^ 2), ctrl, "x"))
  else
    whole = format.copy(h.sized.values.points)
    whole[h.index] = { x = tools.snap(x, ctrl, "x"), y = tools.snap(y, ctrl, "y") }
    -- the running game gets this point alone, as its scripts may move the others meanwhile
    value = live and { [h.index] = whole[h.index] } or whole
  end
  d.changes[n.path] = { values = { [h.sized.type] = { [h.name] = value } } }
  hold(n, d.changes[n.path], { [h.sized.type] = { [h.name] = whole or value } })
end

---The drag's step to a point of the panel, which the preview or the running game draws; the history gets a node file's at the release.
---@param self onlr.editor.View
function shapetool.move(self, sx, sy, ctrl, shift)
  local d = self.drag --[[@as table]]
  local now = self.live and d.follows and self.byPath[d.nodes[1].path]
  local place, wx, wy = now and now.place or d.place, self:toWorld(sx, sy)
  -- with Shift on a corner, both sides grow by one amount, so neither edge goes where it is pulled
  local of = not (shift and d.handle.edges and d.handle.edges.x and d.handle.edges.y) and d.lineUp or nil
  local overX, overY = 0, 0
  if of and not tools.snapping(ctrl) then
    overX, overY = lineup.pull(self, of, wx, wy, wx, wy)
  end
  local x, y = tools.worldToNode(place, wx + overX, wy + overY)
  x, y = overX ~= 0 and tools.round(x) or x, overY ~= 0 and tools.round(y) or y
  if d.box then
    sizeBox(d, x, y, ctrl, shift)
  elseif d.handle.edges then
    sizeNode(d, x, y, ctrl, shift)
  else
    movePoint(d, x, y, ctrl, self.live)
  end
  d.lines = nil
  if of then
    local l, t, r, b = lineup.around({ place = place, rect = d.rect })
    d.lines = lineup.lines(self, of, l, t, r, b)
  end
  for _, n in ipairs(d.nodes) do
    local change = d.changes[n.path]
    if self.live then
      changes.set("view", n.node, change, true)
    else
      runners.change(self.file, n.path, change.fields, change.values)
    end
  end
end

---The drag's end: what it changed is one record of the history. The running game has it already, and the inspector's Keep offers it.
---@param self onlr.editor.View
---@param d table the drag
function shapetool.drop(self, d)
  if self.live then
    for _, n in ipairs(d.nodes) do
      changes.set("view", n.node, d.changes[n.path] or {})
    end
  elseif next(d.changes) then
    project.setNodes(self.file, d.changes, (d.handle.edges or d.handle.middle) and "Size" or "Move a point")
  end
end

-- The points of a shape

-- Adds a point to the chosen node's shape, or takes one out, as one change of its file; or of the running game, as its list's + and × in the
-- inspector do.
---@param sized onlr.editor.Sized
---@param index integer the point's place in the list
---@param point {x: number, y: number}? the one to add; nil takes out the one there
local function changePoints(self, sized, index, point)
  local path = self.chosen[1]
  if self.live then
    local node = tools.nodeOf(self, path) --[[@as table]]
    if point then
      changes.addItem(node, sized.type, { "points", index }, point)
    else
      changes.removeItem(node, sized.type, { "points", index })
    end
    return
  end
  local points = format.copy(sized.values.points)
  if point then
    table.insert(points, index, point)
  else
    table.remove(points, index)
  end
  local change = { values = { [sized.type] = { points = points } } }
  hold(held(self, tools.nodeOf(self, path) --[[@as table]], self.byPath[path]), change)
  project.setNodes(self.file, { [path] = change }, point and "Add a point" or "Remove a point")
end

-- A double click adds a point to the chosen node's shape: between the two neighbouring points whose line is under the pointer, or after
-- the last, which closes a polygon between its last corner and its first.
---@param self onlr.editor.View
function shapetool.addPoint(self, sx, sy, ctrl)
  local _, sized = shapetool.handles(self)
  if not sized then
    return false
  end
  local placed, points = self.byPath[self.chosen[1]], sized.values.points
  local at = #points + 1
  for i = 2, #points do
    local ax, ay = self:toScreen(tools.nodeToWorld(placed, points[i - 1].x or 0, points[i - 1].y or 0))
    local bx, by = self:toScreen(tools.nodeToWorld(placed, points[i].x or 0, points[i].y or 0))
    local dx, dy = bx - ax, by - ay
    local length = dx * dx + dy * dy
    local f = length > 0 and math.max(0, math.min(1, ((sx - ax) * dx + (sy - ay) * dy) / length)) or 0
    if math.sqrt((ax + dx * f - sx) ^ 2 + (ay + dy * f - sy) ^ 2) <= 6 then
      at = i
    end
  end
  local x, y = tools.worldToNode(placed.place, self:toWorld(sx, sy))
  changePoints(self, sized, at, { x = tools.snap(x, ctrl, "x"), y = tools.snap(y, ctrl, "y") })
  self.point = { sized = sized, name = "points", index = at }
  return true
end

-- Delete removes the point that the user clicked last.
---@param self onlr.editor.View
function shapetool.removePoint(self)
  local p = self.point
  local _, sized = shapetool.handles(self)
  if not (p and sized and p.name == "points" and sized.values.points[p.index]) then
    return false
  end
  changePoints(self, sized, p.index)
  self.point = nil
  return true
end

return shapetool
