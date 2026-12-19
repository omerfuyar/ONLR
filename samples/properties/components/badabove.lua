-- A type whose needsAbove names a condition on a property that it does not declare, which the engine refuses (DESIGN 6.6).
local onlr = require("onlr")

local BadAbove = {}

BadAbove.needsAbove = { { "every", when = { size = 1 } } }

BadAbove.speed = onlr.property.number(3)

return BadAbove
