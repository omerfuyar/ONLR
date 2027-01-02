-- The component type onlr.audio.source: a sound of LÖVE's at its node. It plays, loops, and pauses when its node is turned off or paused, and may
-- play from the node's place. Its sound is decoded whole when it loads, for short sounds such as a jump or a coin, or
-- streamed as it plays, for music and other long sounds. It may play a part of its file, fade in and out, and sound different each time.
local onlr = require("onlr")
local mix = require("onlr.library.audio.mix")
local Voice = require("onlr.library.audio.voice")

---Audio player attached to a node.
---@class onlr.audio.source : onlr.Component
---@field sound love.Source?
---@field autoPlay boolean
---@field looping boolean
---@field volume number
---@field kind string
---@field pitch number
---@field fade number
---@field part {from: number, to: number, loopFrom: number}
---@field variation {more: {sound: love.Source?, chance: number}[], order: "random"|"in turn", pitch: number, volume: number}
---@field place {positional: boolean, attenuation: {reference: number, max: number}, falloff: "model"|"curve", rolloff: number, fade: onlr.Curve}
---@field private voice onlr.audio.Voice? what play plays
---@field private voices onlr.audio.Voice[]? what playNew plays, until each ends
---@field private held onlr.audio.Voice[]? those that disable or nodePaused paused, which enable or nodeResumed plays on
---@field private playing boolean? play was called and the sound has not ended or stopped since
---@field private started boolean? it has been enabled once, so autoPlay is done
---@field private turn integer? which of its sounds played last, for playing them in turn
---@field private loadedSound love.Source? the sound that it had at its last frame, which a script may give another
---@field private situated boolean? whether its voices have a place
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
  description = "Mixer category in onlr.audio.mixer (such as music); leave empty to use only this volume",
})
Source.pitch = onlr.property.number(1, { min = 0.01, description = "Playback speed and pitch multiplier (1 = normal, 2 = double)" })
Source.fade = onlr.property.number(0, { min = 0, description = "Seconds to fade in when it plays and out when it stops" })
Source.part = onlr.property.group({
  from = onlr.property.number(0, { min = 0, description = "Where it starts, in seconds" }),
  to = onlr.property.number(0, { min = 0, description = "Where it ends, in seconds (0 = the end of the file)" }),
  loopFrom = onlr.property.number(0, { min = 0, description = "Where a loop goes back to, in seconds, so an intro plays only once" }),
}, { description = "Plays only a part of the sound file" })
Source.variation = onlr.property.group({
  more = onlr.property.list(onlr.property.group({
    sound = onlr.property.sound({ description = "Another sound file" }),
    chance = onlr.property.number(0.25, { min = 0, max = 1, description = "How often it plays, from 0 to 1; the main sound gets what is left" }),
  }), { description = "Other sounds that may play in place of the main one, such as more footsteps" }),
  order = onlr.property.choice("random", { choices = { "random", "in turn" }, description = "Pick by chance, or play them one after another" }),
  pitch = onlr.property.number(0, { min = 0, max = 0.99, description = "Changes the pitch a little each time (0.05 = up to 5% higher or lower)" }),
  volume = onlr.property.number(0, { min = 0, max = 1, description = "Makes it a little quieter each time (0.1 = up to 10%)" }),
}, { description = "Makes the sound different each time it plays" })
---2D spatial audio settings relative to onlr.audio.listener (requires a mono audio file).
Source.place = onlr.property.group({
  positional = onlr.property.bool(false, { description = "Play in 2D space relative to onlr.audio.listener" }),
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
}, { description = "2D spatial audio settings relative to onlr.audio.listener (requires a mono audio file)." })

-- The part of a sound that plays whole, as those of variation.more do.
local WHOLE = { from = 0, to = 0, loopFrom = 0 }

-- What the component is, for its errors.
---@param self onlr.audio.source
---@return string
local function where(self)
  return ("onlr.audio.source on %s"):format(self.node.name)
end

-- Whether its volume falls off by its fade curve, which it computes itself, in place of OpenAL's distance model (DESIGN 10.2).
local function curved(self)
  return self.place.positional and self.place.falloff == "curve"
end

