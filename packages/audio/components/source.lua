-- The component type audio.source: a sound of LÖVE's at its node. It plays, loops, and pauses when its node is turned off or paused, and may
-- play from the node's place. Its sound is decoded whole when it loads, for short sounds such as a jump or a coin, or
-- streamed as it plays, for music and other long sounds.
local onlr = require("onlr")
local mix = require("audio.mix")

---A sound of LÖVE's at its node.
---@class audio.source : onlr.Component
---@field sound love.Source?
---@field autoPlay boolean
---@field looping boolean
---@field volume number
---@field kind string
---@field pitch number
---@field positional boolean
---@field attenuation {reference: number, max: number}
---@field rolloff number
---@field falloff "model"|"curve"
---@field fade onlr.Curve
---@field private copies love.Source[]? what playNew plays, until each ends
---@field private held love.Source[]? what disable or nodePaused paused, which enable or nodeResumed plays on
---@field private playing boolean? play was called and the sound has not ended or stopped since
---@field private started boolean? it has been enabled once, so autoPlay is done
---@field private applied table? the values last given to LÖVE
local Source = {}

Source.sound = onlr.property.sound({
  description = "A sound file. Stream: LÖVE streams it as it plays, as music needs; without, it decodes it whole when it loads, as short sounds need",
})
Source.autoPlay = onlr.property.bool(false, { description = "It plays from its start. Without, a script calls play" })
Source.looping = onlr.property.bool(false, { description = "It plays again from the start when it ends" })
Source.volume = onlr.property.number(1, { min = 0, max = 1 })
Source.kind = onlr.property.string("", {
  description = "The kind of sound in the audio.mixer, such as music or effects, whose volume it takes too. Empty: its own volume only",
})
Source.pitch = onlr.property.number(1, { min = 0.01, description = "1 is as the file is; 2 is an octave higher, and faster" })
Source.positional = onlr.property.bool(false, {
  heading = "Place",
  description = "It plays from its node's place, louder near the audio.listener and from its side. The file must be mono",
})
Source.attenuation = onlr.property.group({
  reference = onlr.property.number(100, { min = 0 }),
  max = onlr.property.number(1000, { min = 0 }),
}, { when = { positional = true }, description = "In pixels: nearer than reference it is at its volume; farther, it fades, until max. As setAttenuationDistances" })
Source.falloff = onlr.property.choice("model", {
  choices = { "model", "curve" },
  when = { positional = true },
  description = "How it fades between reference and max: model, by the audio.listener's distanceModel and rolloff, as OpenAL fades it; curve, by fade",
})
Source.rolloff = onlr.property.number(1, { min = 0, description = "How fast it fades with distance. 0 does not fade", when = { positional = true, falloff = "model" } })
Source.fade = onlr.property.curve({ { x = 0, y = 1 }, { x = 1, y = 0 } }, {
  description = "Its volume over the distance to the listener, from reference at the left to max at the right, times volume. Nearer it is the curve's left, farther its right",
  when = { positional = true, falloff = "curve" },
})

-- What the component is, for its errors.
local function where(self)
  return ("audio.source on %s"):format(self.node.name)
end

-- Whether its volume falls off by its fade curve, which it computes itself, in place of OpenAL's distance model (DESIGN 11.12).
local function curved(self)
  return self.positional and self.falloff == "curve"
end

-- Its volume, times its kind's in the mixer that runs, and with a fade curve, times the curve's y at the distance to the listener.
---@param self audio.source
local function volumeOf(self)
  local volume = self.volume
  if curved(self) then
    local x, y = self.node:toWorld(0, 0)
    local lx, ly = love.audio.getPosition()
    local reference, max = self.attenuation.reference, self.attenuation.max
    local distance = math.sqrt((x - lx) ^ 2 + (y - ly) ^ 2)
    volume = volume * math.max(self.fade:at(max > reference and (distance - reference) / (max - reference) or (distance > reference and 1 or 0)), 0)
  end
  local mixer = mix.mixer
  if self.kind == "" or not mixer then
    return volume
  end
  return volume * mixer:volumeOf(self.kind, where(self))
end

-- Gives a source the properties that a script may change while it plays.
---@param self audio.source
local function settle(self, source)
  source:setVolume(volumeOf(self))
  source:setPitch(self.pitch)
  if self.positional then
    source:setAttenuationDistances(self.attenuation.reference, self.attenuation.max)
    -- a fade curve is its own volume, so OpenAL fades it no more: a rolloff of 0
    source:setRolloff(curved(self) and 0 or self.rolloff)
  end
end

-- Puts a positional source at its node's place in the world.
local function place(self, source)
  local x, y = self.node:toWorld(0, 0)
  source:setPosition(x, y, 0)
end

-- Gives a source its place, or none: a sound with a place must be mono.
---@param self audio.source
local function situate(self, source)
  if source:getChannelCount() > 1 then
    if self.positional then
      error(("%s: a sound with a place has one channel, and this one has %d. Save it as mono"):format(where(self), source:getChannelCount()), 0)
    end
  else
    -- A mono sound without a place plays at the listener, as a stereo one does, wherever the listener is.
    source:setRelative(not self.positional)
    if self.positional then
      place(self, source)
    else
      source:setPosition(0, 0, 0)
    end
  end
end

function Source:load()
  self.copies = {}
  local source = self.sound
  if not source then
    return
  end
  situate(self, source)
  source:setLooping(self.looping)
  settle(self, source)
  self.applied = {
    positional = self.positional,
    volume = volumeOf(self),
    pitch = self.pitch,
    looping = self.looping,
    reference = self.attenuation.reference,
    max = self.attenuation.max,
    rolloff = self.rolloff,
    falloff = self.falloff,
  }
