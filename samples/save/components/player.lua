-- The save sample's player: its coins, which its onlr.saved keeps, and what it found when it started.
local onlr = require("onlr")

---@class player : onlr.Component
local Player = {}

Player.coins = onlr.property.integer(0)
Player.speed = onlr.property.number(100)
Player.picture = onlr.property.image()
Player.ease = onlr.property.curve({ { x = 0, y = 0 }, { x = 1, y = 1 } })
Player.ramp = onlr.property.gradient({ { position = 0, color = { 0, 0, 0, 1 } }, { position = 1, color = { 1, 1, 1, 1 } } })
Player.target = onlr.property.node()
Player.targetSwitch = onlr.property.component("switch")
Player.allies = onlr.property.list(onlr.property.node())
Player.nextNode = onlr.property.nodeFile()
Player.pictures = onlr.property.list(onlr.property.image())

function Player:start()
  self.startCoins = self.coins
end

return Player
