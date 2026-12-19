-- A type that needs others on its node or above it: one by name, one that Add puts on the node itself, under a condition (DESIGN 6.6).
local onlr = require("onlr")

local HasAbove = {}

HasAbove.kind = onlr.property.choice("near", { choices = { "near", "far" } })

HasAbove.needsAbove = { "nosuch.package.world", { "every", on = "node", when = { kind = "near" } } }

return HasAbove
