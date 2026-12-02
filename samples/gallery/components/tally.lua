-- Counts the clicks that its node's widget tells it of, for the gallery's test.
---@class tally : onlr.Component
local Tally = {}

function Tally:load()
  self.clicks = 0
end

function Tally:clicked()
  self.clicks = self.clicks + 1
end

return Tally