end

-- Pauses what plays and keeps it, to play on later: when its node is turned off or paused. What was kept already stays kept.
local function hold(self)
  local held = self.held or {}
  for _, source in ipairs({ self.sound, unpack(self.copies) }) do
    if source:isPlaying() then
      source:pause()
      held[#held + 1] = source
    end
  end
  self.held = held
end

-- Plays on what hold kept.
local function playOn(self)
  for _, source in ipairs(self.held or {}) do
    source:play()
  end
  self.held = nil
end

function Source:enable()
  if not self.sound then
    return
  end
  if not self.started then
    self.started = true
    if self.autoPlay then
      self:play()
    end
    return
  end
  playOn(self)
end

-- A node turned off pauses its sounds, and they play on when it is on again.
function Source:disable()
  if self.sound then
    hold(self)
  end
end

-- A node that setPaused pauses pauses its sounds too, and they play on when it is resumed (DESIGN 6.4, 11.12).
function Source:nodePaused()
  if self.sound then
    hold(self)
  end
end

function Source:nodeResumed()
  playOn(self)
end

function Source:destroy()
  if self.sound then
    self:stop()
  end
end

-- Gives LÖVE what a script or a tween changed, follows the node, and tells the node when the sound ended.
function Source:update()
  local source, a = self.sound, self.applied
  if not source or not a then
    return
  end
  for i = #self.copies, 1, -1 do
    if not self.copies[i]:isPlaying() then
      table.remove(self.copies, i)
    end
  end
  if a.positional ~= self.positional then
    situate(self, source)
    for _, copy in ipairs(self.copies) do
      situate(self, copy)
    end
    a.positional = self.positional
    a.volume = nil
  end
  local volume = volumeOf(self)
  if a.volume ~= volume or a.pitch ~= self.pitch or a.reference ~= self.attenuation.reference
    or a.max ~= self.attenuation.max or a.rolloff ~= self.rolloff or a.falloff ~= self.falloff then
    settle(self, source)
    for _, copy in ipairs(self.copies) do
      settle(self, copy)
    end
    a.volume, a.pitch, a.rolloff, a.falloff = volume, self.pitch, self.rolloff, self.falloff
    a.reference, a.max = self.attenuation.reference, self.attenuation.max
  end
  if a.looping ~= self.looping then
    source:setLooping(self.looping)
    a.looping = self.looping
  end
  if self.positional then
    place(self, source)
    for _, copy in ipairs(self.copies) do
      place(self, copy)
    end
  end
  if self.playing and not source:isPlaying() and source:tell() == 0 then
    self.playing = false
    self.node:send("soundEnd")
  end
end

-- In the node view, a speaker at the node, and for a sound with a place, the circles where it starts to fade and
-- where it fades no more.
function Source:drawMarks(chosen)
  love.graphics.setColor(1, 0.85, 0.4, chosen and 1 or 0.7)
  love.graphics.polygon("fill", -6, -3, -2, -3, 3, -7, 3, 7, -2, 3, -6, 3)
  if chosen and self.positional then
    love.graphics.setLineWidth(1)
    love.graphics.circle("line", 0, 0, self.attenuation.reference)
    love.graphics.setColor(1, 0.85, 0.4, 0.4)
    love.graphics.circle("line", 0, 0, self.attenuation.max)
  end
end

function Source:bounds()
  return -8, -8, 16, 16
end

-- Not called by the engine: scripts call these. They are LÖVE's own, on the source.

--- Plays the sound: from its start when it is stopped, or on from where pause left it. A sound that plays already
--- plays on; playNew plays it over itself. Its node is told soundEnd() when it plays to its end, and not at stop.
function Source:play()
  local source = assert(self.sound, where(self) .. ": no sound")
  self.playing = true
  source:play()
end

-- Plays a new copy of the sound, with its values, over the copies that play already, as shots and steps do.
-- It plays to its end, follows the node with a place, and stop stops it. Returns LÖVE's source of the copy.
---@return love.Source
function Source:playNew()
  local copy = assert(self.sound, where(self) .. ": no sound"):clone()
  copy:seek(0)
  copy:setLooping(false)
  copy:play()
  self.copies[#self.copies + 1] = copy
  return copy
end

--- Stops the sound and its copies, and goes back to its start. Its node is not told soundEnd.
function Source:stop()
  self.playing = false
  self.held = nil
  if self.sound then
    self.sound:stop()
  end
  for _, copy in ipairs(self.copies) do
    copy:stop()
  end
  self.copies = {}
end

--- Pauses the sound where it is, and play plays on from there. The copies play on.
function Source:pause()
  if self.sound then
    self.sound:pause()
  end
end

---@return boolean
function Source:isPlaying()
  return self.sound ~= nil and self.sound:isPlaying()
end

-- Goes to a time of the sound, in seconds.
---@param seconds number
function Source:seek(seconds)
  assert(self.sound, where(self) .. ": no sound"):seek(seconds)
end

-- The time of the sound where it plays, in seconds.
---@return number
function Source:tell()
  return self.sound and self.sound:tell() or 0
end

-- The sound's length, in seconds.
---@return number
function Source:getDuration()
  return self.sound and self.sound:getDuration() or 0
end

-- LÖVE's source, for what the component does not do, such as setFilter or setEffect.
---@return love.Source?
function Source:get()
  return self.sound
end

return Source
