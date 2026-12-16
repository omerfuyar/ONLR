-- A module of the project's own, which a graph calls (DESIGN 6.8): lerp is ---@pure, so a value block, and remember a flow
-- block, which keeps what it was given.
local maths = { kept = {} }

---The number between a and b at t, from 0 to 1.
---@param a number
---@param b number
---@param t number
---@return number value
---@pure
function maths.lerp(a, b, t)
  return a + (b - a) * t
end

---Keeps a value, and gives how many are kept.
---@param value number
---@return integer count
function maths.remember(value)
  maths.kept[#maths.kept + 1] = value
  return #maths.kept
end

---The module's own, which no graph calls.
function maths._reset()
  maths.kept = {}
end

return maths
