-- A type that needs others across scopes (node, above, tree) with optional when (DESIGN 6.6).
local onlr = require("onlr")

local HasAbove = {}

HasAbove.kind = onlr.property.choice("near", { choices = { "near", "far" } })

HasAbove.needs = {
  { "nosuch.package.world", where = "tree" },
  { "every", where = "above", when = { kind = "near" } },
}

return HasAbove
