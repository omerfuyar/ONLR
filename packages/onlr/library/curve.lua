-- A curve's value (DESIGN 6.2): its points, from x 0 to 1, and at(x), the y at an x, smooth through them. The inspector draws it with
-- OpenECS-std's ui.curve, which computes the same curve, so what the author shapes is what the game reads.

---A curve that a component reads: its points, each { x = , y = }, from x 0 to 1, as self.fade[1].y, and at(x).
---@class onlr.Curve
---@field [integer] {x: number, y: number}
local Curve = {}
Curve.__index = Curve

local curve = {}

---The y at an x from 0 to 1, as the curve's first point's y before 0 and its last one's after 1: a cubic through the points that never
---goes past them, Fritsch and Carlson's monotone cubic with the harmonic mean of the slopes beside each point. A tween's ease, a
---particle's size over its life or a sound's volume over a distance read it so: self.fade:at(time / duration).
---@param x number
---@return number
function Curve:at(x)
  local count = #self
  if count == 0 then
    return 0
  elseif x <= self[1].x then
    return self[1].y
  elseif x >= self[count].x then
    return self[count].y
  end
  local i = 1
  while self[i + 1].x < x do
    i = i + 1
  end
  local a, b = self[i], self[i + 1]
  local width = b.x - a.x
  if width <= 0 then
    return b.y
  end
  local t = (x - a.x) / width
  -- the slope at a point: the harmonic mean of the slopes beside it, 0 where they differ in sign, and the one beside an end
  local function slope(k)
    local before = k > 1 and (self[k].y - self[k - 1].y) / math.max(self[k].x - self[k - 1].x, 1e-9) or nil
    local after = k < count and (self[k + 1].y - self[k].y) / math.max(self[k + 1].x - self[k].x, 1e-9) or nil
    if not before or not after then
      return before or after or 0
    end
    return before * after > 0 and 2 * before * after / (before + after) or 0
  end
  local t2, t3 = t * t, t * t * t
  return (2 * t3 - 3 * t2 + 1) * a.y + (t3 - 2 * t2 + t) * width * slope(i) + (-2 * t3 + 3 * t2) * b.y + (t3 - t2) * width * slope(i + 1)
end

---A curve of points, copied, in the order of their x.
---@param points {x: number, y: number}[]
---@return onlr.Curve
function curve.new(points)
  local copied = {}
  for i, point in ipairs(points) do
    copied[i] = { x = point.x, y = point.y }
  end
  table.sort(copied, function(a, b)
    return a.x < b.x
  end)
  return setmetatable(copied, Curve)
end

return curve
