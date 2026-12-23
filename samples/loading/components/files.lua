-- Names a file of each other kind that loads: what onlr.tree.loadAhead goes over.
local onlr = require("onlr")

---@class files : onlr.Component
local Files = {}

Files.sound = onlr.property.sound()
Files.song = onlr.property.sound({ stream = true })
Files.font = onlr.property.font({ size = 30 })
Files.shader = onlr.property.shader()
Files.pictures = onlr.property.list(onlr.property.image())

return Files
