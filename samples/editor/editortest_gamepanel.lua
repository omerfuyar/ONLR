-- The editor's test of the Game panel (DESIGN 12.10, 13.18, 16): Play shows the game in it, as large as the panel, with the panel's keys, text,
-- pointer and wheel; a divider's drag resizes the game; a game that gives its window a size, locks the pointer, changes its shape or fails; a screen
-- of the Game bar's list; and Stop, which brings the node view back. Runs beside editortest.lua on a copy of the sample of its own.
local help = dofile("editorhelp.lua")
local read, check, panelOf, waitUntil = help.read, help.check, help.panelOf, help.waitUntil

-- writes every event of LÖVE's that it gets into a file, and does as some keys say
help.write("components/echo.lua", [[
local Echo = {}

local function say(...)
  local parts = {}
  for i = 1, select("#", ...) do
    local value = select(i, ...)
    parts[i] = type(value) == "number" and ("%g"):format(value) or tostring(value)
  end
  local file = assert(io.open("echo.txt", "ab"))
  file:write(table.concat(parts, " "), "\n")
  file:close()
end

local DO = {
  h = function() love.mouse.setCursor(love.mouse.getSystemCursor("hand")) end,
  n = function() love.mouse.setVisible(false) end,
  i = function()
    local image = love.image.newImageData(16, 16)
    image:mapPixel(function() return 0, 0, 1, 1 end)
    love.mouse.setCursor(love.mouse.newCursor(image, 0, 0))
  end,
  l = function() love.mouse.setVisible(true) love.mouse.setRelativeMode(true) end,
  u = function() love.mouse.setRelativeMode(false) end,
  m = function() love.window.setMode(300, 200) say("mode", love.graphics.getDimensions()) end,
  f = function() love.window.setFullscreen(true) say("fullscreen", love.window.getFullscreen()) end,
  w = function() say("down", love.keyboard.isDown("w"), love.keyboard.isScancodeDown("w"), love.keyboard.isDown("a")) end,
  p = function() say("place", love.mouse.getPosition()) say("focused", love.window.hasFocus(), love.window.hasMouseFocus()) end,
  x = function() error("The echo fails.") end,
}

function Echo:load()
  say("load", love.graphics.getDimensions())
  self.kept = love.graphics.newCanvas(8, 8)
  self.kept:renderTo(function() love.graphics.clear(0, 1, 0) end)
end

function Echo:draw()
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(self.kept, 0, 0)
  love.graphics.setColor(1, 0, 0)
  love.graphics.rectangle("fill", love.graphics.getWidth() - 20, love.graphics.getHeight() - 20, 20, 20)
end

function Echo:keypressed(key, scancode, again)
  say("press", key, scancode, again)
  if DO[key] then DO[key]() end
end
function Echo:keyreleased(key, scancode) say("release", key, scancode) end
function Echo:textinput(text) say("text", text) end
function Echo:mousemoved(x, y, dx, dy) say("move", x, y, dx, dy) end
function Echo:mousepressed(x, y, button, _, clicks) say("mouse", x, y, button, clicks, love.mouse.isDown(button)) end
function Echo:mousereleased(x, y, button) say("free", x, y, button, love.mouse.isDown(button)) end
function Echo:touchpressed(_, x, y) say("touch", x, y) end
function Echo:wheelmoved(x, y) say("wheel", x, y) end
function Echo:resize(w, h) say("resize", w, h) end

return Echo
]])
help.write("nodes/start.lua", (help.read("nodes/start.lua"):gsub("    marker = {},\n", "    echo = {},\n", 1)))

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    local game = panelOf(test, "onlr.game")
    local id, view
    for _, panel in ipairs(test.panels()) do
      if panel.workspace == 1 then
        id = panel.type == "onlr.gameview" and panel.id or id
        view = panel.type == "onlr.view" and panel.id or view
      end
    end
    local function state()
      return test.panel(id).test
    end
    -- waits for a line that the game wrote since the last one that the test waited for
    local after = 1
    local function said(line, what)
      local found
      check(waitUntil(test, function()
        local text = read("echo.txt")
        found = select(2, text:find("\n" .. line .. "\n", math.max(1, after - 1), true))
        return found
      end, 10), ("%s: no line %q in\n%s"):format(what, line, read("echo.txt"):sub(after)))
      after = found or after
    end
    local function shows(what)
      -- the first picture is there before the panel has drawn it, and so has its place
      check(waitUntil(test, function()
        return state().width > 0 and state().at
      end, 30), what .. ": " .. tostring(state().note))
    end
    check(waitUntil(test, function() return test.call("onlr.previewReady") end, 60), "the preview runs")
    os.remove("echo.txt")
    help.write("echo.txt", "\n")

    -- Play brings the tab in front of the node view, and the game's window is as large as the panel
    local before = test.rect(view)
    test.key("F5")
    shows("the game shows in its panel")
    local rect = test.rect(id)
    test.match({ rect.x, rect.y, rect.width, rect.height }, { before.x, before.y, before.width, before.height }, "where the node view was")
    local width, height = math.floor(rect.width), math.floor(rect.height)
    said(("load %d %d"):format(width, height), "the game starts at the panel's size")
    test.match({ state().width, state().height, state().at.scale, state().focus }, { width, height, 1, true }, "its picture")
    local function colour(x, y)
      return test.pixel(rect.x + x, rect.y + y)
    end
    test.match({ colour(3, 3), colour(width - 10, height - 10) }, { "#00FF00", "#FF0000" }, "its colours, at its corners")

    -- keys: a plain one runs nothing of the editor's, and a held one is down for the game until it is let go
    test.keyEvent("W", true, 0)
    said("press w w false", "W")
    said("down true true false", "W is down in its own event")
    test.keyEvent("W", false, 0)
    said("release w w", "W let go")
    test.key("Delete")
    said("press delete delete false", "Delete")
    test.key("Left Shift")
    said("press lshift lshift false", "a modifier")
    test.key("Keypad 1")
    said("press kp1 kp1 false", "the keypad")
    test.text("é")
    said("text é", "typed text")
    -- the keys lie where they do on the keyboard, whatever they type
    test.layout({ W = "z", Z = "w" })
    test.key("Z")
    said("press z w false", "the key that types Z on a French keyboard")
    test.layout()

    -- the pointer, with LÖVE's numbers of its buttons
    test.move(rect.x + 90, rect.y + 50)
    test.move(rect.x + 100, rect.y + 60)
    said("move 100 60 10 10", "a move")
    test.press(rect.x + 100, rect.y + 60, 3)
    said("mouse 100 60 2 1 true", "a press of the right button")
    test.release(rect.x + 100, rect.y + 60, 3)
    said("free 100 60 2 false", "its release")
    test.wheel(rect.x + 100, rect.y + 60, 2)
    said("wheel 0 2", "the wheel")
    test.key("P")
    said("place 100 60", "where the pointer is")
    said("focused true true", "the panel's focus is the window's")
    test.key("H")
    check(waitUntil(test, function() return state().cursor == "pointer" end, 5), "the game's hand")
    test.key("I")
    check(waitUntil(test, function()
      return state().cursor == "none" and colour(104, 64) == "#0000FF" and colour(120, 64) ~= "#0000FF"
    end, 5), "an image for a pointer is drawn into the game's picture")
    test.key("H")
    check(waitUntil(test, function() return state().cursor == "pointer" and colour(104, 64) ~= "#0000FF" end, 5), "the hand again")
    test.key("N")
    check(waitUntil(test, function() return state().cursor == "none" end, 5), "a hidden pointer")

    -- the relative mode locks the pointer to the panel: it stays, and the game hears how far the mouse goes, past the panel too
    test.key("L")
    check(waitUntil(test, function() return state().locked end, 5), "the pointer is locked")
    test.move(rect.x - 200, rect.y + 60)
    said("move 100 60 -300 0", "a move past the panel's edge")
    test.key("U")
    check(waitUntil(test, function() return not state().locked end, 5), "the pointer is free")

    -- a divider's drag resizes the game, which keeps what it drew
    test.drag(rect.x + 400, rect.y + rect.height + 3, rect.x + 400, rect.y + rect.height + 103)
    test.wait(0.3)
    rect = test.rect(id)
    width, height = math.floor(rect.width), math.floor(rect.height)
    check(height > before.height + 50, "the panel is larger")
    said(("resize %d %d"):format(width, height), "the game's window is as large")
    check(waitUntil(test, function()
      return state().height == height and colour(3, 3) == "#00FF00" and colour(width - 10, height - 10) == "#FF0000"
    end, 5), "and its canvas keeps its picture")

    -- a size that the game gives its window shows whole, in the middle, and fullscreen is the panel
    test.click(rect.x + 50, rect.y + 50)
    test.key("M")
    said("mode 300 200", "the game's own size")
    check(waitUntil(test, function() return state().width == 300 end, 5), "its picture")
    test.match({ state().at.x, state().at.y, state().at.scale }, { math.floor((width - 300) / 2), math.floor((height - 200) / 2), 1 }, "in the middle")
    test.move(rect.x + state().at.x + 10, rect.y + state().at.y + 10)
    test.key("P")
    said("place 10 10", "the pointer in the game's own pixels")
    test.key("F")
    said("fullscreen true desktop", "fullscreen")
    check(waitUntil(test, function() return state().width == width end, 5), "is the whole panel")

    -- the editor's functions: Ctrl+S saves, and Pause and Stop work by their keys, which the game does not get
    test.key("F7")
    check(waitUntil(test, function() return test.panel(game).test.note == "Paused" end, 5), "F7 pauses")
    test.key("F7")
    -- a game that fails shows LÖVE's screen of errors there
    test.key("X")
    check(waitUntil(test, function() return test.panel(game).test.note == "Stopped at an error" end, 10), "the game stopped at its error")
    check(waitUntil(test, function() return colour(width - 10, height - 10) ~= "#FF0000" end, 5), "LÖVE's screen of the error")
    test.key("Shift+F5")
    check(waitUntil(test, function() return pcall(test.rect, view) and test.panel(game).test.note == "" end, 10), "Stop brings the node view back")
    check(not read("echo.txt"):find("f7", 1, true), "the game got no F7")

    -- a screen of the list keeps its size, and shows whole
    local bar, size = test.rect(game), test.panel(game).test.playSize
    test.click(bar.x + size.x + size.width / 2, bar.y + size.y + size.height / 2)
    test.wait(0.2)
    test.choose("768×1024 tablet")
    local touch = test.panel(game).test.playTouch
    test.click(bar.x + touch.x + touch.width / 2, bar.y + touch.y + touch.height / 2)
    test.key("F5")
    shows("the game on a tablet's screen")
    said("load 768 1024", "its window")
    check(state().at.scale < 1 and math.abs(state().at.scale - height / 1024) < 0.01, "shown smaller, whole")
    -- with Touch, the mouse is a finger there too, at the game's own pixels
    test.click(rect.x + state().at.x + 100 * state().at.scale, rect.y + state().at.y + 200 * state().at.scale)
    check(waitUntil(test, function()
      local x, y = read("echo.txt"):match("\ntouch (%S+) (%S+)\n")
      return x and math.abs(x - 100) < 1 and math.abs(y - 200) < 1
    end, 5), "a finger")
    test.key("Shift+F5")
    check(waitUntil(test, function() return test.panel(game).test.note == "" end, 10), "the game stopped")

    -- Window on the Game bar gives it a window of its own, and the node view stays in front
    local button = test.panel(game).test.playWindow
    test.click(bar.x + button.x + button.width / 2, bar.y + button.y + button.height / 2)
    check(waitUntil(test, function() return read(".onlr/editor.lua"):find("playWindow = true", 1, true) end, 5), "the project's editor settings keep it")
    test.key("F5")
    said("load 768 1024", "the game in a window of its own")
    check(pcall(test.rect, view), "the node view stays")
    test.call("onlr.showGamePanel")
    test.wait(0.2)
    check(state().note:find("window of its own", 1, true), "the Game panel says where it plays: " .. tostring(state().note))
    test.match(test.errors(), {}, "no plugin failed")
  end,
}
