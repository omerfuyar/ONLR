-- The component type onlr.typing: types its node's onlr.text letter by letter, with a sound, and tells its node (DESIGN 10.1).
local onlr = require("onlr")
local mix = require("onlr.library.audio.mix")

---Typewriter reveal effect for onlr.text.
---@class onlr.typing : onlr.Component
local Typing = {}

Typing.description = "Typewriter reveal effect for onlr.text."

Typing.needs = { "onlr.text" }

---Delay settings (speed 0 shows all text immediately)
Typing.speed = onlr.property.number(30, { min = 0, description = "Characters revealed per second (0 = instant)" })
---Sound played as characters appear
Typing.sound = onlr.property.sound({ description = "Sound played as characters appear" })
---Characters revealed between sound plays
Typing.soundEvery = onlr.property.integer(2, { min = 1, description = "Number of characters per sound trigger" })
---Mixer category of the typing sounds
Typing.kind = onlr.property.string("", {
  description = "Mixer category in onlr.audio.mixer (such as effects); leave empty for full volume",
})
---Random pitch range for typing sounds
Typing.pitch = onlr.property.group({
  min = onlr.property.number(0.9, { min = 0.01, description = "Lowest pitch multiplier" }),
  max = onlr.property.number(1.1, { min = 0.01, description = "Highest pitch multiplier" }),
}, { description = "Random pitch range for typing sounds" })
---Start typing automatically when the node loads
Typing.autoPlay = onlr.property.bool(true, { description = "Start typing automatically when the node loads" })

function Typing:start()
  if self.autoPlay then
    self:play()
  end
end

---Start typing the given text (or restart existing text).
---@param text string?
function Typing:play(text)
  local view = self.node.components.onlr.text --[[@as onlr.text]]
  if text then
    view.text = text
  end
  self.source = view.text
  self.parsed = onlr.richtext.parse(view.text)
  self.shown, self.step, self.delay, self.sounded = 0, 1, 0, 0
  self.held, self.done = false, false
  view.shown = 0
  if self.speed <= 0 then
    self:skip()
  end
end

-- Stops typing and shows the whole text.
function Typing:stopTyping()
  self.shown, self.held = nil, false
  self.node.components.onlr.text.shown = nil
end

function Typing:finish()
  self:stopTyping()
  self.done = true
  self.node:send("typingEnd")
end

local SILENT = "^[%s%p]$"

-- The sound for a letter: its [voice]'s, loaded once, or the component's.
function Typing:soundOf(k)
  local path = self.parsed.voices and self.parsed.voices[k]
  if not path then
    return self.sound
  end
  self.voices = self.voices or {}
  local source = self.voices[path]
  if not source then
    source = love.audio.newSource(path, "static")
    self.voices[path] = source
  end
  return source
end

-- Takes the next step of typing: a pause, a wait, or a letter. timed: as update types, with the pauses, the speed and
-- the sound; otherwise at once, as advance and skip do; skipping passes the waits too. Gives whether typing goes on.
function Typing:next(timed, skipping)
  local rich = self.parsed
  local k = self.shown + 1
  local stops = rich.stops[k]
  while stops and self.step <= #stops do
    local stop = stops[self.step]
    self.step = self.step + 1
    if stop.kind == "wait" and not skipping then
      self.held = true
      self.node:send("waiting")
      return false
    elseif stop.kind == "pause" and timed then
      self.delay = self.delay + stop.seconds
      if self.delay > 0 then
        return true
      end
    end
  end
  if k > rich.count then
    self:finish()
    return false
  end
  self.shown, self.step = k, 1
  self.node.components.onlr.text.shown = k
  local letter = rich.letters[k]
  self.node:send("typed", letter)
  if not self.shown then
    return false -- a script that typed() calls skip or play
  end
  if timed then
    if not letter:find(SILENT) then
      self.sounded = self.sounded + 1
      local source = self:soundOf(k)
      if source and (self.sounded - 1) % self.soundEvery == 0 then
        source:stop()
        source:setVolume(mix.volumeOf(self.kind, "onlr.typing on " .. self.node.name))
        source:setPitch(self.pitch.min + love.math.random() * (self.pitch.max - self.pitch.min))
        source:play()
      end
    end
    self.delay = self.delay + 1 / (self.speed * (rich.speeds and rich.speeds[k] or 1))
  end
  return true
end

function Typing:update(dt)
  local view = self.node.components.onlr.text --[[@as onlr.text]]
  if self.shown and view.text ~= self.source then
    -- a script set the text: it shows at once
    self:stopTyping()
    self.done = true
  end
  if not self.shown or self.held then
    return
  end
  if self.speed <= 0 then
    self:skip()
    return
  end
  self.delay = self.delay - dt
  while self.shown and not self.held and self.delay <= 0 and self:next(true) do
  end
end

---Advance past a [wait] tag or reveal up to the next pause.
function Typing:advance()
  if not self.shown then
    return
  end
  if self.held then
    self.held, self.delay = false, 0
    return
  end
  while self.shown and not self.held and self:next(false) do
  end
end

---Reveal the full text immediately.
function Typing:skip()
  self.held = false
  while self.shown and self:next(false, true) do
  end
end

---Whether typing is paused at a [wait] tag.
---@return boolean
function Typing:isWaiting()
  return self.held == true
end

---Whether the full text has finished revealing.
---@return boolean
function Typing:isFinished()
  return self.done == true
end

-- Turned off, the text shows whole.
function Typing:disable()
  if self.shown then
    self:stopTyping()
  end
end

return Typing
