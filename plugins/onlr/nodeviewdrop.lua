-- What is dropped on the node view, and where it goes (DESIGN 13.3): an image makes a node with a sprite of it, and a picture of the Sheet panel one
-- with a sprite of that part (13.14), a node file an instance, a part its nodes (13.16), and a script a component of the node under the pointer. Over a node that arranges what is under it, such as a row, they go into
-- it, at their place among its nodes; elsewhere they go under the file's first node, at the pointer.

local project = require("project")
local format = require("format")
local runners = require("runners")
local console = require("console")
local edits = require("projectedits")
local parts = require("parts")
local anchors = require("anchors")
local lineup = require("lineup")
local screens = require("screens")
local tools = require("nodeviewtools")

local viewdrop = {}

---Where a drop puts its nodes, which the view shows while something is dragged over it.
---@class onlr.editor.Landing
---@field parent onlr.editor.Node the node that they go under
---@field index integer? the place of the first among the nodes that its own list writes; nil for the end
---@field x number the pointer's place in its space
---@field y number
---@field holder table? what the view has of it, when it arranges what is under it
---@field line number[]? where they go in it, a line in its space: x1, y1, x2, y2
---@field box number[]? the rectangle in its space that a part takes, which the view draws while the project lacks its package: x, y, width, height
---@field lines number[][]? the lines of what a part is in line with there, in the world

-- The room between a line that marks a place at the end of a row and the node beside it, in the row's space.
local BESIDE = 4

-- A node's rectangle in the space of another one, whose place is given.
---@return number x1, number y1, number x2, number y2
local function rectIn(place, placed)
  local r = placed.rect
  local x1, y1, x2, y2
  for _, corner in ipairs({ { r[1], r[2] }, { r[1] + r[3], r[2] }, { r[1], r[2] + r[4] }, { r[1] + r[3], r[2] + r[4] } }) do
    local x, y = tools.worldToNode(place, tools.nodeToWorld(placed, corner[1], corner[2]))
    x1, y1, x2, y2 = math.min(x1 or x, x), math.min(y1 or y, y), math.max(x2 or x, x), math.max(y2 or y, y)
  end
  return x1, y1, x2, y2
end

