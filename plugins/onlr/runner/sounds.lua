-- What the runners do for the editor's Sound workspace (DESIGN 12.9, 13.17): the game tells what sounds and its mixer's volumes, and the preview
-- plays the sounds that the user asks for, with the components of the project themselves, so they sound as in the game, and reads the waves of
-- sound files.
---@diagnostic disable: invisible -- the engine reads the fields of its nodes that a script does not see

local part = ...
local link = part("link")

local data = require("onlr.library.data")
local life = require("onlr.library.life")
local build = require("onlr.library.build")

local sounds = {}

-- How often the editor hears of what sounds, in seconds.
local STEP = 1 / 20
-- The bars that a wave has for each second at least and at most, and about how many a short sound has in all; how long a turn of the preview
-- reads, in seconds, and the bytes that the decoder gives at once.
local LEAST, MOST, BARS, READ, BYTES = 100, 8000, 2000, 0.006, 16384

---What sounds of some nodes: of each component of a type with editorSounds, what its getPlaying says, with its kind.
---@param records onlr.Record[]
---@param out table[]
local function addPlaying(records, out)
  for _, r in ipairs(records) do
    local c = r.component --[[@as audio.source]]
    if r.type.sounds then
      for _, one in ipairs(c:getPlaying()) do
        out[#out + 1] = { kind = c.kind, file = one.file, at = one.at, volume = one.volume }
      end
    end
  end
end

---What sounds in the game, and the node with its mixer, the first that is on.
---@param top onlr.Node?
---@return table[] playing
---@return onlr.Node? mixer
function sounds.ofGame(top)
  local playing, mixer = {}, nil
  local function walk(node)
    addPlaying(node._records, playing)
    for _, r in ipairs(node._records) do
      if r.type.mixer and r.enabled and not mixer then
        mixer = node
      end
    end
    for _, child in ipairs(node._children) do
      walk(child)
    end
  end
  if top then
    walk(top)
  end
  return playing, mixer
end

-- Hearing sounds in the editor

---A node of the preview's own, with the component of a node file, as the editor sent it.
---@class onlr.runner.Heard
---@field root onlr.Node
---@field component any

local heard = {} ---@type table<string, onlr.runner.Heard> the sounds that the user hears, by the editor's keys
local mixer ---@type onlr.runner.Heard?
local mixerText ---@type string? the node file of the mixer that the editor sent last
local told = 0
local stepped ---@type number?

-- Makes a node of a node file's text, and finds its component of a type that says so.
---@param name string
---@param text string
---@param says "sounds"|"mixer"
---@return onlr.runner.Heard
local function make(name, text, says)
  name = "?sound/" .. name
  data.texts[name] = text
  data.forget(name)
  local root = build.file(name, true)
  data.texts[name] = nil
  data.forget(name)
  for _, r in ipairs(root._records) do
    if r.type[says] then
      return { root = root, component = r.component }
    end
  end
  life.finish(root, data)
  error("the node has no such component", 0)
end

local function endMixer()
  if mixer then
    pcall(mixer.component.disable, mixer.component)
    life.finish(mixer.root, data)
    mixer = nil
  end
end

-- While something is heard, the mixer of the game runs here too, so each kind has its volume; without one, LÖVE's own volume is whole, as in a
-- game without a mixer.
local function startMixer()
  love.audio.setVolume(1)
  if mixerText then
    local ok, made = pcall(make, "mixer", mixerText, "mixer")
    if ok then
      mixer = made
      ok, made = pcall(made.component.enable, made.component)
    end
    if not ok then
      link.send({ type = "heardError", message = tostring(made) })
    end
  end
end

-- Ends a sound, and once none is heard, the mixer, and the preview is silent again (DESIGN 12.1).
local function silence(key)
  local one = heard[key]
  heard[key] = nil
  if one then
    pcall(one.component.stop, one.component, 0)
    life.finish(one.root, data)
  end
  if not next(heard) then
    endMixer()
    love.audio.setVolume(0)
    stepped = nil
  end
end

-- What is heard: each sound's key with what sounds of it, and the errors of those that ended so.
local function tell()
  local out = { type = "heard", sounds = {} }
  for key, one in pairs(heard) do
    local playing = {}
    addPlaying(one.root._records, playing)
    out.sounds[#out.sounds + 1] = { key = key, playing = playing }
  end
  told = love.timer.getTime()
  link.send(out)
end

local function failed(key, err)
  silence(key)
  link.send({ type = "heardError", key = key, message = tostring(err) })
end

---Plays a sound from its start, or from the seconds at of its file, whose node file is the message's text, or ends it without one.
---@param message { key: string, text: string?, at: number? }
function sounds.hear(message)
  local key = message.key
  if not love.audio then
    return link.send({ type = "heardError", key = key, message = "conf.lua turns LÖVE's sound off: t.modules.audio" })
  end
  silence(key)
  if message.text then
    if not next(heard) then
      startMixer()
    end
    local ok, why = pcall(function()
      heard[key] = make(key, message.text, "sounds")
    end)
    if ok then
      ok, why = pcall(function()
        local c = heard[key].component
        c:load()
        c:play()
        if message.at then
          c:seek(math.max(0, message.at - c.part.from))
        end
      end)
    end
    if not ok then
      failed(key, why)
    end
  end
  tell()
end

---The mixer whose volumes what is heard has: a node file's text, or none.
---@param message { text: string? }
function sounds.setMixer(message)
  mixerText = message.text
  if next(heard) then
    endMixer()
    startMixer()
  end
end

---Values of a sound that is heard, or of the mixer without a key, that the user changes: whole properties, as a script sets them.
---@param message { key: string?, values: table<string, any> }
function sounds.change(message)
  local one = message.key and heard[message.key] or not message.key and mixer
  if one then
    for name, value in pairs(message.values) do
      one.component[name] = value
    end
  end
end

-- Waves

local waves = {} ---@type table[] the files whose waves the editor asked for, which are read one after another, a little in each turn

---Reads the wave of a file, as bars of its loudest sample.
---@param path string
function sounds.readWave(path)
  waves[#waves + 1] = { path = path }
end

local function startWave(wave)
  local decoder = love.sound.newDecoder(wave.path, BYTES)
  local rate, seconds = decoder:getSampleRate(), decoder:getDuration()
  local bars = seconds > 0 and math.max(LEAST, math.min(MOST, BARS / seconds)) or LEAST
  wave.decoder, wave.rate, wave.channels = decoder, rate, decoder:getChannelCount()
  wave.each = math.max(1, math.floor(rate / bars))
  wave.bars, wave.top, wave.count, wave.samples = {}, 0, 0, 0
end

-- Reads one piece of the wave, and says whether there was one.
local function readPiece(wave)
  local piece = wave.decoder:decode()
  local count = piece and piece:getSampleCount() or 0
  if count == 0 then
    return false
  end
  local channels, top, filled, bars = wave.channels, wave.top, wave.count, wave.bars
  for i = 0, count - 1 do
    for channel = 1, channels do
      local value = piece:getSample(i, channel)
      value = value < 0 and -value or value
      top = value > top and value or top
    end
    filled = filled + 1
    if filled == wave.each then
      bars[#bars + 1] = string.char(math.min(255, math.floor(top * 255 + 0.5)))
      top, filled = 0, 0
    end
  end
  wave.top, wave.count, wave.samples = top, filled, wave.samples + count
  return true
end

local function stepWave()
  local wave = waves[1]
  if not wave then
    return false
  end
  local ok, more = pcall(function()
    if not wave.decoder then
      startWave(wave)
    end
    local ends = love.timer.getTime() + READ
    repeat
      if not readPiece(wave) then
        return false
      end
    until love.timer.getTime() >= ends
    return true
  end)
  if ok and more then
    return true
  end
  table.remove(waves, 1)
  if not ok then
    link.send({ type = "wave", path = wave.path, error = tostring(more) })
    return true
  end
  if wave.count > 0 then
    wave.bars[#wave.bars + 1] = string.char(math.min(255, math.floor(wave.top * 255 + 0.5)))
  end
  link.send({ type = "wave", path = wave.path, seconds = wave.samples / wave.rate, rate = wave.rate / wave.each, channels = wave.channels },
    table.concat(wave.bars))
  return true
end

---One turn of the preview's loop: moves on what is heard, tells the editor of it, and reads on at a wave.
---@param now number
---@return boolean busy whether there is a wave to read on
---@return boolean timed whether something is heard, which needs the next turn soon
function sounds.step(now)
  if next(heard) then
    local dt = stepped and math.min(now - stepped, 0.1) or 0
    stepped = now
    if mixer then
      local ok, err = pcall(mixer.component.update, mixer.component, dt)
      if not ok then
        link.send({ type = "heardError", message = tostring(err) })
        endMixer()
      end
    end
    local ended = false
    for key, one in pairs(heard) do
      local ok, err = pcall(one.component.update, one.component, dt)
      if not ok then
        failed(key, err)
        ended = true
      elseif #one.component:getPlaying() == 0 then
        silence(key)
        ended = true
      end
    end
    if ended or now - told >= STEP then
      tell()
    end
  end
  return stepWave(), next(heard) ~= nil
end

return sounds
