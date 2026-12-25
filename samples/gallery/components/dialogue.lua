-- The gallery's dialogue: lines that its node's onlr.typing types one after another (DESIGN 10.1). Space moves it on: past
-- a [wait], to the end of the line, then to the next line. Its hint shows while the typing waits for Space.
local onlr = require("onlr")

---@class dialogue : onlr.Component
local Dialogue = {}

Dialogue.needs = { "onlr.typing" }

Dialogue.lines = onlr.property.list(onlr.property.string(""))
---Shown while the typing waits for Space.
Dialogue.hint = onlr.property.node()

function Dialogue:start()
  self.line = 1
  self:say()
end

-- Types the line, and hides the hint.
function Dialogue:say()
  self.node.components.onlr.typing:play(self.lines[self.line])
  self:showHint(false)
end

---@param shown boolean
function Dialogue:showHint(shown)
  if self.hint and not self.hint:isDestroyed() then
    self.hint:setActive(shown)
  end
end

-- What onlr.typing tells the node.
function Dialogue:waiting()
  self:showHint(true)
end

function Dialogue:typingEnd()
  self:showHint(true)
end

---Moves the dialogue on, as Space does.
function Dialogue:next()
  local typing = self.node.components.onlr.typing
  if typing:isFinished() then
    self.line = self.line % #self.lines + 1
    self:say()
  else
    typing:advance()
    self:showHint(typing:isWaiting() or typing:isFinished())
  end
end

function Dialogue:keypressed(key)
  if key == "space" then
    self:next()
  end
end

return Dialogue