-- The place among the nodes that a node arranges for a point in its space, before the first of them whose middle is past the point, and the line
-- that marks it. Whether they stand side by side or below each other is what the arranging component says, or else shows in where they are; for one
-- alone, in the side of the node that it fills less. Nothing for a node that holds none yet.
---@param self onlr.editor.View
---@param node onlr.editor.Node
---@param x number
---@param y number
---@return integer? index
---@return number[]? line
local function among(self, node, x, y)
  local place = self.byPath[node.path].place
  local items, low, high = {}, math.huge, -math.huge
  for _, child in ipairs(node.children) do
    local placed = self.byPath[child.path]
    if placed and placed.rect and not anchors.sidesOf(child) then
      local x1, y1, x2, y2 = rectIn(place, placed)
      items[#items + 1] = { node = child, from = { x1, y1 }, to = { x2, y2 } }
    end
  end
  if #items == 0 then
    return nil, nil
  end
  local first, last, own = items[1], items[#items], self.byPath[node.path].rect
  local function apart(axis)
    return math.abs(last.from[axis] + last.to[axis] - first.from[axis] - first.to[axis])
  end
  local function fills(axis)
    return own and own[axis + 2] > 0 and (first.to[axis] - first.from[axis]) / own[axis + 2] or 1
  end
  local _, way = edits.holds(node)
  local sideBySide = way == "row" or way ~= "column" and (#items > 1 and apart(1) > apart(2) or #items == 1 and fills(1) < fills(2))
  local along, across = sideBySide and 1 or 2, sideBySide and 2 or 1
  local point, at = sideBySide and x or y, #items + 1
  for i = #items, 1, -1 do
    local item = items[i]
    at = point < (item.from[along] + item.to[along]) / 2 and i or at
    low, high = math.min(low, item.from[across]), math.max(high, item.to[across])
  end
  local before, after = items[at - 1], items[at]
  local mark = before and after and (before.to[along] + after.from[along]) / 2 or before and before.to[along] + BESIDE or after.from[along] - BESIDE
  local index = after and edits.placeBeside(after.node) or edits.placeBeside(before.node, true)
  return index, sideBySide and { mark, low, mark, high } or { low, mark, high, mark }
end

-- Where a drop at a point of the panel puts its nodes; nil for a file that does not load.
---@param self onlr.editor.View
---@param sx number
---@param sy number
---@return onlr.editor.Landing?
local function landingAt(self, sx, sy)
  local tree = project.tree(self.file)
  if not tree.first then
    return nil
  end
  local wx, wy = self:toWorld(sx, sy)
  for _, path in ipairs(self:hits(sx, sy)) do
    local node, placed = tree.index[path], self.byPath[path]
    if node and placed and not node.broken and edits.holds(node) then
      local x, y = tools.worldToNode(placed.place, wx, wy)
      local index, line = among(self, node, x, y)
      return { parent = node, index = index, x = x, y = y, holder = placed, line = line }
    end
  end
  local first = self.byPath[tree.first.path]
  local x, y = tools.worldToNode(first and first.place or tools.IDENTITY, wx, wy)
  return { parent = tree.first, x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
end

-- The landing of a drag or a drop, whose event counts in pixels.
---@param self onlr.editor.View
local function landingOf(self, event)
  return landingAt(self, event.x / self.scale, event.y / self.scale)
end

-- The place of a dropped image or node file, snapped as a moved node is.
---@param landing onlr.editor.Landing
---@return number x, number y
local function placeIn(landing)
  return tools.snap(landing.x, false, "x"), tools.snap(landing.y, false, "y")
end

-- What the position of an anchored node under the file's first node counts from, in that one's space (DESIGN 10): that one's own box, else the
-- part of the game's screen that a phone leaves free.
---@param self onlr.editor.View
---@param first onlr.editor.Node
---@return number[]
local function areaUnder(self, first)
  local placed = self.byPath[first.path]
  local box = placed and not first.components["onlr.screen"] and anchors.boxOf(placed)
  if box and box[3] > 0 and box[4] > 0 then
    return box
  end
  local area = self.screen and screens.free(self.screen) or { 0, 0, 0, 0 }
  local place = placed and placed.place or tools.IDENTITY
  local x1, y1 = tools.worldToNode(place, area[1], area[2])
  local x2, y2 = tools.worldToNode(place, area[1] + area[3], area[2] + area[4])
  return { math.min(x1, x2), math.min(y1, y2), math.abs(x2 - x1), math.abs(y2 - y1) }
end

-- Gives a part that lands on the screen its place: its middle at the pointer, or where it is in line with what is near, as a dragged node is.
---@param self onlr.editor.View
---@param landing onlr.editor.Landing
---@param entry table
---@return number[] area what its position counts from
local function placePart(self, landing, entry)
  local area = areaUnder(self, landing.parent)
  local parent, box = self.byPath[landing.parent.path], parts.boxOf(entry)
  local of = not tools.snapping() and lineup.start(self, {})
  if of then
    local place = parent and parent.place or tools.IDENTITY
    local l, t, r, b = lineup.around({ place = place, rect = { landing.x - box[3] / 2, landing.y - box[4] / 2, box[3], box[4] } })
    local x, y = lineup.pull(self, of, l, t, r, b)
    x, y = tools.worldToNode({ place[1], place[2], place[3], place[4], 0, 0 }, x, y)
    landing.x, landing.y = landing.x + x, landing.y + y
  end
  parts.placeAt(entry, area, landing.x, landing.y, function(value, axis)
    return tools.snap(value, false, axis)
  end)
  return area
end

-- The entry of a part as it lands on the screen, for the ghost, which is no child of the first node and so is put at its place without an anchor;
-- and the rectangle that it takes.
---@param self onlr.editor.View
---@param landing onlr.editor.Landing
---@param part onlr.editor.Part
---@return table? entry
---@return number[]? box
local function ghostPart(self, landing, part)
  local entry = parts.nodeOf(part)
  if not entry then
    return nil, nil
  end
  local area = placePart(self, landing, entry)
  entry.format = nil
  local box, parent = anchors.take(entry, area, parts.boxOf(entry)), self.byPath[landing.parent.path]
  local of = lineup.start(self, {})
  landing.lines = of and lineup.lines(self, of, lineup.around({ place = parent and parent.place or tools.IDENTITY, rect = box })) or nil
  return entry, box
end

-- Shows, while something is dragged over the view, what its drop makes, and where (DESIGN 13.3): each image a sprite, each node file an instance,
-- and a part itself, half seen at the place where it lands, which the preview draws as a node file of their nodes; over a row, its outline and a
-- line at the place among its nodes. A file from outside the project, which a drop asks to copy in first, shows nothing; nil, at the drag's
-- leave, takes all of it away.
---@param self onlr.editor.View
function viewdrop.over(self, event)
  local external = event ~= nil and not self.live and self.file ~= nil and event.dataType == "file-list"
    and type(event.value) == "table" and #event.value == 0
  if (external or nil) ~= self.externalDrop then
    self.externalDrop = external or nil
    self.panel:redraw()
  end
  local landing = event and not self.live and self.file and type(event.value) == "table" and landingOf(self, event) or nil
  local children = {}
  if landing and event.dataType == "onlr.part" then
    local part = parts.find(event.value.owner .. "." .. event.value.name)
    if part and not landing.holder then
      children[1], landing.box = ghostPart(self, landing, part)
      -- the preview knows none of its types yet, so the view draws where it goes
      children[1] = not part.lacking and children[1] or nil
      landing.box = part.lacking and landing.box or nil
    end
  elseif landing and event.dataType == "onlr.picture" then
    local value = event.value
    local x, y = placeIn(landing)
    children[1] = not landing.holder and { id = "g1", name = "Ghost", posX = x, posY = y,
      components = { onlr = { sprite = { image = value.image, quad = value.quad, origin = value.origin } } } } or nil
  elseif landing then
    local x, y = placeIn(landing)
    local folder, scripts = project.folder(), 0
    for i, path in ipairs(event.value) do
      local inside = path:sub(1, #folder) == folder and path:sub(#folder + 1) or (not path:match("^/") and not path:match("^%a:[/\\]") and path)
      if inside and project.isNodeFile(inside) and inside ~= self.file then
        -- the instance's first node lands at the place, keeping its own turn and scale, as addInstance sets its place
        local base = project.file(inside)
        local data = base and base.data or {}
        children[#children + 1] = { id = "g" .. i, name = "Ghost", posX = x - (data.posX or 0), posY = y - (data.posY or 0),
          children = { { id = "i" .. i, instance = { base = inside } } } }
      elseif inside and project.isImage(inside) then
        children[#children + 1] = { id = "g" .. i, name = "Ghost", posX = x, posY = y, components = { onlr = { sprite = { image = inside } } } }
      elseif project.typeOfFile(path) then
        scripts = scripts + 1
      end
    end
    -- a script goes to the node under the pointer, not among those of a row
    landing = (#children > 0 or #event.value == 0 or scripts < #event.value) and landing or nil
    -- what a row arranges stands where the row puts it
    children = landing and not landing.holder and children or {}
  end
  if landing or self.landing then
    self.landing = landing
    self.panel:redraw()
  end
  runners.setGhost(self.id, #children > 0 and format.write({ format = 1, id = "ghost", name = "Ghost", children = children }, "node") or false)
end

-- Puts a part at a point of the panel, as a drop of it does.
---@param self onlr.editor.View
---@param part onlr.editor.Part
---@param sx number
---@param sy number
function viewdrop.addPart(self, part, sx, sy)
  local landing = landingAt(self, sx, sy)
  if not landing then
    return
  end
  local _, message = parts.add(self.file, part, landing.parent, landing.index, function(entry)
    placePart(self, landing, entry)
  end)
  if message then
    console.add(message, "warn", nil, "onlr")
  end
end

---@param self onlr.editor.View
function viewdrop.drop(self, event)
  if self.externalDrop or self.landing then
    self.externalDrop, self.landing = nil, nil
    self.panel:redraw()
  end
  if self.live then
    console.add("The node view shows the running game. Drop on it after Stop.", "warn", nil, "onlr")
    return
  end
  if not self.file or type(event.value) ~= "table" then
    return
  end
  local sx, sy = event.x / self.scale, event.y / self.scale
  if event.dataType == "onlr.part" then
    local part = parts.find(event.value.owner .. "." .. event.value.name)
    if part then
      viewdrop.addPart(self, part, sx, sy)
    end
    return
  end
  local landing = landingAt(self, sx, sy)
  if not landing then
    return
  end
  -- a script goes to the node under the pointer, and the other files to the place; a row places what is put into it, so its nodes need none
  local x, y = placeIn(landing)
  local to = { node = self:hits(sx, sy)[1], parent = landing.parent.path, index = landing.index, x = landing.holder and 0 or x, y = landing.holder and 0 or y }
  local made = event.dataType == "onlr.picture" and project.dropPicture(self.file, event.value, to) or project.dropFiles(self.file, event.value, to)
  if #made > 0 then
    self:choose(made)
  end
end

return viewdrop
