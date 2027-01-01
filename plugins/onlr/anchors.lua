-- What the editor knows of onlr.anchor, from whose side a node's position counts (DESIGN 10): the node view's tools keep a node where a drag
-- puts it, though the side of its own box moves as its size changes (13.3), and the inspector keeps it where it is as it gets another side
-- (13.4).

local format = require("format")
local resolve = require("resolve")

local anchors = {}

local ANCHOR, SHAPE = "onlr.anchor", "onlr.shape"

-- Each axis: the anchor's property with its sides, and the node's fields of it.
local AXES = {
  { name = "align", sides = { "left", "center", "right" }, position = "posX", scale = "sclX" },
  { name = "valign", sides = { "top", "middle", "bottom" }, position = "posY", scale = "sclY" },
}

-- How far along a box each side is, as the engine's anchor has it.
local ALONG = { left = 0, top = 0, stretch = 0, center = 0.5, middle = 0.5, right = 1, bottom = 1 }

-- What a node's position is, by the side that it counts from.
local POSITIONS = {
  left = "Horizontal position, from the left side of the screen or the box it is in",
  center = "Horizontal position, from the middle of the screen or the box it is in",
  right = "Horizontal position, from the right side of the screen or the box it is in",
  top = "Vertical position, from the top of the screen or the box it is in",
  middle = "Vertical position, from the middle of the screen or the box it is in",
  bottom = "Vertical position, from the bottom of the screen or the box it is in",
}
local MARGINS = { "Space to the left and the right side of the screen or the box it is in", "Space to the top and the bottom of the screen or the box it is in" }

---What the preview and the running game send of an anchored node, both in its parent's space (runner/treeview.lua).
---@class onlr.editor.Anchored
---@field area number[] what the position counts from: x, y, width and height
---@field box number[] the node's own box, where it is

---The sides that a node's position counts from, across and down; nil for a node without an anchor that is on.
---@param node table? of its node file's tree, or as the running game sent it
---@param live boolean?
---@return string[]?
function anchors.sidesOf(node, live)
  local component = node and node.components[ANCHOR]
  local values = component and (live and component or component.values)
  if not values or values.enabled == false then
    return nil
  end
  return { values.align or "left", values.valign or "top" }
end

---The box of a node that its anchor puts at a side, in the node's space: its shape's, while that has a size, else the one around all that it
---shows.
---@param placed table what a node view has of the node
---@return number[]
function anchors.boxOf(placed)
  local shape = placed.parts and placed.parts[SHAPE]
  if shape and shape[3] > 0 and shape[4] > 0 then
    return shape
  end
  return placed.rect or { 0, 0, 0, 0 }
end

-- An edge of a box as the rectangle of a component in it moves its own: it follows the one that it was on, and makes room for the other.
local function edge(box, was, now, least)
  if math.abs(box - was) < 1e-6 then
    return now
  end
  return least(box, now)
end

---A node's box as the rectangle of one of its components becomes another.
---@param box number[]
---@param was number[] the component's rectangle before
---@param now number[] and after
---@return number[]
function anchors.boxWith(box, was, now)
  local x1, y1 = edge(box[1], was[1], now[1], math.min), edge(box[2], was[2], now[2], math.min)
  local x2 = edge(box[1] + box[3], was[1] + was[3], now[1] + now[3], math.max)
  local y2 = edge(box[2] + box[4], was[2] + was[4], now[2] + now[4], math.max)
  return { x1, y1, x2 - x1, y2 - y1 }
end

-- How far a side of a box is from its node, in the node's parent's space: by the node's scale, and not by its angle, as the engine has it.
local function sideAt(box, axis, scale, side)
  local a, b = box[axis] * scale, (box[axis] + box[axis + 2]) * scale
  return math.min(a, b) + math.abs(b - a) * (ALONG[side] or 0)
end

---Keeps a node where a drag of its size, its angle or its scale puts it: gives its position what the side of its own box moves by. A side that
---the anchor stretches keeps its position, the margin.
---@param n { sides: string[]?, box: number[], posX: number, posY: number, sclX: number, sclY: number } the node as it was at the press
---@param fields table<string, number> the node's fields by the drag
---@param box number[]? its box by the drag, when that is another
function anchors.hold(n, fields, box)
  for i, axis in ipairs(n.sides and AXES or {}) do
    local side = n.sides[i]
    if side == "stretch" then
      fields[axis.position] = nil
    else
      local moved = sideAt(box or n.box, i, fields[axis.scale] or n[axis.scale], side) - sideAt(n.box, i, n[axis.scale], side)
      fields[axis.position] = (fields[axis.position] or n[axis.position]) + moved
    end
  end
end

-- A position without the digits that a sum of fractions adds.
local function round(n)
  return math.floor(n * 1000 + 0.5) / 1000
end

---The field and the number that leave a node where it is as its anchor gets another side; nil for a property that is no side, and for a node
---that nothing has placed yet.
---@param anchored onlr.editor.Anchored?
---@param name string the anchor's property
---@param side any
---@return string? field
---@return number? position
function anchors.kept(anchored, name, side)
  if not anchored then
    return nil
  end
  local area, box = anchored.area, anchored.box
  for i, axis in ipairs(AXES) do
    if axis.name == name then
      local before = box[i] - area[i]
      if side == "stretch" then
        return axis.position, round(math.max(0, math.min(before, area[i + 2] - before - box[i + 2])))
      end
      return axis.position, round(before + (box[i + 2] - area[i + 2]) * (ALONG[side] or 0))
    end
  end
end

