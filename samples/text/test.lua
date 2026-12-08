-- Checks a text's marks and its typing (DESIGN 10.1): onlr.richtext's parsing, onlr.text's drawing of colours, moving
-- effects and fades, by its pixels, and onlr.typing's speed, pauses, waits, advance, skip and what it tells its node.
local check = require("check")
local onlr = require("onlr")

check.fixedTime(1 / 60)

local canvas

-- Draws a function into a canvas, and gives the canvas's pixels.
local function pixels(draw)
  canvas = canvas or love.graphics.newCanvas(320, 120)
  love.graphics.setCanvas(canvas)
  love.graphics.clear(0, 0, 0, 1)
  love.graphics.origin()
  draw()
  love.graphics.setCanvas()
  return canvas:newImageData()
end

-- The brightest red, green, blue and alpha in a rectangle of pixels, and how many pixels are lit.
local function lit(data, x, y, width, height)
  local count, red, green = 0, 0, 0
  for py = y, y + height - 1 do
    for px = x, x + width - 1 do
      local r, g, b = data:getPixel(px, py)
      if r + g + b > 0.05 then
        count = count + 1
      end
      red, green = math.max(red, r), math.max(green, g)
    end
  end
  return count, red, green
end

-- Whether two pictures are the same.
local function same(a, b)
  for y = 0, a:getHeight() - 1 do
    for x = 0, a:getWidth() - 1 do
      local r1, g1, b1 = a:getPixel(x, y)
      local r2, g2, b2 = b:getPixel(x, y)
      if math.abs(r1 - r2) + math.abs(g1 - g2) + math.abs(b1 - b2) > 0.01 then
        return false, x, y
      end
    end
  end
  return true
end

