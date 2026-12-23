-- A type that fails in its load or its enable, as the property at says, and writes its calls into shared/log.lua.
local onlr = require("onlr")
local log = require("shared.log")

---@class refusing : onlr.Component
local Refusing = {}

Refusing.at = onlr.property.string("load")

for _, name in ipairs({ "load", "enable", "start", "update", "disable", "destroy" }) do
  Refusing[name] = function(self)
    log.add("refusing." .. name)
    if self.at == name then
      error("refusing fails in " .. name)
    end
  end
end

return Refusing
