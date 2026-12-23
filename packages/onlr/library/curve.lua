-- A curve's value (DESIGN 6.2): its points, from x 0 to 1, each with the way to the next, smooth, straight or in steps, and a slope of
-- its own or none, and at(x), the y at an x. The inspector draws it with OpenECS-std's ui.curve, which computes the same curve, and an
-- ira-shader's Curve block builds the same in GLSL (6.8), so what the author shapes is what the game reads.
-- A shader takes a curve as one array of vec4s (curve.SIZE): each point's x, y, slope and way, then the count of points.

---A point of a curve: its place, the way to the next point, "smooth", "linear" or "steps", "smooth" when left out, and its slope,
---automatic when left out.
---@class onlr.CurvePoint
---@field x number
---@field y number
---@field blend? "smooth"|"linear"|"steps"
---@field slope? number

---A curve that a component reads: its points, from x 0 to 1, as self.fade[1].y, and at(x).
---@class onlr.Curve
---@field [integer] onlr.CurvePoint
local Curve = {}
Curve.__index = Curve

---@class onlr.curve
local curve = {}

-- The most points that a shader's curve holds, and the size of the array of vec4s that holds them: one for each point, and the count.
-- A curve of a Curve block's own, built into the shader's code, holds any number.
curve.POINTS = 8
curve.SIZE = curve.POINTS + 1

-- the ways between points, and their numbers in a shader's array
curve.BLENDS = { smooth = 0, linear = 1, steps = 2 }

---The slope at a point: its own, or the harmonic mean of the slopes beside it, 0 where they differ in sign, and the one beside an end,
---Fritsch and Carlson's, so a curve that rises never dips. The neighbours' ways do not change it.
---@param points onlr.CurvePoint[]
---@param k integer
---@return number
function curve.slope(points, k)
  if type(points[k].slope) == "number" then
    return points[k].slope
  end
  local count = #points
  local before = k > 1 and (points[k].y - points[k - 1].y) / math.max(points[k].x - points[k - 1].x, 1e-9) or nil
  local after = k < count and (points[k + 1].y - points[k].y) / math.max(points[k + 1].x - points[k].x, 1e-9) or nil
  if not before or not after then
    return before or after or 0
  end
  return before * after > 0 and 2 * before * after / (before + after) or 0
end

---The y at an x from 0 to 1, as the curve's first point's y before 0 and its last one's after 1. From each point to the next, as its
---blend says: a cubic through the points with their slopes, straight, or its y held until the next point. A slope of a point's own may
---take the curve past its points, and past its min and max. A tween's ease, a particle's size over its life or a sound's volume over a
---distance read it so: self.fade:at(time / duration).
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
  if a.blend == "steps" then
    return a.y
  elseif a.blend == "linear" then
    return a.y + (b.y - a.y) * t
  end
  local t2, t3 = t * t, t * t * t
  return (2 * t3 - 3 * t2 + 1) * a.y + (t3 - 2 * t2 + t) * width * curve.slope(self, i) + (-2 * t3 + 3 * t2) * b.y
    + (t3 - t2) * width * curve.slope(self, i + 1)
end

---A point copied, with its blend only when it is one of the three and its slope only when it is a number.
---@param point table
---@return onlr.CurvePoint
function curve.point(point)
  local copied = { x = point.x, y = point.y }
  if point.blend == "linear" or point.blend == "steps" then
    copied.blend = point.blend
  end
  if type(point.slope) == "number" and point.slope == point.slope and math.abs(point.slope) < math.huge then
    copied.slope = point.slope
  end
  return copied
end

---A curve of points, copied, in the order of their x.
---@param points onlr.CurvePoint[]
---@return onlr.Curve
function curve.new(points)
  local copied = {}
  for i, point in ipairs(points) do
    copied[i] = curve.point(point)
  end
  table.sort(copied, function(a, b)
    return a.x < b.x
  end)
  return setmetatable(copied, Curve)
end

