-- A type whose needs entry names a condition on a property that it does not declare, which the engine refuses (DESIGN 6.6).
local onlr = require("onlr")

local BadAbove = {}

BadAbove.needs = { { "every", where = "above", when = { size = 1 } } }

BadAbove.speed = onlr.property.number(3)

return BadAbove
