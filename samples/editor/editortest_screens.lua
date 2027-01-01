-- The editor's test of the screens that a game is tried on (DESIGN 12.1, 12.3, 13.16, 14.3, 16): the Screens panel shows a node file on each of
-- them, a click on one makes it the screen of the node view and of Play, and Turn puts it on its side. On a phone, an anchored node stands clear
-- of what the phone hides, in the pictures, in the node view and in the game.

local help = dofile("editorhelp.lua")
local check, panelOf, waitUntil = help.check, help.panelOf, help.waitUntil
help.playInWindow()

local FILE = "nodes/hud.lua"

-- tells the test what the game's phone hides, by LÖVE and by what its window shows at the end of a frame
help.write("components/corner.lua", [[
local onlr = require("onlr")
local Corner = {}

local function write(path, ...)
  local file = assert(io.open(path, "w"))
  file:write(table.concat({ ... }, " "))
  file:close()
end

function Corner:start()
  write("safe.txt", onlr.getSafeArea())
  love.graphics.captureScreenshot(function(shot)
    local colors = {}
    for i, place in ipairs({ { 195, 16 }, { 1, 1 }, { 195, 200 } }) do
      colors[i] = ("%.0f,%.0f,%.0f"):format(shot:getPixel(place[1], place[2]))
    end
    write("shot.txt", unpack(colors))
  end)
end

return Corner
]])
local HUD = [[
return {
  format = 1,
  id = "hud000",
  name = "Hud",
  children = {
    {
      id = "b4ck00",
      name = "Back",
      components = {
        corner = {},
        onlr = {
          anchor = { align = "stretch", valign = "stretch", safeArea = false },
          paint = { color = { 0, 1, 0, 1 } },
          shape = { width = 10, height = 10 },
        },
      },
    },
    {
      id = "sc0re0",
      name = "Score",
      posX = -10,
      posY = 10,
      components = { onlr = { anchor = { align = "right" }, paint = { color = { 1, 0, 0, 1 } }, shape = { width = 100, height = 60 } } },
    },
  },
}
]]
help.write(FILE, HUD)

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    test.call("onlr.openFile", FILE)
    local viewId
    check(waitUntil(test, function()
      for _, panel in ipairs(test.panels()) do
        if panel.type == "onlr.view" and (test.panel(panel.id).test or {}).file == FILE then
          viewId = panel.id
          return test.panel(viewId).test.drawn
        end
      end
      return false
    end, 20), "a view shows " .. FILE)
    help.waitTypes(test, { "corner", "onlr.anchor", "onlr.shape", "onlr.paint" })
    test.call("onlr.showScreens")

    local function state()
      return test.panel(panelOf(test, "onlr.screens")).test
    end
    -- the colour of a picture of the panel at a place of its window, whose size is given
    local function pixel(key, width, height, x, y)
      local box, r = test.rect(panelOf(test, "onlr.screens")), state().rects["picture:" .. key]
      local color = test.pixel(box.x + r.x + x / width * r.width, box.y + r.y + y / height * r.height)
      local red, green, blue = color:match("^#(%x%x)(%x%x)(%x%x)")
      red, green, blue = tonumber(red, 16), tonumber(green, 16), tonumber(blue, 16)
      return red > 180 and green < 90 and blue < 90 and "red" or green > 180 and red < 90 and blue < 90 and "green"
        or blue > 180 and red < 90 and green < 90 and "blue" or red + green + blue < 60 and "black" or color
    end
    local function shows(key, width, height, x, y, wanted, what)
      check(waitUntil(test, function() return pixel(key, width, height, x, y) == wanted end, 10),
        ("%s: %s shows %s at %d, %d, not %s"):format(what, key, pixel(key, width, height, x, y), x, y, wanted))
    end
    local function screens()
      local out = {}
      for i, screen in ipairs(state().screens) do
        out[i] = ("%s %dx%d"):format(screen.key, screen.width, screen.height)
      end
      return table.concat(out, ", ")
    end
    local function click(key)
      test.click(help.placeIn(test, "onlr.screens", "picture:" .. key))
      test.wait(0.2)
    end
    local function setting(name)
      return help.read(".onlr/editor.lua"):match("\n%s*" .. name .. " = ([^\n,]+)")
    end

    -- every screen of the Game bar's list, the manifest's window first
    check(waitUntil(test, function()
      for _, screen in ipairs(state().screens) do
        if not state().drawn[screen.key] then
          return false
        end
      end
      return #state().screens > 0
    end, 20), "the panel shows a picture of each screen")
    test.match(screens(), "manifest 320x240, 1920x1080 1920x1080, 1280x720 1280x720, 360x800 360x800, 390x844 390x844, 800x360 800x360, 768x1024 768x1024",
      "the screens")
    shows("manifest", 320, 240, 260, 40, "red", "the score is at the right")
    shows("1280x720", 1280, 720, 1220, 40, "red", "the score is at the right of a wider screen")
    shows("1280x720", 1280, 720, 260, 40, "green", "and no more where it was")
    -- a phone with a notch of 33 in a part of 47 that it hides
    shows("390x844", 390, 844, 330, 87, "red", "under the part that the phone hides")
    shows("390x844", 390, 844, 195, 14, "black", "the notch")
    shows("390x844", 390, 844, 330, 30, "green", "the background reaches beside it")

    -- a change of the node file, in the pictures too
    help.act(test, "setProperty", FILE, { "sc0re0" }, "onlr.paint", "color", { 0, 0, 1, 1 })
    shows("1280x720", 1280, 720, 1220, 40, "blue", "a change shows at once")

    -- a click makes a screen the one of the node view, which shows the whole of it
    local view = test.rect(viewId)
    local function shownWhole(width, height)
      local s = test.panel(viewId).test
      local left, top = -s.x * s.zoom, -s.y * s.zoom
      return left > 0 and top > 0 and left + width * s.zoom < view.width and top + height * s.zoom < view.height
        and math.max(width * s.zoom / view.width, height * s.zoom / view.height) > 0.7
    end
    click("390x844")
    test.match(setting("playSize"), '"390x844"', "the chosen screen is kept")
    check(waitUntil(test, function() return shownWhole(390, 844) end, 5), "the node view shows the whole phone")
    -- where a node of the node view draws, in the world
    local function placeOf(path)
      for _, node in ipairs(test.call("onlr.view", FILE).nodes) do
        if node.path == path then
          return ("%g %g"):format(node.place[5], node.place[6])
        end
      end
    end
    check(waitUntil(test, function() return placeOf("sc0re0") == "280 57" end, 5), "the score stands clear of the phone's top: " .. tostring(placeOf("sc0re0")))
    -- the phone's top, seen through, over the green of the background
    local function inView(x, y)
      local s = test.panel(viewId).test
      return tonumber(test.pixel(view.x + (x - s.x) * s.zoom, view.y + (y - s.y) * s.zoom):sub(4, 5), 16)
    end
    check(waitUntil(test, function() return inView(195, 14) < 160 and inView(60, 20) > 200 end, 5), ("the notch over the view: %d, %d"):format(inView(195, 14), inView(60, 20)))

    -- Turn puts the chosen one on its side, in its place among the others
    local bar = panelOf(test, "onlr.game")
    local game, turn = test.rect(bar), test.panel(bar).test.playTurned
    test.click(game.x + turn.x + turn.width / 2, game.y + turn.y + turn.height / 2)
    check(waitUntil(test, function() return screens():find("360x800 360x800, 390x844 844x390, 800x360 800x360", 1, true) ~= nil end, 5), "the turned phone: " .. screens())
    check(waitUntil(test, function() return placeOf("sc0re0") == "687 10" end, 5), "in the node view too: " .. tostring(placeOf("sc0re0")))
    shows("390x844", 844, 390, 14, 195, "black", "its notch is at the left")
    -- another screen is shown upright, as its picture is
    click("1280x720")
    test.match(setting("playTurned"), nil, "a click on another screen turns nothing")
    check(waitUntil(test, function() return shownWhole(1280, 720) and placeOf("sc0re0") == "1170 10" end, 5), "the wide screen: " .. tostring(placeOf("sc0re0")))
    -- a click on the chosen one shows the whole of it again
    test.wheel(view.x + 40, view.y + 40, 3)
    test.wait(0.3)
    check(not shownWhole(1280, 720), "the view is elsewhere")
    test.wait(0.5)
    click("1280x720")
    check(waitUntil(test, function() return shownWhole(1280, 720) end, 5), "the whole screen again")

    -- a file that does not load: the panel says so, and the pictures come back with it
    local text = test.call("onlr.text", FILE)
    test.key("Ctrl+S")
    test.wait(0.3)
    help.write(FILE, "return {")
    check(waitUntil(test, function() return state().failed == true end, 10), "a file that does not load")
    help.write(FILE, text)
    check(waitUntil(test, function() return not state().failed and state().drawn["1280x720"] end, 10), "the file is whole again")
    shows("1280x720", 1280, 720, 1220, 40, "blue", "its pictures too")

    -- while nobody sees the panel, the preview draws nothing for it
    test.call("onlr.showInspector")
    check(waitUntil(test, function() return not state().asked end, 5), "a hidden panel asks for no pictures")
    test.call("onlr.showScreens")
    check(waitUntil(test, function() return state().asked end, 5), "and asks again once it shows")

    -- the game plays on the chosen phone, with what it hides drawn over the window, and told to the game
    click("390x844")
    test.call("onlr.playFile")
    check(waitUntil(test, function() return help.read("shot.txt") ~= "" and help.read("safe.txt") ~= "" end, 40), "the game plays")
    test.match(help.read("safe.txt"), "0 47 390 763", "the game knows what the phone leaves free")
    test.match(help.read("shot.txt"), "0,0,0 0,0,0 0,1,0", "the phone hides the notch and the corners")
    test.call("onlr.stop")
    check(waitUntil(test, function() return not test.call("onlr.running").playing end, 10), "the game stopped")

    -- on the manifest's own window nothing is hidden
    os.remove("safe.txt")
    os.remove("shot.txt")
    click("manifest")
    test.match(setting("playSize"), nil, "the manifest's window is kept as none")
    test.call("onlr.playFile")
    check(waitUntil(test, function() return help.read("safe.txt") ~= "" end, 40), "the game plays again")
    test.match(help.read("safe.txt"), "0 0 320 240", "the whole window is free")
    test.call("onlr.stop")
    help.noFault(test)
  end,
}