-- Its volume, times its kind's in the mixer that runs, and with a fade curve, times the curve's y at the distance to the listener.
---@param self onlr.audio.source
local function volumeOf(self)
  local volume = self.volume
  if curved(self) then
    local x, y = self.node:toWorld(0, 0)
    local lx, ly = love.audio.getPosition()
    local reference, max = self.place.attenuation.reference, self.place.attenuation.max
    local distance = math.sqrt((x - lx) ^ 2 + (y - ly) ^ 2)
    volume = volume * math.max(self.place.fade:at(max > reference and (distance - reference) / (max - reference) or (distance > reference and 1 or 0)), 0)
  end
  return volume * mix.volumeOf(self.kind, where(self))
end

-- Gives a voice the properties that a script may change while it plays.
---@param self onlr.audio.source
---@param voice onlr.audio.Voice
---@param volume number
local function settle(self, voice, volume)
  local source = voice.source
  volume = volume * voice.volume * voice.level
  if voice.volumeSet ~= volume then
    voice.volumeSet = volume
    source:setVolume(volume)
  end
  local pitch = self.pitch * voice.pitch
  if voice.pitchSet ~= pitch then
    voice.pitchSet = pitch
    source:setPitch(pitch)
  end
  local p = self.place
  if p.positional then
    local x, y = self.node:toWorld(0, 0)
    source:setPosition(x, y, 0)
    source:setAttenuationDistances(p.attenuation.reference, p.attenuation.max)
    -- a fade curve is its own volume, so OpenAL fades it no more: a rolloff of 0
    source:setRolloff(curved(self) and 0 or p.rolloff)
  end
end

-- Gives a voice its place, or none: a sound with a place must be mono.
---@param self onlr.audio.source
---@param voice onlr.audio.Voice
local function situate(self, voice)
  local source, positional = voice.source, self.place.positional
  if source:getChannelCount() > 1 then
    if positional then
      error(("%s: a sound with a place has one channel, and this one has %d. Save it as mono"):format(where(self), source:getChannelCount()), 0)
    end
    return
  end
  -- A mono sound without a place plays at the listener, as a stereo one does, wherever the listener is.
  source:setRelative(not positional)
  if not positional then
    source:setPosition(0, 0, 0)
  end
end

-- A voice of one of its sounds, with its place.
---@param self onlr.audio.source
---@param sound love.Source
---@param looping boolean
---@param own boolean? it may play the property's own source, and not a copy
---@return onlr.audio.Voice
local function voiceOf(self, sound, looping, own)
  local ok, voice = pcall(Voice.new, sound, sound == self.sound and self.part or WHOLE, looping, own)
  if not ok then
    error(where(self) .. ": " .. tostring(voice), 0)
  end
  situate(self, voice)
  return voice
end

-- The sound that plays next: the property's, or one of variation.more, by chance or in turn.
---@return love.Source
local function nextSound(self)
  local sound = assert(self.sound, where(self) .. ": no sound")
  local more = self.variation.more
  if #more == 0 then
    return sound
  end
  if self.variation.order == "in turn" then
    for _ = 0, #more do
      self.turn = (self.turn or -1) + 1
      if self.turn > #more then
        self.turn = 0
      end
      local item = more[self.turn]
      if not item or item.sound then
        return item and item.sound or sound
      end
    end
  end
  -- the main sound has what the others leave of 1, and nothing when they fill it
  local sum = 0
  for _, item in ipairs(more) do
    sum = sum + (item.sound and item.chance or 0)
  end
  local at = mix.random:random() * math.max(sum, 1)
  for _, item in ipairs(more) do
    if item.sound then
      at = at - item.chance
      if at < 0 then
        return item.sound
      end
    end
  end
  return sound
end

-- Starts a voice, with a pitch and a volume of its own, and fading in.
---@param self onlr.audio.source
---@param voice onlr.audio.Voice
---@param fade number
local function start(self, voice, fade)
  local vary = self.variation
  voice.pitch = 1 + (mix.random:random() * 2 - 1) * vary.pitch
  voice.volume = 1 - mix.random:random() * vary.volume
  voice.level, voice.goal, voice.rate = fade > 0 and 0 or 1, 1, fade > 0 and 1 / fade or 0
  settle(self, voice, volumeOf(self))
  voice:play()
end

-- Stops a voice, or lets it fade out. One that is paused is not heard, so it stops at once.
---@param voice onlr.audio.Voice
---@param fade number
local function finish(voice, fade)
  if fade > 0 and voice:isPlaying() then
    voice.goal, voice.rate = 0, 1 / fade
  else
    voice:stop()
  end
