-- A type that needs a log only while it is loud, and a later somewhere in the tree, so its own node may lose both while it is quiet (DESIGN 6.6).
local onlr = require("onlr")

---@class whenever : onlr.Component
local Whenever = {}

Whenever.needs = { { "log", when = { loud = true } }, { "later", where = "tree" } }

Whenever.loud = onlr.property.bool(false)

return Whenever
