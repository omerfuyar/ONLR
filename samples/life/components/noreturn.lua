-- A type whose file forgets to return it.
local onlr = require("onlr")

---@class noreturn : onlr.Component
local Noreturn = {}

Noreturn.count = onlr.property.integer(1)
