-- A type that needs a type that does not exist, which the engine refuses before it changes the type's table (DESIGN 6.6).
local onlr = require("onlr")

local BadNeed = {}

BadNeed.needs = { "nosuchtype" }

BadNeed.speed = onlr.property.number(2)

return BadNeed
