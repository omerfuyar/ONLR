-- A button of the language room: a click makes the game's language its own.
local onlr = require("onlr")

---@class speak : onlr.Component
local Speak = {}

Speak.language = onlr.property.string("en", { description = "The language that a click chooses" })

function Speak:clicked()
  assert(onlr.tree.findComponent("smiti18n.language")).language = self.language
end

return Speak
