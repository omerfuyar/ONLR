-- Notes what onlr.typing tells its node (DESIGN 10.1), for the test.
---@class listener : onlr.Component
local Listener = {}

function Listener:load()
  self.letters, self.waits, self.finishes = {}, 0, 0
end

function Listener:typed(letter)
  self.letters[#self.letters + 1] = letter
end

function Listener:waiting()
  self.waits = self.waits + 1
end

function Listener:typingEnd()
  self.finishes = self.finishes + 1
end

return Listener
