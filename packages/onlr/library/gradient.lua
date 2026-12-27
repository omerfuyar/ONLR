-- A gradient's value (DESIGN 6.2, 6.8): a colour ramp of stops, each a place from 0 to 1 and a colour, blended smooth between them
-- or held in steps, and at(t), its colour at a place. The inspector edits it with OpenECS-std's ui.gradient, which draws the same
-- ramp, and an ira-shader's Gradient block computes it as at does, so what the author shapes is what the game reads.
-- A shader takes a gradient as one array of vec4s (gradient.SIZE): the colours of up to gradient.STOPS stops, then their places,
-- four in each vec4, then the count of stops and whether they blend in steps.

---A colour ramp that a component reads: its stops, in the order of their places, each { position = , color = { r, g, b, a } }, its
---blend, "smooth" or "steps", and at(t).
---@class onlr.Gradient
---@field stops {position: number, color: number[]}[]
---@field blend "smooth"|"steps"
local Gradient = {}
Gradient.__index = Gradient

---@class onlr.gradient
local gradient = {}

-- The most stops that a shader's gradient holds, and the size of the array of vec4s that holds them: the colours, the places, four
-- in each, and the count with the blend. A ramp of a Gradient block's own, built into the shader's code, holds any number.
gradient.STOPS = 8
gradient.SIZE = gradient.STOPS + gradient.STOPS / 4 + 1

---The colour at a place from 0 to 1, as four numbers from 0 to 1: the first stop's before it and the last one's after it, and between
---two stops a straight blend, or in steps the colour of the stop before. A fire's colour over its life reads it so:
---self.ramp:at(age / life).
---@param t number
---@return number r, number g, number b, number a
function Gradient:at(t)
  local stops = self.stops
  local count = #stops
  if count == 0 then
    return 1, 1, 1, 1
  end
  local color = stops[1].color
  if t > stops[1].position then
    color = stops[count].color
    for i = 2, count do
      local before, after = stops[i - 1], stops[i]
      if t < after.position then
        if self.blend == "steps" then
          color = before.color
        else
          local w = (t - before.position) / math.max(after.position - before.position, 1e-9)
          local a, b = before.color, after.color
          return a[1] + (b[1] - a[1]) * w, a[2] + (b[2] - a[2]) * w, a[3] + (b[3] - a[3]) * w, a[4] + (b[4] - a[4]) * w
        end
        break
      end
    end
  end
  return color[1], color[2], color[3], color[4]
end

-- A colour of a value: a list of up to four numbers, white for what is missing but alpha's 1.
local function colorOf(value)
  value = type(value) == "table" and value or {}
  local out = {}
  for i = 1, 4 do
    out[i] = tonumber(value[i]) or 1
  end
  return out
end

