-- Checks the suit package (DESIGN 11.13): a button tells its node when it is clicked; a checkbox, a slider and a text
-- field change their properties and tell their nodes; a widget draws at its node; a script's change of a property shows; a widget under a camera
-- takes the pointer in its own space, as one under an onlr.screen does; a suit.theme colours the widgets under it; of two
-- widgets under the pointer, the one drawn on top takes it; a widget is as large as its node's onlr.shape, or fits what it holds; and the
-- node view draws a widget still.
local check = require("check")
local onlr = require("onlr")

check.fixedTime(1 / 60)

-- The mouse, as the test moves it: LÖVE's own reads the real pointer, which the offscreen window has not.
local mouse = { x = -100, y = -100, down = false }
love.mouse.getPosition = function()
  return mouse.x, mouse.y
end
love.mouse.getX = function()
  return mouse.x
end
love.mouse.getY = function()
  return mouse.y
end
love.mouse.isDown = function()
  return mouse.down
end

-- A pixel of the window, as LÖVE shows it at the end of the frame, from 0 to 255.
local function rgb(x, y)
  local shot
  love.graphics.captureScreenshot(function(data)
    shot = data
  end)
  check.frames(2)
  local r, g, b = assert(shot, "no screenshot"):getPixel(x, y)
  return math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5)
end

-- Moves the pointer to a place of the window, presses its button and lets it go.
local function click(x, y)
  mouse.x, mouse.y = x, y
  check.frames(2)
  mouse.down = true
  check.frames(2)
  mouse.down = false
  check.frames(2)
end

