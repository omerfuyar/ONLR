-- An effect of the game's own, [pop]: each letter grows in its place from when it shows.

---@class pop : onlr.TextEffect
local Pop = {}

Pop.values = { time = 0.5 }
Pop.main = "time"

function Pop.apply(letter, values)
  local size = math.min(letter.age / values.time, 1)
  letter.sclX, letter.sclY = size, size
end

return Pop