---A curve as a shader's array (curve.SIZE vec4s): each point's x, y, slope and blend's number, then the count of points in the last
---one's x. A curve of more points than curve.POINTS is cut to its first ones, its last point kept; fewer repeat the last.
---@param value onlr.CurvePoint[]
---@return number[][]
function curve.uniform(value)
  local points = {}
  for i, point in ipairs(value) do
    points[i] = curve.point(point)
  end
  table.sort(points, function(a, b)
    return a.x < b.x
  end)
  if #points > curve.POINTS then
    local last = points[#points]
    for i = #points, curve.POINTS, -1 do
      points[i] = nil
    end
    points[curve.POINTS] = last
  end
  local out = {}
  for i = 1, curve.POINTS do
    local k = math.min(i, #points)
    local p = points[k]
    out[i] = p and { p.x, p.y, curve.slope(points, k), curve.BLENDS[p.blend or "smooth"] } or { 1, 0, 0, 0 }
  end
  out[curve.SIZE] = { #points, 0, 0, 0 }
  return out
end

-- A number as GLSL writes a float, with its point.
local function float(n)
  local text = ("%.6f"):format(n):gsub("0+$", ""):gsub("%.$", ".0")
  return text == "-0.0" and "0.0" or text
end

-- A number of a note, without an exponent, as shader.lua reads notes.
local function noteNumber(n)
  local text = ("%.6f"):format(tonumber(n) or 0):gsub("0+$", ""):gsub("%.$", "")
  return text == "-0" and "0" or text
end

-- the code of a curve's points sorted, each with its slope worked out: vec4(x, y, slope, way)
local function points4(points)
  local out = {}
  for k, p in ipairs(points) do
    out[k] = ("vec4(%s, %s, %s, %s)"):format(float(p.x), float(p.y), float(curve.slope(points, k)), float(curve.BLENDS[p.blend or "smooth"]))
  end
  return out
end

-- The GLSL function of one way between two points, each a vec4 of x, y, slope and way: as Curve:at computes it.
curve.SEGMENT = table.concat({
  "float onlr_segment(vec4 a, vec4 b, float x) {",
  "  float w = b.x - a.x;",
  "  if (w <= 0.0) return b.y;",
  "  float t = (x - a.x) / w;",
  "  if (a.w > 1.5) return a.y;",
  "  if (a.w > 0.5) return mix(a.y, b.y, t);",
  "  float t2 = t * t;",
  "  float t3 = t2 * t;",
  "  return (2.0 * t3 - 3.0 * t2 + 1.0) * a.y + (t3 - 2.0 * t2 + t) * w * a.z + (-2.0 * t3 + 3.0 * t2) * b.y + (t3 - t2) * w * b.z;",
  "}",
}, "\n")

-- The GLSL overloads of a curve's function for a vec2, a vec3 and a vec4, which put each of their numbers through the curve, as GLSL's
-- own functions work on each number (DESIGN 6.8): head is the parameters before x, such as "vec4 c[9], ", and pass their arguments.
local function overloads(name, head, pass)
  local lines = {}
  for n = 2, 4 do
    local parts = {}
    for i = 1, n do
      parts[i] = ("%s(%sx.%s)"):format(name, pass, ("xyzw"):sub(i, i))
    end
    lines[#lines + 1] = ("vec%d %s(%svec%d x) { return vec%d(%s); }"):format(n, name, head, n, n, table.concat(parts, ", "))
  end
  return table.concat(lines, "\n")
end

---The GLSL function that gives a shader's curve's y at an x, from the array that curve.uniform fills, as Curve:at does: the points
---past the count repeat the last one, so the array's last vec4 is the curve's last point; and its overloads for a vec2, a vec3 and a
---vec4, which put each number through it. It calls curve.SEGMENT's onlr_segment.
---@return string
function curve.curveFunction()
  local lines = { ("float onlr_curve(vec4 c[%d], float x) {"):format(curve.SIZE), "  if (x <= c[0].x) return c[0].y;",
    ("  if (x >= c[%d].x) return c[%d].y;"):format(curve.POINTS - 1, curve.POINTS - 1) }
  for i = 1, curve.POINTS - 1 do
    lines[#lines + 1] = ("  if (x <= c[%d].x) return onlr_segment(c[%d], c[%d], x);"):format(i, i - 1, i)
  end
  lines[#lines + 1] = ("  return c[%d].y;"):format(curve.POINTS - 1)
  lines[#lines + 1] = "}"
  lines[#lines + 1] = overloads("onlr_curve", ("vec4 c[%d], "):format(curve.SIZE), "c, ")
  return table.concat(lines, "\n")
end

---The GLSL function of a Curve block's own curve, its points built into the code, so it holds any number (DESIGN 6.8): named
---onlr_curve_ and the block's id, with its overloads for a vec2, a vec3 and a vec4. It calls curve.SEGMENT's onlr_segment.
---@param points onlr.CurvePoint[]?
---@param name string
---@return string
function curve.code(points, name)
  local made = curve.new(type(points) == "table" and #points >= 2 and points or { { x = 0, y = 0 }, { x = 1, y = 1 } })
  local vecs = points4(made)
  local first, last = made[1], made[#made]
  local lines = { ("float %s(float x) {"):format(name), ("  if (x <= %s) return %s;"):format(float(first.x), float(first.y)),
    ("  if (x >= %s) return %s;"):format(float(last.x), float(last.y)) }
  for i = 2, #made do
    lines[#lines + 1] = ("  if (x <= %s) return onlr_segment(%s, %s, x);"):format(float(made[i].x), vecs[i - 1], vecs[i])
  end
  lines[#lines + 1] = ("  return %s;"):format(float(last.y))
  lines[#lines + 1] = "}"
  lines[#lines + 1] = overloads(name, "", "")
  return table.concat(lines, "\n")
end

---A curve's points as Lua's code, which an ira-script's Curve block builds its own curve from: { { x = 0, y = 0 }, { x = 1, y = 1 } },
---with blend and slope where they are set.
---@param points onlr.CurvePoint[]?
---@return string
function curve.lua(points)
  local made = curve.new(type(points) == "table" and #points >= 2 and points or { { x = 0, y = 0 }, { x = 1, y = 1 } })
  local parts = {}
  for i, p in ipairs(made) do
    local fields = { "x = " .. noteNumber(p.x), "y = " .. noteNumber(p.y) }
    fields[#fields + 1] = p.blend and ("blend = %q"):format(p.blend) or nil
    fields[#fields + 1] = p.slope and "slope = " .. noteNumber(p.slope) or nil
    parts[i] = "{ " .. table.concat(fields, ", ") .. " }"
  end
  return "{ " .. table.concat(parts, ", ") .. " }"
end

---The words of a shader's note that give a curve (DESIGN 6.7): curve, and its default, each point's x and y, then its way when it is not
---smooth or it has a slope, and its slope or auto: "curve, default 0 0 1 1", "curve, default 0 0 steps auto 1 1".
---@param points onlr.CurvePoint[]?
---@return string
function curve.note(points)
  local made = curve.new(type(points) == "table" and #points >= 2 and points or { { x = 0, y = 0 }, { x = 1, y = 1 } })
  local words = {}
  for _, p in ipairs(made) do
    words[#words + 1] = noteNumber(p.x)
    words[#words + 1] = noteNumber(p.y)
    if p.blend or p.slope then
      words[#words + 1] = p.blend or "smooth"
      words[#words + 1] = p.slope and noteNumber(p.slope) or "auto"
    end
  end
  return "curve, default " .. table.concat(words, " ")
end

---The points of a note's default: for each point x and y, then optionally its way, smooth, linear or steps, and after the way its slope
---or auto; nil when it gives fewer than two points, or a word out of place.
---@param text string
---@return onlr.CurvePoint[]?
function curve.ofNote(text)
  local tokens = {}
  for token in text:gmatch("%S+") do
    tokens[#tokens + 1] = token
  end
  local points, i = {}, 1
  while i + 1 <= #tokens do
    local x, y = tonumber(tokens[i]), tonumber(tokens[i + 1])
    if not x or not y then
      return nil
    end
    local point = { x = x, y = y }
    i = i + 2
    if curve.BLENDS[tokens[i] or ""] then
      point.blend = tokens[i] ~= "smooth" and tokens[i] or nil
      if tokens[i + 1] ~= "auto" and not tonumber(tokens[i + 1] or "") then
        return nil
      end
      point.slope = tonumber(tokens[i + 1])
      i = i + 2
    end
    points[#points + 1] = point
  end
  return #points >= 2 and curve.new(points) or nil
end

---Whether a value is a curve object made by curve.new.
---@param value any
---@return boolean
function curve.isCurve(value)
  return getmetatable(value) == Curve
end

return curve
