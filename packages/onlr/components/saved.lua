-- The component type onlr.saved: what a save keeps of its node (DESIGN 10, 7.3). It does nothing while the game runs: onlr.save
-- reads it when a script takes a snapshot, and sets its node back when a script restores one, as binser's save does.
local onlr = require("onlr")
local save = require("onlr.library.save")

---Marks a node and selected component properties to persist in save files.
---@class onlr.saved : onlr.Component
local Saved = {}

Saved.description = "Marks a node and selected component properties to persist in save files."

---Save node transform (position, rotation, scale, z)
Saved.place = onlr.property.bool(true, { description = "Save node transform (position, rotation, scale, z)" })
---Save whether the node is active
Saved.active = onlr.property.bool(false, { description = "Save whether the node is active" })
---Remember whether this node was destroyed or dynamically spawned
Saved.exists = onlr.property.bool(true, { description = "Remember whether this node was destroyed or dynamically spawned" })
---Component properties to include in save files (eg. player.coins)
Saved.properties = onlr.property.list(onlr.property.string("", { pick = "property" }), { description = "Component properties to include in save files (eg. player.coins)" })

function Saved:load()
  save._loaded(self.node)
end

function Saved:destroy()
  if self.exists then
    save._ended(self.node)
  end
end

return Saved
