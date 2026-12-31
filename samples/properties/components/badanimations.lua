local onlr = require("onlr")

local BadAnimations = {}

BadAnimations.editorAnimations = true
BadAnimations.needs = { "onlr.sprite" }
BadAnimations.first = onlr.property.string("")

return BadAnimations
