-- The component type onlr.saved: what a save keeps of its node (DESIGN 10, 7.3). It does nothing while the game runs: onlr.save
-- reads it when a script takes a snapshot, and sets its node back when a script restores one, as binser's save does.
local onlr = require("onlr")

---Marks a node and selected component properties to persist in save files.
---@class onlr.saved : onlr.Component
local Saved = {}

Saved.description = "Marks a node and selected component properties to persist in save files."

---Save node transform (position, rotation, scale, z)
Saved.place = onlr.property.bool(true, { description = "Save node transform (position, rotation, scale, z)" })
---Save whether the node is active
Saved.active = onlr.property.bool(false, { description = "Save whether the node is active" })
---Save the tags that scripts gave the node or took
Saved.tags = onlr.property.bool(false, { description = "Save the tags that scripts gave the node or took" })
---Remember whether this node was destroyed, spawned, or created at runtime
Saved.exists = onlr.property.bool(true, { description = "Remember whether this node was destroyed, spawned, or created at runtime" })
---Component properties to include in save files, such as player.coins
Saved.properties = onlr.property.list(onlr.property.string("", { pick = "property" }), { description = "Component properties to include in save files (such as player.coins)" })

return Saved
