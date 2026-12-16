-- A type that declares conflicts, including a package type that is not present here (DESIGN 6.6).
local onlr = require("onlr")

local HasConflict = {}

HasConflict.conflicts = { "nosuch.package.comp", "every" }

HasConflict.speed = onlr.property.number(1)

return HasConflict
