-- Records lifecycle callback order when Trace.recording is enabled (for save.restore ordering tests).
local onlr = require("onlr")

---@class trace : onlr.Component
local Trace = {}

Trace.recording = false
---@type string[]
Trace.log = {}

Trace.tag = onlr.property.string("")
Trace.ref = onlr.property.node()

local function note(self, kind)
  if Trace.recording then
    local suffix = kind == "load" and self.ref and (":ref=" .. self.ref.name) or ""
    Trace.log[#Trace.log + 1] = kind .. ":" .. self.tag .. suffix
  end
end

function Trace:load()
  note(self, "load")
end

function Trace:enable()
  note(self, "enable")
end

function Trace:disable()
  note(self, "disable")
end

function Trace:destroy()
  note(self, "destroy")
end

return Trace
