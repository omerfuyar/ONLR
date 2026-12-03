-- On a slider: it sets the volume of a kind of sound in the game's audio.mixer, as an options menu does (DESIGN 11.12).
local onlr = require("onlr")

---@class volume : onlr.Component
local Volume = {}

Volume.kind = onlr.property.string("music", { description = "The kind of sound in the audio.mixer whose volume the slider sets" })

function Volume:changed(value)
  (onlr.tree.findComponent("audio.mixer") --[[@as audio.mixer]]):setVolume(self.kind, value)
end

return Volume
