-- On a checkbox: it turns another node on or off, such as music, or an effect's node, or pauses it while checked (DESIGN 6.4).
local onlr = require("onlr")

---@class switch : onlr.Component
local Switch = {}

Switch.target = onlr.property.node({ description = "The node that the checkbox turns on and off" })
Switch.pause = onlr.property.bool(false, { description = "The checkbox pauses the node while checked, with node:setPaused, in place of turning it off" })

function Switch:changed(checked)
  if self.target then
    if self.pause then
      self.target:setPaused(checked)
    else
      self.target:setActive(checked)
    end
  end
end

return Switch
