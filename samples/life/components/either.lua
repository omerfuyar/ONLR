-- A type that needs one of two, log or later (DESIGN 6.6): its node may lose one of them, but not both, also in one frame.
---@class either : onlr.Component
local Either = {}

Either.needs = { { "log", "later" } }

return Either
