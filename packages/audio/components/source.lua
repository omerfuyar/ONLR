-- The component type audio.source: a sound of LÖVE's at its node. It plays, loops, and pauses when its node is turned off or paused, and may
-- play from the node's place. Its sound is decoded whole when it loads, for short sounds such as a jump or a coin, or
-- streamed as it plays, for music and other long sounds.
local onlr = require("onlr")
local mix = require("audio.mix")

---Audio player attached to a node.
---@class audio.source : onlr.Component
---@field sound love.Source?
---@field autoPlay boolean
---@field looping boolean
---@field volume number
---@field kind string
---@field pitch number
---@field place {positional: boolean, attenuation: {reference: number, max: number}, falloff: "model"|"curve", rolloff: number, fade: onlr.Curve}
---@field private copies love.Source[]? what playNew plays, until each ends
---@field private held love.Source[]? the copies that disable or nodePaused paused, which enable or nodeResumed plays on
---@field private heldSound boolean? the same of its sound, which a script may give another meanwhile
---@field private playing boolean? play was called and the sound has not ended or stopped since
---@field private started boolean? it has been enabled once, so autoPlay is done
---@field private applied table? the values last given to LÖVE
local Source = {}

Source.description = "Audio player attached to a node."
Source.editorIcon = "onlr.sound"

Source.sound = onlr.property.sound({
  description = "Sound file to play; enable Stream for long tracks like music",
})
Source.autoPlay = onlr.property.bool(false, { description = "Play automatically when the node loads" })
Source.looping = onlr.property.bool(false, { description = "Loop the sound when it finishes" })
Source.volume = onlr.property.number(1, { min = 0, max = 1, description = "Sound volume (0 = silent, 1 = full)" })
Source.kind = onlr.property.string("", {
  description = "Mixer category in audio.mixer (such as music); leave empty to use only this volume",
})
Source.pitch = onlr.property.number(1, { min = 0.01, description = "Playback speed and pitch multiplier (1 = normal, 2 = double)" })
---2D spatial audio settings relative to audio.listener (requires a mono audio file).
Source.place = onlr.property.group({
  positional = onlr.property.bool(false, { description = "Play in 2D space relative to audio.listener" }),
  attenuation = onlr.property.group({
    reference = onlr.property.number(100, { min = 0, description = "Distance in pixels where volume starts fading" }),
    max = onlr.property.number(1000, { min = 0, description = "Distance in pixels where volume stops fading" }),
  }, { when = { positional = true }, description = "Distance range in pixels where attenuation starts (reference) and stops (max)" }),
  falloff = onlr.property.choice("model", {
    choices = { "model", "curve" },
    when = { positional = true },
    description = "Attenuation mode between reference and max: listener distance model or custom curve",
  }),
  rolloff = onlr.property.number(1, { min = 0, description = "Roll-off rate with distance (0 = no fade)", when = { positional = true, falloff = "model" } }),
  fade = onlr.property.curve({ { x = 0, y = 1 }, { x = 1, y = 0 } }, {
    description = "Volume curve over distance from reference (left) to max (right)",
    when = { positional = true, falloff = "curve" },
  }),
}, { description = "2D spatial audio settings relative to audio.listener (requires a mono audio file)." })

-- What the component is, for its errors.
local function where(self)
  return ("audio.source on %s"):format(self.node.name)
end

-- Whether its volume falls off by its fade curve, which it computes itself, in place of OpenAL's distance model (DESIGN 11.12).
local function curved(self)
  return self.place.positional and self.place.falloff == "curve"
end

-- Its volume, times its kind's in the mixer that runs, and with a fade curve, times the curve's y at the distance to the listener.
---@param self audio.source
local function volumeOf(self)
  local volume = self.volume
  if curved(self) then
    local x, y = self.node:toWorld(0, 0)
    local lx, ly = love.audio.getPosition()
    local reference, max = self.place.attenuation.reference, self.place.attenuation.max
    local distance = math.sqrt((x - lx) ^ 2 + (y - ly) ^ 2)
    volume = volume * math.max(self.place.fade:at(max > reference and (distance - reference) / (max - reference) or (distance > reference and 1 or 0)), 0)
  end
  local mixer = mix.mixer
  if self.kind == "" or not mixer then
    return volume
  end
  return volume * mixer:_volumeOf(self.kind, where(self))
end

