-- The editor's test of the picture of the game's screen (DESIGN 12.3, 13.3, 16): while a camera is chosen, the node view shows at its
-- bottom right what the game shows first, the level through the camera with the score and the top node's bar over it. It follows the
-- edits, it hides what is under it from a click, and it goes with the choice, with the Marks and with the running game. Runs beside
-- editortest.lua on a copy of the sample of its own.

local help = dofile("editorhelp.lua")
local check, waitUntil = help.check, help.waitUntil

local FILE = "nodes/level.lua"
local RED, GREEN, WHITE, BLUE = "#FF0000", "#00FF00", "#FFFFFF", "#0000FF"

local manifest = help.read("manifest.lua")
help.write("manifest.lua", (manifest:gsub('  startNode = "[^"]*",\n', '%0  topNode = "nodes/top.lua",\n')))
local function box(id, name, more, width, height, color)
  return ('{ id = "%s", name = "%s", %s, components = { onlr = { shape = { width = %d, height = %d }, paint = { color = { %s, 1 } } } } },')
    :format(id, name, more, width, height, color)
end
help.write("nodes/top.lua", 'return { format = 1, id = "t0p000", name = "Top", children = {\n'
  .. box("b4r000", "Bar", "z = 10", 320, 20, "0, 0, 1") .. "\n} }\n")
-- the window is 320 by 240; the camera's own point is far from the player, whom it follows
help.write(FILE, [[
return {
  format = 1,
  id = "l3v3l0",
  name = "Level",
  children = {
    {
      id = "w0r1d0",
      name = "World",
      components = { onlr = { camera = { view = { posX = 5000, posY = 5000 }, follow = { target = "p1ay3r" } } } },
      children = {
]] .. box("gr0und", "Ground", "posX = -1000, posY = -1000", 4000, 4000, "0, 1, 0") .. "\n"
  .. box("p1ay3r", "Player", "posX = 400, posY = 300", 40, 40, "1, 0, 0") .. "\n"
  .. "      },\n    },\n" .. box("sc0r30", "Score", "posX = 20, posY = 60", 40, 40, "1, 1, 1") .. [[

  },
}
]])

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    help.waitTypes(test, { "onlr.camera.view", "onlr.camera.follow", "onlr.shape" })
    test.call("onlr.openFile", FILE)
    local id
    check(waitUntil(test, function()
      for _, panel in ipairs(test.panels()) do
        if panel.type == "onlr.view" and panel.workspace == 1 and panel.title == "level.lua" then
          id = panel.id
          return test.panel(id).test.drawn
        end
      end
    end, 10), "the level shows")
    local view = test.rect(id)
    local function picture()
      return test.panel(id).test.camera
    end
    local function chosen()
      return (test.call("onlr.chosen") or {}).paths or {}
    end
    -- the colour of a place of the game's screen in the picture
    local function screen(x, y)
      local c = picture()
      return c and test.pixel(view.x + c.x + x / 320 * c.width, view.y + c.y + y / 240 * c.height)
    end

    test.call("onlr.choose", FILE, { "sc0r30" }, false, false)
    test.wait(0.5)
    check(picture() == nil, "no picture for a node without a camera")
    test.call("onlr.choose", FILE, { "w0r1d0" }, false, false)
    check(waitUntil(test, picture, 5), "a picture while the camera is chosen")
    local c = picture()
    check(math.abs(c.width / c.height - 320 / 240) < 0.02, ("in the shape of the game's window: %d by %d"):format(c.width, c.height))
    check(math.abs(c.width - view.width * 0.3) <= 1 or math.abs(c.height - view.height * 0.4) <= 1, "as large as its room")
    check(math.abs(c.x + c.width - view.width + 12) <= 1 and math.abs(c.y + c.height - view.height + 12) <= 1, "at the view's bottom right")
    test.match({ screen(180, 140), screen(160, 200), screen(40, 80), screen(160, 10) }, { RED, GREEN, WHITE, BLUE },
      "the player from the middle on, the level around it, the score at its place, and the top node's bar")

    -- it hides the ground under it, so a click there leaves the choice, and opens no menu; the wheel and a pan go on
    local x, y = view.x + c.x + c.width / 2, view.y + c.y + c.height / 2
    test.click(x, y)
    test.match(chosen(), { "w0r1d0" }, "a click on the picture keeps the choice")
    test.click(x, y, 3)
    test.wait(0.2)
    check(#(test.menu() or {}) == 0, "and the right button opens no menu there")
    local zoom = test.panel(id).test.zoom
    test.wheel(x, y, 1)
    test.wait(0.1)
    check(test.panel(id).test.zoom > zoom, "the wheel zooms the view over it")
    test.wheel(x, y, -1)
    check(waitUntil(test, function() return screen(180, 140) == RED end, 2), "and the picture stays as it is")
    test.click(view.x + c.x - 40, y)
    test.match(chosen(), { "gr0und" }, "beside it, the ground takes the click")
    check(waitUntil(test, function() return not picture() end, 5), "another choice takes the picture away")
    test.call("onlr.choose", FILE, { "w0r1d0" }, false, false)

    -- an edit shows in it at once, and so does its undo
    check(waitUntil(test, function() return screen(40, 80) == WHITE end, 5), "the picture again")
    help.act(test, "setField", FILE, { "sc0r30" }, "posX", 220)
    check(waitUntil(test, function() return screen(40, 80) == GREEN and screen(240, 80) == WHITE end, 5), "the score moved")
    help.act(test, "setField", "nodes/top.lua", { "b4r000" }, "posY", 200)
    check(waitUntil(test, function() return screen(160, 10) == GREEN and screen(160, 210) == BLUE end, 5), "the top node's bar moved")
    test.key("Ctrl+Z")
    test.key("Ctrl+Z")
    check(waitUntil(test, function() return screen(40, 80) == WHITE and screen(160, 10) == BLUE end, 5), "both back by an undo")

    -- the Marks take it away with the camera's frame
    test.call("onlr.toggleOverlay", "marks")
    check(waitUntil(test, function() return not picture() end, 5), "no picture with the Marks off")
    test.call("onlr.toggleOverlay", "marks")
    check(waitUntil(test, function() return screen(180, 140) == RED end, 5), "and one with them on")

    -- the running game's view has none, as the game shows its screen itself; it is back after Stop
    test.call("onlr.playFile")
    check(waitUntil(test, function() return test.call("onlr.running").playing and not picture() end, 40), "no picture while the game runs")
    test.wait(1)
    check(not picture(), "nor later")
    test.call("onlr.stop")
    check(waitUntil(test, function() return screen(180, 140) == RED and screen(40, 80) == WHITE end, 10), "the picture after Stop")
    test.match(chosen(), { "w0r1d0" }, "of the camera, still chosen")

    -- another size of the game's window is the picture's shape at once, before the manifest is saved
    test.call("onlr.setManifest", "window.width", 480)
    check(waitUntil(test, function()
      local now = picture()
      return now and math.abs(now.width / now.height - 2) < 0.03
        and test.pixel(view.x + now.x + 260 / 480 * now.width, view.y + now.y + 140 / 240 * now.height) == RED
    end, 20), "the picture of a wider window")
    check(not help.read("manifest.lua"):find("480", 1, true), "which is not saved")
    help.noFault(test)
  end,
}
