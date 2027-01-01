-- The editor's test of the lines of a drag (DESIGN 13.3, 16): a dragged node goes onto a line with the edges and the middles of the nodes near
-- it and of the game's screen, and the view tells which; so does an edge that the Shape tool drags. Snap's grid and the setting Line up leave
-- it where it is. Runs beside editortest.lua on a copy of the sample of its own.

local help = dofile("editorhelp.lua")
local check, waitUntil = help.check, help.waitUntil
help.playInWindow()

local FILE = "nodes/lines.lua"

-- arranges the nodes under its own, so a drag of one of them does not say where it goes
help.write("components/row.lua", [[
local Row = {}

Row.editorHolds = true

return Row
]])
help.write(FILE, [[
return {
  format = 1,
  id = "l1nes0",
  name = "Lines",
  children = {
    { id = "l3ft00", name = "Left", posX = 100, posY = 50, components = { onlr = { shape = { width = 40, height = 20 } } } },
    { id = "r1ght0", name = "Right", posX = 200, posY = 130, components = { onlr = { shape = { width = 60, height = 30 } } } },
    {
      id = "gr0up0",
      name = "Group",
      posX = 20,
      posY = 190,
      children = {
        { id = "0ne000", name = "One", components = { onlr = { shape = { width = 10, height = 10 } } } },
        { id = "tw0000", name = "Two", posX = 30, posY = 10, components = { onlr = { shape = { width = 10, height = 10 } } } },
      },
    },
    { id = "turn3d", name = "Turned", posX = 310, posY = 190, rot = 1.5707963267948966, components = { onlr = { shape = { width = 20, height = 10 } } } },
    {
      id = "r0w000",
      name = "Row",
      posX = 20,
      posY = 100,
      components = { row = {} },
      children = {
        { id = "b0x000", name = "Box", components = { onlr = { shape = { width = 20, height = 10 } } } },
      },
    },
  },
}
]])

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
    help.waitTypes(test, { "row", "onlr.shape" })
    -- the whole screen shows, 320 x 240 as the manifest's window is
    test.call("onlr.choose", FILE, { "l3ft00", "gr0up0", "turn3d" }, false, false)
    test.click(test.rect(viewId).x + 5, test.rect(viewId).y + 5)
    local function state()
      return test.panel(viewId).test
    end
    test.key("F")
    test.wait(0.1)
    check(waitUntil(test, function() return not state().gliding end, 10), "the view comes to rest")
    local function at(x, y)
      local s, box = state(), test.rect(viewId)
      return box.x + (x - s.x) * s.zoom, box.y + (y - s.y) * s.zoom
    end
    -- the lines as text, in the order of their places
    local function lines()
      local out = {}
      for i, line in ipairs(state().lines or {}) do
        out[i] = ("%g,%g-%g,%g"):format(line[1], line[2], line[3], line[4])
      end
      table.sort(out)
      return table.concat(out, " ")
    end
    local function position(path)
      for _, node in ipairs(test.call("onlr.view", FILE).nodes) do
        if node.path == path then
          return ("%g %g"):format(node.place[5], node.place[6])
        end
      end
    end
    local function stands(path, wanted, what)
      check(waitUntil(test, function() return position(path) == wanted end, 4), ("%s: %s is at %s, not at %s"):format(what, path, tostring(position(path)), wanted))
    end
    -- drags a node from a point of the world by a way, and gives the lines that show before the release; with a key held, it gives none. In
    -- place of a point, grip says that it takes the square of the move tool's gizmo, which is at the node's place there
    local function drag(path, x, y, dx, dy, mods, grip)
      test.call("onlr.choose", FILE, { path }, false, false)
      test.wait(0.6)
      local fromX, fromY = at(x, y)
      local toX, toY = at(x + dx, y + dy)
      if grip then
        fromX, fromY, toX, toY = fromX + 19, fromY + 19, toX + 19, toY + 19
      end
      if mods then
        test.drag(fromX, fromY, toX, toY, mods)
        return nil
      end
      test.press(fromX, fromY)
      test.move((fromX + toX) / 2, (fromY + toY) / 2)
      test.move(toX, toY)
      test.wait(0.05)
      local shown = lines()
      test.release(toX, toY)
      test.wait(0.1)
      return shown
    end
    local function undone(path, wanted)
      test.key("Ctrl+Z")
      stands(path, wanted, "one Undo")
    end
    check(state().zoom > 1 and state().zoom < 5, "the view shows the nodes, at " .. state().zoom)
    test.call("onlr.toolMove")

    -- an edge that comes near another node's edge goes onto it, and a line goes from one to the other
    test.match(drag("l3ft00", 120, 60, 99, 33), "200,83-200,160", "Left's left edge at Right's")
    stands("l3ft00", "200 83", "the line pulls it across, and the other way it goes with the pointer")
    test.match(test.call("onlr.text", FILE):match("name = \"Left\",\n%s*posX = ([%d.]+)"), "200", "the file has the place without a rest")
    undone("l3ft00", "100 50")
    -- a middle to a middle, of a node and of the screen; the edges of the two are not in line
    test.match(drag("l3ft00", 120, 60, 109, -26), "230,24-230,160", "Left's middle at Right's")
    stands("l3ft00", "210 24", "its middle is at 230")
    undone("l3ft00", "100 50")
    test.match(drag("l3ft00", 120, 60, 41, 23), "160,0-160,240", "Left's middle at the screen's")
    stands("l3ft00", "140 73", "in the middle of 320")
    undone("l3ft00", "100 50")
    -- the screen's edge
    test.match(drag("l3ft00", 120, 60, 179, -21), "320,0-320,240", "Left's right edge at the screen's")
    stands("l3ft00", "280 29", "at the right edge")
    undone("l3ft00", "100 50")
    -- what is turned counts by the box around it, from 300 to 310 across and from 190 to 210 down; and a node without a picture of its own is as
    -- large as what is under it, 40 by 20
    test.match(drag("gr0up0", 20, 190, 249, -1, nil, true), "270,190-310,190 270,200-310,200 270,210-310,210 310,190-310,210",
      "the group at the box around a turned node")
    stands("gr0up0", "270 190", "the group's right edge is at 310")
    undone("gr0up0", "20 190")

    -- Shift keeps a move to one way, which alone goes onto lines; the grid, which Ctrl turns on, leaves no room for them
    drag("l3ft00", 120, 60, 99, 3, "Shift")
    stands("l3ft00", "200 50", "down it stays")
    undone("l3ft00", "100 50")
    drag("l3ft00", 120, 60, 99, 33, "Ctrl")
    stands("l3ft00", "192 96", "on the grid of 32")
    undone("l3ft00", "100 50")
    -- what a row arranges goes where the row puts it
    test.match(drag("b0x000", 30, 105, 69, 0), "", "no line for a node of a row")
    test.key("Ctrl+Z")
    -- a hidden node is no place to go to
    test.call("onlr.choose", FILE, { "r1ght0" }, false, false)
    test.call("onlr.hideChosen")
    test.match(drag("l3ft00", 120, 60, 99, 33), "", "nothing at a hidden node")
    stands("l3ft00", "199 83", "where the pointer puts it")
    undone("l3ft00", "100 50")
    test.call("onlr.choose", FILE, { "r1ght0" }, false, false)
    test.call("onlr.hideChosen")

    -- the Shape tool's edges
    test.call("onlr.toolShape")
    test.match(drag("l3ft00", 140, 60, 59, 0), "200,50-200,160", "Left's right edge at Right's left one")
    check(help.waitText(test, "width = 100,", 4, FILE), "it is as wide as up to there:" .. test.call("onlr.text", FILE))
    test.key("Ctrl+Z")
    test.match(drag("l3ft00", 140, 70, 61, 61), "100,130-260,130 200,50-200,160", "a corner takes both")
    check(help.waitText(test, "height = 80,", 4, FILE), "down to Right's top:" .. test.call("onlr.text", FILE))
    test.key("Ctrl+Z")

    -- in the running game: F6 plays the file, whose window and camera are as the file's view shows them
    test.call("onlr.toolMove")
    test.key("F6")
    check(waitUntil(test, function()
      return test.panel(viewId).title == "Running game" and test.call("onlr.running").tree and state().drawn
    end, 20), "the node view shows the running game")
    test.wait(0.6)
    local pressX, pressY = at(120, 60)
    local dropX, dropY = at(219, 93)
    test.click(pressX, pressY)
    test.wait(0.6)
    test.press(pressX, pressY)
    test.move((pressX + dropX) / 2, (pressY + dropY) / 2)
    test.move(dropX, dropY)
    test.wait(0.1)
    test.match(lines(), "200,83-200,160", "Left's left edge at Right's in the running game")
    test.release(dropX, dropY)
    check(waitUntil(test, function()
      local values = test.call("onlr.running").values
      return values and values[1] and values[1].posX == 200
    end, 4), "the running node stands there")
    test.call("onlr.stop")
    check(waitUntil(test, function() return test.panel(viewId).title ~= "Running game" and state().drawn end, 10), "the view shows the file again")

    -- the setting Line up turns it off
    test.call("onlr.toolMove")
    test.call("onlr.toggleLines")
    test.match(drag("l3ft00", 120, 60, 99, 33), "", "no line")
    stands("l3ft00", "199 83", "where the pointer puts it")
    help.noFault(test)
  end,
}
