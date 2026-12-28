-- The editor's test of the node view (DESIGN 16): Move, Turn, Scale and Shape tools, snapping, overlays, file drops, Add Node Here and framing.
-- Runs beside editortest.lua on a copy of the sample of its own.

local help = dofile("editorhelp.lua")
local read, check, panelOf, showTab, waitUntil, save = help.read, help.check, help.panelOf, help.showTab, help.waitUntil, help.save

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    local start = read("nodes/start.lua")
    local view = test.rect(panelOf(test, "onlr.view"))
    local function at(x, y)
      return view.x + x + 40, view.y + y + 40
    end
    local function waitText(needle, seconds)
      return help.waitText(test, needle, seconds)
    end

    help.ready(test)
    help.waitTypes(test, { "thing", "onlr.shape" })
    -- the test's places of the gizmo are of Own place, which it chooses
    test.call("onlr.pivotOwn")
    help.closeViewer(test)

    -- a drag with the move tool moves the node under the pointer, as one change
    local x, y = at(70, 70)
    test.drag(x, y, x + 64, y + 32)
    waitUntil(test, function() return test.panel(panelOf(test, "onlr.view")).unsaved == true end, 2)
    test.match(test.panel(panelOf(test, "onlr.view")), { unsaved = true })
    save(test)
    local moved = read("nodes/start.lua")
    check(moved == start:gsub("posX = 40,\n      posY = 40,", "posX = 104,\n      posY = 72,"), "a moved node changes its two lines only:\n" .. moved)
    test.match(test.panel(panelOf(test, "onlr.view")), { unsaved = false })

    -- undoing it gives the file's first text again: the same table always gives the same text
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "undo and save give the first text again")

    -- Ctrl+Z, Ctrl+Y and Ctrl+S act in the whole editor, also while a panel that is not ONLR's has the focus, as the console
    test.key("Ctrl+Y")
    local log = showTab(test, "console.log", "files.tree", 120)
    test.click(log.x + log.width / 2, log.y + log.height / 2)
    test.key("Ctrl+S")
    waitUntil(test, function() return read("nodes/start.lua") == moved end, 2)
    check(read("nodes/start.lua") == moved, "Ctrl+Y and Ctrl+S in the console redo and save the move")
    test.key("Ctrl+Z")
    test.key("Ctrl+S")
    waitUntil(test, function() return read("nodes/start.lua") == start end, 2)
    check(read("nodes/start.lua") == start, "Ctrl+Z and Ctrl+S in the console undo and save")

    -- with Ctrl held, a drag snaps to the grid of 32, though snapping is off
    x, y = at(70, 70)
    test.drag(x, y, x + 50, y + 20, "Ctrl")
    waitText("posX = 96,\n      posY = 64,")
    save(test)
    check(read("nodes/start.lua"):find("posX = 96,\n      posY = 64,"), "Ctrl snaps the drag:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save(test)
    do
      -- the grid's Y multiplier of 0.5 makes cells of 32 by 16 (DESIGN 13.3): the node view draws a line at 16 down, which a grid of
      -- 32 has not, and none at 16 across; a drag 50 across and 14 down snaps to 96, 48, where a cell of 32 would give 64
      local function lineAt(wx, wy)
        return test.pixel(at(wx, wy)) ~= test.pixel(at(wx + 4, wy + 4))
      end
      check(not lineAt(10, 16), "a grid of 32 draws no line at 16")
      test.call("onlr.setSetting", "gridY", 0.5)
      waitUntil(test, function() return lineAt(10, 16) and not lineAt(16, 10) end, 2)
      check(lineAt(10, 16) and not lineAt(16, 10), "a Y multiplier of 0.5 draws a line at 16 down only")
      x, y = at(70, 70)
      test.drag(x, y, x + 50, y + 14, "Ctrl")
      waitText("posX = 96,\n      posY = 48,")
      save(test)
      check(read("nodes/start.lua"):find("posX = 96,\n      posY = 48,"), "the move snaps to a cell of 32 by 16:\n" .. read("nodes/start.lua"))
      test.key("Ctrl+Z")
      save(test)
      test.call("onlr.setSetting", "gridY", 1)
    end
    do
      -- Shift held in a move keeps it to the axis that the pointer went farther along, as the owner chose on 2026-12-04 (DESIGN 13.3): a
      -- drag 64 across and 20 down moves A along x alone
      x, y = at(70, 70)
      test.drag(x, y, x + 64, y + 20, "Shift")
      waitText("posX = 104,\n      posY = 40,")
      save(test)
      check(read("nodes/start.lua") == start:gsub("posX = 40,\n      posY = 40,", "posX = 104,\n      posY = 40,"), "Shift keeps the move to x:\n" .. read("nodes/start.lua"))
      test.key("Ctrl+Z")
      save(test)
      -- a click on empty space chooses nothing, with every tool; the Shape tool waits for a double click's second press first
      local function chosenCount()
        return #((test.call("onlr.chosen") or {}).paths or {})
      end
      check(chosenCount() == 1, "A is chosen")
      test.click(at(400, 300))
      waitUntil(test, function() return chosenCount() == 0 end, 2)
      check(chosenCount() == 0, "a click on empty space chooses nothing")
      test.click(at(70, 70))
      test.call("onlr.toolShape")
      test.click(at(400, 300))
      test.wait(0.8)
      check(chosenCount() == 0, "with the Shape tool too, once the time of a double click has passed")
      -- an undo in that time keeps what was chosen, as a choice after it would take its redo away
      test.call("onlr.toolMove")
      test.click(at(70, 70))
      x, y = at(70, 70)
      test.drag(x, y, x + 64, y + 20, "Shift")
      waitText("posX = 104,\n      posY = 40,")
      test.call("onlr.toolShape")
      test.click(at(400, 300))
      test.key("Ctrl+Z")
      waitText("posX = 40,\n      posY = 40,")
      test.wait(0.8)
      check(chosenCount() == 1, "an undo in that time keeps the choice")
      test.key("Ctrl+Y")
      waitText("posX = 104,\n      posY = 40,")
      test.key("Ctrl+Z")
      waitText("posX = 40,\n      posY = 40,")
      test.call("onlr.toolMove")
      test.click(at(400, 300))
      test.click(at(70, 70))
      waitUntil(test, function() return chosenCount() == 1 end, 2)
      check(chosenCount() == 1, "a click on A chooses it again")

      -- the Overlays bar shows what the node view draws, and a click on an icon leaves it out of that view, which keeps it in its
      -- state (DESIGN 13.3); onlr.toggleOverlay does the same
      local function gridLine()
        return test.pixel(at(10, 32)) ~= test.pixel(at(14, 36))
      end
      local function frameLine()
        return test.pixel(at(100, 0))
      end
      local framed = frameLine()
      check(gridLine(), "the grid shows")
      test.call("onlr.toggleOverlay", "grid")
      waitUntil(test, function() return not gridLine() end, 2)
      check(not gridLine(), "the grid is left out")
      test.call("onlr.toggleOverlay", "frame")
      waitUntil(test, function() return frameLine() ~= framed end, 2)
      check(frameLine() ~= framed, "the window's frame is left out")
      local bar, barState = test.rect(panelOf(test, "onlr.overlays")), test.panel(panelOf(test, "onlr.overlays")).test
      check(barState.grid.on == false and barState.frame.on == false and barState.gizmos.on == true, "the bar shows Grid and Frame off")
      local motion = barState.motion.rect
      test.click(bar.x + motion.x + motion.width / 2, bar.y + motion.y + motion.height / 2)
      waitUntil(test, function()
        local o = test.panel(panelOf(test, "onlr.view")).test.overlays
        return o and o.motion == false
      end, 2)
      test.match(test.panel(panelOf(test, "onlr.view")).test.overlays, { grid = false, frame = false, motion = false }, "the view keeps its overlays")
      test.click(bar.x + motion.x + motion.width / 2, bar.y + motion.y + motion.height / 2)
      test.call("onlr.toggleOverlay", "grid")
      test.call("onlr.toggleOverlay", "frame")
      waitUntil(test, function()
        return gridLine() and frameLine() == framed and test.panel(panelOf(test, "onlr.view")).test.overlays == nil
      end, 2)
      check(gridLine() and frameLine() == framed and test.panel(panelOf(test, "onlr.view")).test.overlays == nil, "every overlay shows again")

      -- while Snap is off, the step's field is dimmed and takes no typing, as the owner chose on 2026-12-04 (DESIGN 13.3)
      local transform = test.rect(panelOf(test, "onlr.transform"))
      local field = test.panel(panelOf(test, "onlr.transform")).test.step
      test.click(transform.x + field.x + field.width / 2, transform.y + field.y + field.height / 2)
      test.text("64")
      test.key("Return")
      test.wait()
      check(test.call("onlr.setting", "grid") == 32, "the step's field takes no typing while Snap is off")
    end

    -- the move tool's arrow along x moves the chosen node along x alone, though the pointer goes down too (DESIGN 13.3)
    x, y = at(80, 40)
    test.drag(x, y, x + 64, y + 32)
    waitText("posX = 104,\n      posY = 40,")
    save(test)
    check(read("nodes/start.lua") == start:gsub("posX = 40,\n      posY = 40,", "posX = 104,\n      posY = 40,"), "the arrow moves A along x:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "the move along x is undone")
    -- the square between the arrows moves on both axes
    x, y = at(59, 59)
    test.drag(x, y, x + 64, y + 32)
    waitText("posX = 104,\n      posY = 72,")
    save(test)
    check(read("nodes/start.lua") == start:gsub("posX = 40,\n      posY = 40,", "posX = 104,\n      posY = 72,"), "the square moves A:\n" .. read("nodes/start.lua"))
    -- a move changes the file's tree in place (DESIGN 13.1), so the next drag starts where A is now, and a drag back gives the first
    -- text
    x, y = at(59 + 64, 59 + 32)
    test.drag(x, y, x - 64, y - 32)
    waitText("posX = 40,\n      posY = 40,")
    save(test)
    check(read("nodes/start.lua") == start, "a second drag starts where the first left A:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "both drags are undone")
    -- the instance Part is at 200, 40 by its change, over its base's 0, 0: two drags that end at the base's place take the change out
    x, y = at(210, 50)
    test.drag(x, y, x + 32, y)
    waitText('["p4rt00"] = {\n            posX = 232,\n            posY = 40,')
    save(test)
    check(read("nodes/start.lua"):find('["p4rt00"] = {\n            posX = 232,\n            posY = 40,', 1, true),
      "a drag moves the instance:\n" .. read("nodes/start.lua"))
    x, y = at(242, 50)
    test.drag(x, y, x - 232, y - 40)
    waitUntil(test, function() return not test.call("onlr.text", "nodes/start.lua"):find("changes", 1, true) end, 2)
    save(test)
    check(not read("nodes/start.lua"):find("changes", 1, true), "a drag to the base's place takes the change out:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "the instance's drags are undone")

    -- one gizmo for the chosen nodes, at their pivot, turns them all (DESIGN 13.3). A and B are squares of 32 at 40, 40 and 120, 40;
    -- B, chosen last, leads. A drag from 10 right and 10 below the gizmo to 10 left of it turns them a quarter, clockwise.
    local function place(id)
      local tree = assert(load(read("nodes/start.lua")))()
      for _, node in ipairs(tree.children) do
        if node.id == id then
          return node.posX or 0, node.posY or 0, node.rot or 0
        end
      end
    end
    local function near(a, b)
      return math.abs(a - b) < 1e-6
    end
    local function turnAround(gx, gy)
      local fx, fy = at(gx + 10, gy + 10)
      local tx, ty = at(gx - 10, gy + 10)
      local before = test.call("onlr.text", "nodes/start.lua")
      test.drag(fx, fy, tx, ty)
      waitUntil(test, function() return test.call("onlr.text", "nodes/start.lua") ~= before end, 2)
      save(test)
    end
    x, y = at(70, 70)
    test.click(x, y)
    local bx, by = at(136, 56)
    test.click(bx, by, nil, "Shift")
    test.call("onlr.toolTurn")
    -- each around its own place: the gizmo is at B's place, and both stay where they are
    test.call("onlr.pivotOwn")
    turnAround(120, 40)
    local ax, ay, ar = place("aaaaaa")
    local px, py, pr = place("bbbbbb")
    check(near(ar, math.pi / 2) and near(pr, math.pi / 2), "both nodes turn a quarter:\n" .. read("nodes/start.lua"))
    check(near(ax, 40) and near(ay, 40) and near(px, 120) and near(py, 40), "and stay in their places")
    test.key("Ctrl+Z")
    -- each around the middle of its bounds: the gizmo is at B's middle, and each turns around its own, so its place moves
    test.call("onlr.pivotBounds")
    turnAround(136, 56)
    ax, ay = place("aaaaaa")
    px, py = place("bbbbbb")
    check(near(ax, 72) and near(ay, 40) and near(px, 152) and near(py, 40), "each turns around its middle:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    -- around the middle of the choice, 96, 56, where the one gizmo is: a press beside the nodes, on the gizmo, turns them
    test.call("onlr.pivotSelection")
    turnAround(96, 56)
    ax, ay, ar = place("aaaaaa")
    px, py = place("bbbbbb")
    check(near(ar, math.pi / 2) and near(ax, 112) and near(ay, 0) and near(px, 112) and near(py, 80), "both turn around the choice's middle:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    -- the middle of the choice stays where a turn went around, though the box around the turned bounds changes: A, turned an
    -- eighth alone first, makes the box lopsided, and two eighths around the choice's middle end where a quarter would
    local function eighth(gx, gy)
      local fx, fy = at(gx + 10, gy + 10)
      local tx, ty = at(gx, gy + math.sqrt(200))
      local before = test.call("onlr.text", "nodes/start.lua")
      test.drag(fx, fy, tx, ty)
      waitUntil(test, function() return test.call("onlr.text", "nodes/start.lua") ~= before end, 2)
    end
    local function nearly(a, b)
      return math.abs(a - b) < 0.01
    end
    x, y = at(56, 56)
    test.click(x, y)
    test.call("onlr.pivotOwn")
    eighth(40, 40)
    test.click(bx, by, nil, "Shift")
    test.call("onlr.pivotSelection")
    -- A turned around its corner, 40, 40: its bounds reach from 40 - 16√2 to 40 + 16√2 across and from 40 to 40 + 32√2 down
    local mx, my = (40 - 16 * math.sqrt(2) + 152) / 2, 40 + 16 * math.sqrt(2)
    eighth(mx, my)
    eighth(mx, my)
    save(test)
    ax, ay, ar = place("aaaaaa")
    px, py, pr = place("bbbbbb")
    check(nearly(ar, math.pi * 3 / 4) and nearly(pr, math.pi / 2) and nearly(ax, mx + my - 40) and nearly(ay, my - mx + 40)
      and nearly(px, mx + my - 40) and nearly(py, my + 120 - mx), "two eighths turn around one middle:\n" .. read("nodes/start.lua"))
    -- the choices are in the history too, so Ctrl+Z goes back until the file is as it was, and A and B are chosen again
    for _ = 1, 8 do
      if read("nodes/start.lua") == start then
        break
      end
      test.key("Ctrl+Z")
      save(test)
    end
    check(read("nodes/start.lua") == start, "the turns are undone:\n" .. read("nodes/start.lua"))
    x, y = at(56, 56)
    test.click(x, y)
    test.click(bx, by, nil, "Shift")
    test.call("onlr.pivotOwn")
    -- with Snap on, a turn puts the leading node's angle on the turn's step, which the Transform bar's field holds while Turn is
    -- chosen: at 40 degrees, an eighth, 45, turns B, which leads, and A to 40 (DESIGN 13.3)
    test.call("onlr.setSetting", "snap", true)
    local transform = test.rect(panelOf(test, "onlr.transform"))
    local field = test.panel(panelOf(test, "onlr.transform")).test.step
    test.click(transform.x + field.x + field.width / 2, transform.y + field.y + field.height / 2)
    test.key("Ctrl+A")
    test.text("40")
    test.key("Return")
    waitUntil(test, function() return test.call("onlr.setting", "turnStep") == 40 end, 2)
    check(test.call("onlr.setting", "turnStep") == 40 and test.call("onlr.setting", "grid") == 32, "the bar's field sets the turn's step")
    eighth(120, 40)
    save(test)
    _, _, ar = place("aaaaaa")
    _, _, pr = place("bbbbbb")
    check(nearly(ar, math.rad(40)) and nearly(pr, math.rad(40)), "the turn snaps to 40 degrees:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save(test)
    test.call("onlr.setSetting", "snap", false)

    -- the scale tool's grips scale one axis alone, along the leading node's own x and y: the gizmo is at B's place, its x grip
    -- 60 to the right and its y grip 60 below. A drag along a grip from 50 to 100 from the gizmo doubles that axis of both nodes.
    local function scales(id)
      local tree = assert(load(read("nodes/start.lua")))()
      for _, node in ipairs(tree.children) do
        if node.id == id then
          return node.sclX or 1, node.sclY or 1
        end
      end
    end
    test.call("onlr.toolScale")
    local fx, fy = at(170, 40)
    local tx, ty = at(220, 46)
    test.drag(fx, fy, tx, ty)
    waitText("sclX = 2,")
    save(test)
    local asx, asy = scales("aaaaaa")
    local bsx, bsy = scales("bbbbbb")
    check(near(asx, 2) and near(asy, 1) and near(bsx, 2) and near(bsy, 1), "the x grip scales x alone:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    -- with Snap on and a scale's step of 0.25, a drag to 1.8 puts B's Scale X, which leads, on 1.75, and A's too (DESIGN 13.3)
    test.call("onlr.setSetting", "snap", true)
    test.call("onlr.setSetting", "scaleStep", 0.25)
    tx, ty = at(210, 46)
    test.drag(fx, fy, tx, ty)
    waitText("sclX = 1.75,")
    save(test)
    asx = scales("aaaaaa")
    bsx = scales("bbbbbb")
    check(nearly(asx, 1.75) and nearly(bsx, 1.75), "the scale snaps to 1.75:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    test.call("onlr.setSetting", "snap", false)
    fx, fy = at(120, 90)
    tx, ty = at(126, 140)
    test.drag(fx, fy, tx, ty)
    waitText("sclY = 2,")
    save(test)
    asx, asy = scales("aaaaaa")
    bsx, bsy = scales("bbbbbb")
    check(near(asx, 1) and near(asy, 2) and near(bsx, 1) and near(bsy, 2), "the y grip scales y alone:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    test.call("onlr.toolMove")
    save(test)
    check(read("nodes/start.lua") == start, "the turns and scales are undone")

    -- the Shape tool's handles (DESIGN 13.3): A's square of 32 has one at each corner and at each edge's middle. A drag of its right
    -- edge from 32 to 64 widens it; a drag of its top left corner to -32, -32 moves its origin, so its right and bottom edges stay.
    local function shapeOf(id)
      local tree = assert(load(read("nodes/start.lua")))()
      for _, node in ipairs(tree.children) do
        if node.id == id then
          return node.components.onlr.shape
        end
      end
    end
    x, y = at(50, 50)
    test.click(x, y)
    waitUntil(test, function() return (test.call("onlr.chosen").paths or {})[1] == "aaaaaa" end, 2)
    test.call("onlr.toolShape")
    fx, fy = at(72, 56)
    tx, ty = at(104, 56)
    test.drag(fx, fy, tx, ty)
    waitText("width = 64,")
    save(test)
    local shape = shapeOf("aaaaaa")
    check(shape.width == 64 and shape.height == nil and shape.origin == nil, "the right edge widens A:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    fx, fy = at(40, 40)
    tx, ty = at(8, 8)
    test.drag(fx, fy, tx, ty)
    waitText("width = 64,")
    save(test)
    shape = shapeOf("aaaaaa")
    check(shape.width == 64 and shape.height == 64 and shape.origin and shape.origin.x == 32 and shape.origin.y == 32,
      "the top left corner moves the origin:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    -- Shift on a corner keeps the proportions: the height grows by as much as the width, which grew more
    fx, fy = at(72, 72)
    tx, ty = at(104, 80)
    test.drag(fx, fy, tx, ty, "Shift")
    waitText("width = 64,")
    save(test)
    shape = shapeOf("aaaaaa")
    check(shape.width == 64 and shape.height == 64 and shape.origin == nil, "Shift keeps the shape's proportions:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    -- the Shape tool on a node whose shape is a rectangle drags the shape's edges
    test.call("onlr.toolShape")
    fx, fy = at(72, 56)
    tx, ty = at(104, 56)
    test.drag(fx, fy, tx, ty)
    waitText("width = 64,")
    save(test)
    shape = shapeOf("aaaaaa")
    check(shape.width == 64 and shape.origin == nil, "the Shape tool widens A's shape:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    test.call("onlr.toolMove")
    save(test)
    check(read("nodes/start.lua") == start, "the shape's changes are undone")

    -- an image dropped into the node view makes a node with a sprite of it
    x, y = at(100, 150)
    local folder = help.here(test)
    test.dropFiles(x, y, { folder .. "images/coin.png" })
    waitUntil(test, function() return test.panel(panelOf(test, "onlr.view")).unsaved == true end, 2)
    test.match(test.panel(panelOf(test, "onlr.view")), { unsaved = true })
    save(test)
    local dropped = read("nodes/start.lua")
    check(dropped:find('name = "Coin",\n      posX = 100,\n      posY = 150,'), "the dropped image is a node:\n" .. dropped)
    check(dropped:find('image = "images/coin.png"'), "with a sprite of the image")
    do
      -- the image field's dialog starts at the image that the field holds, in the project (DESIGN 13.4)
      local browse
      waitUntil(test, function()
        for key in pairs(test.panel(panelOf(test, "onlr.inspector")).test.rects or {}) do
          browse = key:match("onlr%.sprite:image:browse$") and key or browse
        end
        return browse ~= nil
      end, 4)
      check(browse ~= nil, "the sprite's image has its dialog's button")
      if browse then
        local box, r = test.rect(panelOf(test, "onlr.inspector")), test.panel(panelOf(test, "onlr.inspector")).test.rects[browse]
        test.click(box.x + r.x + r.width / 2, box.y + r.y + r.height / 2)
        waitUntil(test, function()
          return test.fileDialog() ~= nil
        end, 4)
        local shown = test.fileDialog()
        local location = shown and shown.location or ""
        -- the systems' open dialogs start in a folder, which OpenECS gives for a file (OpenECS DESIGN 7.7)
        check(location:sub(-#"/images/") == "/images/", "the image's dialog starts in the image's folder: " .. location)
        if shown then
          test.fileDialog({})
        end
      end
    end
    -- the Shape tool scales a node without a shape by its bounds: the coin's left edge, dragged 16 to the left,
    -- doubles its width, and its right edge stays (DESIGN 13.3)
    local coinY = tonumber(dropped:match('name = "Coin",\n      posX = 100,\n      posY = (%d+),'))
    x, y = at(108, coinY + 8)
    test.click(x, y)
    waitUntil(test, function()
      local p = test.call("onlr.chosen").paths or {}
      return #p == 1 and p[1] ~= "aaaaaa" and p[1] ~= "bbbbbb"
    end, 2)
    test.call("onlr.toolShape")
    fx, fy = at(100, coinY + 8)
    tx, ty = at(84, coinY + 8)
    test.drag(fx, fy, tx, ty)
    waitText("sclX = 2,")
    save(test)
    check(read("nodes/start.lua"):find('name = "Coin",\n      posX = 84,\n      posY = ' .. coinY .. ',\n      sclX = 2,'),
      "the left edge doubles the coin's width:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    fx, fy = at(116, coinY + 16)
    tx, ty = at(132, coinY + 20)
    test.drag(fx, fy, tx, ty, "Shift")
    waitText("sclX = 2,")
    save(test)
    check(read("nodes/start.lua"):find('name = "Coin",\n      posX = 100,\n      posY = ' .. coinY .. ',\n      sclX = 2,\n      sclY = 2,'),
      "Shift scales the coin alike on both axes:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    test.call("onlr.toolMove")
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "the drop is undone")

    -- an image from outside the project is copied in first, into images/, after asking (DESIGN 13.4)
    local outside = folder .. "../gem_nodeview.png"
    local copy = assert(io.open(outside, "wb"))
    copy:write(read("images/coin.png"))
    copy:close()
    os.remove("images/gem_nodeview.png")
    test.dropFiles(x, y, { outside })
    test.match(test.dialog(), { title = "Copy into the project" }, "a file from outside asks")
    test.key("Return")
    waitText('image = "images/gem_nodeview.png"')
    save(test)
    check(read("images/gem_nodeview.png") == read("images/coin.png"), "the copy is in images/")
    check(read("nodes/start.lua"):find('image = "images/gem_nodeview.png"'), "and the sprite names it:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save(test)
    os.remove("images/gem_nodeview.png")
    os.remove(outside)
    check(read("nodes/start.lua") == start, "the drop from outside is undone")

    -- the Shape tool's points (DESIGN 13.3): A becomes a polygon, whose points have handles. A double click adds a point after the
    -- last, also beside the shape, and one on the line between two points adds it between them; Delete removes the point clicked last.
    local function pointsIn(text, id)
      local tree = assert(load(text))()
      for _, node in ipairs(tree.children) do
        if node.id == id then
          local list = {}
          for _, p in ipairs(node.components.onlr.shape.points or {}) do
            list[#list + 1] = ("%g,%g"):format(p.x, p.y)
          end
          return table.concat(list, " "), #list
        end
      end
      return "", 0
    end
    local function pointsOf(id)
      return (pointsIn(read("nodes/start.lua"), id))
    end
    test.click(at(56, 56))
    waitUntil(test, function()
      return test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:onlr.shape:kind"] ~= nil
    end, 2)
    test.click(help.inspected(test, "aaaaaa:onlr.shape:kind", 0.5))
    for _, letter in ipairs({ "p", "o", "l", "y" }) do
      test.key(letter)
    end
    test.key("Return")
    check(waitText('kind = "polygon"'), "shape switches to polygon")
    test.call("onlr.toolShape")
    local function doubleClick(px2, py2, wantCount)
      local sx, sy = at(px2, py2)
      test.click(sx, sy)
      test.click(sx, sy)
      check(waitUntil(test, function()
        local _, n = pointsIn(test.call("onlr.text", "nodes/start.lua"), "aaaaaa")
        return n == wantCount
      end, 4), "double click adds point #" .. wantCount)
    end
    doubleClick(40, 40, 1)
    doubleClick(40, 140, 2)
    doubleClick(100, 140, 3)
    doubleClick(40, 90, 4)
    save(test)
    check(pointsOf("aaaaaa") == "0,0 0,50 0,100 60,100", "double clicks add points, and one on a line between two:\n" .. read("nodes/start.lua"))
    test.click(at(100, 140))
    test.key("Delete")
    waitUntil(test, function()
      local _, n = pointsIn(test.call("onlr.text", "nodes/start.lua"), "aaaaaa")
      return n == 3
    end, 2)
    save(test)
    check(pointsOf("aaaaaa") == "0,0 0,50 0,100", "Delete removes the point clicked last:\n" .. read("nodes/start.lua"))
    for _ = 1, 6 do
      test.key("Ctrl+Z")
    end
    test.call("onlr.toolMove")
    save(test)
    check(read("nodes/start.lua") == start, "the points and the kind are undone:\n" .. read("nodes/start.lua"))

    -- a right click in the node view's empty space opens its menu, whose first entry adds a node at the pointer (DESIGN 13.3)
    local ex, ey = at(320, 300)
    test.click(ex, ey, 3)
    test.key("Return")
    save(test)
    local added = read("nodes/start.lua")
    check(added:find("posX = 320,\n%s*posY = 300"), "Add Node Here puts the node at the pointer:\n" .. added)
    test.key("Ctrl+Z")
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "the added node is undone")

    -- F fits the view to the chosen node: node A's red square fills its middle, at a greater zoom
    local tree = test.rect(panelOf(test, "onlr.hierarchy"))
    local function row(i)
      return tree.x + 60, tree.y + 71 + 21 * (i - 1)
    end
    local function viewState()
      local f = test.panel(panelOf(test, "onlr.view")).test
      return { x = f.x, y = f.y, zoom = f.zoom }
    end
    local function waitGlided()
      local prev = viewState()
      waitUntil(test, function()
        test.wait(0.05)
        local cur = viewState()
        local still = math.abs(cur.x - prev.x) < 0.001 and math.abs(cur.y - prev.y) < 0.001 and math.abs(cur.zoom - prev.zoom) < 0.001
        prev = cur
        return still
      end, 5)
      return prev
    end
    test.click(at(56, 56))
    test.key("F")
    check(waitUntil(test, function()
      local f = test.panel(panelOf(test, "onlr.view")).test
      return f.zoom > 2
    end, 10), "F starts zooming in on the chosen node")
    local fitted = waitGlided()
    check(fitted.zoom > 2, "F zooms in on the chosen node: " .. tostring(fitted.zoom))
    check(waitUntil(test, function()
      return test.pixel(view.x + view.width / 2, view.y + view.height / 2) == "#FF0000"
    end, 5), "and centres it")
    -- F also frames a node chosen in the node hierarchy, with the focus there: B, which lies apart from A, moves the view
    local onA = { x = fitted.x, y = fitted.y }
    local rx, ry = row(3)
    test.click(rx, ry)
    test.key("F")
    check(waitUntil(test, function()
      local f = test.panel(panelOf(test, "onlr.view")).test
      return f.x ~= onA.x or f.y ~= onA.y
    end, 10), "F in the node hierarchy starts framing B")
    fitted = waitGlided()
    -- a double click on a node in the node hierarchy frames it, as F does, gliding there (DESIGN 13.3): A again, then Return frames B
    local function nearView(to)
      local now = test.panel(panelOf(test, "onlr.view")).test
      return math.abs(now.x - to.x) < 0.01 and math.abs(now.y - to.y) < 0.01
    end
    local onB = { x = fitted.x, y = fitted.y }
    test.wait(0.5)
    rx, ry = row(2)
    test.click(rx, ry)
    test.click(rx, ry)
    check(not nearView(onA), "the double click's frame glides, so it is not there at once")
    check(waitUntil(test, function() return nearView(onA) end, 10), "a double click in the node hierarchy frames A")
    test.wait(0.5)
    rx, ry = row(3)
    test.click(rx, ry)
    test.key("Return")
    check(waitUntil(test, function() return nearView(onB) end, 10), "Return in the node hierarchy frames B")

    -- a view may close while it still glides, as with Ctrl+W right after F
    test.wait(0.5)
    local closing = panelOf(test, "onlr.view")
    test.click(view.x + view.width / 2, view.y + view.height / 2)
    test.key("F")
    test.call("ecs.layout.close")
    test.wait(0.4)
    for _, panel in ipairs(test.panels()) do
      check(panel.id ~= closing, "a node view closes while it glides")
    end
    help.noFault(test)
  end,
}
