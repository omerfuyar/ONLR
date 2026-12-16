-- The save sample's player: its coins, which its onlr.saved keeps, and what it found when it started.
local onlr = require("onlr")

---@class player : onlr.Component
local Player = {}

Player.coins = onlr.property.integer(0)
Player.speed = onlr.property.number(100)
Player.picture = onlr.property.image()

function Player:start()
  self.startCoins = self.coins
end

return Player
