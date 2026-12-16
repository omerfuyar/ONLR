-- A type with an invalid conflicts entry, which the engine refuses before changing the type's table (DESIGN 6.6).
local onlr = require("onlr")

local BadConflict = {}

BadConflict.conflicts = { "" }

BadConflict.speed = onlr.property.number(2)

return BadConflict