-- Gives a source the properties that a script may change while it plays.
---@param self audio.source
local function settle(self, source)
  source:setVolume(volumeOf(self))
  source:setPitch(self.pitch)
  local p = self.place
  if p.positional then
    source:setAttenuationDistances(p.attenuation.reference, p.attenuation.max)
    -- a fade curve is its own volume, so OpenAL fades it no more: a rolloff of 0
    source:setRolloff(curved(self) and 0 or p.rolloff)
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
    if self.place.positional then
      error(("%s: a sound with a place has one channel, and this one has %d. Save it as mono"):format(where(self), source:getChannelCount()), 0)
    end
  else
    -- A mono sound without a place plays at the listener, as a stereo one does, wherever the listener is.
    source:setRelative(not self.place.positional)
    if self.place.positional then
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
    positional = self.place.positional,
    volume = volumeOf(self),
    pitch = self.pitch,
    looping = self.looping,
    reference = self.place.attenuation.reference,
    max = self.place.attenuation.max,
    rolloff = self.place.rolloff,
    falloff = self.place.falloff,
  }
end

-- Pauses what plays and keeps it, to play on later: when its node is turned off or paused. What was kept already stays kept.
local function hold(self)
  local held = self.held or {}
  if self.sound:isPlaying() then
    self.sound:pause()
    self.heldSound = true
  end
  for _, source in ipairs(self.copies) do
    if source:isPlaying() then
      source:pause()
      held[#held + 1] = source
    end
  end
  self.held = held
end

-- Plays on what hold kept.
local function playOn(self)
  if self.heldSound and self.sound then
    self.sound:play()
  end
  for _, source in ipairs(self.held or {}) do
    source:play()
  end
  self.held, self.heldSound = nil, nil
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
  local p = self.place
  if a.positional ~= p.positional then
    situate(self, source)
    for _, copy in ipairs(self.copies) do
      situate(self, copy)
    end
    a.positional = p.positional
    a.volume = nil
  end
  local volume = volumeOf(self)
  if a.volume ~= volume or a.pitch ~= self.pitch or a.reference ~= p.attenuation.reference
    or a.max ~= p.attenuation.max or a.rolloff ~= p.rolloff or a.falloff ~= p.falloff then
    settle(self, source)
    for _, copy in ipairs(self.copies) do
      settle(self, copy)
    end
    a.volume, a.pitch, a.rolloff, a.falloff = volume, self.pitch, p.rolloff, p.falloff
    a.reference, a.max = p.attenuation.reference, p.attenuation.max
  end
  if a.looping ~= self.looping then
    source:setLooping(self.looping)
    a.looping = self.looping
  end
  if p.positional then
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

-- In the node view, for a chosen sound with a place, the circles where it starts to fade and where it fades no more. Its node shows the
-- editor's icon of a speaker, unless another component of it is seen there (DESIGN 11.12).
function Source:drawMarks(chosen)
  if chosen and self.place.positional then
    love.graphics.setColor(1, 0.85, 0.4)
    love.graphics.setLineWidth(1)
    love.graphics.circle("line", 0, 0, self.place.attenuation.reference)
    love.graphics.setColor(1, 0.85, 0.4, 0.4)
    love.graphics.circle("line", 0, 0, self.place.attenuation.max)
  end
end

-- Not called by the engine: scripts call these. They are LÖVE's own, on the source.

--- Play or resume the sound.
function Source:play()
  local source = assert(self.sound, where(self) .. ": no sound")
  self.playing = true
  source:play()
end

---Plays a new copy of the sound over those already playing, as for shots and steps. It plays to its end, follows the
---node, and Stop stops it. Gives LÖVE's Source of the copy.
---@return love.Source
function Source:playNew()
  local copy = assert(self.sound, where(self) .. ": no sound"):clone()
  copy:seek(0)
  copy:setLooping(false)
  copy:play()
  self.copies[#self.copies + 1] = copy
  return copy
end

--- Stop the sound and reset to the start.
function Source:stop()
  self.playing = false
  self.held, self.heldSound = nil, nil
  if self.sound then
    self.sound:stop()
  end
  for _, copy in ipairs(self.copies) do
    copy:stop()
  end
  self.copies = {}
end

--- Pause the sound at its current position.
function Source:pause()
  if self.sound then
    self.sound:pause()
  end
end

---Whether the sound is playing.
---@return boolean
function Source:isPlaying()
  return self.sound ~= nil and self.sound:isPlaying()
end

---Moves the sound to a time, in seconds from its start.
---@param seconds number
function Source:seek(seconds)
  assert(self.sound, where(self) .. ": no sound"):seek(seconds)
end

---Where the sound is playing, in seconds from its start.
---@return number
function Source:tell()
  return self.sound and self.sound:tell() or 0
end

---The sound's length, in seconds.
---@return number
function Source:getDuration()
  return self.sound and self.sound:getDuration() or 0
end

---LÖVE's Source, for what the component does not do, such as filters and effects.
---@return love.Source?
function Source:get()
  return self.sound
end

return Source
