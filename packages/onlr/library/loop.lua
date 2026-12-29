-- onlr.loop: the steps that the engine adds to LÖVE's loop (DESIGN 8.1). The engine's love.run calls them,
-- around LÖVE's own callbacks. A game that sets its own love.run calls them from its own loop instead.

local data = require("onlr.library.data")
local life = require("onlr.library.life")
local shaders = require("onlr.library.shader")
local tree = require("onlr.library.tree")

---@class onlr.loop
local loop = {}

-- The time that fixedUpdate has not used yet.
local rest = 0

-- What the runner's files set when the editor started the game (DESIGN 12.1): frame() is called once
-- in each turn of the loop, and over() once the game is drawn, before the frame shows. While paused is true the loop draws and calls
-- nothing else of the game; step asks for one frame of a fixed step while paused. The loop says of each turn whether the game ran in it,
-- in ran, and how many seconds its update and its draw took, in updateTime and drawTime, for the editor's graph of them (DESIGN 12.6);
-- an exported game has no runner, and measures nothing.
---@type {frame: fun()?, over: fun()?, paused: boolean?, step: boolean?, ran: boolean?, updateTime: number?, drawTime: number?}?
loop._runner = nil

-- Whether the engine's own love.run runs, and not a game's.
loop._running = false

-- The clock of a loop that no runner measures.
local function still()
  return 0
end

---Loads the top node and the first root. Called once, after love.load.
function loop.load()
  tree._load()
end

---Calls the components' function of an event's name, after LÖVE's handler of it.
---@param name string such as "keypressed"
---@param ... any what LÖVE gives with the event
---@return boolean stay for quit only: a component's quit returned true, so the game does not quit
function loop.event(name, ...)
  local any = life.call(name, ...)
  return name == "quit" and any
end

---Calls the components' fixedUpdate as often as the time asks, then their update, then their lateUpdate.
---Called after love.update.
---@param dt number seconds since the last frame
function loop.update(dt)
  local step = 1 / (data.manifest().fixedRate or 50)
  rest = rest + dt
  local count = 0
  while rest >= step and count < 8 do
    life.call("fixedUpdate", step)
    rest = rest - step
    count = count + 1
  end
  if rest >= step then
    rest = 0
  end
  life.call("update", dt)
  life.call("lateUpdate", dt)
  shaders.advance(dt)
end

---Calls the components' draw in the order of drawing, and each group's drawTree in its place. Called before love.draw.
function loop.draw()
  shaders.fillAll()
  life.draw()
end

---Takes out what was destroyed, loads a new root if a script asked for one,
---and calls start of the components that started to run. Called when the frame ends.
function loop.endFrame()
  tree._endFrame()
end

---The engine's love.run: LÖVE's own loop, with the steps above added. onlr.start makes it LÖVE's.
---@return fun(): any
function loop.run()
  if love.load then
    ---@diagnostic disable-next-line: undefined-field
    love.load(love.arg.parseGameArguments(arg), arg)
  end
  loop.load()
  loop._running = true
  if love.timer then
    love.timer.step()
  end
  local dt = 0

  return function()
    local runner = loop._runner
    if runner and runner.frame then
      runner.frame()
    end
    local paused = runner and runner.paused and not runner.step
    -- the time of update is all that the game does outside its draw: what it does on the events, and at the end of the frame, as when it loads
    -- a new root; pump and present wait for the system and the screen, so they are left out
    local clock = runner and love.timer and love.timer.getTime or still
    if love.event then
      love.event.pump()
    end
    local started = clock()
    if love.event then
      for name, a, b, c, d, e, f in love.event.poll() do
        if name == "quit" then
          local stay = not paused and love.quit and love.quit()
          if not paused and loop.event("quit", a) then
            stay = true
          end
          if not stay then
            return a or 0
          end
        elseif not paused then
          ---@diagnostic disable-next-line: undefined-field
          love.handlers[name](a, b, c, d, e, f)
          loop.event(name, a, b, c, d, e, f)
        end
      end
    end
    local updateTime = clock() - started

    if love.timer then
      dt = love.timer.step()
    end
    if runner and runner.step then
      dt = 1 / (data.manifest().fixedRate or 50)
      rest = 0
    end
    started = clock()
    if not paused then
      if love.update then
        love.update(dt)
      end
      loop.update(dt)
    end
    updateTime = updateTime + clock() - started

    if love.graphics and love.graphics.isActive() then
      started = clock()
      love.graphics.origin()
      love.graphics.clear(love.graphics.getBackgroundColor())
      loop.draw()
      if love.draw then
        love.draw()
      end
      if runner then
        runner.drawTime = clock() - started
        if runner.over then
          runner.over()
        end
      end
      love.graphics.present()
    end

    started = clock()
    if not paused then
      loop.endFrame()
    end
    if runner then
      runner.ran, runner.updateTime = not paused, updateTime + clock() - started
      runner.step = false
    end
    if love.timer then
      love.timer.sleep(0.001)
    end
  end
end

return loop
