-- Checks the flux and tick packages (DESIGN 11.8): a node's tweens move it and its timers call their functions, both
-- wait while the node is turned off and end with it, and stop is safe in their own functions.
local check = require("check")
local onlr = require("onlr")

check.fixedTime(1 / 60)

-- Within 2 pixels: a frame of a tween of 100 pixels in a second is 1.7.
local function near(actual, expected, what)
  check.ok(math.abs(actual - expected) < 2, ("%s: %s, not about %s"):format(what, tostring(actual), tostring(expected)))
end

check.run(function()
  local one, two = assert(onlr.tree.find("One")), assert(onlr.tree.find("Two"))
  local mover, tweens, timers = one.components.mover, one.components.flux.tweens, one.components.tick.timers
  check.ok(tweens ~= nil and timers ~= nil, "a script that needs them gets them")

  -- Half a second and a frame, since 30 steps of 1/60 fall a hair short of 0.5: the tween is half way, the timer has
  -- ticked twice, and the delay has come.
  check.frames(31)
  near(one.posX, 50, "a linear tween is half way after half its time")
  check.equal(mover.ticks, 2, "a timer every quarter of a second has ticked twice")
  check.equal(mover.later, true, "a delay of half a second has come")
  check.equal(tweens:count(), 2, "two tweens move")
  near(mover.hopped, 25 + 75 * (31 / 60 - 0.5) / 0.5, "an ease of a curve: held at a quarter by a step, then straight")

  -- Turned off for half a second: nothing moves, and nothing ticks.
  two:setActive(false)
  local x, ticks = two.posX, two.components.mover.ticks
  check.frames(30)
  check.equal(two.posX, x, "a node turned off: its tweens wait")
  check.equal(two.components.mover.ticks, ticks, "and its timers wait")
  two:setActive(true)

  -- A quarter of a second on: the second node goes on from where it waited, and the first's tween has ended.
  check.frames(15)
  near(two.posX, 75, "the second node goes on from where it waited")
  check.equal(one.posX, 100, "the tween ends at its value")
  check.equal(mover.slid, true, "and calls oncomplete")
  check.equal(mover.hopped, 100, "a tween of a curve's ease ends at its value")
  check.equal(tweens:count(), 0, "and is gone")

  -- stop: a tween of a table stops where it is, and calls no oncomplete; the others go on.
  local a, b, done = { v = 0 }, { v = 0 }, false
  tweens:to(a, 1, { v = 10 }):ease("linear"):oncomplete(function()
    done = true
  end)
  tweens:to(b, 1, { v = 10 }):ease("linear")
  check.frames(30)
  tweens:stop(a)
  check.frames(60)
  near(a.v, 5, "a stopped tween stays where it was")
  check.equal(done, false, "and calls no oncomplete")
  check.equal(b.v, 10, "the other went on")

  -- stop in a timer's own function, while the timers update: every timer ends, and nothing breaks.
  local calls = 0
  for _ = 1, 3 do
    timers:delay(function()
      calls = calls + 1
      timers:stop()
    end, 0.1)
  end
  check.frames(10)
  check.equal(calls, 1, "the first timer stopped the others")
  local count = mover.ticks
  check.frames(30)
  check.equal(mover.ticks, count, "a stopped recurring timer ticks no more")
  check.equal(timers:count(), 0, "no timer waits")

  -- A stopped tween in a tween's own function.
  local c = { v = 0 }
  tweens:to(c, 0.1, { v = 1 }):oncomplete(function()
    tweens:stop()
  end)
  tweens:to({ v = 0 }, 1, { v = 1 })
  tweens:to({ v = 0 }, 1, { v = 1 })
  check.frames(10)
  check.equal(tweens:count(), 0, "stop in oncomplete ends every tween")

  -- Destroyed: a node's timers end with it, and call nothing.
  local second = two.components.mover
  two:destroy()
  local after = second.ticks
  check.frames(30)
  check.equal(second.ticks, after, "a destroyed node's timers call nothing")

  -- The libraries' own stop, of one tween or one timer, in another's function while the group updates: those not yet
  -- reached this frame stop, and the walk goes on to the rest, which it took out from under it before.
  local fired = {}
  local events = {}
  for i = 1, 4 do
    events[i] = timers:delay(function()
      fired[#fired + 1] = i
      if i == 4 then
        events[1]:stop()
        events[2]:stop()
      end
    end, 0.001)
  end
  check.frames(1)
  table.sort(fired)
  check.equal(fired, { 3, 4 }, "a timer's own stop of others in its function: they do not fire, and the rest does")
  check.equal(timers:count(), 0, "and none waits")
  local values = {}
  local moving = {}
  for i = 1, 4 do
    values[i] = { v = 0 }
    moving[i] = tweens:to(values[i], 0.001, { v = 1 })
  end
  moving[4]:oncomplete(function()
    moving[1]:stop()
    moving[2]:stop()
  end)
  check.frames(1)
  check.equal({ values[1].v, values[2].v, values[3].v, values[4].v }, { 0, 0, 1, 1 },
    "a tween's own stop of others in its oncomplete: they stay, and the rest ends")
  check.equal(tweens:count(), 0, "and none moves")

  -- Declarative tweens (DESIGN 11.8): autoplay pingpong moves back and forth, play(name) drives rotation/scale/alpha,
  -- stop(name) stops one named tween, and an unknown name is an error.
  local declared = assert(onlr.tree.find("Declared"))
  local dtw = assert(declared.components.flux.tweens)
  local dpaint = assert(declared.components.onlr.paint)
  check.ok(declared.posX >= 10 and declared.posX <= 70 and dtw:count() >= 1,
    "autoplay pingpong tween runs on Declared: x=" .. tostring(declared.posX))
  dtw:stop("slide")
  local stoppedX = declared.posX
  check.frames(15)
  check.equal(declared.posX, stoppedX, "stop(name) halts a looping named tween cleanly")

  local completed = false
  dtw:play("spin"):oncomplete(function()
    completed = true
  end)
  dtw:play("grow")
  dtw:play("fade")
  check.frames(15)
  near(declared.rot, 0.75, "play('spin') rotates halfway")
  near(declared.sclX, 1.5, "play('grow') scales halfway")
  check.ok(math.abs(dpaint.color[4] - 0.6) < 0.08, "play('fade') fades alpha halfway: " .. tostring(dpaint.color[4]))
  check.frames(20)
  check.ok(math.abs(declared.rot - 1.5) < 1e-4, "spin reaches target rotation")
  check.ok(math.abs(declared.sclX - 2) < 1e-4 and math.abs(declared.sclY - 2) < 1e-4, "grow reaches target scale")
  check.ok(math.abs(dpaint.color[4] - 0.2) < 1e-4, "fade reaches target alpha")
  check.equal(completed, true, "play(name) returns the flux.Tween so :oncomplete chains")
  check.fails(function()
    dtw:play("missing")
  end, "no tween named", "unknown declarative tween name fails clearly")

  -- Declarative alpha tweens share one proxy (so takeover works), mutate color[4] in place without per-frame allocation,
  -- and stop cleanly via tweens:stop(node) (DESIGN 11.8).
  dpaint.color = { 1, 0, 0, 1 }
  dtw:play("fade")
  check.frames(1)
  local colorTable = dpaint.color
  check.frames(10)
  check.equal(dpaint.color, colorTable, "alpha tween updates color[4] in place without allocating tables each frame")
  dtw:play("fadeIn")
  check.equal(dtw:count(), 1, "starting fadeIn while fade runs takes over the alpha tween instead of fighting")
  check.frames(20)
  check.ok(math.abs(dpaint.color[4] - 1) < 1e-4, "taken-over fadeIn reaches alpha 1: " .. tostring(dpaint.color[4]))
  dtw:play("fade")
  check.frames(10)
  dtw:stop(declared)
  local frozenAlpha = dpaint.color[4]
  check.equal(dtw:count(), 0, "stop(node) stops a running declarative alpha tween")
  check.frames(15)
  check.equal(dpaint.color[4], frozenAlpha, "stopped alpha tween stays frozen")

  -- Editor preview pingpong waits delay once (matching runtime), resetEditor restores pose, and drawMarks handles scale 0.
  local previewNode = onlr.tree.newNode("PreviewPingpong", onlr.tree.root)
  previewNode.posX, previewNode.posY = 10, 20
  local ptw = previewNode:addComponent("flux.tweens", {
    tweens = {
      {
        name = "pp",
        property = "position",
        relative = true,
        to = { x = 100, y = 0 },
        duration = 1,
        delay = 0.5,
        ease = "linear",
        loop = "pingpong",
      },
    },
  })
  ptw:updateEditor(0)
  check.equal(previewNode.posX, 10, "pingpong preview starts at base before delay")
  ptw:updateEditor(0.25)
  check.equal(previewNode.posX, 10, "pingpong preview holds at base during initial delay")
  ptw:updateEditor(0.75) -- t = 1.0 (0.5 into first forward leg)
  near(previewNode.posX, 60, "pingpong preview reaches midpoint at delay + 0.5*dur")
  ptw:updateEditor(1.5) -- t = 2.5 (end of first full forward+back cycle, back at base)
  near(previewNode.posX, 10, "pingpong preview returns to base at delay + 2*dur")
  ptw:updateEditor(0.5) -- t = 3.0 (0.5 into second forward leg, NO repeated delay!)
  near(previewNode.posX, 60, "pingpong preview does not repeat delay on subsequent cycles")
  ptw:resetEditor()
  check.equal({ previewNode.posX, previewNode.posY }, { 10, 20 }, "resetEditor restores saved pose")
  -- drawMarks works at normal scale, single-axis zero scale, and both-axes zero scale without errors
  local drawnLines = 0
  local origLine = love.graphics.line
  love.graphics.line = function(...)
    drawnLines = drawnLines + 1
  end
  love.graphics.push("all")
  love.graphics.origin()
  love.graphics.translate(previewNode.posX, previewNode.posY)
  ptw:drawMarks(true)
  love.graphics.pop()
  check.ok(drawnLines > 0, "drawMarks draws path at normal scale")
  drawnLines = 0
  previewNode.sclX = 0
  love.graphics.push("all")
  love.graphics.origin()
  love.graphics.translate(previewNode.posX, previewNode.posY)
  love.graphics.scale(0, 1)
  ptw:drawMarks(true)
  love.graphics.pop()
  check.ok(drawnLines > 0, "drawMarks still draws path when sclX is 0")
  drawnLines = 0
  previewNode.sclY = 0
  love.graphics.push("all")
  love.graphics.origin()
  love.graphics.translate(previewNode.posX, previewNode.posY)
  love.graphics.scale(0, 0)
  ptw:drawMarks(true)
  love.graphics.pop()
  check.ok(drawnLines > 0, "drawMarks still draws path when sclX and sclY are both 0 using cached zoom")
  love.graphics.line = origLine
  previewNode:destroy()

  -- Empty and duplicate tween names fail cleanly on load and play, and are skipped by editor preview/marks (DESIGN 11.8).
  local emptyNode = onlr.tree.newNode("EmptyTweenName", onlr.tree.root)
  check.fails(function()
    emptyNode:addComponent("flux.tweens", {
      tweens = {
        { name = "", property = "position", to = { x = 40, y = 0 }, duration = 0.5 },
      },
    })
  end, "must have a name", "empty tween name fails on addComponent/load")
  emptyNode:destroy()

  local dupNode = onlr.tree.newNode("DupTweenName", onlr.tree.root)
  check.fails(function()
    dupNode:addComponent("flux.tweens", {
      tweens = {
        { name = "pop", property = "position", to = { x = 40, y = 0 }, duration = 0.5 },
        { name = "pop", property = "scale", to = { x = 1, y = 1 }, duration = 0.5 },
      },
    })
  end, 'two tweens are named "pop"', "duplicate tween name fails on addComponent/load")
  dupNode:destroy()

  local mutNode = onlr.tree.newNode("MutTweenName", onlr.tree.root)
  mutNode.posX, mutNode.posY = 5, 6
  local mtw = mutNode:addComponent("flux.tweens", {
    tweens = {
      { name = "ok", property = "position", to = { x = 20, y = 0 }, duration = 1, ease = "linear" },
    },
  })
  -- Runtime mutation adding a duplicate or blank name fails on play(), and editor preview skips both invalid entries.
  mtw.tweens = {
    { name = "", property = "position", to = { x = 50, y = 0 }, duration = 1, ease = "linear" },
    { name = "dup", property = "position", to = { x = 50, y = 0 }, duration = 1, ease = "linear" },
    { name = "dup", property = "scale", to = { x = 2, y = 2 }, duration = 1, ease = "linear" },
  } --[[@as any]]
  check.fails(function()
    mtw:play("dup")
  end, "must have a name", "play() catches runtime-added empty tween name")
  mtw.tweens = {
    { name = "dup", property = "position", to = { x = 50, y = 0 }, duration = 1, ease = "linear" },
    { name = "dup", property = "scale", to = { x = 2, y = 2 }, duration = 1, ease = "linear" },
  } --[[@as any]]
  check.fails(function()
    mtw:play("dup")
  end, 'two tweens are named "dup"', "play() catches runtime-added duplicate tween names")
  -- Node view preview/marks skip empty and duplicate entries without moving the node or drawing marks for them.
  mtw.tweens = {
    { name = "", property = "position", to = { x = 50, y = 0 }, duration = 1, ease = "linear" },
    { name = "dup", property = "position", to = { x = 50, y = 0 }, duration = 1, ease = "linear" },
    { name = "dup", property = "scale", to = { x = 2, y = 2 }, duration = 1, ease = "linear" },
  } --[[@as any]]
  check.equal(mtw:updateEditor(0.5), false, "updateEditor skips empty and duplicate tween entries")
  check.equal({ mutNode.posX, mutNode.posY }, { 5, 6 }, "node stays unmoved when only invalid tween entries exist")
  local invalidLines = 0
  love.graphics.line = function(...)
    invalidLines = invalidLines + 1
  end
  love.graphics.push("all")
  love.graphics.origin()
  love.graphics.translate(mutNode.posX, mutNode.posY)
  mtw:drawMarks(true)
  love.graphics.pop()
  love.graphics.line = origLine
  check.equal(invalidLines, 0, "drawMarks draws nothing for empty or duplicate tween entries")
  mutNode:destroy()
end)
