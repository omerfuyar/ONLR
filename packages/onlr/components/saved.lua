-- The component type onlr.saved: what a save keeps of its node (DESIGN 10, 7.3). It does nothing while the game runs: onlr.save
-- reads it when a script takes a snapshot, and sets its node back when a script restores one, as binser's save does.
local onlr = require("onlr")
local save = require("onlr.library.save")

---What a save keeps of its node: its place, whether it is on, whether it still exists, and the properties of its components that
---it names. A spawned node with it is spawned again when the save is read.
---@class onlr.saved : onlr.Component
local Saved = {}

---The node's place, turn, scale and z.
Saved.place = onlr.property.bool(true)
---Whether the node is on, as node:setActive sets it.
Saved.active = onlr.property.bool(false, { label = "On or off" })
---A node that was destroyed stays destroyed, as a coin that was taken; a spawned node is spawned again.
Saved.exists = onlr.property.bool(true)
---The properties that the save keeps, each its type and its name, such as player.coins: values and paths, not images or nodes.
Saved.properties = onlr.property.list(onlr.property.string("", { pick = "property" }))

function Saved:load()
  save._loaded(self.node)
end

function Saved:destroy()
  if self.exists then
    save._ended(self.node)
  end
end

return Saved
