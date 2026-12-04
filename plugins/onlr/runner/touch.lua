-- The Game bar's Touch (DESIGN 14.3): while the game plays, the mouse is one finger, as a phone's screen is. The runner gives the
-- game LÖVE's events as it polls them, with a press, a drag and a release of the left button followed by touchpressed,
-- touchmoved and touchreleased, before the mouse's own, and the mouse's events with istouch true, as LÖVE gives them on a phone.
-- love.touch tells of the finger while the button is down. Only the game that the editor plays does so; an exported game is
-- LÖVE's own.

local part = ...
local _ = part

return function()
  local poll = love.event.poll
  -- the finger's id, which LÖVE gives as a light userdata and a game only compares
  local finger = setmetatable({}, { __tostring = function()
    return "the mouse's finger"
  end })
  local down, fx, fy = false, 0, 0

  love.event.poll = function()
    local queue = {}
    for name, a, b, c, d, e, f in poll() do
      if (name == "mousepressed" or name == "mousereleased") and not d then
        if c == 1 and name == "mousepressed" then
          down, fx, fy = true, a, b
          queue[#queue + 1] = { "touchpressed", finger, a, b, 0, 0, 1 }
        elseif c == 1 and down then
          down, fx, fy = false, a, b
          queue[#queue + 1] = { "touchreleased", finger, a, b, 0, 0, 1 }
        end
        queue[#queue + 1] = { name, a, b, c, true, e }
      elseif name == "mousemoved" and not e then
        if down then
          fx, fy = a, b
          queue[#queue + 1] = { "touchmoved", finger, a, b, c, d, 1 }
        end
        queue[#queue + 1] = { name, a, b, c, d, true }
      else
        queue[#queue + 1] = { name, a, b, c, d, e, f }
      end
    end
    local i = 0
    return function()
      i = i + 1
      local event = queue[i]
      if event then
        return event[1], event[2], event[3], event[4], event[5], event[6], event[7]
      end
    end
  end

  if love.touch then
    love.touch.getTouches = function()
      return down and { finger } or {}
    end
    love.touch.getPosition = function(id)
      if id == finger and down then
        return fx, fy
      end
      error("Invalid touch id.", 2)
    end
    love.touch.getPressure = function(id)
      if id == finger and down then
        return 1
      end
      error("Invalid touch id.", 2)
    end
  end
end
