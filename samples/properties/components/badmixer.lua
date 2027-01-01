local onlr = require("onlr")

local BadMixer = {}

BadMixer.editorMixer = true
BadMixer.master = onlr.property.number(1)

return BadMixer
