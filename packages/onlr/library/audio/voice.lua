-- One sounding of a sound's file, which onlr.audio.source plays (DESIGN 10.2): LÖVE's source, or for a part of a file, a source of that part. A short
-- sound's part is cut out of the decoded file once. A part that streams, or that loops back to another place than its start, is decoded piece by
-- piece into one of LÖVE's queueable sources, so it goes round without a gap.
local ffi = require("ffi")
local onlr = require("onlr")

---@class onlr.audio.Voice
---@field sound love.Source the property's sound that it plays
---@field source love.Source LÖVE's, which sounds
---@field feed onlr.audio.Feed? of a part that is decoded as it plays
---@field from number the part, in the file's seconds, for knowing when it changed
---@field to number
---@field loopFrom number
---@field looping boolean
---@field volume number what its chance made of its volume and its pitch
---@field pitch number
---@field level number how far it is faded in, from 0 to 1, and where that goes
---@field goal number
---@field rate number how much of it goes in a second
---@field state "stopped"|"playing"|"paused" of a feed, as its source also stops when it has too little
---@field cut love.Source? the cut part that it copies
---@field startAt integer? the sample of a feed that stopped, from which it plays next
---@field volumeSet number? what LÖVE was given last
---@field pitchSet number?
local Voice = {}
Voice.__index = Voice

---What feeds a queueable source.
---@class onlr.audio.Feed
---@field decoder love.Decoder
---@field rate integer the samples of a second
---@field first integer the part in samples: its start, its end, and where a loop goes back to
---@field last integer
---@field back integer
---@field at integer the sample that is decoded next
---@field ended boolean? all of it is queued
---@field pieces integer[][] those that wait in the source, each { its first sample, how many }

-- How many pieces wait in the source, and the bytes of each: about three seconds of a stereo file, so a frame that takes long, such as one that
-- loads a level, makes no gap. Two are decoded in a frame, and as many at the start.
local PIECES, BYTES, AT_ONCE = 16, 32768, 2

-- The parts of decoded files that were cut out, by the file and the part, each a source that is cloned.
---@type table<string, love.Source>
local cuts = setmetatable({}, { __mode = "v" })

---@param seconds number
---@param rate integer
---@return integer
local function samplesIn(seconds, rate)
  return math.floor(seconds * rate + 0.5)
end

-- A piece of decoded sound from one of its samples on.
---@param data love.SoundData
---@param first integer
---@param count integer
---@return love.SoundData
local function slice(data, first, count)
  local bits, channels = data:getBitDepth(), data:getChannelCount()
  local out = love.sound.newSoundData(count, data:getSampleRate(), bits, channels)
  local frame = bits / 8 * channels
  ffi.copy(out:getFFIPointer(), ffi.cast("const char *", data:getFFIPointer()) + first * frame, count * frame)
  return out
end

-- The part in samples: an end that is not behind its start is the file's end, and a part has one sample at least. A file that does not say
-- how long it is has endless many, and its decoder ends it.
---@return integer first, integer last, integer back
local function partIn(voice, rate, count)
  local first = math.min(samplesIn(voice.from, rate), count - 1)
  local last = voice.to > voice.from and math.min(samplesIn(voice.to, rate), count) or count
  last = math.max(last, first + 1)
  local back = math.max(first, math.min(samplesIn(voice.loopFrom, rate), last - 1))
  return first, last, back
end

-- Whether a part is the whole file.
local function isWhole(voice)
  return voice.from <= 0 and voice.to <= 0
end

-- Whether a loop goes back to another place than the part's start.
local function goesBack(voice)
  return voice.looping and voice.loopFrom > math.max(voice.from, 0)
end

---@param sound love.Source
---@return string
local function fileOf(sound)
  return onlr.getFile(sound) or error("a part needs a sound that the project's file gives, and not one that a script made", 0)
end

