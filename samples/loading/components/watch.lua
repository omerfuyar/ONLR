-- Tracks lifecycle calls, a node reference, and a translated string for loadAhead tests (DESIGN 7.5).
local onlr = require("onlr")

---@class watch : onlr.Component
---@field target onlr.Node?
---@field label string
local Watch = {}

Watch.target = onlr.property.node()
Watch.label = onlr.property.string("greeting", { translate = true })

Watch.counts = { load = 0, enable = 0, start = 0 }

function Watch:load()
  Watch.counts.load = Watch.counts.load + 1
end

function Watch:enable()
  Watch.counts.enable = Watch.counts.enable + 1
end

function Watch:start()
  Watch.counts.start = Watch.counts.start + 1
end

return Watch