---A gradient of a value as a node file keeps it, { stops = { { position = , color = }, ... }, blend = }, copied, its places kept from
---0 to 1, in their order; black to white when it has fewer than two stops.
---@param value table?
---@return onlr.Gradient
function gradient.new(value)
  value = type(value) == "table" and value or {}
  local stops = {}
  for _, stop in ipairs(type(value.stops) == "table" and value.stops or {}) do
    if type(stop) == "table" and tonumber(stop.position) then
      stops[#stops + 1] = { position = math.min(math.max(tonumber(stop.position) --[[@as number]], 0), 1), color = colorOf(stop.color) }
    end
  end
  if #stops < 2 then
    stops = { { position = 0, color = { 0, 0, 0, 1 } }, { position = 1, color = { 1, 1, 1, 1 } } }
  end
  table.sort(stops, function(a, b)
    return a.position < b.position
  end)
  return setmetatable({ stops = stops, blend = value.blend == "steps" and "steps" or "smooth" }, Gradient)
end

---The plain value of a gradient, as a node file keeps it.
---@param g table?
---@return table
function gradient.plain(g)
  local made = gradient.new(g)
  local stops = {}
  for i, stop in ipairs(made.stops) do
    stops[i] = { position = stop.position, color = { unpack(stop.color) } }
  end
  return { stops = stops, blend = made.blend }
end

---A gradient as a shader takes it, gradient.SIZE vec4s: the colours of its first gradient.STOPS stops, their places four in a vec4,
---and the count with 1 for steps; Shader:send takes them so. A gradient of more stops is cut to its first ones.
---@param g table?
---@return number[][]
function gradient.uniform(g)
  local made = gradient.new(g)
  local count = math.min(#made.stops, gradient.STOPS)
  local out = {}
  for i = 1, gradient.STOPS do
    local stop = made.stops[math.min(i, count)]
    out[i] = { unpack(stop.color) }
  end
  for row = 1, gradient.STOPS / 4 do
    local places = {}
    for k = 1, 4 do
      local i = (row - 1) * 4 + k
      places[k] = made.stops[math.min(i, count)].position
    end
    out[gradient.STOPS + row] = places
  end
  out[gradient.SIZE] = { count, made.blend == "steps" and 1 or 0, 0, 0 }
  return out
end

-- A number as GLSL writes a float, with its point.
local function float(n)
  local text = ("%.6f"):format(n):gsub("0+$", ""):gsub("%.$", ".0")
  return text == "-0.0" and "0.0" or text
end

local function vec4(color)
  return ("vec4(%s, %s, %s, %s)"):format(float(color[1]), float(color[2]), float(color[3]), float(color[4]))
end

---The GLSL of a gradient's colour at a place, its stops built into the code (DESIGN 6.8): a mix for each stop after the first,
---which reaches the stop's colour at its place, or a step there in steps, so it holds any number of stops. t is the code of the
---place, a name or a short expression, which each mix repeats.
---@param g table?
---@param t string
---@return string
function gradient.code(g, t)
  local made = gradient.new(g)
  local code = vec4(made.stops[1].color)
  for i = 2, #made.stops do
    local before, stop = made.stops[i - 1], made.stops[i]
    local weight
    if made.blend == "steps" then
      weight = ("step(%s, %s)"):format(float(stop.position), t)
    else
      local span = math.max(stop.position - before.position, 1e-5)
      weight = ("clamp((%s - %s) / %s, 0.0, 1.0)"):format(t, float(before.position), float(span))
    end
    code = ("mix(%s, %s, %s)"):format(code, vec4(stop.color), weight)
  end
  return code
end

---The GLSL function that gives a shader's gradient's colour at a place, from the array that gradient.uniform fills: the same
---mixes as gradient.code's, a stop's place and colour read from the array. Its stops past the count repeat the last one, so
---their mixes keep its colour.
---@return string
function gradient.rampFunction()
  local lines = { ("vec4 onlr_ramp(vec4 g[%d], float t) {"):format(gradient.SIZE), "  vec4 c = g[0];",
    ("  float steps = g[%d].y;"):format(gradient.SIZE - 1) }
  local function place(i)
    return ("g[%d].%s"):format(gradient.STOPS + math.floor(i / 4), ("xyzw"):sub(i % 4 + 1, i % 4 + 1))
  end
  for i = 1, gradient.STOPS - 1 do
    lines[#lines + 1] = ("  c = mix(c, g[%d], mix(clamp((t - %s) / max(%s - %s, 0.00001), 0.0, 1.0), step(%s, t), steps));"):format(i,
      place(i - 1), place(i), place(i - 1), place(i))
  end
  lines[#lines + 1] = "  return c;"
  lines[#lines + 1] = "}"
  return table.concat(lines, "\n")
end

-- A number of a note, without an exponent, as shader.lua reads notes.
local function noteNumber(n)
  local text = ("%.6f"):format(tonumber(n) or 0):gsub("0+$", ""):gsub("%.$", "")
  return text == "-0" and "0" or text
end

---The words of a shader's note that give a gradient (DESIGN 6.7): gradient, steps when it blends in steps, and its default, each
---stop's place and colour, five numbers: "gradient, default 0 0 0 0 1 1 1 1 1 1".
---@param g table?
---@return string
function gradient.note(g)
  local made = gradient.new(g)
  local numbers = {}
  for _, stop in ipairs(made.stops) do
    numbers[#numbers + 1] = noteNumber(stop.position)
    for i = 1, 4 do
      numbers[#numbers + 1] = noteNumber(stop.color[i])
    end
  end
  return "gradient" .. (made.blend == "steps" and ", steps" or "") .. ", default " .. table.concat(numbers, " ")
end

---A gradient of a note's default's numbers, five for each stop, and its blend.
---@param numbers number[]
---@param steps boolean
---@return table
function gradient.ofNumbers(numbers, steps)
  local stops = {}
  for i = 1, #numbers - 4, 5 do
    stops[#stops + 1] = { position = numbers[i], color = { numbers[i + 1], numbers[i + 2], numbers[i + 3], numbers[i + 4] } }
  end
  return gradient.plain({ stops = stops, blend = steps and "steps" or "smooth" })
end

---Whether a value is a gradient object made by gradient.new.
---@param value any
---@return boolean
function gradient.isGradient(value)
  return getmetatable(value) == Gradient
end

return gradient
