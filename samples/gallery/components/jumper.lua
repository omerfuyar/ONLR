-- A click makes the ball jump: its animation plays jump once, and rolls again when that ends. The marks of the jump's frames show in a text.
local onlr = require("onlr")

---@class jumper : onlr.Component
local Jumper = {}

Jumper.needs = { "anim8.animation" }
Jumper.label = onlr.property.component("onlr.text", { description = "The text that shows the marks" })

function Jumper:mousepressed()
  self.node.components.anim8.animation:play("jump")
end

function Jumper:animationMark(_, mark)
  if self.label then
    self.label.text = mark
  end
end

function Jumper:animationEnd(name)
  if name == "jump" then
    self.node.components.anim8.animation:play("roll")
  end
end

return Jumper
