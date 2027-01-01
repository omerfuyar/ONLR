-- A game that a script or an AI agent plays (DESIGN 12.8): nobody sees its window, and it stands still but for the runs that the editor asks for,
-- each some frames long, with the keys and the mouse held as it says. So nothing happens in it while an agent thinks.
-- Each frame of a run is a sixtieth of a second for the game, however long it took, so the same runs play the same way on every computer, and a
-- long one is over soon. The game gets LÖVE's events as from a user, and love.keyboard, love.mouse and love.timer tell what is held and the
-- game's own time. Only a game that the editor holds has these; one that the user plays, and an exported one, have LÖVE's own.

local part = ...
local link = part("link")
local input = part("input")

local held = {
  over = false, -- whether the editor ends the game
}

local STEP = 1 / 60
-- How long a game that stands still waits for the editor before it draws again, in seconds.
local REST = 0.1

local state
local run ---@type { left: integer, frames: integer }? the run that goes on
local picture = false -- whether a picture is asked for, which the end of a frame gives

-- The game's time: that of the runs so far, and in a frame the time that passed in it, so what waits for a time comes to it.
local base, since, last = 0, 0, 0

local function replaceTime(timer)
  local real = timer.getTime
  base, since = real(), real()
  last = base
  function timer.getTime()
    last = math.max(last, base + (run and real() - since or 0))
    return last
  end
  function timer.step()
    if not run then
      return 0
    end
    base, since = math.max(base + STEP, timer.getTime()), real()
    return STEP
  end
  function timer.getDelta()
    return run and STEP or 0
  end
  function timer.getAverageDelta()
    return STEP
  end
  function timer.getFPS()
    return 1 / STEP
  end
end

-- What a list holds, by itself.
local function set(list)
  local out = {}
  for _, item in ipairs(list or {}) do
    out[item] = true
  end
  return out
end

-- Presses and lets go the keys that differ from those of the run before, so one that the next run holds too is held all along.
---@return string? problem
local function giveKeys(list)
  local wanted, found = set(list), {}
  for key in pairs(wanted) do
    local ok, scancode = pcall(love.keyboard.getScancodeFromKey, key)
    if not ok then
      return ("There is no key %s. LÖVE's names are such as right, space, a, return, escape and lshift."):format(tostring(key))
    end
    found[key] = scancode
  end
  for scancode, key in pairs(input.held()) do
    if not wanted[key] then
      input.release(scancode)
    end
  end
  for _, key in ipairs(list or {}) do
    if not input.isHeld(key) then
      input.press(key, found[key])
    end
  end
end

local BUTTONS = { 1, 2, 3, 4, 5 }

local function giveMouse(mouse)
  local x, y = input.place()
  input.move(mouse.x or x, mouse.y or y)
  local down = set(mouse.buttons)
  for _, button in ipairs(BUTTONS) do
    if not down[button] then
      input.button(button, false)
    end
  end
  for _, button in ipairs(mouse.buttons or {}) do
    input.button(button, true)
  end
end

---Starts a run: the game goes on for some seconds, at least a frame.
---@param message { seconds: number, keys: string[]?, mouse: { x: number?, y: number?, buttons: integer[]? }?, wheel: { x: number?, y: number? }?, text: string? }
function held.run(message)
  local problem = love.keyboard and giveKeys(message.keys)
  if problem then
    link.send({ type = "ran", seconds = 0, problem = problem })
    return
  end
  giveMouse(message.mouse or {})
  if message.wheel then
    love.event.push("wheelmoved", message.wheel.x or 0, message.wheel.y or 0)
  end
  input.type(message.text or "")
  local frames = math.max(1, math.floor(message.seconds / STEP + 0.5))
  run = { left = frames, frames = frames }
  state.paused = false
end

---Takes a picture of what the window shows at the end of the next frame, and sends it as a PNG file's bytes.
function held.picture()
  picture = true
  love.graphics.captureScreenshot(function(imageData)
    picture = false
    link.send({ type = "picture" }, imageData:encode("png"):getString())
  end)
end

---Called once in each turn of the loop, before the link is read: ends a run whose frames are done, and waits while the game stands still.
function held.turn()
  if run then
    run.left = run.left - 1
    if run.left <= 0 then
      local frames = run.frames
      run, state.paused = nil, true
      link.send({ type = "ran", seconds = frames * STEP })
    end
  end
  if not run and not picture then
    link.wait(REST)
  end
end

---Whether the game stands still, so a love.run of its own, which nothing else holds, waits where its frame ends.
function held.still()
  return not run and not picture and not link.closed and not held.over
end

---@param loopState table what the engine's loop reads of the runner (onlr.loop._runner)
function held.start(loopState)
  state = loopState
  part("window").hide()
  state.paused = true
  if love.timer then
    replaceTime(love.timer)
  end
  input.stand()
  -- a game that stops while its window has no focus runs here too
  if love.window then
    love.window.hasFocus = function()
      return true
    end
    love.window.hasMouseFocus = love.window.hasFocus
  end
end

return held
