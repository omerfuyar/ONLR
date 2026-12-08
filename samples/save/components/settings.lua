-- The save sample's settings, on a node of the top node, which outlives the roots.
local onlr = require("onlr")

---@class settings : onlr.Component
local Settings = {}

Settings.volume = onlr.property.number(1, { min = 0, max = 1 })
Settings.name = onlr.property.string("")
Settings.tint = onlr.property.color({ 1, 1, 1, 1 })

return Settings