check.run(function()
  local tree = onlr.tree
  local parse = onlr.richtext.parse

  -- Parsing: the marks go, and what they give each letter stays.
  local rich = parse("[color=#f00]a[/color]b")
  check.equal(rich.plain, "ab", "the marks are not in the plain text")
  check.equal(rich.colors[1], { 1, 0, 0, 1 }, "#f00 is red")
  check.equal(rich.colors[2], nil, "the colour ends at its closing tag")
  check.equal(parse("[[x] [1] [nope=2] [wave spread]").plain, "[x] [1] [nope=2] [wave spread]",
    "[[ is a plain [, and what is no tag is plain text")
  rich = parse("[wave amplitude=4]a[/wave]")
  check.equal(rich.effects[1][1][2], { amplitude = 4, frequency = 1, spread = 0.5 }, "named values over the defaults")
  check.ok(rich.moving, "a wave moves")
  check.equal(parse("[shake=3]ab").effects[2][1][2].amplitude, 3, "a main value; a span without its end goes to the text's")
  rich = parse("é[pause=1]b[wait]")
  check.equal({ rich.count, rich.letters[1], rich.stops[2][1].seconds, rich.stops[3][1].kind }, { 2, "é", 1, "wait" },
    "UTF-8 letters, and the stops before a letter and after the last")
  check.equal(parse("[speed=2]a[/speed]b").speeds, { 2 }, "a speed for its letters")
  check.ok(parse("x") == parse("x"), "a text is parsed once")
  check.equal(onlr.richtext.plain("[fade]hi[/fade]"), "hi", "richtext.plain")

  -- Drawing: a [color] tag colours its letters, and the rest is the text's colour.
  local data = pixels(onlr.loop.draw)
  local count, red, green = lit(data, 4, 60, 24, 16)
  check.ok(count > 0 and red > 0.9 and green < 0.1, "RED is red")
  count, red, green = lit(data, 40, 60, 40, 20)
  check.ok(count > 0 and green > 0.9, "the wave is the text's white")

  -- Each letter drawn on its own lies where LÖVE's printf puts it: a wave of 0 draws as the plain text, in every align.
  local node = tree.newNode("Measure")
  local text = node:addComponent("onlr.text", { width = 60 })
  local words = "aa bb cc dd ee ff gg hh"
  for _, align in ipairs({ "left", "center", "right", "justify" }) do
    text.align = align
    text.text = words
    local plain = pixels(function()
      text:draw()
    end)
    text.text = "[wave amplitude=0]" .. words .. "[/wave]"
    local ok, x, y = same(plain, pixels(function()
      text:draw()
    end))
    check.ok(ok, ("letters lie as printf's, %s; first apart at %s, %s"):format(align, x, y))
  end

  -- How many letters show, as onlr.typing sets it.
  text.text, text.width = "MMMM", 0
  text.shown = 0
  check.equal(lit(pixels(function() text:draw() end), 0, 0, 60, 20), 0, "no letter shown")
  text.shown = 2
  local two = lit(pixels(function() text:draw() end), 0, 0, 60, 20)
  text.shown = nil
  local four = lit(pixels(function() text:draw() end), 0, 0, 60, 20)
  check.ok(two > 0 and four > two, ("two letters, then all: %d, %d"):format(two, four))

  -- A [fade] letter comes in over its time from when it shows.
  text.text, text.time = "[fade time=1]MMMM[/fade]", 0
  local _, at0 = lit(pixels(function() text:draw() end), 0, 0, 60, 20)
  text.time = 0.5
  local _, half = lit(pixels(function() text:draw() end), 0, 0, 60, 20)
  text.time = 2
  local _, whole = lit(pixels(function() text:draw() end), 0, 0, 60, 20)
  check.ok(at0 < 0.05 and half > 0.3 and half < 0.7 and whole > 0.95, ("faded: %.2f, %.2f, %.2f"):format(at0, half, whole))
  node:destroy()

  -- Typing: 10 letters a second, a pause of half a second before the third letter, and a wait after "you.".
  local dialogue = assert(tree.find("Dialogue"))
  local typing = dialogue.components.onlr.typing --[[@as onlr.typing]]
  local view = dialogue.components.onlr.text --[[@as onlr.text]]
  local heard = dialogue.components.listener
  check.frames(1)
  check.equal(view.shown, 1, "the first letter shows in the first frame")
  check.frames(29)
  check.equal(view.shown, 2, "half a second: two letters, then the pause")
  check.frames(60)
  check.ok(typing:isWaiting(), "at the wait")
  check.equal({ view.shown, table.concat(heard.letters), heard.waits }, { 7, "Hi you.", 1 }, "typed(letter) and waiting()")
  check.frames(30)
  check.equal(view.shown, 7, "a wait waits")
  typing:advance()
  check.frames(30)
  check.ok(typing:isFinished(), "typed on after advance, the [speed=2] letters faster")
  check.equal({ view.shown, heard.finishes, table.concat(heard.letters) }, { nil, 1, "Hi you. Bye!" }, "finished() once")
  typing:advance()
  check.equal(heard.finishes, 1, "advance after the end does nothing")

  -- advance while typing shows up to the next wait; skip shows all, past the waits, and tells no wait.
  typing:play("ab[wait]cd[wait]ef")
  check.equal(view.text, "ab[wait]cd[wait]ef", "play(text) sets the text")
  typing:advance()
  check.equal({ view.shown, typing:isWaiting(), heard.waits }, { 2, true, 2 }, "advance shows up to the wait")
  typing:skip()
  check.equal({ view.shown, typing:isFinished(), heard.waits, heard.finishes }, { nil, true, 2, 2 }, "skip")

  -- A text that a script sets shows at once; a speed of 0 too; and turned off, the text shows whole.
  typing:play("slow text")
  check.frames(2)
  view.text = "set"
  check.frames(1)
  check.equal({ view.shown, typing:isFinished() }, { nil, true }, "a text set by a script shows at once")
  typing.speed = 0
  typing:play("now")
  check.equal({ view.shown, typing:isFinished() }, { nil, true }, "a speed of 0")
  typing.speed = 10
  typing:play("later")
  check.frames(2)
  typing:setEnabled(false)
  check.equal(view.shown, nil, "turned off, the text shows whole")
end)
