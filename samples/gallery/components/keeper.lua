-- Counts the coins that its node takes, and shows the count in the text that it names: the save room's player, whose onlr.saved
-- keeps the count.
local onlr = require("onlr")

---@class keeper : onlr.Component
local Keeper = {}

Keeper.coins = onlr.property.integer(0)
Keeper.label = onlr.property.component("onlr.text", { description = "The text that shows the count" })

function Keeper:contact(other)
  -- a coin that was taken this frame stays until the frame ends, so a second touch is not counted
  if other.components.pickup and not other:isDestroyed() then
    self.coins = self.coins + 1
  end
end

function Keeper:update()
  if self.label then
    self.label.text = ("Coins: %d"):format(self.coins)
  end
end

return Keeper
