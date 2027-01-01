-- Checks loading (DESIGN 6.2): a file loads once, a preloaded node file loads with its holder,
-- and when the root changes the engine keeps the files that the new root names and lets go of the others.
-- Then onlr.tree.loadAhead (DESIGN 7.5): files that load while the game runs, before their node file is the root.
local check = require("check")
local onlr = require("onlr")
local data = require("onlr.library.data")

check.run(function()
  local holder = onlr.tree.root.components.holder
  local one = holder.picture

  -- The root's own files, and those of the node file that it preloads.
  check.equal(data.isLoaded("image:images/one.png"), true, "the root's image")
  check.equal(data.isLoaded("node:nodes/bullet.lua"), true, "the preloaded node file")
  check.equal(data.isLoaded("image:images/two.png"), true, "the image that the preloaded node file names")
  check.equal(data.isLoaded("node:nodes/spark.lua"), false, "a node file without preload waits")
  check.equal(data.isLoaded("image:images/three.png"), false, "and so do its files")

  -- A node file without preload loads when it is first spawned.
  local spark = onlr.tree.spawn(holder.later)
  check.equal(data.isLoaded("image:images/three.png"), true, "loaded at the first spawn")
  local bullet = onlr.tree.spawn(holder.ahead)
  check.equal(bullet.components.holder.picture:typeOf("Image"), true, "a spawn of the preloaded file")
  check.equal(spark.name, "Spark", "the spawned node")

  -- The root changes: the new root names one.png too, so it is kept, and the others are let go.
  onlr.tree.loadRoot("nodes/next.lua")
  check.frames(1)
  check.equal(onlr.tree.root.name, "Next", "the new root")
  check.equal(onlr.tree.root.components.holder.picture, one, "a file that both roots name is kept")
  check.equal(data.isLoaded("image:images/two.png"), false, "a file that only the old root named is let go")
  check.equal(data.isLoaded("image:images/three.png"), false, "and one that it spawned")
  check.equal(data.isLoaded("node:nodes/bullet.lua"), false, "and the preloaded node file")

  -- Loading ahead: the game goes on while the files load, a thread decoding the images and the sounds.
  local KEYS = { "node:nodes/far.lua", "node:nodes/spark.lua", "image:images/two.png", "image:images/three.png", "sound:sounds/blip.wav",
    "sound:sounds/song.wav:stream", "font:" .. ":30", "shader:plain.glsl" }
  local function countLoaded()
    local count = 0
    for _, key in ipairs(KEYS) do
      count = count + (data.isLoaded(key) and 1 or 0)
    end
    return count
  end
  local function waitFor(load)
    local last, frames = load:getProgress(), 0
    while not load:isReady() and frames < 600 do
      check.frames(1)
      frames = frames + 1
      check.ok(load:getProgress() >= last, "the progress only grows")
      last = load:getProgress()
    end
    return frames
  end
  local far = onlr.tree.loadAhead("nodes/far.lua")
  check.equal({ far:isReady(), far:getProgress() }, { false, 0 }, "a load starts")
  check.equal(data.isLoaded("image:images/two.png"), false, "and stops nothing to read a picture")
  local again = onlr.tree.loadAhead("nodes/far.lua")
  check.ok(waitFor(far) > 0, "it takes frames")
  check.equal({ far:isReady(), far:getProgress(), again:isReady() }, { true, 1, true }, "ready, as is a second load of the same file")
  check.equal(countLoaded(), #KEYS, "every file of the root, of its instance's base and of each kind")
  check.equal(onlr.tree.root.name, "Next", "the root is still the old one")
  -- another root in between keeps them
  onlr.tree.loadRoot("nodes/start.lua")
  check.frames(1)
  check.equal({ onlr.tree.root.name, countLoaded() }, { "Start", #KEYS }, "they stay when another root loads")
  -- the switch reads nothing from disk
  local two = data.load("image", "images/two.png")
  -- plain tables for the Lua check, which would take LÖVE's functions to give nothing in every file
  local graphics, audio = love.graphics --[[@as table]], love.audio --[[@as table]]
  local newImage, newSource, newShader = graphics.newImage, audio.newSource, graphics.newShader
  local made = 0
  local function counted()
    made = made + 1
  end
  graphics.newImage, audio.newSource, graphics.newShader = counted, counted, counted
  onlr.tree.loadRoot("nodes/far.lua")
  check.frames(1)
  graphics.newImage, audio.newSource, graphics.newShader = newImage, newSource, newShader
  local files = onlr.tree.root.components.files
  check.equal({ onlr.tree.root.name, made }, { "Far", 0 }, "the root changes with no file left to load")
  check.equal({ files.pictures[2], files.pictures[2]:getWidth() }, { two, (love.graphics.newImage("images/two.png")):getWidth() }, "with the pictures that were loaded")
  check.ok(files.sound:typeOf("Source") and files.sound:getType() == "static" and files.song:getType() == "stream", "its sounds")
  check.equal(files.sound:getDuration("samples"), love.audio.newSource("sounds/blip.wav", "static"):getDuration("samples"), "a decoded sound lasts as long")
  -- once it was the root, the load holds nothing
  onlr.tree.loadRoot("nodes/next.lua")
  check.frames(1)
  check.equal(countLoaded(), 0, "and they are let go with the root")

  -- A spawn uses a load too, cancel lets go of one, and a root that is asked for before its load is done just loads.
  local spark = onlr.tree.loadAhead("nodes/spark.lua")
  waitFor(spark)
  onlr.tree.spawn("nodes/spark.lua"):destroy()
  check.frames(1)
  onlr.tree.loadRoot("nodes/next.lua")
  check.frames(1)
  check.equal(data.isLoaded("image:images/three.png"), false, "a spawn ends the load")
  far = onlr.tree.loadAhead("nodes/far.lua")
  waitFor(far)
  far:cancel()
  far:cancel()
  check.equal(far:isReady(), false, "a cancelled load is not ready")
  check.equal(countLoaded(), 0, "cancel immediately drops newly loaded unheld assets without waiting for loadRoot")
  -- Cancelling keeps assets already loaded by the current root, and transfers ownership across overlapping loadAhead jobs.
  check.equal(data.isLoaded("image:images/one.png"), true, "current root image stays loaded after cancel")
  local overlapFar = onlr.tree.loadAhead("nodes/far.lua")
  waitFor(overlapFar)
  local overlapSpark = onlr.tree.loadAhead("nodes/spark.lua")
  waitFor(overlapSpark)
  overlapFar:cancel()
  check.equal(data.isLoaded("image:images/two.png"), false, "asset exclusive to cancelled job drops immediately")
  check.equal(data.isLoaded("image:images/three.png"), true, "shared asset stays loaded while second loadAhead holds it")
  overlapSpark:cancel()
  check.equal(data.isLoaded("image:images/three.png"), false, "shared asset drops immediately once second loadAhead also cancels")
  -- Discarded prebuilt nodes release their cloned love.audio.Source instances explicitly instead of waiting for GC.
  local clonedSources = {}
  local realNewSource = audio.newSource --[[@as fun(...): love.Source]]
  audio.newSource = function(...)
    local src = realNewSource(...)
    local mt = getmetatable(src)
    if not mt._cloneWrapped then
      mt._cloneWrapped = true
      local realClone = mt.__index.clone
      mt.__index.clone = function(self, ...)
        local c = realClone(self, ...)
        clonedSources[#clonedSources + 1] = c
        return c
      end
    end
    return src
  end
  local soundJob = onlr.tree.loadAhead("nodes/far.lua")
  waitFor(soundJob)
  audio.newSource = realNewSource
  check.ok(#clonedSources >= 2, "loadAhead prebuilt detached nodes cloned sound Sources: " .. #clonedSources)
  soundJob:cancel()
  for i, c in ipairs(clonedSources) do
    local okType = pcall(c.getType, c)
    check.equal(okType, false, "cloned Source " .. i .. " was explicitly released when prebuilt nodes were discarded")
  end
  check.equal(countLoaded(), 0, "soundJob cancel dropped all newly loaded keys immediately")
  far = onlr.tree.loadAhead("nodes/far.lua")
  onlr.tree.loadRoot("nodes/far.lua")
  check.frames(1)
  check.equal({ onlr.tree.root.name, far:isReady() }, { "Far", true }, "a root that does not wait for its load")

  -- What is wrong is an error where the files are used, as without loading ahead, but a node file that is not there.
  check.fails(function()
    onlr.tree.loadAhead("nodes/nowhere.lua")
  end, "nodes/nowhere.lua", "no such node file")
  local torn = onlr.tree.loadAhead("nodes/torn.lua")
  waitFor(torn)
  check.ok(torn:isReady(), "a file that does not load does not stop the others")
  check.fails(function()
    onlr.tree.spawn("nodes/torn.lua")
  end, "torn.png", "its error comes when it is used")
  torn:cancel()

  -- Cancelling a zero-asset node file gives 0 (never NaN), and cancelling mid-decode drains cleanly.
  onlr.tree.loadRoot("nodes/next.lua")
  check.frames(1)
  local empty = onlr.tree.loadAhead("nodes/empty.lua")
  empty:cancel()
  local emptyProg = empty:getProgress()
  check.equal({ empty:isReady(), emptyProg, emptyProg == emptyProg }, { false, 0, true }, "cancelled empty load reports 0, not NaN")
  for _ = 1, 5 do
    local cancelled = onlr.tree.loadAhead("nodes/far.lua")
    cancelled:cancel()
    cancelled:cancel()
  end
  check.frames(5)
  check.equal(data.isLoaded("image:images/two.png"), false, "cancelled decoding loads hold nothing")
  check.equal(data.isLoaded("image:images/three.png"), false, "and drain cleanly")

  -- A shader's default image loads ahead, stays held with its shader across roots, and releases when unused.
  local shadedA = onlr.tree.loadAhead("nodes/shaded_a.lua")
  waitFor(shadedA)
  check.equal({ data.isLoaded("shader:default_img.glsl"), data.isLoaded("image:images/two.png") }, { true, true },
    "loadAhead loads a shader and its default image")
  local imgCalls = 0
  local savedNewImage = graphics.newImage --[[@as fun(...): any]]
  graphics.newImage = function(...)
    imgCalls = imgCalls + 1
    return savedNewImage(...)
  end
  onlr.tree.loadRoot("nodes/shaded_a.lua")
  check.frames(1)
  onlr.loop.draw()
  check.equal(imgCalls, 0, "switching to and drawing a shader with a default image loads no image")
  onlr.tree.loadRoot("nodes/shaded_b.lua")
  check.frames(1)
  onlr.loop.draw()
  graphics.newImage = savedNewImage
  check.equal({ imgCalls, data.isLoaded("image:images/two.png") }, { 0, true },
    "another root sharing the shader keeps its default image loaded")
  onlr.tree.loadRoot("nodes/next.lua")
  check.frames(1)
  check.equal({ data.isLoaded("shader:default_img.glsl"), data.isLoaded("image:images/two.png") }, { false, false },
    "leaving the shader releases both shader and default image")

  -- An instance that overrides only text does not load the default 12px font.
  local visitedFonts = {}
  require("onlr.library.build").files("nodes/text_inst.lua", function(kind, file, option)
    if kind == "node" then
      return (data.load("node", file))
    elseif kind == "font" then
      visitedFonts[#visitedFonts + 1] = tostring(file) .. ":" .. tostring(option)
    end
  end)
  check.equal(visitedFonts, { "nil:30" }, "build.files visits only the base font for a text-only override")
  local textInst = onlr.tree.loadAhead("nodes/text_inst.lua")
  waitFor(textInst)
  check.equal({ data.isLoaded("font::30"), data.isLoaded("font::12") }, { true, false },
    "loadAhead loads the base font without loading the default 12px font")
  textInst:cancel()

  -- Incremental detached node building for a large root (DESIGN 7.5):
  -- builds across multiple frames with monotonic 0..1 progress, calls no lifecycle hooks until loadRoot,
  -- attaches without rebuilding, updates translations if the translator changes while waiting, and cleans up on cancel.
  local build = require("onlr.library.build")
  local life = require("onlr.library.life")
  local watchType = require("onlr.library.component").type("watch").table
  local function recordCount()
    local n = 0
    for _ in pairs(life.records) do
      n = n + 1
    end
    return n
  end

  onlr.tree.loadRoot("nodes/next.lua")
  check.frames(1)
  local baseRecords = recordCount()
  watchType.counts.load, watchType.counts.enable, watchType.counts.start = 0, 0, 0
  onlr.setTranslator(function(id)
    return id == "hello" and "Hi" or id
  end)

  local many = onlr.tree.loadAhead("nodes/many.lua")
  local manyFrames, sawMiddle = 0, false
  local prev = many:getProgress()
  while not many:isReady() and manyFrames < 600 do
    check.frames(1)
    manyFrames = manyFrames + 1
    local p = many:getProgress()
    check.ok(p >= prev, "large-root progress is monotonic")
    if p > 0 and p < 1 then
      sawMiddle = true
    end
    prev = p
  end
  check.ok(many:isReady() and many:getProgress() == 1, "large root finishes loading ahead")
  check.ok(manyFrames >= 2 and sawMiddle, "large root builds nodes across multiple frames with intermediate progress")
  check.equal({ watchType.counts.load, watchType.counts.enable, watchType.counts.start }, { 0, 0, 0 },
    "no lifecycle callbacks run while detached nodes wait in loadAhead")

  -- Changing the translator while the prebuilt root waits updates its translated properties too.
  onlr.setTranslator(function(id)
    return id == "hello" and "Merhaba" or id
  end)

  local buildCalls = 0
  local origBuildFile = build.file
  build.file = function(...)
    buildCalls = buildCalls + 1
    return origBuildFile(...)
  end
  onlr.tree.loadRoot("nodes/many.lua")
  check.frames(1)
  build.file = origBuildFile
  check.equal(buildCalls, 0, "loadRoot attaches the prebuilt tree without calling build.file")
  check.equal({ onlr.tree.root.name, #onlr.tree.root:getChildren() }, { "Many", 1500 }, "all 1500 prebuilt nodes attached")
  local w = onlr.tree.root.components.watch
  check.equal({ w.target and w.target.posX, w.label }, { 1500, "Merhaba" },
    "prebuilt node references and live translator updates stay intact")
  check.equal({ watchType.counts.load, watchType.counts.enable, watchType.counts.start }, { 1, 1, 1 },
    "lifecycle callbacks run once when the prebuilt root attaches")
  onlr.setTranslator(nil)

  -- Cancelling a large load both mid-build and after ready leaks zero engine records and zero asset holds.
  onlr.tree.loadRoot("nodes/next.lua")
  check.frames(1)
  check.equal({ recordCount(), data.isLoaded("image:images/two.png") }, { baseRecords, false },
    "leaving the large root frees its records and image")
  local midCancel = onlr.tree.loadAhead("nodes/many.lua")
  check.frames(2)
  midCancel:cancel()
  check.equal({ recordCount(), data.isLoaded("image:images/two.png") }, { baseRecords, false },
    "cancelling mid-build drops records and newly loaded image immediately")
  local readyCancel = onlr.tree.loadAhead("nodes/many.lua")
  waitFor(readyCancel)
  readyCancel:cancel()
  check.equal({ recordCount(), data.isLoaded("image:images/two.png") }, { baseRecords, false },
    "cancelling after ready drops records and newly loaded image immediately")

  -- Calling loadRoot before isReady finishes the in-progress incremental build instead of starting over.
  local early = onlr.tree.loadAhead("nodes/many.lua")
  check.frames(2)
  check.equal(early:isReady(), false, "early loadRoot interrupts a build still in progress")
  buildCalls = 0
  build.file = function(...)
    buildCalls = buildCalls + 1
    return origBuildFile(...)
  end
  onlr.tree.loadRoot("nodes/many.lua")
  check.frames(1)
  build.file = origBuildFile
  check.equal({ onlr.tree.root.name, #onlr.tree.root:getChildren(), early:isReady() }, { "Many", 1500, true },
    "early loadRoot finishes the partial build cleanly")

  -- spawn uses a prebuilt tree once, then builds fresh nodes on later spawns.
  onlr.tree.loadRoot("nodes/next.lua")
  check.frames(1)
  local spLoad = onlr.tree.loadAhead("nodes/spark.lua")
  waitFor(spLoad)
  buildCalls = 0
  build.file = function(...)
    buildCalls = buildCalls + 1
    return origBuildFile(...)
  end
  local s1 = onlr.tree.spawn("nodes/spark.lua", 10, 20)
  local s2 = onlr.tree.spawn("nodes/spark.lua", 30, 40)
  build.file = origBuildFile
  check.equal({ buildCalls, s1 ~= s2, s1.posX, s1.posY, s2.posX, s2.posY }, { 1, true, 10, 20, 30, 40 },
    "first spawn uses prebuilt node; second spawn builds fresh")
  s1:destroy()
  s2:destroy()
  check.frames(1)
end)
