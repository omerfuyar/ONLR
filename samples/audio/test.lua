-- Checks the components of sound (DESIGN 10.2): a source of music streams and loops from its start; a source plays when a script asks,
-- and its node is told when it ends; playNew plays copies over each other; a sound with a place follows its node, and
-- one without plays at the listener; a script's changes reach LÖVE; a node turned off pauses its sounds; the listener
-- hears from its node, or from its camera's point; a stereo sound cannot have a place; and a script may stream a sound. The
-- mixer's master volume is LÖVE's, and a source plays at its volume times its kind's, which a script changes. A source plays a part of its
-- file, whole or streamed, and loops back to where its part says; it fades in and out; it picks among several sounds by chance or in turn, with
-- a pitch and a volume of its own; and a kind that plays one at a time stops the sound before.
local check = require("check")
local onlr = require("onlr")

check.fixedTime(1 / 60)

local function near(actual, expected, what, within)
  check.ok(math.abs(actual - expected) <= (within or 0.01), ("%s: %s, not about %s"):format(what, tostring(actual), tostring(expected)))
end

check.run(function()
  local tree = onlr.tree
  check.frames(1)

  -- Music: a source that streams, loops and plays from its start.
  local song = assert(tree.find("Song")).components.onlr.audio.source
  local track = assert(song:get())
  check.equal(track:getType(), "stream", "music streams")
  check.equal(track:isLooping(), true, "and loops")
  check.equal(song:isPlaying(), true, "and plays from its start")
  near(track:getVolume(), 0.2, "at its volume times its kind's")

  -- A source: decoded whole, silent until a script plays it, and its node told when it ends.
  local beepNode = assert(tree.find("Beep"))
  local beep = beepNode.components.onlr.audio.source
  check.equal(assert(beep:get()):getType(), "static", "a source is decoded whole")
  check.equal(beep:isPlaying(), false, "without autoPlay it waits")
  check.equal(beep:get():isRelative(), true, "a mono sound without a place plays at the listener")
  beep:play()
  -- before the next frame, as the beep takes a tenth of a second and a frame of a slow computer may take longer
  check.equal(beep:isPlaying(), true, "play plays it")
  check.frames(1)
  love.timer.sleep(0.25)
  check.frames(1)
  check.equal(beep:isPlaying(), false, "it ends")
  check.equal(beepNode.components.probe.ends, 1, "and its node is told")
  check.frames(2)
  check.equal(beepNode.components.probe.ends, 1, "once")
  beep:play()
  beep:stop()
  check.frames(1)
  check.equal(beepNode.components.probe.ends, 1, "stop does not tell it")

  -- playNew: copies that play over each other, and stop stops them all.
  local a, b = beep:playNew(), beep:playNew()
  check.ok(a ~= b and a:isPlaying() and b:isPlaying(), "two copies play at once")
  beep:stop()
  check.ok(not a:isPlaying() and not b:isPlaying(), "stop stops the copies")

  -- A script's changes reach LÖVE in the next frame, as a tween's do.
  beep.volume, beep.pitch, beep.looping = 0.3, 1.5, true
  check.frames(1)
  near(beep:get():getVolume(), 0.3, "the volume")
  near(beep:get():getPitch(), 1.5, "the pitch")
  check.equal(beep:get():isLooping(), true, "looping")

  -- A sound with a place: at its node in the world, following it.
  local humNode = assert(tree.find("Hum"))
  local hum = assert(humNode.components.onlr.audio.source:get())
  local humLength = hum:getDuration()
  check.equal(hum:isRelative(), false, "a sound with a place is in the world")
  local x, y = hum:getPosition()
  check.equal({ x, y }, { 280, 60 }, "at its node")
  local min, max = hum:getAttenuationDistances()
  check.equal({ min, max }, { 50, 400 }, "with its distances")
  humNode.posX = 100
  check.frames(1)
  check.equal((hum:getPosition()), 100, "and follows it")

  -- A node turned off pauses its sounds, and they play on.
  local songNode = assert(tree.find("Song"))
  songNode:setActive(false)
  check.equal(song:isPlaying(), false, "a node turned off pauses its sound")
  songNode:setActive(true)
  check.equal(song:isPlaying(), true, "and it plays on")
  -- A node that setPaused pauses pauses its sounds too, through nodePaused, and they play on when it is resumed (DESIGN 6.4).
  songNode:setPaused(true)
  check.equal(song:isPlaying(), false, "a paused node pauses its sound")
  check.frames(2)
  check.equal(song:isPlaying(), false, "and it stays paused")
  songNode:setPaused(false)
  check.equal(song:isPlaying(), true, "and it plays on when resumed")

  -- A fade curve: the sound's volume over the distance to the listener, from reference to max, in place of OpenAL's model.
  local humSource = humNode.components.onlr.audio.source
  humSource.place.falloff = "curve"
  humSource.place.fade[1].blend = "steps"
  humSource.place.fade[1].y, humSource.place.fade[2].y = 0.5, 0
  check.frames(1)
  local ex, ey = love.audio.getPosition()
  humNode.posX, humNode.posY = ex + 20, ey
  check.frames(1)
  near(hum:getVolume(), humSource.volume * 0.5, "nearer than reference, the volume is the curve's left")
  check.equal(hum:getRolloff(), 0, "and OpenAL fades it no more")
  humNode.posX = ex + 300
  check.frames(1)
  near(hum:getVolume(), humSource.volume * 0.5, "a step holds until the next point")
  humSource.place.fade[1].blend = nil
  check.frames(1)
  near(hum:getVolume(), humSource.volume * 0.5 * (1 - 250 / 350), "smooth from reference to max, as onlr.Curve's at gives it " .. table.concat({ love.audio.getPosition() }, " ") .. " " .. table.concat({ humNode:toWorld(0, 0) }, " "))
  humSource.place.falloff = "model"
  check.frames(1)
  check.equal(hum:getRolloff(), humSource.place.rolloff, "the model fades it again")

  -- The listener: LÖVE's, at its node, with its distance model.
  local ears = assert(tree.find("Ears"))
  local lx, ly = love.audio.getPosition()
  check.equal({ lx, ly }, { 80, 60 }, "the listener is at its node")
  check.equal(love.audio.getDistanceModel(), "linearclamped", "and its distance model")
  ears.posX = 90
  check.frames(1)
  check.equal((love.audio.getPosition()), 90, "and follows it")
  local view = ears:addComponent("onlr.camera.view", { posX = 200, posY = 10 })
  check.frames(1)
  lx, ly = love.audio.getPosition()
  check.equal({ lx, ly }, { 290, 70 }, "on a camera's node, it hears from the camera's point")
  view.posX = 0
  check.fails(function()
    tree.newNode("More ears"):addComponent("onlr.audio.listener")
  end, "a game has one listener", "a second listener is an error")

  -- A stereo sound has no place in the world.
  check.fails(function()
    tree.newNode("Wide"):addComponent("onlr.audio.source", { sound = "sounds/wide.wav", place = { positional = true } })
  end, "has one channel", "a stereo sound with a place is an error")
  local wide = tree.newNode("Wide too"):addComponent("onlr.audio.source", { sound = "sounds/wide.wav" })
  wide:play()
  check.equal(wide:isPlaying(), true, "and plays without one")
  wide:stop()

  -- A script gives a sound as a path, or with stream.
  local streamed = tree.newNode("Streamed"):addComponent("onlr.audio.source", { sound = { path = "sounds/beep.wav", stream = true } })
  check.equal(assert(streamed:get()):getType(), "stream", "a script's sound with stream streams")
  check.equal(wide:get():getType(), "static", "and a path alone is decoded whole")

  -- The mixer: its master volume is LÖVE's, and its kinds' volumes reach their sounds, and their copies, in the next frame.
  local mixer = assert(tree.find("Mixer")).components.onlr.audio.mixer
  near(love.audio.getVolume(), 0.5, "the master volume")
  mixer.master = 0.8
  check.frames(1)
  near(love.audio.getVolume(), 0.8, "a script's master volume")
  mixer:setVolume("music", 1)
  check.equal(mixer:getVolume("music"), 1, "setVolume sets a kind's volume")
  check.frames(1)
  near(track:getVolume(), 0.4, "which its sounds take")
  beep.looping = false
  beep.volume = 1
  local copy = beep:playNew()
  mixer.kinds[2].volume = 0.25
  check.frames(1)
  near(beep:get():getVolume(), 0.25, "a kind's volume that a script sets in the list")
  near(copy:getVolume(), 0.25, "and the copies that play take it too")
  beep:stop()
  check.fails(function()
    mixer:setVolume("voice", 1)
  end, "has no kind voice", "a kind that the mixer lacks")
  beep.kind = "voice"
  check.fails(function()
    beep:update()
  end, "onlr.audio.source on Beep: the onlr.audio.mixer on Mixer has no kind voice", "a source of a kind that the mixer lacks")
  beep.kind = "effects"
  check.fails(function()
    tree.newNode("More mixing"):addComponent("onlr.audio.mixer")
  end, "a game has one mixer", "a second mixer is an error")
  mixer:setEnabled(false)
  check.frames(1)
  near(track:getVolume(), 0.4, "without a mixer, a sound plays at its own volume")
  near(love.audio.getVolume(), 1, "and LÖVE's master volume is whole")
  check.fails(function()
    tree.newNode("Twice"):addComponent("onlr.audio.mixer", { kinds = { { name = "a", volume = 1 }, { name = "a", volume = 1 } } })
  end, "two kinds are named a", "two kinds of one name")
  mixer:setEnabled(true)

  -- A part of a file, cut out of the decoded one: its length, and where it ends.
  local function newSource(values)
    return tree.newNode("Made"):addComponent("onlr.audio.source", values)
  end
  local cut = newSource({ sound = "sounds/hum.wav", part = { from = 0.1, to = 0.3 } })
  near(cut:getDuration(), 0.2, "a part has its own length")
  check.equal(cut:get():getType(), "static", "a part of a decoded sound is one")
  cut:play()
  cut:seek(0.1)
  near(cut:tell(), 0.1, "seek and tell count from the part's start", 0.03)
  love.timer.sleep(0.2)
  check.frames(1)
  check.equal(cut:isPlaying(), false, "and it ends at the part's end")
  cut.part.to = 0
  check.frames(1)
  near(cut:getDuration(), humLength - 0.1, "a changed part is taken, and an end of 0 is the file's")

  -- A whole file that streams and loops tells its place in the file, also after the first round.
  local round = newSource({ sound = { path = "sounds/beep.wav", stream = true }, looping = true })
  round:play()
  local length, far = round:getDuration(), 0
  local stops = love.timer.getTime() + 4 * length
  while love.timer.getTime() < stops do
    love.timer.sleep(0.01)
    check.frames(1)
    far = math.max(far, round:tell())
  end
  check.equal(round:isPlaying(), true, "a streamed file loops")
  check.ok(far < length and far > length / 3, ("and tells where it is in the file: %g of %g"):format(far, length))
  round:stop()

  -- A part that streams, and a loop that goes back to another place than its start: no gap, and told from the part's start.
  local loop = newSource({
    sound = { path = "sounds/song.wav", stream = true }, looping = true, part = { from = 0.1, to = 0.5, loopFrom = 0.4 },
  })
  near(loop:getDuration(), 0.4, "a part that streams has its length")
  loop:play()
  local highest, lowest = 0, 1
  local ends = love.timer.getTime() + 1
  while love.timer.getTime() < ends do
    love.timer.sleep(0.01)
    check.frames(1)
    local at = loop:tell()
    highest = math.max(highest, at)
    if love.timer.getTime() > ends - 0.5 then
      lowest = math.min(lowest, at)
    end
  end
  check.equal(loop:isPlaying(), true, "a loop goes on")
  check.ok(highest <= 0.41 and highest > 0.3, "up to its part's end: " .. highest)
  check.ok(lowest >= 0.29 and lowest < 0.4, "and back to where its loop goes, not to its start: " .. lowest)
  -- from here on it is far from the loop's end, so a slow frame does not take it round
  loop:seek(0.05)
  loop:pause()
  local held = loop:tell()
  check.equal(loop:isPlaying(), false, "it pauses")
  loop:play()
  near(loop:tell(), held, "and plays on from there", 0.15)
  -- a file that is saved while the game runs is a new source of the same file, which goes on where the old one was (DESIGN 12.7)
  loop:seek(0.05)
  held = loop:tell()
  loop.sound = newSource({ sound = { path = "sounds/song.wav", stream = true } }).sound
  check.frames(1)
  near(loop:tell(), held, "a sound of the same file goes on", 0.15)
  check.equal(loop:isPlaying(), true, "and plays")
  loop.looping = false
  check.frames(1)
  check.equal(loop:isPlaying(), true, "turned to no loop, it plays to its part's end")
  love.timer.sleep(0.5)
  check.frames(2)
  check.equal(loop:isPlaying(), false, "and ends")
  loop:stop()

  -- Fades: in with play, out with stop, which counts as stopped at once.
  local fading = newSource({ sound = "sounds/hum.wav", looping = true, fade = 0.5, volume = 0.8 })
  fading:play()
  near(fading:get():getVolume(), 0, "a fade starts silent")
  check.frames(15)
  near(fading:get():getVolume(), 0.4, "is half in at half its time", 0.03)
  check.frames(20)
  near(fading:get():getVolume(), 0.8, "and whole at its end")
  fading:stop()
  check.equal(fading:isPlaying(), false, "stop is stopped")
  check.frames(15)
  near(fading:get():getVolume(), 0.4, "while it fades out", 0.03)
  check.equal(fading:get():isPlaying(), true, "still heard")
  check.frames(20)
  check.equal(fading:get():isPlaying(), false, "and then silent")
  fading:play(0)
  near(fading:get():getVolume(), 0.8, "play(0) fades nothing in")
  fading:stop(0)
  check.equal(fading:get():isPlaying(), false, "and stop(0) stops at once")

  -- Several sounds: in turn, and by chances that add up to 1, where the main sound has what is left.
  local function soundOf(source)
    return (onlr.getFile(source.voice.sound) or ""):match("(%w+)%.wav$")
  end
  local steps = newSource({
    sound = "sounds/beep.wav",
    variation = { order = "in turn", more = { { sound = "sounds/hum.wav" }, { sound = "sounds/song.wav" } } },
  })
  local order = {}
  for i = 1, 4 do
    steps:play(0)
    order[i] = soundOf(steps)
    steps:stop(0)
  end
  check.equal(order, { "beep", "hum", "song", "beep" }, "in turn, the main sound first")
  steps.variation.order = "random"
  steps.variation.more[1].chance, steps.variation.more[2].chance = 0.1, 0.6
  local times = { beep = 0, hum = 0, song = 0 }
  for _ = 1, 400 do
    steps:play(0)
    times[soundOf(steps)] = times[soundOf(steps)] + 1
    steps:stop(0)
  end
  check.ok(times.beep > 70 and times.beep < 175, "the main sound has what is left, about 120 of 400: " .. times.beep)
  check.ok(times.hum > 12 and times.hum < 85, "a chance of 0.1, about 40: " .. times.hum)
  check.ok(times.song > 185 and times.song < 295, "and of 0.6, about 240: " .. times.song)
  steps.variation.more[2].chance = 1
  steps.variation.more[1].chance = 0
  steps:play(0)
  check.equal(soundOf(steps), "song", "a chance of 1 is always")
  steps:stop(0)
  steps.variation.pitch, steps.variation.volume = 0.1, 0.5
  local low, high, quiet = 2, 0, 1
  for _ = 1, 60 do
    steps:play(0)
    local source = assert(steps:get())
    low, high = math.min(low, source:getPitch()), math.max(high, source:getPitch())
    quiet = math.min(quiet, source:getVolume())
    steps:stop(0)
  end
  check.ok(low >= 0.9 and low < 0.95 and high <= 1.1 and high > 1.05, "a pitch of its own each time")
  check.ok(quiet >= 0.5 and quiet < 0.7, "and a volume")

  -- A kind that plays one at a time: the sound before fades out as the next one starts.
  mixer.kinds[2].single = true
  local calm = newSource({ sound = "sounds/hum.wav", looping = true, kind = "effects", fade = 0.2 })
  local boss = newSource({ sound = "sounds/song.wav", looping = true, kind = "effects", fade = 0.2 })
  calm:play()
  check.frames(15)
  boss:play()
  check.ok(not calm:isPlaying() and boss:isPlaying(), "the next song stops the one before")
  check.frames(6)
  check.ok(calm:get():isPlaying() and calm:get():getVolume() < 0.25 and boss:get():getVolume() > 0, "one fades out while the other fades in")
  check.frames(10)
  check.equal(calm:get():isPlaying(), false, "until only the next is heard")
  local one = boss:playNew()
  check.frames(15)
  check.ok(not boss:isPlaying() and one:isPlaying(), "a new copy is one of them")
  boss:stop(0)
  mixer.kinds[2].single = false

  -- positional applies when a script changes it, as the other properties do.
  beep.place.positional = true
  check.frames(1)
  check.equal(beep:get():isRelative(), false, "a sound that a script gives a place is in the world")
end)
