-- On a slider: it sets the volume of a kind of sound in the game's onlr.audio.mixer, as an options menu does (DESIGN 10.2).
local onlr = require("onlr")

---@class volume : onlr.Component
local Volume = {}

Volume.kind = onlr.property.string("music", { description = "The kind of sound in the onlr.audio.mixer whose volume the slider sets" })

function Volume:changed(value)
  (onlr.tree.findComponent("onlr.audio.mixer") --[[@as onlr.audio.mixer]]):setVolume(self.kind, value)
end

return Volume
