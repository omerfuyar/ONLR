-- Checks the suit package (DESIGN 11.13): a button tells its node when it is clicked; a checkbox, a slider and a text
-- field change their properties and tell their nodes; a widget draws at its node; a script's change of a property shows; a widget under a camera
-- takes the pointer in its own space, as one under an onlr.screen does; a suit.theme colours the widgets under it; of two
-- widgets under the pointer, the one drawn on top takes it; a widget is as large as its node's onlr.shape, or fits what it holds; the
-- node view draws a widget still; and the keys and a gamepad move between the widgets under a suit.focus.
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

-- A key as the player presses it, held until another: LÖVE tells its event, and says that it is down.
local down
love.keyboard.isDown = function(key)
  return key == down
end
local function press(key, hold)
  down = key
  love.event.push("keypressed", key, key, false)
  check.frames(2)
  down = hold and key or nil
end

-- A gamepad, as LÖVE gives one to its events.
local pad = { button = nil, leftx = 0, lefty = 0 }
function pad:isConnected()
  return true
end
function pad:isGamepadDown(button)
  return button == self.button
end
function pad:getGamepadAxis(axis)
  return self[axis]
end

-- suit.layout's Fit: the node's shape as large as what it holds; and what scrolls: cut at the edge, by the wheel, a drag and the keys.
local function lists()
  local tree = onlr.tree
  mouse.x, mouse.y = -100, -100
  local panel = tree.newNode("Panel")
  panel:setZ(20)
  panel.posX, panel.posY = 20, 10
  panel:addComponent("onlr.shape", { width = 90, height = 70 })
  panel:addComponent("onlr.paint", { color = { 0, 0, 1, 1 } })
  local shape = panel.components.onlr.shape --[[@as onlr.shape]]
  local layout = panel:addComponent("suit.layout", { fit = true, gap = 4, padding = { x = 10, y = 6 } })
  local function add(name, type, values, width, height)
    local node = tree.newNode(name, panel)
    node:addComponent("probe")
    node:addComponent("onlr.shape", { width = width or 40, height = height or 20 })
    return node, node:addComponent(type or "suit.button", values or { text = name })
  end
  local function size()
    return { shape.width, shape.height }
  end
  check.frames(2)
  check.equal(size(), { 90, 70 }, "an empty one keeps its own size")
  local a = add("A")
  check.frames(2)
  check.equal(size(), { 60, 32 }, "the shape is as large as what it holds, and its padding")
  local b = add("B", nil, nil, 50)
  check.frames(2)
  check.equal({ size(), a.components.suit.button._layoutW }, { { 70, 56 }, 50 }, "another makes it larger, and the narrow one is stretched")
  b:setActive(false)
  check.frames(2)
  check.equal(size(), { 60, 32 }, "without it, it shrinks")
  b:setActive(true)
  layout.fit = false
  check.frames(2)
  check.equal({ size(), { layout:getScroll() } }, { { 90, 70 }, { 0, 0 } }, "without Fit, its own size")
  layout.fit = true
  shape.width = 120
  check.frames(2)
  layout:setEnabled(false)
  check.equal(size(), { 120, 70 }, "a size that a script sets is its own")
  shape.width = 90
  layout:setEnabled(true)

  -- an anchor that stretches a side keeps it, and one in the middle keeps the panel there as it grows
  local anchor = panel:addComponent("onlr.anchor", { align = "stretch" })
  panel.posX = 15
  check.frames(2)
  local wide, high = onlr.getScreenSize()
  check.equal({ size(), a.components.suit.button._layoutW }, { { wide - 30, 56 }, wide - 50 }, "as wide as the screen, less the margins, and as high as it holds")
  anchor.align, anchor.valign, panel.posX, panel.posY = "center", "middle", 0, 0
  check.frames(2)
  check.equal({ panel:toWorld(0, 0) }, { (wide - 70) / 2, (high - 56) / 2 }, "in the middle")
  panel:removeComponent("onlr.anchor")
  panel.posX, panel.posY = 20, 10
  check.frames(2)

  -- text goes on to the next line at the largest width, which makes it higher
  local long = tree.newNode("Long", panel)
  local label = long:addComponent("suit.label", { text = "a text that is much too long for one line of it" })
  layout.largest = { x = 100, y = 0 }
  check.frames(2)
  check.equal({ shape.width, label._layoutW }, { 100, 80 }, "no wider than the largest")
  check.ok(shape.height > 56 + 4 + 2 * love.graphics.getFont():getHeight(), "the text has more lines")
  long:destroy()
  layout.largest = { x = 0, y = 0 }

  -- past the largest height, it is cut there, with a bar, and the wheel moves it
  local rows = {}
  for i = 1, 8 do
    rows[i] = add("R" .. i, nil, nil, 50)
  end
  check.frames(2)
  check.equal({ size(), { layout:getScroll() } }, { { 70, 12 + 10 * 20 + 9 * 4 }, { 0, 0 } }, "without a largest, as high as all")
  layout.largest = { x = 0, y = 100 }
  check.frames(2)
  local most = 10 * 20 + 9 * 4 - 88
  check.equal({ size(), { layout:getScroll() } }, { { 70, 100 }, { 0, most } }, "as high as the largest, and the rest scrolls")
  local function blue(x, y)
    local _, _, bl = rgb(x, y)
    return bl == 255
  end
  check.equal({ blue(22, 108), blue(22, 112), blue(40, 112) }, { true, false, false }, "cut at its edge")
  local br, bg = rgb(20 + 70 - 4, 10 + 6)
  check.ok(br > 60 and bg > 60, "a bar at its side")
  check.equal({ rgb(20 + 70 - 4, 10 + 90) }, { 0, 0, 255 }, "as long as what shows")
  local function wheel(x, y)
    love.event.push("wheelmoved", x, y)
    check.frames(60)
  end
  wheel(0, -1)
  check.equal({ layout:getScroll() }, { 0, most }, "the wheel elsewhere moves nothing")
  mouse.x, mouse.y = 50, 50
  check.frames(2)
  wheel(0, -1)
  check.equal({ layout:getScroll() }, { 48, most }, "a step of the wheel")
  check.equal(a.posY, 6 - 48, "moves what it holds")
  wheel(0, -20)
  check.equal({ layout:getScroll() }, { most, most }, "to its end")
  wheel(0, 20)
  check.equal({ layout:getScroll() }, { 0, most }, "and back")

  -- what is scrolled out of sight takes no click: R3 is at 10 + 6 + 4 * 24 = 112, under the panel's edge at 110
  click(50, 118)
  check.equal(rows[3].components.probe.told, {}, "a button past the edge is not there")
  click(50, 20)
  check.equal(a.components.probe.told, { "clicked" }, "one that shows is clicked")

  -- a drag moves it, clicks nothing, and goes on a little when it is let go
  local function drag(x1, y1, x2, y2, steps)
    mouse.x, mouse.y = x1, y1
    check.frames(2)
    mouse.down = true
    check.frames(2)
    for i = 1, steps do
      mouse.x, mouse.y = x1 + (x2 - x1) * i / steps, y1 + (y2 - y1) * i / steps
      check.frames(1)
    end
  end
  drag(50, 90, 50, 50, 20)
  local at = layout:getScroll()
  check.ok(at > 24 and at <= 40, "a drag goes with the pointer: " .. at)
  check.frames(30)
  mouse.down = false
  check.frames(60)
  check.ok(math.abs(layout:getScroll() - at) < 4, "one that rests before it ends stays there")
  check.equal({ a.components.probe.told, rows[1].components.probe.told, rows[2].components.probe.told }, { { "clicked" }, {}, {} }, "and clicks nothing")
  layout:setScroll(0)
  drag(50, 90, 50, 50, 5)
  at = layout:getScroll()
  mouse.down = false
  check.frames(90)
  check.ok(layout:getScroll() > at + 20, "one that is let go as it moves goes on")
  -- a tap, whose finger trembles, is a click
  layout:setScroll(0)
  drag(50, 20, 53, 23, 2)
  mouse.down = false
  check.frames(2)
  check.equal({ a.components.probe.told, { layout:getScroll() } }, { { "clicked", "clicked" }, { 0, most } }, "a small move is no drag")

  -- the bar: its mark is dragged, and a press beside it jumps there
  drag(86, 20, 86, 30, 10)
  at = layout:getScroll()
  check.ok(at > 20 and at < 30, "ten pixels of the bar are more of the list: " .. at)
  mouse.down = false
  check.frames(30)
  check.equal(layout:getScroll(), at, "where it is let go")
  click(86, 104)
  check.equal({ layout:getScroll() }, { most, most }, "a press at the bar's end")
  layout:setScroll(0)

  -- a slider keeps a drag along it, and gives back its value for a drag of the list
  local volume, slider = add("Loud", "suit.slider", { value = 0 })
  layout:scrollTo(volume)
  check.frames(90)
  check.equal({ layout:getScroll() }, { most + 24, most + 24 }, "scrollTo shows the node")
  local told = volume.components.probe.told
  drag(35, 94, 62, 95, 10)
  check.ok(slider.value > 0.5, "a drag along a slider moves it: " .. slider.value)
  mouse.x, mouse.y = 62, 60
  check.frames(2)
  check.ok(slider.value > 0.5 and slider.value < 0.9, "and only so far, also over another button: " .. slider.value)
  mouse.down = false
  check.frames(2)
  slider.value = 0
  drag(55, 94, 56, 114, 10)
  check.equal({ slider.value, told[#told], layout:getScroll() < most + 24 }, { 0, 0, true }, "a drag of the list leaves it as it was")
  mouse.down = false
  check.frames(60)
  volume:destroy()

  -- the keys go to a button out of sight, and the list to it
  layout:setScroll(0)
  mouse.x, mouse.y = -100, -100
  local focus = panel:addComponent("suit.focus", { wrap = false })
  check.frames(2)
  check.equal({ focus:getFocused().name, (layout:getScroll()) }, { "A", 0 }, "the first is chosen")
  for _ = 1, 5 do
    press("down")
  end
  check.frames(60)
  check.equal({ focus:getFocused().name, (layout:getScroll()) }, { "R4", 6 * 20 + 5 * 4 - 88 }, "down to one that was out of sight")
  for _ = 1, 5 do
    press("up")
  end
  check.frames(60)
  check.equal({ focus:getFocused().name, (layout:getScroll()) }, { "A", 0 }, "and back to the top")
  -- one in a group of the list that is longer than what shows
  local group = tree.newNode("Group", panel)
  group:addComponent("suit.layout", { gap = 4 })
  local last
  for i = 1, 8 do
    last = tree.newNode("G" .. i, group)
    last:addComponent("onlr.shape", { width = 50, height = 20 })
    last:addComponent("suit.button", { text = "G" .. i })
  end
  check.frames(2)
  focus:setFocused(group:getChildren()[4])
  check.frames(90)
  check.equal((layout:getScroll()), 10 * 24 + 3 * 24 + 20 - 88, "a button of a group")
  panel:removeComponent("suit.focus")
  check.frames(2)
  group:destroy()
  check.frames(2)
  check.equal({ layout:getScroll() }, { most, most }, "it does not stay past its end")

  -- a shape of a fixed size: Scroll
  layout.fit, layout.scroll = false, true
  check.frames(2)
  check.equal({ size(), { layout:getScroll() } }, { { 90, 70 }, { most, 10 * 24 - 4 - 58 } }, "its own size, and it scrolls")
  layout.scroll = false
  check.frames(2)
  check.equal({ { layout:getScroll() }, a.posY }, { { 0, 0 }, 6 }, "without Scroll, all shows, past its edge")

  -- each asks how large the one in it is by itself once in a frame: 20 of them, asked twice by each, would be a million
  local chain = tree.newNode("Chain")
  local inner = chain
  for _ = 1, 20 do
    inner:addComponent("suit.layout", { padding = { x = 1, y = 1 } })
    inner = tree.newNode("In", inner)
  end
  inner:addComponent("onlr.shape", { width = 30, height = 10 })
  inner:addComponent("suit.button", { text = "" })
  check.frames(2)
  check.equal({ chain.components.suit.layout:bounds() }, { 0, 0, 70, 50 }, "layouts deep in each other")
  chain:destroy()

  -- a row goes by the wheel, and one in a column takes it only while it has more that way
  layout.scroll = true
  local row = tree.newNode("Row", panel)
  panel.components.onlr.shape.height = 100
  row:setParent(panel, 1)
  row:addComponent("onlr.shape", { width = 70, height = 20 })
  local across = row:addComponent("suit.layout", { direction = "row", gap = 4, scroll = true })
  for i = 1, 3 do
    local node = tree.newNode("C" .. i, row)
    node:addComponent("onlr.shape", { width = 40, height = 20 })
    node:addComponent("suit.button", { text = "C" .. i })
  end
  check.frames(2)
  check.equal({ across:getScroll() }, { 0, 3 * 44 - 4 - 70 }, "a row in a column")
  mouse.x, mouse.y = 50, 25
  check.frames(2)
  wheel(1, 0)
  check.equal({ (across:getScroll()), (layout:getScroll()) }, { 48, 0 }, "a sideways wheel moves the row")
  wheel(0, -1)
  check.equal({ (across:getScroll()), (layout:getScroll()) }, { 48, 48 }, "and the other one the column")

  -- an error names a wrong node
  local ok, err = pcall(layout.scrollTo, layout, panel)
  check.ok(not ok and tostring(err):find("scrollTo takes a node that is under it", 1, true), "scrollTo says what it takes")
  panel:destroy()
  mouse.x, mouse.y = -100, -100
  check.frames(2)
end

-- A menu of each widget, one under the other, that the keys go through (suit.focus).
local function keys()
  local tree = onlr.tree
  mouse.x, mouse.y = -100, -100
  local menu = tree.newNode("Pause")
  menu:setZ(20)
  menu.posX, menu.posY = 20, 5
  menu:addComponent("probe")
  local function add(name, type, values, y, x)
    local node = tree.newNode(name, menu)
    node.posX, node.posY = x or 0, y
    node:addComponent("probe")
    node:addComponent("onlr.shape", { width = 60, height = 16 })
    return node, node:addComponent(type, values)
  end
  add("Title", "suit.label", { text = "Paused" }, 0)
  local resume, resumeButton = add("Resume", "suit.button", { text = "Resume" }, 20)
  local volume, slider = add("Loud", "suit.slider", { value = 0.5, step = 0.25 }, 40)
  local sound, box = add("Noise", "suit.checkbox", { text = "Noise" }, 60)
  local name, field = add("Who", "suit.input", { text = "ab" }, 80)
  local quit, quitButton = add("Leave", "suit.button", { text = "Leave" }, 100)
  local close = add("Close", "suit.button", { text = "x" }, 20, 80)
  local focus = menu:addComponent("suit.focus")
  local told = menu.components.probe.told
  check.frames(2)

  -- What is chosen shows as under the pointer: the first that can be clicked, past the label.
  check.equal({ focus:getFocused().name, resumeButton:getState(), quitButton:getState() }, { "Resume", "hovered", "normal" }, "the first button is chosen")
  check.equal({ rgb(24, 38) }, { 48, 153, 186 }, "and looks so")

  -- The arrows go to the nearest in their direction, and along a slider, which they move.
  press("down")
  check.equal({ told, slider:getState(), resumeButton:getState() }, { { "Loud" }, "hovered", "normal" }, "down goes to the slider")
  press("right")
  press("right")
  press("right")
  check.equal({ slider.value, volume.components.probe.told }, { 1, { 0.75, 1 } }, "right moves it by its step, to its end")
  press("return")
  check.equal(slider.value, 1, "Enter does nothing to it")
  press("up")
  press("right")
  press("left")
  press("down")
  check.equal(told, { "Loud", "Resume", "Close", "Resume", "Loud" }, "sideways to the button beside, and back")

  -- Enter and Space click: they check a box, and let the keyboard type into a field, whose keys they are from then on.
  press("down")
  press("space")
  check.equal({ box.checked, sound.components.probe.told }, { true, { true } }, "Space checks the box")
  press("down")
  check.equal({ focus:getFocused().name, field:hasFocus() }, { "Who", false }, "a field that is chosen has no keyboard yet")
  press("return")
  check.equal({ field:hasFocus(), name.components.probe.told }, { true, {} }, "Enter gives it the keyboard, and submits nothing")
  press("left")
  love.event.push("textinput", "x")
  check.frames(2)
  press("space")
  check.equal({ field.text, focus:getFocused().name, box.checked }, { "axb", "Who", true }, "the arrows go along its text")
  press("return")
  check.equal(name.components.probe.told, { "axb", "submitted axb" }, "and Enter submits it")
  press("down")
  check.equal({ focus:getFocused().name, field:hasFocus() }, { "Leave", false }, "down leaves it, without the keyboard")
  press("return")
  check.equal(quit.components.probe.told, { "clicked" }, "Enter clicks a button once")

  -- From the last to the first, and back, but not by a key that is held, which goes on by itself.
  press("down")
  check.equal(focus:getFocused().name, "Resume", "round from the last to the first")
  press("up", true)
  check.equal(focus:getFocused().name, "Leave", "and back")
  check.frames(40)
  check.ok(focus:getFocused().name ~= "Leave", "a held key goes on")
  check.frames(60)
  check.equal(focus:getFocused().name, "Resume", "and stops at the end")
  down = nil
  focus.wrap = false
  press("up")
  check.equal(focus:getFocused().name, "Resume", "without Wrap, the first is the end")

  -- The pointer takes over when it moves, and the keys when one comes, which at first only shows what is chosen.
  love.event.push("mousemoved", 1, 1, 1, 1, false)
  check.frames(2)
  check.equal(resumeButton:getState(), "hovered", "a mouse that trembles does not take over")
  love.event.push("mousemoved", 9, 9, 8, 8, false)
  check.frames(2)
  check.equal(resumeButton:getState(), "normal", "one that moves does")
  press("down")
  check.equal({ focus:getFocused().name, resumeButton:getState() }, { "Resume", "hovered" }, "a first key shows what is chosen")
  mouse.x, mouse.y = 30, 72
  love.event.push("mousemoved", 30, 72, 20, 60, false)
  check.frames(3)
  check.equal({ box:getState(), resumeButton:getState() }, { "hovered", "normal" }, "the pointer over the box")
  press("down")
  check.equal({ focus:getFocused().name, box:getState() }, { "Who", "normal" }, "from which a key goes on, and the pointer rests")
  click(30, 72)
  check.equal(box.checked, true, "a click without the mouse's event waits")
  love.event.push("mousepressed", 30, 72, 1, false, 1)
  check.frames(1)
  click(30, 72)
  check.equal(box.checked, false, "a press takes over too")
  mouse.x, mouse.y = -100, -100
  check.frames(2)

  -- A gamepad: its D-pad and its stick move, and A clicks.
  focus:setFocused(resume)
  local function padEvent(event, what)
    onlr.loop.event(event, pad, what)
    check.frames(2)
  end
  padEvent("gamepadpressed", "a")
  check.equal(resume.components.probe.told, {}, "a first button shows what is chosen")
  padEvent("gamepadpressed", "a")
  check.equal(resume.components.probe.told, { "clicked" }, "A clicks")
  padEvent("gamepadpressed", "dpright")
  check.equal(focus:getFocused(), close, "the D-pad")
  pad.leftx, pad.lefty = -0.9, 0.2
  padEvent("gamepadaxis", "leftx")
  check.equal(focus:getFocused(), resume, "the stick")
  pad.leftx = -0.5
  padEvent("gamepadaxis", "leftx")
  pad.leftx, pad.lefty = 0.1, 1
  padEvent("gamepadaxis", "lefty")
  check.equal(focus:getFocused(), volume, "another way")
  check.frames(40)
  check.ok(focus:getFocused() ~= volume, "held, it goes on")
  pad.leftx, pad.lefty = 0, 0
  padEvent("gamepadaxis", "lefty")

  -- A dialog with a suit.focus of its own, under the menu, has the keys while it is there, and its buttons are its own.
  focus.wrap = true
  focus:setFocused(quit)
  local dialog = tree.newNode("Sure", menu)
  dialog.posX, dialog.posY = 0, 120
  local yes = tree.newNode("Yes", dialog)
  yes:addComponent("onlr.shape", { width = 30, height = 10 })
  yes:addComponent("suit.button", { text = "Yes" })
  local no = tree.newNode("No", dialog)
  no.posX = 40
  no:addComponent("probe")
  no:addComponent("onlr.shape", { width = 30, height = 10 })
  no:addComponent("suit.button", { text = "No" })
  local ask = dialog:addComponent("suit.focus", { first = no })
  check.frames(2)
  check.equal({ ask:getFocused(), quitButton:getState() }, { no, "normal" }, "a dialog takes the keys, and starts where First says")
  press("return")
  check.equal(no.components.probe.told, { "clicked" }, "Enter clicks there")
  press("left")
  check.equal({ ask:getFocused(), focus:getFocused() }, { yes, quit }, "and the arrows move there")
  press("up")
  check.equal(ask:getFocused(), yes, "not out of it")
  dialog:setActive(false)
  check.frames(2)
  check.equal(quitButton:getState(), "hovered", "closed, it gives them back")
  press("down")
  check.equal(focus:getFocused(), resume, "and its buttons are no part of the menu")

  -- What a script does, and what it cannot.
  focus:move("down")
  check.frames(1)
  check.equal(focus:getFocused(), volume, "move goes as an arrow does")
  focus:setFocused(quit)
  focus:press()
  check.frames(2)
  check.equal(#quit.components.probe.told, 2, "press clicks as Enter does")
  local wrong = "Down" ---@type any
  check.fails(function() focus:move(wrong) end, 'suit.focus:move takes "left", "right", "up" or "down", not Down', "a direction that is none")
  check.fails(function() focus:setFocused(menu) end, "suit.focus on Pause: Pause has no widget under it that can be chosen", "a node without a button")
  quit:destroy()
  check.frames(2)
  check.equal(focus:getFocused(), resume, "a button that goes leaves the first one")

  -- A paused menu takes no keys, and one that is turned off none.
  menu:setPaused(true)
  check.frames(2)
  press("down")
  check.equal({ focus:getFocused(), resumeButton:isHovered() }, { resume, true }, "a paused menu stays as it was")
  menu:setPaused(false)
  focus:setEnabled(false)
  check.frames(2)
  check.equal(resumeButton:getState(), "normal", "nothing is chosen without it")
  menu:destroy()
  check.frames(1)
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
  local after = name:toWorld(0, 0) + 3 + (input.font or love.graphics.getFont()):getWidth("zed")
  for _, x in ipairs({ after - 1, after, after + 1 }) do
    check.equal({ rgb(x, 105) }, { 63, 63, 63 }, "no line stands after its text, as a cursor would")
  end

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

  -- A theme's picture stands in place of the box, its corners as large as they are: red ones, and a blue middle. A state without one has
  -- the picture of the state before it.
  local function picture(r, g, b)
    local data = love.image.newImageData(6, 6)
    data:mapPixel(function(x, y)
      if (x < 2 or x > 3) and (y < 2 or y > 3) then
        return 1, 0, 0, 1
      end
      return r, g, b, 1
    end)
    local image = love.graphics.newImage(data)
    image:setFilter("nearest", "nearest")
    return image
  end
  local framed = tree.newNode("Framed")
  framed.posX, framed.posY = 120, 40
  framed:addComponent("onlr.shape", { width = 30, height = 16 })
  framed:addComponent("suit.button", { text = "" })
  local look = framed:addComponent("suit.theme", { edge = 2, normal = { image = picture(0, 0, 1) }, hovered = { bg = { 1, 1, 1, 1 } } })
  check.frames(2)
  check.equal({ { rgb(121, 41) }, { rgb(148, 55) }, { rgb(135, 48) } }, { { 255, 0, 0 }, { 255, 0, 0 }, { 0, 0, 255 } }, "a theme's picture behind a button")
  check.equal({ { rgb(122, 42) }, { rgb(147, 53) } }, { { 0, 0, 255 }, { 0, 0, 255 } }, "whose corners keep their size")
  framed.sclX, framed.sclY = 2, 2
  check.equal({ { rgb(123, 43) }, { rgb(124, 44) } }, { { 255, 0, 0 }, { 0, 0, 255 } }, "and grow with a scaled node")
  framed.sclX, framed.sclY = 1, 1
  mouse.x, mouse.y = 130, 50
  check.frames(2)
  check.equal({ rgb(135, 48) }, { 0, 0, 255 }, "a state without a picture keeps the normal one")
  look.hovered.image = picture(0, 1, 0)
  check.equal({ rgb(135, 48) }, { 0, 255, 0 }, "and one with a picture of its own shows it")
  mouse.x, mouse.y = -100, -100
  framed:destroy()
  check.frames(1)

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
  -- drawEditor says when it moved one, so the node view shows its outline where it is (DESIGN 6.5)
  check.equal(pLayout:drawEditor(), false, "nothing moved")
  p1.components.onlr.shape.width = 50
  check.equal({ pLayout:drawEditor(), p2.posX }, { true, 60 }, "a wider child moves the next")
  check.equal(pLayout:drawEditor(), false, "once")
  -- a child that a component moves for the node view now, as a chosen flux.tweens does, is left where it is
  local mover = p2:addComponent("probe") ---@type table
  mover.movesNode = function()
    return true
  end
  p2.posX = 70
  check.equal({ pLayout:drawEditor(), p2.posX }, { false, 70 }, "a movement that the node view shows")
  mover.movesNode = nil
  check.equal({ pLayout:drawEditor(), p2.posX }, { true, 60 }, "and back in its place")
  -- a child that is no widget, such as a picture or a text, takes what it shows
  local plainNode = tree.newNode("Plain", previewMenu)
  plainNode:addComponent("onlr.shape", { width = 16, height = 8, origin = { x = 8, y = 4 } })
  check.equal({ pLayout:drawEditor(), plainNode.posX, plainNode.posY }, { true, 118, 4 }, "a node with no widget")
  plainNode:destroy()
  -- a layout in another is arranged by the one above it, in the same frame, and says what it moved
  local inner = tree.newNode("Inner", previewMenu)
  local iLayout = inner:addComponent("suit.layout", { direction = "column", gap = 2 })
  local i1, i2 = tree.newNode("I1", inner), tree.newNode("I2", inner)
  i1:addComponent("onlr.shape", { width = 20, height = 8 })
  i2:addComponent("onlr.shape", { width = 10, height = 8 })
  check.equal({ pLayout:drawEditor(), inner.posX, i2.posY }, { true, 110, 10 }, "both in one pass")
  i1.components.onlr.shape.height = 9
  check.equal({ iLayout:drawEditor(), i2.posY }, { false, 10 }, "the inner one waits for the one above it")
  check.equal({ pLayout:drawEditor(), i2.posY }, { true, 11 }, "which says that the inner one moved a node")
  menu:destroy()
  previewMenu:destroy()
  check.frames(1)

  -- each part that the package gives (DESIGN 13.16) is a node file, which the game takes, with a name, a size and an anchor
  for _, part in ipairs(onlr.readData("packages/suit/manifest.lua").parts) do
    local node = tree.spawn("packages/suit/parts/" .. part.file)
    check.frames(2)
    local shape = assert(node.components.onlr.shape)
    check.equal({ node.name, shape.width > 0 and shape.height > 0, node.components.onlr.anchor.align }, { part.name, true, "center" }, "the part " .. part.name)
    check.ok(rawget(node.components, "suit"), part.name .. " is of suit's components")
    node:destroy()
  end
  check.frames(1)

  -- a theme's own function, as SUIT's users write one, draws every widget, those with marks in their texts too
  local theme, drew = require("suit").theme, nil
  local plain = theme.Button
  ---@diagnostic disable-next-line: duplicate-set-field
  theme.Button = function(text, opt, _, _, w, h)
    drew = { text, opt.state, w > 0, h > 0 }
  end
  check.frames(2)
  check.equal(drew ~= nil and { drew[2], drew[3], drew[4] }, { "normal", true, true }, "a script's own look of a button")
  theme.Button = plain
  plain("Own", { id = "Own", font = love.graphics.getFont(), state = "normal" }, 0, 0, 20, 20)

  lists()
  keys()
end)
