-- The mark [ghost]: its letters drift and grow faint, each a little behind the one before.

---@class ghost : onlr.TextEffect
local Ghost = {}

Ghost.values = { height = 5, speed = 1.5 }
Ghost.main = "height"

function Ghost.apply(letter, values, time)
  local t = time * values.speed - letter.index * 0.4
  letter.y = letter.y + math.sin(t) * values.height
  letter.rot = letter.rot + math.sin(t * 0.7) * 0.15
  letter.a = letter.a * (0.55 + 0.35 * math.cos(t))
end

return Ghost
