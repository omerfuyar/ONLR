-- A type that sets the game's own error handler, as main.lua may, and then fails: the link's test reads that the editor hears of the error.
---@class ownhandler : onlr.Component
local OwnHandler = {}

function OwnHandler:load()
  local before = love.errorhandler
  function love.errorhandler(message)
    print("the game's own handler: " .. tostring(message))
    return before(message)
  end
  error("this component fails with a handler")
end

return OwnHandler
