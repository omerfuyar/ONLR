-- The language sample's script: a translated text of its own, and a list of them, and what it was told.
local onlr = require("onlr")

---@class hud : onlr.Component
local Hud = {}

Hud.greeting = onlr.property.string("hud.hello", { translate = true })
Hud.tips = onlr.property.list(onlr.property.string("", { translate = true }))
Hud.code = onlr.property.string("hud.hello")

function Hud:languageChanged(language)
  self.told = language
end

return Hud
