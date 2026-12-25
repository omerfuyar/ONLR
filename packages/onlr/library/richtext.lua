-- onlr.richtext: a text with marks, as onlr.text draws it and onlr.typing types it (DESIGN 10.1). A mark is a tag in square
-- brackets: [wave]sing[/wave], [color=#ff4040]red[/color], [shake amplitude=2]scared[/shake], [pause=0.5], [wait]. A tag
-- has a main value after =, and named values after it, each optional. [[ is a plain [, and a tag that is not one of these
-- is plain text, as [1] is. A game or package registers custom effects with onlr.richtext.register(name, effect). What reads a
-- text with marks, onlr.text, a SUIT label or a translated text, parses it here and draws it with its draw, so the marks mean
-- the same everywhere.

---What a parsed text holds. The engine makes it once for each text, and a script reads it and does not change it.
---@class onlr.RichText
---@field source string the text with its marks
---@field plain string the text without them
---@field count integer how many letters it has, UTF-8 characters
---@field letters string[] each letter, as a text
---@field starts integer[] where each letter starts in plain, in bytes
---@field colors table<integer, number[]> the colour of each letter in a [color] tag, by its number
---@field effects table<integer, table[]> the effects of each letter in a moving tag, by its number: each { effect, values }
---@field stops table<integer, table[]> what typing does before a letter, by its number, up to count + 1: each { kind = "pause", seconds = } or { kind = "wait" }
---@field speeds table<integer, number>? how much faster each letter in a [speed] tag types, by its number
---@field voices table<integer, string>? the sound of each letter in a [voice] tag, by its number
---@field moving boolean whether an effect moves with the time, so the text draws anew each frame
---@field ages boolean whether an effect may read how long ago a letter was shown, so what draws the text gives those times
---@field fade number the longest [fade] of a letter, in seconds; 0 without one
---@field colored table LÖVE's coloured text of it, which love.graphics.printf draws while no letter moves
local RichText = {}
RichText.__index = RichText

---A letter as an effect changes it, on top of what the effects around it did: made anew for each letter in each frame, so an
---effect keeps nothing on it (DESIGN 10.1).
---@class onlr.TextLetter
---@field text string the letter, a UTF-8 character
---@field index integer its number in the text, from 1
---@field age number seconds since it was shown
---@field x number its place, in the node's pixels
---@field y number
---@field r number its colour, from 0 to 1, which the text's color multiplies
---@field g number
---@field b number
---@field a number
---@field rot number its turn around its middle, in radians, clockwise
---@field sclX number its size, around its middle; the letters beside it keep their places
---@field sclY number

---A custom text effect passed to onlr.richtext.register(name, effect).
---@class onlr.TextEffect
---@field apply fun(letter: onlr.TextLetter, values: table, time: number) changes a letter; time is the seconds that the text has run
---@field values? table<string, number|string> what a tag can set, as [ghost height=4], with their defaults
---@field main? string the value that [ghost=4] sets

---@class onlr.richtext
---@field version integer bumped whenever custom effects change, so texts re-parse
local richtext = { version = 0 }

local utf8

local function hue(h)
  -- a colour of the rainbow, of a saturation of 0.75, h from 0 to 1
  local function channel(n)
    local k = (n + h * 6) % 6
    return 1 - 0.75 * math.max(0, math.min(k, 4 - k, 1))
  end
  return channel(5), channel(3), channel(1)
end

-- The engine's effects, by their tags' names, each as a game's own are written.
---@type table<string, onlr.TextEffect>
local EFFECTS = {
  shake = {
    main = "amplitude",
    values = { amplitude = 1.5, frequency = 15 },
    apply = function(letter, v, time)
      local seed = letter.index * 7.31
      letter.x = letter.x + v.amplitude * (love.math.noise(seed, time * v.frequency) * 2 - 1)
      letter.y = letter.y + v.amplitude * (love.math.noise(seed + 101.7, time * v.frequency) * 2 - 1)
    end,
  },
  wave = {
    main = "amplitude",
    values = { amplitude = 3, frequency = 1, spread = 0.5 },
    apply = function(letter, v, time)
      letter.y = letter.y - v.amplitude * math.sin(2 * math.pi * v.frequency * time - letter.index * v.spread)
    end,
  },
  rainbow = {
    main = "frequency",
    values = { frequency = 0.5, spread = 0.08 },
    apply = function(letter, v, time)
      local r, g, b = hue((v.frequency * time + letter.index * v.spread) % 1)
      letter.r, letter.g, letter.b = letter.r * r, letter.g * g, letter.b * b
    end,
  },
  fade = {
    main = "time",
    values = { time = 0.25 },
    apply = function(letter, v)
      if v.time > 0 and letter.age < v.time then
        letter.a = letter.a * math.max(0, letter.age / v.time)
      end
    end,
  },
}

-- The tags that hold a value over a span of letters, and those that stand alone, with their main value's name.
local SPANS = { color = "color", speed = "speed", voice = "sound" }
local SINGLES = { pause = "seconds", wait = false }
for name, effect in pairs(EFFECTS) do
  SPANS[name] = effect.main
end

-- Custom effects registered with onlr.richtext.register, by their tags' names in small letters.
---@type table<string, onlr.TextEffect>
local registered = {}

-- Parses a text with marks. Each text is parsed once, and the same text gives the same table while something holds it.
local cache = setmetatable({}, { __mode = "v" })

local function invalidate()
  cache = setmetatable({}, { __mode = "v" })
  richtext.version = richtext.version + 1
end

---Registers a custom rich-text mark, such as "ghost" for [ghost]...[/ghost] (DESIGN 10.1).
---@param name string tag name (Lua identifier, case-insensitive)
---@param effect onlr.TextEffect
function richtext.register(name, effect)
  if type(name) ~= "string" or not name:match("^[%a_][%w_]*$") then
    error("onlr.richtext.register takes a tag name such as \"ghost\"", 2)
  end
  local key = name:lower()
  if SPANS[key] ~= nil or SINGLES[key] ~= nil then
    error(("onlr.richtext.register: [%s] is a mark of the engine's, so give the effect another name"):format(key), 2)
  end
  if type(effect) ~= "table" or type(effect.apply) ~= "function" then
    error(("onlr.richtext.register(%s): a text effect is a table with a function apply(letter, values, time)"):format(name), 2)
  end
  if effect.values ~= nil and type(effect.values) ~= "table" then
    error(("onlr.richtext.register(%s): values is a table of what the tag can set, such as { height = 4 }"):format(name), 2)
  end
  for k, v in pairs(effect.values or {}) do
    if type(v) ~= "number" and type(v) ~= "string" then
      error(("onlr.richtext.register(%s): the value %s is a number or a text"):format(name, tostring(k)), 2)
    end
  end
  if effect.main ~= nil and (effect.values or {})[effect.main] == nil then
    error(("onlr.richtext.register(%s): main names %s, which values does not hold"):format(name, tostring(effect.main)), 2)
  end
  registered[key] = effect
  invalidate()
end

---Removes a custom rich-text mark registered with onlr.richtext.register (DESIGN 10.1).
---@param name string tag name
function richtext.unregister(name)
  if type(name) ~= "string" or name == "" then
    error("onlr.richtext.unregister takes a tag name such as \"ghost\"", 2)
  end
  local key = name:lower()
  if registered[key] ~= nil then
    registered[key] = nil
    invalidate()
  end
end

---Drops all custom registered marks; used by the editor preview when reloading top-node setup.
function richtext.clear()
  if next(registered) ~= nil then
    registered = {}
    invalidate()
  end
end

-- The effect of a tag's name, the engine's or a registered one, or nil.
---@return onlr.TextEffect?
local function effectOf(name)
  return EFFECTS[name] or registered[name]
end

-- The name of the main value of a tag that spans letters, false when it has none, or nil when no such tag is.
local function mainOf(name)
  if SPANS[name] ~= nil then
    return SPANS[name]
  end
  local effect = effectOf(name)
  return effect and (effect.main or false)
end

-- A value of a tag: a number when it reads as one, else the text.
local function value(text)
  return tonumber(text) or text
end

-- #rgb, #rrggbb or #rrggbbaa as a colour, or nil.
local function color(text)
  if type(text) ~= "string" then
    return nil
  end
  local hex = text:match("^#(%x+)$")
  if not hex then
    return nil
  end
  if #hex == 3 then
    hex = hex:gsub(".", "%0%0")
  end
  if #hex ~= 6 and #hex ~= 8 then
    return nil
  end
  local c = {}
  for k = 1, #hex, 2 do
    c[#c + 1] = tonumber(hex:sub(k, k + 1), 16) / 255
  end
  c[4] = c[4] or 1
  return c
end

-- Reads a tag's inside, "wave amplitude=4" or "color=#ff0000" or "/wave", as its name, whether it closes, and its values.
local function readTag(inside)
  local closing, name, rest = inside:match("^(/?)([%a_][%w_]*)(.*)$")
  if not name then
    return nil
  end
  name = name:lower()
  local single = SINGLES[name]
  local main = single
  if single == nil then
    main = mainOf(name)
  end
  if main == nil then
    return nil
  end
  if closing == "/" then
    return single == nil and rest == "" and name or nil, true
  end
  local values = {}
  local first, after = rest:match("^=(%S+)(.*)$")
  if first then
    if not main then
      return nil
    end
    values[main] = value(first)
    rest = after
  end
  for word in rest:gmatch("%S+") do
    local key, v = word:match("^(%a+)=(%S+)$")
    if not key then
      return nil
    end
    values[key] = value(v)
  end
  return name, false, values
end

-- A tag's values over its effect's defaults.
local function withDefaults(effect, values)
  local all = {}
  for key, v in pairs(effect.values or {}) do
    if type(v) == "string" and values[key] ~= nil then
      all[key] = tostring(values[key])
    else
      all[key] = type(values[key]) == "number" and values[key] or v
    end
  end
  return all
end

---A text with marks, parsed: its letters, and what the marks do to them (DESIGN 10.1). The same text gives the same table.
---@param source string
---@return onlr.RichText
function richtext.parse(source)
  local found = cache[source]
  if found then
    return found
  end
  utf8 = utf8 or require("utf8")
  local rich = setmetatable({
    source = source, letters = {}, starts = {}, colors = {}, effects = {}, stops = {}, moving = false, ages = false, fade = 0,
  }, RichText)
  local plain = {}
  local bytes = 0
  local open = {} -- the open spans, in order: each { name, values }
  local count = 0

  local function stop(entry)
    local list = rich.stops[count + 1]
    if not list then
      list = {}
      rich.stops[count + 1] = list
    end
    list[#list + 1] = entry
  end

  -- What the open spans give a letter: the innermost of each kind wins, and every effect adds up.
  local function letter(text)
    count = count + 1
    plain[#plain + 1] = text
    rich.letters[count] = text
    rich.starts[count] = bytes + 1
    bytes = bytes + #text
    local effects
    for k = 1, #open do
      local span = open[k]
      if span.name == "color" then
        rich.colors[count] = span.color
      elseif span.name == "speed" then
        rich.speeds = rich.speeds or {}
        rich.speeds[count] = span.speed
      elseif span.name == "voice" then
        rich.voices = rich.voices or {}
        rich.voices[count] = span.sound
      else
        effects = effects or {}
        effects[#effects + 1] = span.effect
      end
    end
    rich.effects[count] = effects
  end

  local at = 1
  local length = #source
  while at <= length do
    local c = source:sub(at, at)
    if c == "[" and source:sub(at + 1, at + 1) == "[" then
      letter("[")
      at = at + 2
    elseif c == "[" then
      local close = source:find("]", at + 1, true)
      local name, closing, values
      if close then
        name, closing, values = readTag(source:sub(at + 1, close - 1))
      end
      if not name then
        letter("[")
        at = at + 1
      else
        values = values or {}
        if closing then
          for k = #open, 1, -1 do
            if open[k].name == name then
              table.remove(open, k)
              break
            end
          end
        elseif name == "pause" then
          stop({ kind = "pause", seconds = type(values.seconds) == "number" and math.max(0, values.seconds) or 0.5 })
        elseif name == "wait" then
          stop({ kind = "wait" })
        else
          local span = { name = name }
          if name == "color" then
            span.color = color(values.color) or { 1, 1, 1, 1 }
          elseif name == "speed" then
            span.speed = type(values.speed) == "number" and values.speed > 0 and values.speed or 1
          elseif name == "voice" then
            span.sound = type(values.sound) == "string" and values.sound or nil
          else
            local effect = assert(effectOf(name))
            span.effect = { effect, withDefaults(effect, values) }
            -- of the engine's, only fade is still once its letters are shown; what a game's own does is not known
            rich.moving = rich.moving or name ~= "fade"
            rich.ages = rich.ages or name == "fade" or EFFECTS[name] == nil
            if name == "fade" then
              rich.fade = math.max(rich.fade, span.effect[2].time)
            end
          end
          open[#open + 1] = span
        end
        at = close + 1
      end
    else
      local next = at + 1
      local byte = c:byte()
      if byte >= 0xF0 then
        next = at + 4
      elseif byte >= 0xE0 then
        next = at + 3
      elseif byte >= 0xC0 then
        next = at + 2
      end
      letter(source:sub(at, next - 1))
      at = next
    end
  end
  rich.count = count
  rich.plain = table.concat(plain)

  -- LÖVE's coloured text: runs of one colour, white where no [color] is.
  local colored, run, runColor = {}, {}, nil
  local white = { 1, 1, 1, 1 }
  for k = 1, count do
    local c = rich.colors[k] or white
    if c ~= runColor and #run > 0 then
      colored[#colored + 1] = runColor
      colored[#colored + 1] = table.concat(run)
      run = {}
    end
    runColor = c
    run[#run + 1] = rich.letters[k]
  end
  if #run > 0 then
    colored[#colored + 1] = runColor
    colored[#colored + 1] = table.concat(run)
  end
  rich.colored = #colored > 0 and colored or { white, "" }
  cache[source] = rich
  return rich
end

---The text without its marks, as a text with marks shows it.
---@param source string
---@return string
function richtext.plain(source)
  return richtext.parse(source).plain
end

-- Where each letter lies in a font, wrapped at a limit, as love.graphics.printf lays it out: x and y for each letter, and
-- whether it shows, as a space at a wrap does not. Kept for each font, and made again when the limit or the align change.
local function layout(rich, font, limit, align)
  rich.layouts = rich.layouts or setmetatable({}, { __mode = "k" })
  local lay = rich.layouts[font]
  if lay and lay.limit == limit and lay.align == align then
    return lay
  end
  lay = { limit = limit, align = align, x = {}, y = {}, shows = {} }
  rich.layouts[font] = lay
  local plain = rich.plain
  local lines
  if limit then
    local _, wrapped = font:getWrap(plain, limit)
    lines = wrapped
  else
    lines = {}
    for line in (plain .. "\n"):gmatch("(.-)\n") do
      lines[#lines + 1] = line
    end
  end
  local height = font:getHeight() * font:getLineHeight()
  local byte, k = 1, 1
  for number, line in ipairs(lines) do
    local first = plain:find(line, byte, true) or byte
    local last = first + #line - 1
    -- the letters before the line, a newline or the spaces of a wrap, do not show
    while k <= rich.count and rich.starts[k] < first do
      lay.shows[k] = false
      k = k + 1
    end
    -- LÖVE aligns a line by its width without the spaces at its end, which a wrap leaves on it
    local trimmed = line:match("^(.-) *$")
    local width = font:getWidth(trimmed)
    local x0, gap = 0, 0
    if limit and align == "center" then
      x0 = math.floor((limit - width) / 2)
    elseif limit and align == "right" then
      x0 = limit - width
    elseif limit and align == "justify" then
      -- as LÖVE 11 justifies: every line narrower than the limit, its spaces at its end counted too
      local spaces = select(2, line:gsub(" ", " "))
      if spaces > 0 and width < limit then
        gap = (limit - width) / spaces
      end
    end
    local spaces = 0
    while k <= rich.count and rich.starts[k] <= last do
      local start = rich.starts[k] - first
      -- LÖVE puts each letter of a justified line at a whole pixel, each space's share floored
      lay.x[k] = x0 + font:getWidth(line:sub(1, start)) + spaces * math.floor(gap)
      lay.y[k] = (number - 1) * height
      lay.shows[k] = rich.letters[k] ~= "\n"
      if rich.letters[k] == " " then
        spaces = spaces + 1
      end
      k = k + 1
    end
    byte = last + 1
  end
  for rest = k, rich.count do
    lay.shows[rest] = false
  end
  return lay
end

-- one letter's state, which each effect changes, kept between draws so a draw makes no table
---@type onlr.TextLetter
---@diagnostic disable-next-line: missing-fields
local state = {}

---Sets the font, and draws the text with its marks in it, from 0, 0, in the colour that is set, which its [color] tags multiply. While no
---letter moves or fades and every letter shows, it is one love.graphics.printf; otherwise each letter draws on its own.
---@param font love.Font the font to draw with, such as onlr.font.apply gives
---@param limit number? where lines wrap, in the font's pixels, as printf's limit; nil wraps nothing
---@param align? "left"|"center"|"right"|"justify" as printf's, within limit
---@param scale number? the font's size over the drawn one, as onlr.font.apply gives: an effect's offset in the node's pixels is divided by it; 1 when left out
---@param time number? the seconds that moving effects are at
---@param shown integer? how many letters show, from the first; all when left out
---@param appeared number[]? the time at which each letter was shown, for [fade] and a game's own effects; every letter long ago when left out
function RichText:draw(font, limit, align, scale, time, shown, appeared)
  align = align or "left"
  scale = scale or 1
  time = time or 0
  love.graphics.setFont(font)
  local count = self.count
  local fading = self.fade > 0 and appeared and appeared[count] and time - appeared[count] < self.fade
  if not self.moving and not fading and (shown == nil or shown >= count) then
    if limit then
      love.graphics.printf(self.colored, 0, 0, limit, align)
    else
      love.graphics.print(self.colored, 0, 0)
    end
    return
  end
  local lay = layout(self, font, limit, align)
  local r0, g0, b0, a0 = love.graphics.getColor()
  local letters, colors, effects, shows = self.letters, self.colors, self.effects, lay.shows
  for k = 1, math.min(shown or count, count) do
    if shows[k] then
      state.x, state.y, state.index, state.text = lay.x[k], lay.y[k], k, letters[k]
      state.rot, state.sclX, state.sclY = 0, 1, 1
      state.age = appeared and appeared[k] and time - appeared[k] or math.huge
      local c = colors[k]
      if c then
        state.r, state.g, state.b, state.a = c[1], c[2], c[3], c[4]
      else
        state.r, state.g, state.b, state.a = 1, 1, 1, 1
      end
      local list = effects[k]
      if list then
        local x, y = state.x, state.y
        for e = 1, #list do
          list[e][1].apply(state, list[e][2], time)
        end
        state.x, state.y = x + (state.x - x) / scale, y + (state.y - y) / scale
      end
      love.graphics.setColor(r0 * state.r, g0 * state.g, b0 * state.b, a0 * state.a)
      if state.rot ~= 0 or state.sclX ~= 1 or state.sclY ~= 1 then
        -- around the letter's middle, so it turns and grows in its place
        local ox, oy = font:getWidth(letters[k]) / 2, font:getHeight() / 2
        love.graphics.print(letters[k], state.x + ox, state.y + oy, state.rot, state.sclX, state.sclY, ox, oy)
      else
        love.graphics.print(letters[k], state.x, state.y)
      end
    end
  end
  love.graphics.setColor(r0, g0, b0, a0)
end

return richtext