-- Queues the next pieces, until the source holds enough of them or the part ends.
---@param voice onlr.audio.Voice
---@param most integer
local function fill(voice, most)
  local feed, source = voice.feed, voice.source
  if not feed then
    return
  end
  for _ = 1, most do
    if feed.ended or source:getFreeBufferCount() == 0 then
      return
    end
    local data = feed.at < feed.last and feed.decoder:decode() or nil
    local count = data and math.min(data:getSampleCount(), feed.last - feed.at) or 0
    if data and count > 0 then
      source:queue(count < data:getSampleCount() and slice(data, 0, count) or data)
      feed.pieces[#feed.pieces + 1] = { feed.at, count }
      feed.at = feed.at + count
    end
    -- the decoder may end before the length that it named
    if feed.at >= feed.last or count == 0 then
      if voice.looping and feed.at > feed.back then
        feed.decoder:seek((feed.back + 0.5) / feed.rate)
        feed.at = feed.back
      else
        feed.ended = true
      end
    end
  end
end

-- Plays a feed from a sample of its file. Nothing is queued before it plays, as LÖVE's stop leaves what never played in the source.
---@param voice onlr.audio.Voice
---@param sample integer
local function playFrom(voice, sample)
  local feed = voice.feed --[[@as onlr.audio.Feed]]
  voice.source:stop()
  feed.at, feed.ended, feed.pieces = math.max(feed.first, math.min(sample, feed.last - 1)), nil, {}
  feed.decoder:seek(feed.at > 0 and (feed.at + 0.5) / feed.rate or 0)
  fill(voice, AT_ONCE)
  voice.source:play()
  voice.state = "playing"
end

---A voice that plays a sound, a part of it, or a loop.
---@param sound love.Source
---@param part { from: number, to: number, loopFrom: number }
---@param looping boolean
---@param own boolean? it may play the property's own source, and not a copy
---@return onlr.audio.Voice
function Voice.new(sound, part, looping, own)
  local self = setmetatable({
    sound = sound, from = part.from, to = part.to, loopFrom = part.loopFrom, looping = looping, volume = 1, pitch = 1, level = 1, goal = 1, rate = 0,
    state = "stopped",
  }, Voice)
  local streams = sound:getType() == "stream"
  if isWhole(self) and not goesBack(self) then
    self.source = own and sound or sound:clone()
    self.source:setLooping(looping)
  elseif streams or goesBack(self) then
    local decoder = love.sound.newDecoder(fileOf(sound), BYTES)
    local rate = decoder:getSampleRate()
    local seconds = decoder:getDuration()
    if seconds <= 0 then
      seconds = sound:getDuration()
    end
    local first, last, back = partIn(self, rate, seconds > 0 and samplesIn(seconds, rate) or math.huge)
    self.feed = { decoder = decoder, rate = rate, first = first, last = last, back = back, at = first, pieces = {} }
    self.source = love.audio.newQueueableSource(rate, decoder:getBitDepth(), decoder:getChannelCount(), PIECES)
  else
    local file = fileOf(sound)
    local key = ("%s:%s:%s"):format(file, self.from, self.to)
    local cut = cuts[key]
    if not cut then
      local data = love.sound.newSoundData(file)
      local first, last = partIn(self, data:getSampleRate(), data:getSampleCount())
      cut = love.audio.newSource(slice(data, first, last - first))
      cuts[key] = cut
    end
    self.cut = cut -- as long as one plays it, it stays
    self.source = cut:clone()
    self.source:setLooping(looping)
  end
  return self
end

---Whether it was made for this sound and this part.
---@param sound love.Source
---@param part { from: number, to: number, loopFrom: number }
---@return boolean
function Voice:isOf(sound, part)
  return self.sound == sound and self.from == part.from and self.to == part.to and self.loopFrom == part.loopFrom
end

---Loops or not from now on, when the voice can: one that is fed cannot, as what it will play already waits, so it is made again.
---@param looping boolean
---@return boolean
function Voice:loop(looping)
  if self.feed or looping and self.loopFrom > math.max(self.from, 0) then
    return false
  end
  self.looping = looping
  self.source:setLooping(looping)
  return true
end

---Goes on where another voice of its component was, as loud, as high and as far faded.
---@param old onlr.audio.Voice
function Voice:follow(old)
  self.volume, self.pitch, self.level, self.goal, self.rate = old.volume, old.pitch, old.level, old.goal, old.rate
  if old:isOver() then
    return
  end
  local plays = old:isPlaying()
  local at = old.from + old:tell() - self.from
  old:stop()
  if at >= self:getDuration() then
    at = 0
  end
  self.source:setVolume(old.source:getVolume())
  self.source:setPitch(old.source:getPitch())
  self:play()
  self:seek(math.max(at, 0))
  if not plays then
    self:pause()
  end
end

---Forgets the parts that were cut out of a sound's file, which changed.
---@param sound love.Source
function Voice.forget(sound)
  local file = onlr.getFile(sound)
  for key in pairs(cuts) do
    if file and key:sub(1, #file + 1) == file .. ":" then
      cuts[key] = nil
    end
  end
end

---Plays from its start, or plays on.
function Voice:play()
  if not self.feed then
    self.source:play()
  elseif self.state == "paused" then
    self.source:play()
    self.state = "playing"
  elseif self.state == "stopped" then
    playFrom(self, self.startAt or self.feed.first)
    self.startAt = nil
  end
end

function Voice:pause()
  if self.state == "playing" then
    self.state = "paused"
  end
  self.source:pause()
end

function Voice:stop()
  self.state, self.startAt = "stopped", nil
  self.source:stop()
end

---@return boolean
function Voice:isPlaying()
  if self.feed then
    return self.state == "playing"
  end
  return self.source:isPlaying()
end

---Whether it has nothing to play on: it ended, was stopped, or never played.
---@return boolean
function Voice:isOver()
  if self.feed then
    return self.state == "stopped"
  end
  return not self.source:isPlaying() and self.source:tell() == 0
end

---Decodes what comes next, in each frame.
function Voice:update()
  local feed, source = self.feed, self.source
  if not feed or self.state ~= "playing" then
    return
  end
  fill(self, AT_ONCE)
  if not source:isPlaying() then
    if feed.ended and source:getFreeBufferCount() == PIECES then
      self.state = "stopped"
    else
      -- a frame took longer than what waited
      source:play()
    end
  end
end

---Where it is, in seconds from the start of its part.
---@return number
function Voice:tell()
  local feed = self.feed
  if not feed then
    -- LÖVE counts on through the loops of a sound that streams
    local at, length = self.source:tell(), self.source:getDuration()
    return self.source:isLooping() and length > 0 and at % length or at
  elseif self.state == "stopped" then
    return ((self.startAt or feed.first) - feed.first) / feed.rate
  end
  local waiting = PIECES - self.source:getFreeBufferCount()
  while #feed.pieces > waiting do
    table.remove(feed.pieces, 1)
  end
  local offset = self.source:tell("samples")
  for _, piece in ipairs(feed.pieces) do
    if offset < piece[2] then
      return (piece[1] + offset - feed.first) / feed.rate
    end
    offset = offset - piece[2]
  end
  return (feed.at - feed.first) / feed.rate
end

---@param seconds number from the start of its part
function Voice:seek(seconds)
  local feed = self.feed
  if not feed then
    self.source:seek(seconds)
    return
  end
  local state = self.state
  local sample = math.max(feed.first, math.min(feed.first + samplesIn(seconds, feed.rate), feed.last - 1))
  if state == "stopped" then
    self.startAt = sample
    return
  end
  playFrom(self, sample)
  if state == "paused" then
    self:pause()
  end
end

---The part's length, in seconds.
---@return number
function Voice:getDuration()
  local feed = self.feed
  return feed and (feed.last - feed.first) / feed.rate or self.source:getDuration()
end

return Voice