---Gives an anchor the sides that a box is nearest to, by the thirds of what it is in, and tells the position that leaves the box where it is
---(DESIGN 13.16). A side that the anchor stretches along stays so.
---@param values table<string, any> the anchor's
---@param anchored onlr.editor.Anchored
---@return number? posX nil for a side that the anchor stretches along
---@return number? posY
function anchors.nearest(values, anchored)
  local positions = {}
  for i, axis in ipairs(AXES) do
    if values[axis.name] ~= "stretch" then
      local area, box = anchored.area, anchored.box
      local along = area[i + 2] > 0 and (box[i] + box[i + 2] / 2 - area[i]) / area[i + 2] or 0
      local side = axis.sides[along < 1 / 3 and 1 or along < 2 / 3 and 2 or 3]
      values[axis.name] = side
      positions[i] = select(2, anchors.kept(anchored, axis.name, side))
    end
  end
  return positions[1], positions[2]
end

-- Where a node of a tree that stands at some sides is down what it is in: its top, counted from where a box without a height would stand there, and
-- its height; nil for one of other sides, or without a shape that has a height.
---@param node onlr.editor.Node?
---@param sides string[]
---@return number? top
---@return number? height
local function spanOf(node, sides)
  local own, shape = anchors.sidesOf(node), node and node.components[SHAPE]
  local values = shape and shape.values
  if not node or not own or own[1] ~= sides[1] or own[2] ~= sides[2] or not values or (values.kind or "rectangle") ~= "rectangle" then
    return nil
  end
  local height = (tonumber(values.height) or 32) * math.abs(node.sclY)
  return node.posY - height * (ALONG[sides[2]] or 0), height
end

---Gives a new node with an anchor a place that no other node at its sides has (DESIGN 13.16): its own, or below the one that it goes beside, at that
---one's sides; and while another is there, below that, or above it where both keep to the bottom. So nodes that come one after another make no pile.
---@param entry table the new one's
---@param height number the new one's
---@param gap number the room between two
---@param others onlr.editor.Node[] the nodes beside it, of its node file's tree
---@param node onlr.editor.Node? of them, the one that it goes beside
function anchors.placeFree(entry, height, gap, others, node)
  local values = resolve.component(entry, ANCHOR)
  if not values or values.enabled == false then
    return
  end
  local sides = { values.align or "left", values.valign or "top" }
  local beside = node and anchors.sidesOf(node)
  local top, tall = spanOf(node, beside or {})
  if top and beside and beside[2] ~= "stretch" then
    sides[2] = beside[2]
    if beside[1] ~= "stretch" then
      sides[1], entry.posX = beside[1], node and node.posX
    end
  elseif sides[2] == "stretch" then
    return
  end
  local up, along = sides[2] == "bottom", ALONG[sides[2]]
  local at = not top and (entry.posY or 0) - height * along or up and top - gap - height or top + tall + gap
  local moved = true
  while moved do
    moved = false
    for _, other in ipairs(others) do
      local theirs, size = spanOf(other, sides)
      if theirs and at < theirs + size and at + height > theirs then
        at, moved = up and theirs - gap - height or theirs + size + gap, true
      end
    end
  end
  values.align, values.valign, entry.posY = sides[1], sides[2], at + height * along
end

---Takes the anchor out of a node's entry and puts the node where the anchor would, for a picture of it that is in no tree, such as the ghost of a
---dragged part (DESIGN 13.16).
---@param entry table
---@param area number[] what its position counts from: x, y, width and height
---@param box number[] the node's own, in its space
---@return number[] box where that is, in its parent's space
function anchors.take(entry, area, box)
  local values, shape = resolve.component(entry, ANCHOR), resolve.component(entry, SHAPE)
  local out = { (entry.posX or 0) + box[1], (entry.posY or 0) + box[2], box[3], box[4] }
  if not values or values.enabled == false then
    return out
  end
  for i, axis in ipairs(AXES) do
    local side, position = values[axis.name] or axis.sides[1], entry[axis.position] or 0
    if side == "stretch" then
      out[i + 2] = math.max(0, area[i + 2] - 2 * position)
      if shape then
        shape[i == 1 and "width" or "height"] = out[i + 2]
      end
    end
    out[i] = area[i] + position + (side == "stretch" and 0 or (area[i + 2] - out[i + 2]) * (ALONG[side] or 0))
    entry[axis.position] = out[i] - box[i]
  end
  resolve.dropComponent(entry, ANCHOR)
  return out
end

-- The side that every one of some nodes counts from, across for 1 and down for 2; nil when they differ, or when one has no anchor.
local function common(nodes, i, live)
  local side
  for at, node in ipairs(nodes) do
    local sides = anchors.sidesOf(node, live)
    if not sides or at > 1 and sides[i] ~= side then
      return nil
    end
    side = sides[i]
  end
  return side
end

---What the position of some nodes is, for the tooltip of its number; nil without one anchor's side for them all.
---@param nodes table[]
---@param field string
---@param live boolean?
---@return string?
function anchors.describe(nodes, field, live)
  for i, axis in ipairs(AXES) do
    if axis.position == field then
      local side = common(nodes, i, live)
      return side == "stretch" and MARGINS[i] or POSITIONS[side]
    end
  end
end

---What the inspector says of a property that the nodes' anchors set, the width or the height of a shape that they stretch; nil for any other.
---@param nodes table[]
---@param typeName string
---@param name string
---@param live boolean?
---@return string?
function anchors.setsIt(nodes, typeName, name, live)
  local i = typeName == SHAPE and (name == "width" and 1 or name == "height" and 2) or nil
  return i and common(nodes, i, live) == "stretch" and ("onlr.anchor stretches it: %s is stretch"):format(format.words(AXES[i].name)) or nil
end

return anchors