end

function Source:load()
  self.voices = {}
  self.loadedSound = self.sound
  self.situated = self.place.positional
  if self.sound then
    self.voice = voiceOf(self, self.sound, self.looping, true)
    settle(self, self.voice, volumeOf(self))
  end
end

-- Pauses what plays and keeps it, to play on later: when its node is turned off or paused. What was kept already stays kept.
local function hold(self)
  local held = self.held or {}
  if self.voice and self.voice:isPlaying() then
    self.voice:pause()
    held[#held + 1] = self.voice
  end
  for _, voice in ipairs(self.voices) do
    if voice:isPlaying() then
      voice:pause()
      held[#held + 1] = voice
    end
  end
  self.held = held
end

-- Plays on what hold kept.
local function playOn(self)
  for _, voice in ipairs(self.held or {}) do
    voice:play()
  end
  self.held = nil
end

function Source:enable()
  if not self.started then
    self.started = true
    if self.autoPlay and self.sound then
      self:play()
    end
    return
  end
  playOn(self)
end

-- A node turned off pauses its sounds, and they play on when it is on again.
function Source:disable()
  hold(self)
end

-- A node that setPaused pauses pauses its sounds too, and they play on when it is resumed (DESIGN 6.4, 10.2).
function Source:nodePaused()
  hold(self)
end

function Source:nodeResumed()
  playOn(self)
end

function Source:destroy()
  self:stop(0)
end

-- Moves a voice's fade on. One that is faded out stops.
---@param voice onlr.audio.Voice
---@param dt number
local function fadeOn(voice, dt)
  if voice.level == voice.goal or not voice:isPlaying() then
    return
  end
  if voice.goal > voice.level then
    voice.level = math.min(voice.goal, voice.level + voice.rate * dt)
  else
    voice.level = math.max(voice.goal, voice.level - voice.rate * dt)
    if voice.level == 0 then
      voice:stop()
    end
  end
end

-- Makes its voice again where it was, when its sound, its part or its loop changed: a script or the inspector changed it, or its file was saved
-- while the game runs (DESIGN 12.6).
local function renew(self)
  local sound, old = self.sound, self.voice
  local was = self.loadedSound
  self.loadedSound = sound
  if not sound then
    if old then
      old:stop()
      self.voice = nil
    end
    return
  end
  local saved = sound ~= was and was and onlr.getFile(sound) == onlr.getFile(was) and onlr.getFile(sound) ~= nil
  if old and sound == was then
    local main = old.sound == sound
    if (not main or old:isOf(sound, self.part)) and (old.looping == self.looping or old:loop(self.looping)) then
      return
    end
    sound = old.sound
  elseif saved then
    Voice.forget(sound)
  end
  local voice = voiceOf(self, sound, self.looping, sound == self.sound)
  self.voice = voice
  if not old then
    return
  end
  if sound ~= was and not saved then
    -- a script gave it another sound, which plays from its start if the old one played
    local plays = old:isPlaying()
    old:stop()
    if plays then
      start(self, voice, 0)
    end
  elseif voice.source ~= sound then
    voice:follow(old)
  else
    -- its source is the property's own: the runner put the new one where the old one was
    voice.volume, voice.pitch, voice.level, voice.goal, voice.rate = old.volume, old.pitch, old.level, old.goal, old.rate
    if old.source ~= sound then
      voice:follow(old)
    end
  end
end

-- Gives LÖVE what a script or a tween changed, follows the node, moves the fades on, and tells the node when the sound ended.
function Source:update(dt)
  renew(self)
  local positional = self.place.positional
  local volume = volumeOf(self)
  for i = #self.voices, 1, -1 do
    local voice = self.voices[i]
    voice:update()
    fadeOn(voice, dt)
    if voice:isOver() then
      table.remove(self.voices, i)
    else
      if self.situated ~= positional then
        situate(self, voice)
      end
      settle(self, voice, volume)
    end
  end
  local voice = self.voice
  if voice then
    voice:update()
    fadeOn(voice, dt)
    if self.situated ~= positional then
      situate(self, voice)
    end
    settle(self, voice, volume)
  end
  self.situated = positional
  if not voice or voice:isOver() then
    if #self.voices == 0 then
      mix.playing[self] = nil
    end
    if self.playing then
      self.playing = false
      self.node:send("soundEnd")
    end
  end
end

-- In the node view, for a chosen sound with a place, the circles where it starts to fade and where it fades no more. Its node shows the
-- editor's icon of a speaker, unless another component of it is seen there (DESIGN 10.2).
function Source:drawMarks(chosen)
  if chosen and self.place.positional then
    love.graphics.setColor(1, 0.85, 0.4)
    love.graphics.setLineWidth(1)
    love.graphics.circle("line", 0, 0, self.place.attenuation.reference)
    love.graphics.setColor(1, 0.85, 0.4, 0.4)
    love.graphics.circle("line", 0, 0, self.place.attenuation.max)
  end
end

-- Not called by the engine: scripts call these. Most are LÖVE's own, on the source.

---Plays the sound, or plays it on when it is paused or fades out.
---@param fade number? seconds to fade in, in place of the property's
function Source:play(fade)
  fade = fade or self.fade
  assert(self.sound, where(self) .. ": no sound")
  local voice = self.voice
  mix.begin(self)
  self.playing = true
  if voice and not voice:isOver() then
    -- one that is paused after it faded in goes on as loud as it was
    voice.goal, voice.rate = 1, fade > 0 and 1 / fade or 0
    if fade <= 0 then
      voice.level = 1
    end
    voice:play()
    return
  end
  local sound = nextSound(self)
  if not voice or voice.sound ~= sound or sound == self.sound and not voice:isOf(sound, self.part) or voice.looping ~= self.looping and not voice:loop(self.looping) then
    voice = voiceOf(self, sound, self.looping, sound == self.sound)
    self.voice = voice
  end
  start(self, voice, fade)
end

---Plays a new copy of the sound over those already playing, as for shots and steps. It plays to its end, follows the
---node, and Stop stops it. Gives LÖVE's Source of the copy.
---@return love.Source
function Source:playNew()
  assert(self.sound, where(self) .. ": no sound")
  mix.begin(self, true)
  local voice = voiceOf(self, nextSound(self), false)
  start(self, voice, self.fade)
  self.voices[#self.voices + 1] = voice
  return voice.source
end

---Stops the sound and its copies. The next play starts at the beginning.
---@param fade number? seconds to fade out, in place of the property's; 0 stops at once
function Source:stop(fade)
  fade = fade or self.fade
  self.playing = false
  for _, voice in ipairs(self.held or {}) do
    voice:stop()
  end
  self.held = nil
  if self.voice then
    finish(self.voice, fade)
  end
  for _, voice in ipairs(self.voices) do
    finish(voice, fade)
  end
  if fade <= 0 then
    self.voices = {}
    mix.playing[self] = nil
  end
end

--- Pause the sound at its current position.
function Source:pause()
  if self.voice then
    self.voice:pause()
  end
end

---Whether the sound is playing. One that fades out has stopped.
---@return boolean
function Source:isPlaying()
  local voice = self.voice
  return voice ~= nil and voice:isPlaying() and voice.goal > 0
end

---Moves the sound to a time, in seconds from the start of its part.
---@param seconds number
function Source:seek(seconds)
  assert(self.voice, where(self) .. ": no sound"):seek(seconds)
end

---Where the sound is playing, in seconds from the start of its part.
---@return number
function Source:tell()
  return self.voice and self.voice:tell() or 0
end

---The length of the sound's part, in seconds.
---@return number
function Source:getDuration()
  return self.voice and self.voice:getDuration() or 0
end

---LÖVE's Source of what plays, or played last, for what the component does not do, such as filters and effects. With a part or with
---variation, the next play may have another.
---@return love.Source?
function Source:get()
  return self.voice and self.voice.source
end

---What sounds now, for the editor's Sound workspace, such as its mixer's bars: for each, its file, the seconds in the file where it is, and how
---loud, with its kind's volume and its fade, and without the master volume and its place.
---@return { file: string?, at: number, volume: number }[]
function Source:getPlaying()
  local list, volume = {}, volumeOf(self)
  local function add(voice)
    if voice:isPlaying() then
      list[#list + 1] = { file = onlr.getFile(voice.sound), at = math.max(voice.from, 0) + voice:tell(), volume = volume * voice.volume * voice.level }
    end
  end
  if self.voice then
    add(self.voice)
  end
  for _, voice in ipairs(self.voices or {}) do
    add(voice)
  end
  return list
end

-- For the package's mix: who it is, for an error.
---@return string
function Source:_where()
  return where(self)
end

return Source
