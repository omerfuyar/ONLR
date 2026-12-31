-- Checks the anim8 package (DESIGN 11.5): an animation sets its sprite's quad to each frame in turn, loops, plays
-- another on play, stops at the end of one that does not loop and tells its node, and plays a range backwards. Its runs
-- of frames go on in another row, each for its own duration, and a script that changes the sprite's image or a property
-- makes the animations again. Marks tell the node which frame came, also when a long frame of the game goes past several, and with Follow
-- states the animation of a state's name plays.
local check = require("check")
local onlr = require("onlr")

check.fixedTime(1 / 60)

-- The column and row, from 1, of the frame that a node's sprite shows.
local function frame(node)
  local quad = node.components.onlr.sprite.quad
  check.equal(quad.width, 16, "a frame is 16 pixels wide")
  return quad.x / 16 + 1, quad.y / 16 + 1
end

check.run(function()
  local tree = onlr.tree
  local roller, jumper = assert(tree.find("Roller")), assert(tree.find("Jumper"))
  local animation = roller.components.anim8.animation

  -- Without first, the first of the list plays, from its first frame.
  check.equal(animation.current, "roll", "the first animation of the list plays")
  check.equal(select(1, frame(roller)), 1, "from the first frame")
  check.equal(select(2, frame(roller)), 1, "of the first row")
  check.equal(#animation:get().frames, 4, "get() gives anim8's animation")

  -- first names the animation that plays first; 4-1 plays the row backwards, each frame for 0.2 seconds.
  local other = jumper.components.anim8.animation
  check.equal(other.current, "jump", "first chooses the animation")
  check.equal(frame(jumper), 4, "4-1 starts at the fourth column")

  -- A frame shows for 0.1 seconds: 7 frames of the game are past it.
  check.frames(7)
  check.equal(frame(roller), 2, "the second frame after 0.1 seconds")
  check.frames(18)
  check.equal(frame(roller), 1, "and the first again after 0.4: it loops")
  check.equal(frame(jumper), 2, "the jumper went back two columns in 0.4 seconds")

  -- play: another animation, from its first frame. Playing the one that plays changes nothing.
  animation:play("jump")
  check.equal(select(2, frame(roller)), 2, "the jump shows the second row")
  check.equal(frame(roller), 1, "from its first frame")
  check.frames(7)
  animation:play("jump")
  check.equal(frame(roller), 2, "play of the animation that plays goes on")
  check.frames(30)
  check.equal(frame(roller), 3, "it stops on its last frame")
  check.equal(animation:isPlaying(), false, "and plays no more")
  check.equal(#roller.components.probe.ended, 1, "its node is told once")
  check.equal(roller.components.probe.ended[1], "jump", "with the animation's name")
  animation:play("jump")
  check.equal(frame(roller), 1, "play starts one that stopped again")
  check.fails(function()
    animation:play("fly")
  end, "there is no animation fly", "play of a name that is not in the list fails")

  -- pause holds the frame, and resume goes on.
  animation:play("roll")
  animation:pause()
  check.frames(30)
  check.equal(frame(roller), 1, "a paused animation holds its frame")
  animation:resume()
  check.frames(7)
  check.equal(frame(roller), 2, "and resume goes on")
  check.equal(frame(jumper), 1, "the jumper stopped on its last frame, the first column")
  check.equal(jumper.components.probe.ended[1], "jump", "and was told")

  -- Runs: the walker shows the end of the first row for 0.1 seconds a frame, then the start of the second for 0.3.
  local walker = assert(tree.find("Walker"))
  local walk = walker.components.anim8.animation
  walk:play("walk", true)
  check.equal({ frame(walker) }, { 3, 1 }, "the walk starts at its first run")
  check.equal(#walk:get().frames, 4, "its runs make four frames")
  check.frames(7)
  check.equal({ frame(walker) }, { 4, 1 }, "the first run's next frame after 0.1 seconds")
  check.frames(6)
  check.equal({ frame(walker) }, { 1, 2 }, "then the second run, in the next row")
  check.frames(12)
  check.equal({ frame(walker) }, { 1, 2 }, "whose frame shows longer: 0.3 seconds")
  check.frames(6)
  check.equal({ frame(walker) }, { 2, 2 }, "and then its next")

  -- A script that changes a property makes the animations again: the one that plays goes on at its frame.
  local runs = walk.animations[1].frames
  runs[2].rows = "1"
  check.frames(1)
  check.equal({ frame(walker) }, { 2, 1 }, "a changed run shows at once, at the frame it was on")
  check.equal(walk.current, "walk", "and the same animation plays")
  walk.animations[#walk.animations + 1] = { name = "spin", loop = true, frames = { { columns = "1-4", rows = "2", duration = 0.1 } } }
  walk:play("spin")
  check.equal({ frame(walker) }, { 1, 2 }, "an animation that a script adds plays")

  -- A new image is cut again: one of 32 by 16 pixels has two frames in one row.
  local sprite = walker.components.onlr.sprite
  sprite.image = love.graphics.newImage(love.image.newImageData(32, 16))
  local err = check.fails(function()
    walk:play("spin")
  end, "There is no frame for x=3, y=1", "a new image cuts the grid again, which lacks the third column")
  check.ok(err and err:find("anim8.animation walk", 1, true), "the error names the animation")
  walk.animations = { { name = "small", loop = true, frames = { { columns = "2-1", rows = "1", duration = 0.1 } } } }
  check.frames(1)
  check.equal(walk.current, "small", "an animation that is gone gives way to the first")
  check.equal({ frame(walker) }, { 2, 1 }, "which plays the frames of the new image")

  -- Two animations of one name are an error, and so is playing one with no frames.
  walk.animations[2] = { name = "small", loop = false, frames = { { columns = "1", rows = "1", duration = 0.1 } } }
  check.fails(function()
    walk:play("small")
  end, "two animations are named small", "a name that two animations have fails")
  walk.animations[2] = { name = "still", loop = true, frames = {} }
  walk:play("small")
  check.fails(function()
    walk:play("still")
  end, "the animation still has no frames", "an animation with no frames stops no other, and cannot play")
  walk.animations[2] = { name = "empty", loop = true, frames = { { columns = "", rows = "", duration = 0.1 } } }
  check.fails(function()
    walk:play("small")
  end, "set columns and rows for frame 1", "empty columns/rows fails clearly instead of guessing 1-4")
  walk.animations = {
    { name = "walk", loop = true, frames = { { columns = "1", rows = "1", duration = 0.1, mark = "left" }, { columns = "2", rows = "1", duration = 0.1, mark = "right" } } },
    { name = "swing", loop = false, frames = { { columns = "1", rows = "1", duration = 0.1 }, { columns = "2-1", rows = "1", duration = 0.1, mark = "hit" } } },
  }

  -- Marks: the node is told each as its frame comes, the first frame's too.
  local probe = walker.components.probe
  probe.marks, probe.ended = {}, {}
  walk:play("walk", true)
  check.frames(1)
  check.equal(probe.marks, { "walk left" }, "the first frame's mark is told as the animation starts")
  check.frames(5)
  check.equal(probe.marks, { "walk left" }, "once, however long the frame shows")
  check.frames(8)
  check.equal(probe.marks, { "walk left", "walk right", "walk left" }, "each mark as its frame comes, and again after the loop")
  probe.marks = {}
  walk:update(5)
  check.equal(#probe.marks, 2, "a long update tells the marks that it went past, each once")

  -- An animation that does not loop tells its last marks, and then its end; one that a mark's answer plays has marks of its own.
  probe.marks = {}
  walk:play("swing")
  walk:update(1)
  check.equal(probe.marks, { "swing hit" }, "a long update misses no mark")
  check.equal(probe.ended, { "swing" }, "and tells the end")
  check.frames(10)
  check.equal(probe.marks, { "swing hit" }, "a frame that stays is told no more")
  probe.marks, probe.ended = {}, {}
  probe.answer = function(name)
    if name == "swing" then
      walk:play("walk")
    end
  end
  walk:play("swing")
  walk:update(1)
  check.equal(walk.current, "walk", "a mark's answer plays another animation")
  check.equal(probe.ended, {}, "so the first one never ends")
  probe.answer = nil

  -- Follow states: the animation named as the state plays; without the switch, or without an animation of the name, nothing changes.
  walker:send("stateChanged", "attack", "walk", "swing")
  check.equal(walk.current, "walk", "Follow states is off by default")
  walk.followStates = true
  walker:send("stateChanged", "attack", "walk", "swing")
  check.equal(walk.current, "swing", "the animation of the state's name plays")
  walker:send("stateChanged", "rest", "swing", "asleep")
  check.equal(walk.current, "swing", "a state without an animation changes nothing")
end)