check.run(function()
  local tree = onlr.tree
  check.frames(2)

  -- A widget draws at its node, in the theme's colours: the button's box is SUIT's grey, and blue under the pointer.
  check.equal({ rgb(12, 28) }, { 63, 63, 63 }, "the button draws its box at its node")
  check.equal({ rgb(5, 5) }, { 0, 0, 0 }, "and nothing beside it")

  -- A button: hovered under the pointer, and clicked.
  local play = assert(tree.find("Play"))
  local button = play.components.suit.button
  mouse.x, mouse.y = 30, 20
  check.frames(2)
  check.equal(button:isHovered(), true, "the pointer is over the button")
  check.equal(button:getState(), "hovered", "its state")
  check.equal({ rgb(12, 28) }, { 48, 153, 186 }, "it draws as hovered")
  click(30, 20)
  check.equal(play.components.probe.told, { "clicked" }, "a click tells its node")
  click(100, 20)
  check.equal(play.components.probe.told, { "clicked" }, "a click beside it does not")

  -- A checkbox: a click unchecks it.
  local sound = assert(tree.find("Sound"))
  click(20, 50)
  check.equal(sound.components.suit.checkbox.checked, false, "a click unchecks the checkbox")
  check.equal(sound.components.probe.told, { false }, "and tells its node")
  sound.components.suit.checkbox.checked = true
  click(20, 50)
  check.equal(sound.components.probe.told, { false, false }, "a script's check counts")

  -- A slider: held at three quarters of its width.
  local volume = assert(tree.find("Volume"))
  local slider = volume.components.suit.slider
  mouse.x, mouse.y = 85, 78
  check.frames(2)
  mouse.down = true
  check.frames(3)
  mouse.down = false
  check.frames(2)
  check.ok(math.abs(slider.value - 0.75) < 0.01, "the slider follows the pointer: " .. slider.value)
  check.ok(#volume.components.probe.told > 0, "and tells its node")

  -- A text field: a click gives it the keyboard, typing changes its text, and Enter submits it.
  local name = assert(tree.find("Name"))
  local input = name.components.suit.input
  click(50, 105)
  check.equal(input:hasFocus(), true, "a click gives the field the keyboard")
  love.event.push("textinput", "c")
  check.frames(2)
  check.equal(input.text, "abc", "typing adds to its text")
  -- two texts in one frame, as fast typing or a slow frame gives, are both kept
  love.event.push("textinput", "d")
  love.event.push("textinput", "e")
  check.frames(2)
  check.equal(input.text, "abcde", "every text of a frame is typed")
  for _ = 1, 3 do
    love.event.push("keypressed", "backspace", "backspace", false)
    check.frames(2)
  end
  check.equal(input.text, "ab", "backspace takes away")
  love.event.push("keypressed", "return", "return", false)
  check.frames(2)
  check.equal(name.components.probe.told, { "abc", "abcde", "abcd", "abc", "ab", "submitted ab" }, "its node is told each change, and Enter")
  input.text = "zed"
  check.frames(2)
  check.equal(input.text, "zed", "a script sets its text")
  click(5, 140)
  check.equal(input:hasFocus(), false, "a click elsewhere takes the keyboard away")

  -- Under a camera that shows it twice as large, from the screen's middle: the coin at 30, 10 is at 160, 95.
  local coin = assert(tree.find("Coin"))
  click(176, 111)
  check.equal(coin.components.probe.told, { "clicked" }, "a widget under a camera takes the pointer in its own space")
  click(105, 80)
  check.equal(coin.components.probe.told, { "clicked" }, "and not at its place of the window")

  -- Under an onlr.screen of half the window's size, a widget at 60, 50 of the game is at 120, 100 of the window.
  local game = tree.newNode("Game")
  game:addComponent("onlr.screen", { width = 100, height = 75 })
  local small = tree.newNode("Small", game)
  small.posX, small.posY = 60, 50
  small:addComponent("probe")
  small:addComponent("onlr.shape", { width = 20, height = 10 })
  small:addComponent("suit.button", { text = "Go" })
  check.frames(2)
  click(140, 110)
  check.equal(small.components.probe.told, { "clicked" }, "a widget under an onlr.screen takes the game's pointer")
  game:destroy()
  check.frames(1)

  -- A suit.theme colours the widgets on its node and under it: the Quit button is red, and light red under the pointer.
  check.equal({ rgb(125, 28) }, { 204, 0, 0 }, "a theme above a widget colours it")
  mouse.x, mouse.y = 150, 20
  check.frames(2)
  check.equal({ rgb(125, 28) }, { 255, 102, 102 }, "in each state")
  local danger = assert(tree.find("Danger")).components.suit.theme
  danger:setEnabled(false)
  mouse.x, mouse.y = -100, -100
  check.equal({ rgb(125, 28) }, { 63, 63, 63 }, "a theme turned off gives the game's back")
  danger:setEnabled(true)
  local quit = assert(tree.find("Quit"))
  quit:addComponent("suit.theme", { normal = { bg = { 0, 0.4, 0, 1 }, fg = { 1, 1, 1, 1 } } })
  check.equal({ rgb(125, 28) }, { 0, 102, 0 }, "the nearest theme, its own node's, wins")

  -- Of two widgets under the pointer, the one drawn on top takes it, and the one under it sees none.
  local under = tree.newNode("Under")
  under.posX, under.posY = 120, 40
  under:addComponent("probe")
  under:addComponent("onlr.shape", { width = 60, height = 20 })
  under:addComponent("suit.button", { text = "Under" })
  local over = tree.newNode("Over")
  over.posX, over.posY = 140, 50
  over:addComponent("probe")
  over:addComponent("onlr.shape", { width = 40, height = 20 })
  over:addComponent("suit.button", { text = "Over" })
  check.frames(2)
  click(150, 55)
  check.equal(over.components.probe.told, { "clicked" }, "the widget drawn on top takes the click")
  check.equal(under.components.probe.told, {}, "and the one under it does not")
  check.equal(under.components.suit.button:isHovered(), false, "nor is it hovered")
  click(125, 45)
  check.equal(under.components.probe.told, { "clicked" }, "where only the one under shows, it takes it")
  under:destroy()
  over:destroy()
  check.frames(1)

  -- A text field cuts its text to its box where it shows: on a node scaled twice, its long text shows inside the box,
  -- and not past its right edge.
  local big = tree.newNode("Big")
  big.posX, big.posY, big.sclX, big.sclY = 10, 120, 2, 2
  big:addComponent("onlr.shape", { width = 40, height = 14 })
  big:addComponent("suit.input", { text = "WWWWWWWWWWWWWWWW" })
  check.frames(2)
  local shot
  love.graphics.captureScreenshot(function(data)
    shot = data
  end)
  check.frames(2)
  local inside, past = 0, 0
  for x = 20, 85 do
    for y = 125, 145 do
      local r, g, b = assert(shot):getPixel(x, y)
      if r + g + b > 2 then
        inside = inside + 1
      end
    end
  end
  for x = 95, 140 do
    for y = 120, 148 do
      local r, g, b = shot:getPixel(x, y)
      if r + g + b > 0.1 then
        past = past + 1
      end
    end
  end
  check.ok(inside > 0, "the scaled field's text shows inside its box")
  check.equal(past, 0, "and nothing of it past its box")
  big:destroy()
  check.frames(1)

  -- The node view draws a widget with no pointer over it, and knows its rectangle: its node's shape's, or its own without one, which fits
  -- its text, as a size of 0 in the shape does.
  love.graphics.push("all")
  button:drawEditor(false)
  love.graphics.pop()
  check.equal({ button:bounds() }, {}, "a button as large as its node's shape has no rectangle of its own")
  local fits = tree.newNode("Fits")
  fits.posX, fits.posY = 10, 120
  local font = fits:addComponent("suit.label", { text = "Fits" }).font
  local width, height = font:getWidth("Fits") + 4, font:getHeight() + 4
  check.frames(2)
  check.equal({ fits.components.suit.label:bounds() }, { 0, 0, width, height }, "a label without a shape fits its text")
  local shape = fits:addComponent("onlr.shape", { width = 100, height = 0, origin = { x = 50, y = 0 } })
  check.frames(2)
  check.equal({ fits.components.suit.label:bounds() }, { -50, 0, 100, height }, "one of no height in its shape fits its text in height alone")
  shape.height = 30
  check.equal({ fits.components.suit.label:bounds() }, {}, "and a shape with both sizes says all")
  fits:destroy()
  local lone = tree.newNode("Lone")
  local slider, field = lone:addComponent("suit.slider"), lone:addComponent("suit.input")
  check.equal({ slider:bounds() }, { 0, 0, 100, 16 }, "a slider without a shape")
  slider.direction, slider.drawn = "vertical", nil
  check.equal({ slider:bounds() }, { 0, 0, 16, 100 }, "one that stands")
  check.equal({ field:bounds() }, { 0, 0, 100, field.font:getHeight() + 4 }, "and a field fits its font")
  lone:destroy()

  -- An image button is as large as its image, or as its node's shape, which it fills: where the image has grown to, it takes the click.
  local picture = coin.components.suit.imagebutton
  check.equal({ picture:bounds() }, { 0, 0, 16, 16 }, "the image button's rectangle is its image's")
  coin:addComponent("onlr.shape", { width = 40, height = 20, origin = { x = 20, y = 0 } })
  check.frames(2)
  local told = #coin.components.probe.told
  -- the coin at 30, 10 of the world is at 160, 95 of the window, and twice as large
  click(125, 100)
  click(195, 130)
  check.equal(#coin.components.probe.told, told + 2, "a click on either side of the node, in its shape")
  click(210, 100)
  click(160, 140)
  check.equal(#coin.components.probe.told, told + 2, "and none beside it")
end)
