local onlr = require("onlr")

local BadStates = {}

BadStates.editorStates = true
BadStates.initial = onlr.property.string("idle")

return BadStates
