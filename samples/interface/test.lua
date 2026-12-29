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

  -- Rich-text marks in suit.label, suit.button and suit.checkbox (DESIGN 10.1, 11.13):
  -- auto-sizing measures plain text without tags, unknown brackets and [[ stay literal, [color] tints pixels, and [wave] moves.
  local richRoot = tree.newNode("RichTest")
  richRoot:setZ(10)
  richRoot.posX, richRoot.posY = 10, 120
  local richLabel = tree.newNode("RichLabel", richRoot)
  local lbl = richLabel:addComponent("suit.label", { text = "[color=#ff0000]Red[/color] [1] [[ok]" })
  check.equal(lbl:rich().plain, "Red [1] [ok]", "suit.label parses marks and keeps literal brackets")
  check.equal({ lbl:bounds() }, { 0, 0, lbl.font:getWidth("Red [1] [ok]") + 4, lbl.font:getHeight() + 4 }, "label auto-sizes to plain text")
  local richBtn = tree.newNode("RichBtn", richRoot)
  richBtn.posY = 24
  local rbtn = richBtn:addComponent("suit.button", { text = "[color=#00ff00]Go[/color]" })
  check.equal(rbtn:rich().plain, "Go", "suit.button parses marks")
  check.equal({ rbtn:bounds() }, { 0, 0, rbtn.font:getWidth("Go") + 4, rbtn.font:getHeight() + 4 }, "button auto-sizes to plain text")
  local richChk = tree.newNode("RichChk", richRoot)
  richChk.posY = 48
  local rchk = richChk:addComponent("suit.checkbox", { text = "[wave]Move[/wave]" })
  check.equal(rchk:rich().plain, "Move", "suit.checkbox parses marks")
  check.equal({ rchk:bounds() }, { 0, 0, rchk.font:getWidth("Move") + rchk.font:getHeight() + 4, rchk.font:getHeight() + 4 }, "checkbox auto-sizes to plain text")
  -- Multi-line label inside a fixed-width, zero-height shape grows vertically for wrapped lines.
  local wrapped = tree.newNode("Wrapped", richRoot)
  wrapped.posY = 72
  wrapped:addComponent("onlr.shape", { width = 44, height = 0 })
  local wlbl = wrapped:addComponent("suit.label", { text = "One two three four" })
  local _, _, ww, wh = wlbl:bounds()
  check.equal(ww, 44, "wrapped label keeps shape width")
  check.ok(wh > wlbl.font:getHeight() + 4, "wrapped label grows height for multiple lines")
  -- Render check: [color=#ff0000] on white theme fg draws red pixels (r > g + 0.3, r > b + 0.3).
  richRoot:addComponent("suit.theme", {
    normal = { bg = { 0, 0, 0, 1 }, fg = { 1, 1, 1, 1 } },
    hovered = { bg = { 0, 0, 0, 1 }, fg = { 1, 1, 1, 1 } },
    active = { bg = { 0, 0, 0, 1 }, fg = { 1, 1, 1, 1 } },
  })
  check.frames(2)
  local richShot
  love.graphics.captureScreenshot(function(data)
    richShot = data
  end)
  check.frames(2)
  local redPixels = 0
  for x = 10, 45 do
    for y = 120, 140 do
      local r, g, b = assert(richShot):getPixel(x, y)
      if r > 0.5 and g < 0.1 and b < 0.1 then
        redPixels = redPixels + 1
      end
    end
  end
  check.ok(redPixels > 0, "suit.label draws [color=#ff0000] text in red")
  -- updateEditor advances time for moving marks in the node view.
  local t0 = rchk._time or 0
  rchk:updateEditor(0.25)
  check.ok((rchk._time or 0) > t0, "updateEditor advances moving mark clock")
  richRoot:destroy()
  check.frames(1)

  -- suit.layout: column, row, gap, padding, align (stretch/start/center/end), justify, nesting, inactive collapse, focus & disable.
  local menu = tree.newNode("Menu")
  menu:setZ(10)
  menu.posX, menu.posY = 40, 20
  local menuShape = menu:addComponent("onlr.shape", { width = 140, height = 0 })
  local layout = menu:addComponent("suit.layout", { direction = "column", gap = 6, padding = { x = 10, y = 8 }, align = "stretch" })
  local a = tree.newNode("A", menu)
  a:addComponent("probe")
  a:addComponent("onlr.shape", { width = 40, height = 20 })
  local aBtn = a:addComponent("suit.button", { text = "A" })
  local b = tree.newNode("B", menu)
  b:addComponent("onlr.shape", { width = 50, height = 24, origin = { x = 25, y = 12 } })
  local bField = b:addComponent("suit.input", { text = "hi" })
  local subRow = tree.newNode("SubRow", menu)
  local rowLayout = subRow:addComponent("suit.layout", { direction = "row", gap = 4, align = "center" })
  local c1 = tree.newNode("C1", subRow)
  c1:addComponent("onlr.shape", { width = 50, height = 16 })
  c1:addComponent("suit.button", { text = "C1" })
  local c2 = tree.newNode("C2", subRow)
  c2:addComponent("probe")
  c2:addComponent("onlr.shape", { width = 66, height = 24 })
  c2:addComponent("suit.button", { text = "C2" })
  check.frames(2)
  -- Column stretched inner width is 140 - 20 = 120.
  check.equal({ a.posX, a.posY }, { 10, 8 }, "first child starts at padding")
  check.equal({ aBtn:bounds() }, { 0, 0, 120, 20 }, "stretch overrides child widget width to inner column width")
  -- Child B has origin (25, 12) so posX = 10 - (-25) = 35, posY = 8 + 20 + 6 - (-12) = 46.
  check.equal({ b.posX, b.posY }, { 35, 46 }, "child with centered shape origin lands cleanly in its slot")
  check.equal({ bField:bounds() }, { -25, -12, 120, 24 }, "input stretches to inner width too")
  -- SubRow sits at y = 8 + 20 + 6 + 24 + 6 = 64, and centers C1 (h=16) vertically against C2 (h=24).
  check.equal({ subRow.posX, subRow.posY }, { 10, 64 }, "nested row sits below previous items")
  check.equal({ c1.posX, c1.posY }, { 0, 4 }, "row aligns shorter item to center")
  check.equal({ c2.posX, c2.posY }, { 54, 0 }, "row places second item after first + gap")
  -- Clicking laid-out buttons works at their arranged screen positions (A stretched right side at 40+110=150, 20+18=38; C2 at 40+10+80=130, 20+64+12=96).
  click(150, 38)
  check.equal(a.components.probe.told, { "clicked" }, "stretched button takes clicks across its stretched width")
  click(130, 96)
  check.equal(c2.components.probe.told, { "clicked" }, "button inside nested row takes clicks where placed")
  -- grabFocus works on a suit.input inside suit.layout (layout measurement must not consume forcefocus).
  bField:grabFocus()
  check.frames(2)
  check.equal(bField:hasFocus(), true, "suit.input:grabFocus still works inside suit.layout")
  click(5, 5)
  -- Hiding a child collapses its space and gap.
  b:setActive(false)
  check.frames(2)
  check.equal(subRow.posY, 8 + 20 + 6, "inactive child collapses out of suit.layout")
  b:setActive(true)
  check.frames(2)
  -- Justify end inside an explicit container height pushes items to the bottom.
  menuShape.height = 160
  layout.justify = "end"
  layout.align = "end"
  check.frames(2)
  -- Now align = "end" restores A's natural shape width 40, pushed to right: 10 + (120 - 40) = 90.
  check.equal(a.posX, 90, "align end pushes narrower child to right edge")
  local totalH = 20 + 6 + 24 + 6 + 24
  check.equal(a.posY, 8 + (160 - 16 - totalH), "justify end pushes column content to bottom")
  -- Auto-width stretch (no container shape width) stretches siblings to the widest child, and shrinks back if that child shrinks.
  rowLayout.direction = "row"
  menuShape.width, menuShape.height = 0, 0
  layout.align, layout.justify = "stretch", "start"
  check.frames(2)
  -- SubRow is 50 + 4 + 66 = 120 wide, widest child -> A stretches to 120.
  check.equal(aBtn._layoutW, 120, "stretch without container width stretches to widest child")
  c2.components.onlr.shape.width = 20 -- SubRow shrinks to 50 + 4 + 20 = 74
  check.frames(2)
  check.equal(aBtn._layoutW, 74, "and shrinks again when the widest child shrinks")
  -- Disabling suit.layout clears stretch overrides so children return to their own shapes.
  layout:setEnabled(false)
  check.equal(aBtn._layoutW, nil, "disabling suit.layout clears stretch overrides")
  check.equal({ aBtn:bounds() }, {}, "disabled layout returns widget to its own shape bounds")
  -- Node view preview: loadEditor arranges children without running update.
  local previewMenu = tree.newNode("PreviewMenu")
  local pLayout = previewMenu:addComponent("suit.layout", { direction = "row", gap = 10, align = "start" })
  local p1 = tree.newNode("P1", previewMenu)
  p1:addComponent("onlr.shape", { width = 30, height = 20 })
  p1:addComponent("suit.button", { text = "1" })
  local p2 = tree.newNode("P2", previewMenu)
  p2:addComponent("onlr.shape", { width = 40, height = 20 })
  p2:addComponent("suit.button", { text = "2" })
  pLayout:loadEditor()
  check.equal({ p1.posX, p2.posX }, { 0, 40 }, "loadEditor arranges children for the node view")
  check.equal({ pLayout:bounds() }, { 0, 0, 80, 20 }, "layout bounds cover arranged children")
  menu:destroy()
  previewMenu:destroy()
  check.frames(1)
end)
