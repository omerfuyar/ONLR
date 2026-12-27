-- A type that sets the game's own error handler, as main.lua may, and a library's over it, and then fails: the link's test reads that the editor hears of the error.
---@class ownhandler : onlr.Component
local OwnHandler = {}

function OwnHandler:load()
  local before = love.errorhandler
  function love.errorhandler(message)
    print("the game's own handler: " .. tostring(message))
    return before(message)
  end
  local own = love.errorhandler
  function love.errorhandler(message)
    print("a library's handler, before the game's own")
    return own(message)
  end
  error("this component fails with a handler")
end

return OwnHandler
