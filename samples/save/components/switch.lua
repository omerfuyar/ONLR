-- Notes its node's name when the node turns on or off, so the save's test reads in which order a restore turned them (DESIGN 7.3).
---@class switch : onlr.Component
local Switch = {}

Switch.turned = {}

function Switch:enable()
  Switch.turned[#Switch.turned + 1] = "on " .. self.node.name
end

function Switch:disable()
  Switch.turned[#Switch.turned + 1] = "off " .. self.node.name
end

return Switch
