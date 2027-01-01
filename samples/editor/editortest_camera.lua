-- The editor's test of what a node view shows of the player's view (DESIGN 12.3, 13.3, 16): the frame of the game's screen, which an
-- onlr.screen of the top node sets, or the running game's window, that of a camera, which takes it, and their names, which show only
-- while their nodes are chosen. Runs beside editortest.lua on a copy of the sample of its own.

local help = dofile("editorhelp.lua")
local check, panelOf, waitUntil = help.check, help.panelOf, help.waitUntil
help.playInWindow()

local FILE, TOP = "nodes/room.lua", "nodes/top.lua"

local manifest = help.read("manifest.lua")
help.write("manifest.lua", (manifest:gsub('  startNode = "[^"]*",\n', '%0  topNode = "nodes/top.lua",\n')))
help.write(TOP, [[
return {
  format = 1,
  id = "t0p000",
  name = "Top",
  components = { onlr = { screen = { mode = "expand", width = 160, height = 90 } } },
}
]])
help.write(FILE, [[
return {
  format = 1,
  id = "r00m00",
  name = "Room",
  children = {
    { id = "w0r1d0", name = "World", components = { onlr = { camera = { view = { posX = 80, posY = 60 } } } } },
    { id = "b0x000", name = "Box", posX = 60, posY = 30, components = { onlr = { shape = {}, paint = { color = { 1, 1, 1, 1 } } } } },
    { id = "sma110", name = "Small", posX = 300, posY = 200, components = { onlr = { screen = { width = 100, height = 50 } } } },
  },
}
]])

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    help.waitTypes(test, { "onlr.camera.view", "onlr.screen", "onlr.shape" })
    test.call("onlr.openFile", FILE)
    local function viewOf(title)
      for _, panel in ipairs(test.panels()) do
        if panel.type == "onlr.view" and panel.workspace == 1 and panel.title == title then
          return panel.id
        end
      end
    end
    local id = viewOf("room.lua") or panelOf(test, "onlr.view")
    local view = test.rect(id)
    -- a point of the world's colour, as red, green and blue
    local function colorAt(x, y)
      local r, g, b = test.pixel(view.x + 40 + x, view.y + 40 + y):match("^#(%x%x)(%x%x)(%x%x)$")
      return tonumber(r, 16), tonumber(g, 16), tonumber(b, 16)
    end
    -- whether a line or a name in a colour, such as the camera's blue, is in a rectangle of the world
    local function shows(isColor, x, y, w, h)
      for dy = 0, h - 1 do
        for dx = 0, w - 1 do
          if isColor(colorAt(x + dx, y + dy)) then
            return true
          end
        end
      end
      return false
    end
    local function blue(r, g, b)
      return b > 150 and b > r + 60 and b > g + 30
    end
    local function green(r, g, b)
      return g > 150 and g > r + 60 and g > b + 60
    end

    -- a camera without a size of its own shows the game's screen, as in the game: 160 by 90 made taller for the window of 320 by 240, so
    -- 160 by 120, not the window's size
    test.call("onlr.choose", FILE, { "b0x000" }, false, false)
    check(waitUntil(test, function() return shows(blue, 156, 70, 8, 1) end, 10), "the camera's frame ends at the game's screen")
    check(shows(blue, 100, 116, 1, 8), "and at its height")
    check(not shows(blue, 316, 70, 8, 1), "not at the window's")
    -- its name shows only while its node is chosen, above the name of the window's frame, which starts at the same corner
    check(not shows(blue, 0, -38, 50, 34), "no name while another node is chosen")
    test.call("onlr.choose", FILE, { "w0r1d0" }, false, false)
    check(waitUntil(test, function() return shows(blue, 0, -38, 50, 16) end, 5), "the name of the chosen camera")
    -- a screen that is not the game's: its frame, and its name while chosen, just above it, as no other name stands there
    check(shows(green, 396, 220, 8, 1) and not shows(green, 300, 180, 90, 18), "a screen's frame, without its name")
    test.call("onlr.choose", FILE, { "sma110" }, false, false)
    check(waitUntil(test, function() return shows(green, 300, 180, 90, 18) end, 5), "the name of the chosen screen")

    -- the top node's own view: its screen has bounds and a frame there too, where it does not run, so no icon says that it failed; the
    -- view names that frame itself, as the game's, so the screen does not name it again
    test.call("onlr.openFile", TOP)
    check(waitUntil(test, function()
      local shown = viewOf("top.lua")
      return shown ~= nil and test.panel(shown).test.drawn
    end, 10), "the top node's file opens")
    id = viewOf("top.lua")
    view = test.rect(id)
    check(waitUntil(test, function() return shows(green, 156, 70, 8, 1) end, 10), "the screen's frame")
    test.match(#test.panel(id).test.icons, 0, "no icon on the top node")
    local function grey(r, g, b)
      return r > 90 and math.abs(r - g) < 40 and math.abs(g - b) < 40
    end
    test.call("onlr.choose", TOP, { "t0p000" }, false, false)
    test.wait(0.5)
    check(shows(grey, 10, -20, 100, 14) and not shows(green, 10, -38, 100, 34), "the view names the game's screen, and nothing else does")

    -- the frame is of the game's screen on the chosen one, before the game plays, while it does, and after: on a phone of 360 by 800 the
    -- same screen is 160 by 356
    local function black(x, y)
      local r, g, b = colorAt(x, y)
      return r + g + b == 0
    end
    test.call("onlr.openFile", FILE)
    check(waitUntil(test, function() return viewOf("room.lua") ~= nil and (pcall(test.rect, viewOf("room.lua"))) end, 5), "the room again")
    id = viewOf("room.lua")
    view = test.rect(id)
    check(waitUntil(test, function() return black(10, 100) end, 5) and not black(10, 300), "the frame of the manifest's window")
    local bar = panelOf(test, "onlr.game")
    local game, size = test.rect(bar), test.panel(bar).test.playSize
    test.click(game.x + size.x + size.width / 2, game.y + size.y + size.height / 2)
    test.wait(0.3)
    test.choose("360×800 phone")
    local function onPhone()
      return black(10, 300) and black(10, 350) and not black(10, 370) and not black(170, 300)
    end
    check(waitUntil(test, onPhone, 10), "the frame of the phone that is chosen")
    test.call("onlr.playFile")
    check(waitUntil(test, function() return test.call("onlr.running").playing and onPhone() end, 40), "the frame of the running game's window")
    test.call("onlr.stop")
    test.wait(1)
    check(waitUntil(test, onPhone, 10), "and of the node file's again")
    help.noFault(test)
  end,
}
