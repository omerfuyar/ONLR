-- The mark [pop]: each letter jumps to its size as it is typed, a little past it first.

---@class pop : onlr.TextEffect
local Pop = {}

Pop.values = { time = 0.3, size = 1.8 }
Pop.main = "time"

function Pop.apply(letter, values)
  local t = math.min(letter.age / values.time, 1)
  -- from nothing up to size at a half of the time, then down to 1
  local size = t < 0.5 and t * 2 * values.size or values.size + (1 - values.size) * (t * 2 - 1)
  letter.sclX, letter.sclY = letter.sclX * size, letter.sclY * size
end

return Pop
