-- The component type onlr.typing: types its node's onlr.text letter by letter, with a sound, and tells its node (DESIGN 10.1).
local onlr = require("onlr")

---Types its node's text letter by letter, at a speed, with a sound. It stops at each [wait] until a script calls advance(),
---and tells its node typed(letter), waiting() and finished(), with node:send.
---@class onlr.typing : onlr.Component
local Typing = {}

Typing.needs = { "onlr.text" }

---0 shows the text at once.
Typing.speed = onlr.property.number(30, { min = 0, description = "Letters a second" })
---Played for each letter that is not a space or a sign; a [voice] tag names another for its letters.
Typing.sound = onlr.property.sound()
---1 plays the sound for every letter, 2 for every second one.
Typing.soundEvery = onlr.property.integer(2, { min = 1, description = "Letters for each sound" })
---Each sound's pitch is chosen between min and max, so it does not drone.
Typing.pitch = onlr.property.group({ min = onlr.property.number(0.9, { min = 0.01 }), max = onlr.property.number(1.1, { min = 0.01 }) })
---Otherwise the text shows whole until a script calls play().
Typing.playOnStart = onlr.property.bool(true)

function Typing:start()
  if self.playOnStart then
    self:play()
  end
end

---Types a text from its start: sets onlr.text's text to it, or types the text that it has again.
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
  self.node:send("finished")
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

---Moves typing on, as the player's key does: past a [wait] it types on; while typing, it shows the rest up to the next
---[wait], or to the end. When the text is finished, it does nothing.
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

---Shows the whole text at once, past every [wait], and finishes.
function Typing:skip()
  self.held = false
  while self.shown and self:next(false, true) do
  end
end

---Whether typing stopped at a [wait].
---@return boolean
function Typing:isWaiting()
  return self.held == true
end

---Whether the whole text has been typed, or a script set the text, which shows at once.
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
