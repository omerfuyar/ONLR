-- What the editor knows of onlr.anchor, from whose side a node's position counts (DESIGN 10): the node view's tools keep a node where a drag
-- puts it, though the side of its own box moves as its size changes (13.3), and the inspector keeps it where it is as it gets another side
-- (13.4).

local format = require("format")

local anchors = {}

local ANCHOR, SHAPE = "onlr.anchor", "onlr.shape"

-- Each axis: the anchor's property and the node's fields of it.
local AXES = {
  { name = "align", position = "posX", scale = "sclX" },
  { name = "valign", position = "posY", scale = "sclY" },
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
