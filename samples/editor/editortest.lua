-- The editor's test (DESIGN 16): an OpenECS test that opens this sample, acts as a user would, and checks the files
-- that the editor writes. test.sh runs it on a copy of the sample, in build/tests/work/editor/,
-- and each editortest_<part>.lua beside it, a part of its own on a copy of its own, such as build/tests/work/editor-git/.

local help = dofile("editorhelp.lua")
local read, check, panelOf, showTab, le, smallestExe = help.read, help.check, help.panelOf, help.showTab, help.le, help.smallestExe

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    local start, outer = read("nodes/start.lua"), read("nodes/outer.lua")
    -- the editor starts with no warning of fs in the console, as a listed folder that is not there gives (DESIGN 13.11)
    test.match((test.panel(panelOf(test, "console.log")).test.sources or {}).fs, nil, "the editor lists no folder that is not there")

    -- ONLR's packages, which the editor reads to offer a newer one (DESIGN 11.2): each has its own version, and one that wraps a library,
    -- which its library/ holds, or ports a library's shaders, as moonshine's effects, names the library's version, source and licence
    -- in library; the engine wraps none
    for _, name in ipairs({ "anim8", "astar", "audio", "baton", "binser", "bump", "flux", "moonshine", "onlr", "particles", "physics", "shadows", "smiti18n", "statemachine", "suit", "tick" }) do
      local text = read("../../../../packages/" .. name .. "/manifest.lua")
      local chunk = load(text, name, "t", {})
      local ok, manifest = pcall(assert(chunk, name .. "'s manifest loads"))
      check(ok and type(manifest) == "table" and manifest.name == name and manifest.source == nil, name .. "'s manifest")
      check(type(manifest.version) == "string" and manifest.version:match("^%d+%.%d+%.%d+$"), name .. "'s version is the package's own")
      local wraps = name ~= "onlr" and (read("../../../../packages/" .. name .. "/init.lua") ~= "" or manifest.effects ~= nil)
      check((manifest.library ~= nil) == wraps, name .. (wraps and " names its library" or " names no library"))
      check(not wraps or (manifest.library.version and manifest.library.source and manifest.library.license), name .. "'s library")
    end
    -- the link's two ends write and read messages with one file, runner/wire.lua, so they never write them each in its own way
    -- (DESIGN 12.2)
    for _, name in ipairs({ "link.lua", "runner/link.lua" }) do
      local text = read("../../../../plugins/onlr/" .. name)
      check(text:find("wire.lua", 1, true) or text:find('part("wire")', 1, true), name .. " loads wire.lua")
      check(not text:find("function link.write", 1, true) and not text:find('"^(%d+) (%d+)', 1, true), name .. " writes no message itself")
    end
    local view = test.rect(panelOf(test, "onlr.view"))
    -- A node view starts with the world's point -40, -40 at its top left, at a zoom of 1.
    local function at(x, y)
      return view.x + x + 40, view.y + y + 40
    end
    local file
    -- Saving writes every changed file before Ctrl+S is handled, so the file is read right after it
    local function save()
      test.key("Ctrl+S")
      test.wait()
    end
    -- Waits until condition gives true, at most seconds (10 if left out), and gives whether it did: the editor sees a change on disk
    -- and the preview, another process, answers in their own time, so a check waits for what it checks, not for a fixed time that a
    -- slower computer outlasts
    local function waitUntil(condition, seconds)
      for _ = 1, (seconds or 10) / 0.05 do
        if condition() then
          return true
        end
        test.wait(0.05)
      end
      return condition() and true or false
    end
    -- Lets the editor read a change on disk that nothing shows, such as a file put back as the editor holds it: fs's watch reads
    -- changes ten times a second, and the editor reads them 0.05 seconds after the first (DESIGN 13.6)
    local function settle()
      test.wait(0.5)
    end
    -- the preview starts, and answers what the types declare: node A's red square shows, which takes longer
    -- on a slow computer
    waitUntil(function()
      return test.pixel(at(56, 56)) == "#FF0000"
    end, 20)
    test.wait(0.5)
    test.match(test.panel(panelOf(test, "onlr.view")), { title = "start.lua", unsaved = false })
    -- the editor keeps its session, so it starts again with this project, its panels and their locks (DESIGN 13.2)
    test.match(test.setting("ecs.keepSession"), true, "the editor keeps its session")
    -- a new console shows the game's prints, which are info: OpenECS-std's console starts at Warning, and the preset sets Info (DESIGN 12.1, 13.1)
    test.match(test.setting("console.show"), "Info", "the console starts at Info")
    -- the pivot starts at Own middle (DESIGN 13.3); the test's places of the gizmo are of Own place, which it chooses
    test.match(test.call("onlr.setting", "pivot"), "bounds", "the pivot starts at Own middle")
    test.call("onlr.pivotOwn")
    local kept = test.session().pluginState.onlr.state
    check(kept.folder and kept.folder:find("editor/$"), "the session holds the project: " .. tostring(kept.folder))
    -- the projects opened last are ONLR's own, in its data folder, not the session's, so a project's session keeps them (DESIGN 13.2)
    check(test.call("onlr.recent")[1] == kept.folder and kept.recent == nil, "the projects opened last: " .. tostring(test.call("onlr.recent")[1]))
    -- the title bar holds the editor's menus, then the core's Panel and Window, and one button, the search's box at the right: Play,
    -- Pause and Step are in the Game bar (DESIGN 13.2, 13.8)
    local parts = {}
    for _, part in ipairs(test.titleBar()) do
      if part.kind == "menu" or part.kind == "button" then
        parts[#parts + 1] = { kind = part.kind, label = part.label, rect = part.rect }
      end
    end
    test.match(#parts, 6, "the title bar has its five menus and the search's box")
    test.match(parts, {
      { kind = "menu", label = "File" }, { kind = "menu", label = "Edit" }, { kind = "menu", label = "Game" },
      { kind = "menu", label = "Panel" }, { kind = "menu", label = "Window" },
      { kind = "button", label = "Search everything" },
    })
    -- the menus' entries have short names (similar to Unity): Undo and Redo, not the history's descriptions, and the Game menu's names say
    -- what they act on
    local function menuLabels(part)
      test.click(part.rect.x + part.rect.width / 2, part.rect.y + part.rect.height / 2)
      test.wait(0.2)
      local labels = {}
      for _, entry in ipairs(test.menu() or {}) do
        labels[#labels + 1] = entry.label
      end
      test.key("Escape")
      test.wait(0.2)
      return table.concat(labels, ", ")
    end
    local edit, game = menuLabels(parts[2]), menuLabels(parts[3])
    check(edit:find("^Undo, Redo, Copy"), "the Edit menu starts with Undo and Redo: " .. edit)
    check(game:find("Play this node", 1, true) and game:find("Restart LÖVE link", 1, true), "the Game menu: " .. game)
    do
      -- Panel lists the panel types in a submenu for each folder, onlr then std, and in each by category, with a bullet on each type
      -- open in the current workspace; Window holds the layout's entries alone (DESIGN 13.1, 13.2)
      local function entries()
        local byLabel, order = {}, {}
        for i, entry in ipairs(test.menu() or {}) do
          byLabel[entry.label] = { at = i, keys = entry.keys }
          order[#order + 1] = entry.label
        end
        return byLabel, table.concat(order, ", ")
      end
      test.click(parts[4].rect.x + parts[4].rect.width / 2, parts[4].rect.y + parts[4].rect.height / 2)
      test.wait(0.2)
      local _, folders = entries()
      test.choose("onlr")
      local _, categories = entries()
      test.choose("Node")
      local node, nodes = entries()
      test.key("Escape")
      test.choose("Project")
      local project, projects = entries()
      for _ = 1, 3 do
        test.key("Escape")
      end
      test.wait(0.2)
      check(folders == "onlr, std", "the Panel menu's folders: " .. folders)
      check(categories == "Graphs, Node, Project, Tiles, Toolbars", "ONLR's categories: " .. categories)
      check(nodes == "Inspector, Node hierarchy, Node view, Search" and projects == "Export, Packages, Project settings, Start",
        "Node's and Project's panels: " .. nodes .. "; " .. projects)
      check(node.Inspector.keys == "\u{2022}" and project["Project settings"].keys == nil, "open panel types in Node are marked with a bullet")
      local window = menuLabels(parts[5])
      check(not window:find("Project settings", 1, true) and not window:find("Export", 1, true), "the Window menu: " .. window)
    end
    -- the preset puts the asset viewer under the inspector, in the same column
    local inspector, viewer = test.rect(panelOf(test, "onlr.inspector")), test.rect(panelOf(test, "viewer.file"))
    check(math.abs(viewer.x - inspector.x) < 2 and viewer.y > inspector.y + inspector.height - 2, "the asset viewer is under the inspector")
    -- the Edit workspace as the owner drew it (DESIGN 13.1): the hierarchy, 290 of 2000, at the left; Transform and Game side by side in a
    -- row of 40 over the node view; the files and the console under both; Action, the inspector and the viewer, 440 of 2000, at the right
    do
      local function at(type)
        return test.rect(panelOf(test, type))
      end
      local function hidden(type)
        return not pcall(test.rect, panelOf(test, type))
      end
      local hierarchy, transform, gameBar, view, files, action = at("onlr.hierarchy"), at("onlr.transform"), at("onlr.game"), at("onlr.view"),
        at("files.tree"), at("onlr.action")
      local overlays = at("onlr.overlays")
      -- the columns keep the owner's proportions of 2000 across, 290, 1270 and 440, at the preset's 1920
      local across = hierarchy.width + transform.width + gameBar.width + overlays.width + inspector.width
      check(math.abs(hierarchy.width / across - 0.145) < 0.01 and math.abs(inspector.width / across - 0.22) < 0.01
        and action.width == inspector.width, "the columns' widths: " .. hierarchy.width .. ", " .. inspector.width)
      check(transform.height == 40 and gameBar.height == 40 and transform.y == gameBar.y and gameBar.x > transform.x + transform.width - 2,
        "Transform and Game share a row of 40")
      check(overlays.height == 40 and overlays.y == gameBar.y and overlays.x > gameBar.x + gameBar.width - 2, "Overlays is at the Game bar's right")
      check(view.y >= transform.y + 40 and math.abs(view.x - transform.x) < 2, "the node view is under them")
      check(files.y >= view.y + view.height and files.y >= hierarchy.y + hierarchy.height and math.abs(files.x - hierarchy.x) < 2
        and files.x + files.width >= view.x + view.width - 2, "the files panel is under the hierarchy and the node view, across both")
      check(hidden("console.log") and hidden("history.list"), "the console and the history are tabs behind the files and the inspector")
      check(action.y + action.height <= inspector.y + 1 and math.abs(action.height - 40) <= 1, "Action is over the inspector: " .. action.height)
    end
    -- the rest of the test clicks far down the inspector, which gets the whole column back when the viewer closes
    test.click(viewer.x + viewer.width / 2, viewer.y + viewer.height / 2)
    test.call("ecs.layout.close")
    test.wait(0.2)
    -- opening a project that lacks LÖVE's definitions, as the sample does, gives it them, for a code editor
    check(read(".onlr/love2d/love.lua"):find("---@class love", 1, true), "the project holds LÖVE's definitions")

    -- a drag with the move tool moves the node under the pointer, as one change
    local x, y = at(70, 70)
    test.drag(x, y, x + 64, y + 32)
    test.wait(0.3)
    test.match(test.panel(panelOf(test, "onlr.view")), { unsaved = true })
    save()
    local moved = read("nodes/start.lua")
    check(moved == start:gsub("posX = 40,\n      posY = 40,", "posX = 104,\n      posY = 72,"), "a moved node changes its two lines only:\n" .. moved)
    test.match(test.panel(panelOf(test, "onlr.view")), { unsaved = false })

    -- undoing it gives the file's first text again: the same table always gives the same text
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "undo and save give the first text again")

    -- Ctrl+Z, Ctrl+Y and Ctrl+S act in the whole editor, also while a panel that is not ONLR's has the focus, as the console
    test.key("Ctrl+Y")
    -- the console is a tab behind the files panel
    local log = showTab(test, "console.log", "files.tree", 120)
    test.click(log.x + log.width / 2, log.y + log.height / 2)
    test.key("Ctrl+S")
    test.wait(0.2)
    check(read("nodes/start.lua") == moved, "Ctrl+Y and Ctrl+S in the console redo and save the move")
    test.key("Ctrl+Z")
    test.key("Ctrl+S")
    test.wait(0.2)
    check(read("nodes/start.lua") == start, "Ctrl+Z and Ctrl+S in the console undo and save")

    -- with Ctrl held, a drag snaps to the grid of 32, though snapping is off
    x, y = at(70, 70)
    test.drag(x, y, x + 50, y + 20, "Ctrl")
    test.wait(0.3)
    save()
    check(read("nodes/start.lua"):find("posX = 96,\n      posY = 64,"), "Ctrl snaps the drag:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save()
    do
      -- the grid's Y multiplier of 0.5 makes cells of 32 by 16 (DESIGN 13.3): the node view draws a line at 16 down, which a grid of
      -- 32 has not, and none at 16 across; a drag 50 across and 14 down snaps to 96, 48, where a cell of 32 would give 64
      local function lineAt(wx, wy)
        return test.pixel(at(wx, wy)) ~= test.pixel(at(wx + 4, wy + 4))
      end
      check(not lineAt(10, 16), "a grid of 32 draws no line at 16")
      test.call("onlr.setSetting", "gridY", 0.5)
      test.wait(0.2)
      check(lineAt(10, 16) and not lineAt(16, 10), "a Y multiplier of 0.5 draws a line at 16 down only")
      x, y = at(70, 70)
      test.drag(x, y, x + 50, y + 14, "Ctrl")
      test.wait(0.3)
      save()
      check(read("nodes/start.lua"):find("posX = 96,\n      posY = 48,"), "the move snaps to a cell of 32 by 16:\n" .. read("nodes/start.lua"))
      test.key("Ctrl+Z")
      save()
      test.call("onlr.setSetting", "gridY", 1)
    end
    do
      -- Shift held in a move keeps it to the axis that the pointer went farther along, as the owner chose on 2026-12-04 (DESIGN 13.3): a
      -- drag 64 across and 20 down moves A along x alone
      x, y = at(70, 70)
      test.drag(x, y, x + 64, y + 20, "Shift")
      test.wait(0.3)
      save()
      check(read("nodes/start.lua") == start:gsub("posX = 40,\n      posY = 40,", "posX = 104,\n      posY = 40,"), "Shift keeps the move to x:\n" .. read("nodes/start.lua"))
      test.key("Ctrl+Z")
      save()
      -- a click on empty space chooses nothing, with every tool; the Shape tool waits for a double click's second press first
      local function chosenCount()
        return #((test.call("onlr.chosen") or {}).paths or {})
      end
      check(chosenCount() == 1, "A is chosen")
      test.click(at(400, 300))
      test.wait(0.2)
      check(chosenCount() == 0, "a click on empty space chooses nothing")
      test.click(at(70, 70))
      test.call("onlr.toolShape")
      test.click(at(400, 300))
      test.wait(0.8)
      check(chosenCount() == 0, "with the Shape tool too, once the time of a double click has passed")
      test.call("onlr.toolMove")
      test.click(at(70, 70))
      test.wait(0.2)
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
      test.wait(0.2)
      check(not gridLine(), "the grid is left out")
      test.call("onlr.toggleOverlay", "frame")
      test.wait(0.2)
      check(frameLine() ~= framed, "the window's frame is left out")
      local bar, barState = test.rect(panelOf(test, "onlr.overlays")), test.panel(panelOf(test, "onlr.overlays")).test
      check(barState.grid.on == false and barState.frame.on == false and barState.gizmos.on == true, "the bar shows Grid and Frame off")
      local motion = barState.motion.rect
      test.click(bar.x + motion.x + motion.width / 2, bar.y + motion.y + motion.height / 2)
      test.wait(0.2)
      test.match(test.panel(panelOf(test, "onlr.view")).test.overlays, { grid = false, frame = false, motion = false }, "the view keeps its overlays")
      test.click(bar.x + motion.x + motion.width / 2, bar.y + motion.y + motion.height / 2)
      test.call("onlr.toggleOverlay", "grid")
      test.call("onlr.toggleOverlay", "frame")
      test.wait(0.2)
      check(gridLine() and frameLine() == framed and test.panel(panelOf(test, "onlr.view")).test.overlays == nil, "every overlay shows again")

      -- while Snap is off, the step's field is dimmed and takes no typing, as the owner chose on 2026-12-04 (DESIGN 13.3)
      local transform = test.rect(panelOf(test, "onlr.transform"))
      local field = test.panel(panelOf(test, "onlr.transform")).test.step
      test.click(transform.x + field.x + field.width / 2, transform.y + field.y + field.height / 2)
      test.text("64")
      test.key("Return")
      test.wait(0.2)
      check(test.call("onlr.setting", "grid") == 32, "the step's field takes no typing while Snap is off")
    end

    -- the move tool's arrow along x moves the chosen node along x alone, though the pointer goes down too (DESIGN 13.3)
    x, y = at(80, 40)
    test.drag(x, y, x + 64, y + 32)
    test.wait(0.3)
    save()
    check(read("nodes/start.lua") == start:gsub("posX = 40,\n      posY = 40,", "posX = 104,\n      posY = 40,"), "the arrow moves A along x:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the move along x is undone")
    -- the square between the arrows moves on both axes
    x, y = at(59, 59)
    test.drag(x, y, x + 64, y + 32)
    test.wait(0.3)
    save()
    check(read("nodes/start.lua") == start:gsub("posX = 40,\n      posY = 40,", "posX = 104,\n      posY = 72,"), "the square moves A:\n" .. read("nodes/start.lua"))
    -- a move changes the file's tree in place (DESIGN 13.1), so the next drag starts where A is now, and a drag back gives the first
    -- text
    x, y = at(59 + 64, 59 + 32)
    test.drag(x, y, x - 64, y - 32)
    test.wait(0.3)
    save()
    check(read("nodes/start.lua") == start, "a second drag starts where the first left A:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "both drags are undone")
    -- the instance Part is at 200, 40 by its change, over its base's 0, 0: two drags that end at the base's place take the change out
    x, y = at(210, 50)
    test.drag(x, y, x + 32, y)
    test.wait(0.3)
    save()
    check(read("nodes/start.lua"):find('["p4rt00"] = {\n            posX = 232,\n            posY = 40,', 1, true),
      "a drag moves the instance:\n" .. read("nodes/start.lua"))
    x, y = at(242, 50)
    test.drag(x, y, x - 232, y - 40)
    test.wait(0.3)
    save()
    check(not read("nodes/start.lua"):find("changes", 1, true), "a drag to the base's place takes the change out:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    test.key("Ctrl+Z")
    save()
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
      test.drag(fx, fy, tx, ty)
      test.wait(0.3)
      save()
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
      test.drag(fx, fy, tx, ty)
      test.wait(0.3)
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
    save()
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
      save()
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
    test.wait(0.2)
    check(test.call("onlr.setting", "turnStep") == 40 and test.call("onlr.setting", "grid") == 32, "the bar's field sets the turn's step")
    eighth(120, 40)
    save()
    _, _, ar = place("aaaaaa")
    _, _, pr = place("bbbbbb")
    check(nearly(ar, math.rad(40)) and nearly(pr, math.rad(40)), "the turn snaps to 40 degrees:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save()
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
    test.wait(0.3)
    save()
    local asx, asy = scales("aaaaaa")
    local bsx, bsy = scales("bbbbbb")
    check(near(asx, 2) and near(asy, 1) and near(bsx, 2) and near(bsy, 1), "the x grip scales x alone:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    -- with Snap on and a scale's step of 0.25, a drag to 1.8 puts B's Scale X, which leads, on 1.75, and A's too (DESIGN 13.3)
    test.call("onlr.setSetting", "snap", true)
    test.call("onlr.setSetting", "scaleStep", 0.25)
    tx, ty = at(210, 46)
    test.drag(fx, fy, tx, ty)
    test.wait(0.3)
    save()
    asx = scales("aaaaaa")
    bsx = scales("bbbbbb")
    check(nearly(asx, 1.75) and nearly(bsx, 1.75), "the scale snaps to 1.75:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    test.call("onlr.setSetting", "snap", false)
    fx, fy = at(120, 90)
    tx, ty = at(126, 140)
    test.drag(fx, fy, tx, ty)
    test.wait(0.3)
    save()
    asx, asy = scales("aaaaaa")
    bsx, bsy = scales("bbbbbb")
    check(near(asx, 1) and near(asy, 2) and near(bsx, 1) and near(bsy, 2), "the y grip scales y alone:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    test.call("onlr.toolMove")
    save()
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
    test.wait(0.2)
    test.call("onlr.toolShape")
    fx, fy = at(72, 56)
    tx, ty = at(104, 56)
    test.drag(fx, fy, tx, ty)
    test.wait(0.3)
    save()
    local shape = shapeOf("aaaaaa")
    check(shape.width == 64 and shape.height == nil and shape.origin == nil, "the right edge widens A:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    fx, fy = at(40, 40)
    tx, ty = at(8, 8)
    test.drag(fx, fy, tx, ty)
    test.wait(0.3)
    save()
    shape = shapeOf("aaaaaa")
    check(shape.width == 64 and shape.height == 64 and shape.origin and shape.origin.x == 32 and shape.origin.y == 32,
      "the top left corner moves the origin:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    -- the Shape tool on a node whose shape is a rectangle drags the shape's edges
    test.call("onlr.toolShape")
    fx, fy = at(72, 56)
    tx, ty = at(104, 56)
    test.drag(fx, fy, tx, ty)
    test.wait(0.3)
    save()
    shape = shapeOf("aaaaaa")
    check(shape.width == 64 and shape.origin == nil, "the Shape tool widens A's shape:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    test.call("onlr.toolMove")
    save()
    check(read("nodes/start.lua") == start, "the shape's changes are undone")

    -- the inspector shows the chosen node: a new name, typed in its Name field and ended with Return, is one change
    x, y = at(70, 70)
    test.click(x, y)
    test.wait(0.2)
    local inspector = test.rect(panelOf(test, "onlr.inspector"))
    test.click(inspector.x + 200, inspector.y + 76)
    test.key("Ctrl+A")
    test.text("Hero")
    test.key("Return")
    test.wait(0.2)
    test.click(x, y)
    save()
    check(read("nodes/start.lua") == start:gsub('name = "A"', 'name = "Hero"'), "the inspector renames the node:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the name is undone")
    -- two names typed within history.mergeTime are one record, so one undo gives the name before both back (DESIGN 13.6); the test
    -- makes the time long, as a build with the sanitizers draws the window of 1920 by 1080 slowly
    test.setSetting("history.mergeTime", 5)
    for _, name in ipairs({ "Hero", "Champion" }) do
      test.click(inspector.x + 200, inspector.y + 76)
      test.key("Ctrl+A")
      test.text(name)
      test.key("Return")
    end
    test.wait(0.2)
    test.click(x, y)
    save()
    check(read("nodes/start.lua") == start:gsub('name = "A"', 'name = "Champion"'), "both names are typed:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "one undo takes back both names:\n" .. read("nodes/start.lua"))
    test.setSetting("history.mergeTime", nil)
    test.wait(1.1)

    -- a node's own field that differs from its default has a reset, as a property has: A's Position X of 40 goes back to 0, as one
    -- change, and its Name, which has no default, has none (DESIGN 13.4)
    do
      local rects = test.panel(panelOf(test, "onlr.inspector")).test.rects
      -- Position's x, y and z are one row, as Scale's x and y are (DESIGN 13.4)
      check(rects["aaaaaa:posX"] and rects["aaaaaa:posY"] and rects["aaaaaa:z"] and rects["aaaaaa:posX"].y == rects["aaaaaa:posY"].y
        and rects["aaaaaa:posY"].y == rects["aaaaaa:z"].y and rects["aaaaaa:sclX"].y == rects["aaaaaa:sclY"].y, "a node's vectors are rows")
      local reset = rects["aaaaaa:posX:default"]
      check(reset ~= nil and rects["aaaaaa:name:default"] == nil and rects["aaaaaa:rot:default"] == nil, "Position has a reset, and Rotation and Name none")
      test.click(inspector.x + reset.x + reset.width / 2, inspector.y + reset.y + reset.height / 2)
      test.wait(0.2)
      save()
      local reset0 = read("nodes/start.lua")
      check(not reset0:find("posX = 40,") and reset0 ~= start, "the reset puts back Position's default:\n" .. reset0)
      test.key("Ctrl+Z")
      save()
      check(read("nodes/start.lua") == start, "one undo takes back the reset:\n" .. read("nodes/start.lua"))
      -- Scale defaults to linked when sclX == sclY: editing sclX updates both sclX and sclY atomically
      local scaleLink = assert(rects["aaaaaa:scaleLink"], "Inspector shows aaaaaa:scaleLink")
      check(scaleLink.y == rects["aaaaaa:sclX"].y, "scaleLink sits on the Scale row")
      local sxRect = rects["aaaaaa:sclX"]
      test.click(inspector.x + sxRect.x + sxRect.width / 2, inspector.y + sxRect.y + sxRect.height / 2)
      test.key("Ctrl+A")
      test.text("2")
      test.key("Return")
      test.wait(0.2)
      save()
      check(read("nodes/start.lua"):find("sclX = 2,") and read("nodes/start.lua"):find("sclY = 2,"),
        "linked Scale scales both sclX and sclY:\n" .. read("nodes/start.lua"))
      test.key("Ctrl+Z")
      save()
      check(read("nodes/start.lua") == start, "one undo restores both sclX and sclY")
      test.click(inspector.x + scaleLink.x + scaleLink.width / 2, inspector.y + scaleLink.y + scaleLink.height / 2)
      test.wait(0.1)
      sxRect = assert(test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:sclX"])
      test.click(inspector.x + sxRect.x + sxRect.width / 2, inspector.y + sxRect.y + sxRect.height / 2)
      test.key("Ctrl+A")
      test.text("3")
      test.key("Return")
      test.wait(0.2)
      save()
      check(read("nodes/start.lua"):find("sclX = 3,") and not read("nodes/start.lua"):find("sclY = 3,"),
        "unlinked Scale changes sclX alone:\n" .. read("nodes/start.lua"))
      test.key("Ctrl+Z")
      save()
      check(read("nodes/start.lua") == start, "unlinked Scale edit is undone")
      scaleLink = assert(test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:scaleLink"])
      test.click(inspector.x + scaleLink.x + scaleLink.width / 2, inspector.y + scaleLink.y + scaleLink.height / 2)
      test.wait(0.1)
    end

    -- a drag sideways on a number in the inspector shows each value in the preview at once, and the file and the history get only the
    -- release's, as one change (DESIGN 13.4): A's Position X dragged 100 units right moves its red square away before the release
    do
      local posX = test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:posX"]
      check(posX ~= nil, "the inspector shows A's Position X")
      local fieldX, fieldY = inspector.x + posX.x + posX.width / 2, inspector.y + posX.y + posX.height / 2
      test.press(fieldX, fieldY)
      test.move(fieldX + 50, fieldY)
      test.move(fieldX + 100, fieldY)
      check(waitUntil(function()
        return test.pixel(at(56, 56)) ~= "#FF0000" and test.pixel(at(156, 56)) == "#FF0000"
      end, 4), "the preview moves A while its Position X is dragged")
      save()
      check(read("nodes/start.lua") == start, "the file waits for the release:\n" .. read("nodes/start.lua"))
      test.release(fieldX + 100, fieldY)
      test.wait(0.2)
      save()
      check(read("nodes/start.lua") == start:gsub("posX = 40,", "posX = 140,", 1), "the release writes the dragged number:\n" .. read("nodes/start.lua"))
      test.key("Ctrl+Z")
      save()
      check(read("nodes/start.lua") == start, "one undo takes back the drag:\n" .. read("nodes/start.lua"))
      check(waitUntil(function()
        return test.pixel(at(56, 56)) == "#FF0000"
      end, 4), "and the preview shows A where it was")
    end

    -- a node of an instance's base is changed by a change of the instance
    x, y = at(208, 112)
    test.drag(x, y, x + 10, y + 20)
    test.wait(0.3)
    save()
    local changed = read("nodes/start.lua")
    check(changed:find('%["t1p000"%] = {\n            posX = 10,\n            posY = 84,\n          },'), "the instance holds the change:\n" .. changed)
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the change of the instance is undone, and its table with it")

    -- deleting a node clears what names it, in every node file, as one change
    x, y = at(136, 56)
    test.click(x, y)
    test.key("Delete")
    test.wait(0.3)
    save()
    local deleted = read("nodes/start.lua")
    check(not deleted:find("bbbbbb"), "the node is gone, and the properties that named it:\n" .. deleted)
    check(deleted:find("speed = 25"), "the node's other values stay")
    local outerNow = read("nodes/outer.lua")
    check(not outerNow:find("bbbbbb"), "another file's change and property that named the node are gone:\n" .. outerNow)
    check(outerNow:find('%["p4rt01/t1p000"%]'), "its other change stays")
    test.key("Ctrl+Z")
    test.wait(0.3)
    save()
    check(read("nodes/start.lua") == start and read("nodes/outer.lua") == outer, "one undo puts both files back")
    -- undoing it opens a view of the file that the change was made in when none shows it, and not of the files that it kept right
    -- (DESIGN 13.6)
    local opened = false
    for _, panel in ipairs(test.panels()) do
      opened = opened or (panel.type == "onlr.view" and panel.title == "outer.lua")
    end
    check(not opened, "the undo opens no view of the other file that it changed")

    -- an image dropped into the node view makes a node with a sprite of it
    x, y = at(100, 150)
    local folder = os.getenv("PWD") .. "/"
    test.dropFiles(x, y, { folder .. "images/coin.png" })
    test.wait(0.3)
    test.match(test.panel(panelOf(test, "onlr.view")), { unsaved = true })
    save()
    local dropped = read("nodes/start.lua")
    check(dropped:find('name = "Coin",\n      posX = 100,\n      posY = %d+,'), "the dropped image is a node:\n" .. dropped)
    check(dropped:find('image = "images/coin.png"'), "with a sprite of the image")
    do
      -- the image field's dialog starts at the image that the field holds, in the project (DESIGN 13.4)
      local browse
      waitUntil(function()
        for key in pairs(test.panel(panelOf(test, "onlr.inspector")).test.rects or {}) do
          browse = key:match("onlr%.sprite:image:browse$") and key or browse
        end
        return browse ~= nil
      end, 4)
      check(browse ~= nil, "the sprite's image has its dialog's button")
      if browse then
        local box, r = test.rect(panelOf(test, "onlr.inspector")), test.panel(panelOf(test, "onlr.inspector")).test.rects[browse]
        test.click(box.x + r.x + r.width / 2, box.y + r.y + r.height / 2)
        waitUntil(function()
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
    test.wait(0.2)
    test.call("onlr.toolShape")
    fx, fy = at(100, coinY + 8)
    tx, ty = at(84, coinY + 8)
    test.drag(fx, fy, tx, ty)
    test.wait(0.3)
    save()
    check(read("nodes/start.lua"):find('name = "Coin",\n      posX = 84,\n      posY = ' .. coinY .. ',\n      sclX = 2,'),
      "the left edge doubles the coin's width:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    test.call("onlr.toolMove")
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the drop is undone")

    -- an image from outside the project is copied in first, into images/, after asking (DESIGN 13.4)
    local outside = folder .. "../gem.png"
    local copy = assert(io.open(outside, "wb"))
    copy:write(read("images/coin.png"))
    copy:close()
    os.remove("images/gem.png")
    test.dropFiles(x, y, { outside })
    test.match(test.dialog(), { title = "Copy into the project" }, "a file from outside asks")
    test.key("Return")
    test.wait(0.3)
    save()
    check(read("images/gem.png") == read("images/coin.png"), "the copy is in images/")
    check(read("nodes/start.lua"):find('image = "images/gem.png"'), "and the sprite names it:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save()
    os.remove("images/gem.png")
    os.remove(outside)
    check(read("nodes/start.lua") == start, "the drop from outside is undone")

    -- Ctrl+D duplicates the chosen node: the copy has a new id, and names what the first one names
    x, y = at(70, 70)
    test.click(x, y)
    test.key("Ctrl+D")
    test.wait(0.2)
    save()
    local doubled = read("nodes/start.lua")
    local _, count = doubled:gsub('name = "A"', "")
    check(count == 2, "the node is there twice:\n" .. doubled)
    _, count = doubled:gsub('id = "aaaaaa"', "")
    check(count == 1, "the copy has an id of its own")
    _, count = doubled:gsub('target = "bbbbbb"', "")
    check(count == 2, "the copy names the node that the first one names")
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the copy is undone")

    -- choosing is a record of the history, which marks no file unsaved: after A and then B are chosen, undo chooses A again,
    -- so Delete deletes A; and the copy that Duplicate chose is one record with the copy, so one undo takes both (DESIGN 13.6)
    test.click(x, y)
    local bx, by = at(136, 56)
    test.click(bx, by)
    test.match(test.panel(panelOf(test, "onlr.view")), { unsaved = false }, "choosing marks nothing unsaved")
    test.key("Ctrl+Z")
    test.key("Delete")
    test.wait(0.2)
    save()
    local deleted = read("nodes/start.lua")
    check(not deleted:find('id = "aaaaaa"') and deleted:find('id = "bbbbbb"'), "undo chose A again, which Delete deleted:\n" .. deleted)
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the delete is undone")
    -- the undo chooses A again, as it was chosen before the delete; redo chooses nothing, and undo A again (DESIGN 13.6)
    local function chosenNow()
      return test.panel(panelOf(test, "onlr.hierarchy")).test.chosen
    end
    test.match(chosenNow(), { "aaaaaa" }, "undo chooses the deleted node again")
    test.key("Ctrl+Y")
    test.match(chosenNow(), {}, "redo of the delete chooses nothing")
    test.key("Ctrl+Z")
    test.match(chosenNow(), { "aaaaaa" }, "and undo chooses it again")
    test.click(x, y)
    test.key("Ctrl+D")
    test.key("Ctrl+Z")
    -- Backspace deletes as Delete does (DESIGN 13.9)
    test.key("Backspace")
    save()
    deleted = read("nodes/start.lua")
    check(not deleted:find('id = "aaaaaa"'), "one undo took the copy and its choice, so A was chosen, and Backspace deleted it:\n" .. deleted)
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the delete is undone")

    -- in the node hierarchy, a click chooses a node alone, Ctrl adds a node or takes it out, and Shift chooses the shown nodes from
    -- the last one clicked; the rows are Start, A, B and Part (DESIGN 13.4)
    local tree = test.rect(panelOf(test, "onlr.hierarchy"))
    local function chosen()
      return test.panel(panelOf(test, "onlr.hierarchy")).test.chosen
    end
    local function row(i)
      return tree.x + 60, tree.y + 71 + 21 * (i - 1)
    end
    local rx, ry = row(2)
    test.click(rx, ry)
    test.match(chosen(), { "aaaaaa" }, "a click chooses A")
    rx, ry = row(3)
    test.click(rx, ry, nil, "Ctrl")
    test.match(chosen(), { "bbbbbb", "aaaaaa" }, "Ctrl adds B")
    rx, ry = row(2)
    test.click(rx, ry, nil, "Ctrl")
    test.match(chosen(), { "bbbbbb" }, "Ctrl takes A out")
    rx, ry = row(4)
    test.click(rx, ry, nil, "Shift")
    check(#chosen() == 2 and chosen()[1] == "bbbbbb", "Shift chooses B and Part: " .. table.concat(chosen(), ", "))
    -- Shift+A adds every node under the chosen ones, Part's Tip too, and Ctrl+A chooses every node of the file (DESIGN 13.4)
    test.key("Shift+A")
    local function has(list, path)
      for _, p in ipairs(list) do
        if p == path then
          return true
        end
      end
    end
    local with = chosen()
    check(#with == 3 and has(with, "bbbbbb") and has(with, "p4rt01") and has(with, "p4rt01/t1p000"),
      "Shift+A chooses B, Part and Tip: " .. table.concat(with, ", "))
    test.key("Ctrl+A")
    local all = chosen()
    check(has(all, "aaaaaa") and has(all, "p4rt01/t1p000") and #all > #with, "Ctrl+A chooses every node: " .. table.concat(all, ", "))
    -- Duplicate takes the topmost of the chosen nodes, with all under them, once: with every node chosen that is Start, which is the file's
    -- first node and is not duplicated, so the file stays as it was, and A, B and Part are not copied apart from it
    test.key("Ctrl+D")
    test.wait(0.2)
    save()
    check(read("nodes/start.lua") == start, "Duplicate copies a chosen node's chosen children with it, not again:\n" .. read("nodes/start.lua"))

    -- as in every tree (OpenECS-std DESIGN 5), Right opens the chosen node and Left closes it: Part shows Tip under it
    rx, ry = row(4)
    test.click(rx, ry)
    test.key("Right")
    test.match(test.panel(panelOf(test, "onlr.hierarchy")).test.open, { p4rt01 = true }, "Right opens Part")
    test.key("Left")
    check(not test.panel(panelOf(test, "onlr.hierarchy")).test.open.p4rt01, "Left closes it")
    test.wait(0.5)

    -- H hides the chosen node in the node view, and L locks it there: a click in the view chooses neither. The marks are the
    -- project's settings, not the node file's, and H and L again take them off (DESIGN 13.3, 13.4)
    local function settings()
      return read(".onlr/editor.lua")
    end
    rx, ry = row(2)
    test.click(rx, ry)
    test.key("H")
    test.wait(0.2)
    check(settings():find('hidden = {%s*%["nodes/start.lua"%] = {%s*aaaaaa = true'), "H hides A:\n" .. settings())
    local vx, vy = at(70, 70)
    test.click(vx, vy)
    test.match(chosen(), {}, "a hidden node is not chosen in the view: " .. table.concat(chosen(), ","))
    test.click(rx, ry)
    test.key("H")
    test.key("L")
    test.wait(0.2)
    check(settings():find('locked = {%s*%["nodes/start.lua"%] = {%s*aaaaaa = true') and not settings():find("hidden = {%s*%["),
      "H shows A again, and L locks it:\n" .. settings())
    test.click(vx, vy)
    test.match(chosen(), {}, "a locked node is not chosen in the view")
    test.click(rx, ry)
    test.key("L")
    test.wait(0.2)
    test.click(vx, vy)
    test.match(chosen(), { "aaaaaa" }, "an unlocked node is chosen again")
    -- each row has an eye and a lock at its end, which a click turns as H and L do, and which choose nothing; they are icons, as
    -- square as the row is high, not words
    local function markAt(id)
      local r = assert(test.panel(panelOf(test, "onlr.hierarchy")).test.marks[id], "the node hierarchy shows " .. id)
      return tree.x + r.x + r.width / 2, tree.y + r.y + r.height / 2
    end
    for _, mark in ipairs({ "hidden", "locked" }) do
      local r = test.panel(panelOf(test, "onlr.hierarchy")).test.marks["bbbbbb:" .. mark]
      check(r.width <= r.height + 1, "B's " .. mark .. " mark is an icon, " .. r.width .. " wide and " .. r.height .. " high")
    end
    test.click(markAt("bbbbbb:hidden"))
    test.wait(0.2)
    check(settings():find('hidden = {%s*%["nodes/start.lua"%] = {%s*bbbbbb = true'), "a click on B's eye hides it:\n" .. settings())
    test.match(chosen(), { "aaaaaa" }, "and chooses nothing")
    test.click(markAt("bbbbbb:hidden"))
    test.wait(0.2)
    check(not settings():find("bbbbbb = true"), "another click shows it again:\n" .. settings())
    check(read("nodes/start.lua") == start, "the marks leave the node file as it was")

    -- the search shows the nodes whose name holds the text, and with t:, those with a component of a type: thing is on A, B
    -- and Part's Tip, so Start, A, B, Part and Tip show, opened
    test.click(tree.x + 150, tree.y + 42)
    test.text("t:thing")
    test.wait(0.2)
    rx, ry = row(5)
    test.click(rx, ry)
    test.match(chosen(), { "p4rt01/t1p000" }, "the search shows Tip, under Part, opened")
    test.click(tree.x + 150, tree.y + 42)
    test.key("Ctrl+A")
    test.key("Backspace")
    test.key("Return")
    test.wait(0.2)

    -- The inspector's rows are found by their ids, whose rectangles the inspector saves (DESIGN 16), as A's "aaaaaa:thing:speed".
    -- A row outside the inspector's view is brought into it with the wheel, as a user scrolls.
    local function inspected(id, across, down)
      local panel = panelOf(test, "onlr.inspector")
      local box = test.rect(panel)
      for _ = 1, 40 do
        local r = test.panel(panel).test.rects[id]
        check(r ~= nil, "the inspector shows " .. id)
        local y = box.y + r.y + r.height * (down or 0.5)
        if y >= box.y + box.height - 4 then
          test.wheel(box.x + box.width / 2, box.y + box.height / 2, -1)
        elseif y <= box.y + 4 then
          test.wheel(box.x + box.width / 2, box.y + box.height / 2, 1)
        else
          return box.x + r.x + r.width * (across or 0.5), y
        end
        test.wait(0.05)
      end
      error(id .. " is not brought into the inspector's view")
    end
    -- a click on a component's heading folds it, and another opens it, for every node with one
    local function fold(id)
      test.click(inspected(id .. ":heading", 0.2))
      test.wait(0.2)
    end

    -- a component's menu in the inspector copies its values, and pastes them onto the same type of another node, as one
    -- change: A's thing onto B's; Up goes round from the first entry to the last, Remove Component, then skips Paste while
    -- nothing is copied
    rx, ry = row(2)
    test.click(rx, ry)
    test.wait(0.2)
    local hx, hy = inspected("aaaaaa:thing:heading", 0.2)
    -- the heading shows where its type comes from, its file's picture, and its tooltip names the file (DESIGN 13.4)
    test.move(hx, hy)
    check(waitUntil(function()
      local tip = test.tooltip()
      return tip ~= nil and tip.text == "A test component with every property kind. From components/thing.lua"
    end, 4), "the heading's tooltip names its file: " .. tostring(test.tooltip() and test.tooltip().text))
    -- and its Open button, at the heading's right, opens the script where it is edited
    test.move(inspected("aaaaaa:thing:open"))
    check(waitUntil(function()
      local tip = test.tooltip()
      return tip ~= nil and tip.text == "Open in the code editor"
    end, 4), "the heading's Open opens the script: " .. tostring(test.tooltip() and test.tooltip().text))
    test.click(hx, hy, 3)
    test.key("Up")
    test.key("Up")
    test.key("Return")
    rx, ry = row(3)
    test.click(rx, ry)
    test.wait(0.2)
    hx, hy = inspected("bbbbbb:thing:heading", 0.2)
    test.click(hx, hy, 3)
    test.key("Up")
    test.key("Up")
    test.key("Return")
    test.wait(0.2)
    save()
    local _, speeds = read("nodes/start.lua"):gsub("speed = 25", "")
    check(speeds == 2, "B's thing has A's values:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the paste is one change, undone")

    -- the menu's first entry, Move up, moves A's thing above its shape: the node file keeps the order, which the inspector shows, and
    -- the move is one change (DESIGN 13.4)
    rx, ry = row(2)
    test.click(rx, ry)
    test.wait(0.2)
    hx, hy = inspected("aaaaaa:thing:heading", 0.2)
    test.click(hx, hy, 3)
    test.key("Return")
    test.wait(0.2)
    save()
    check(read("nodes/start.lua"):find('componentOrder = {%s*"onlr.paint",%s*"thing",%s*"onlr.shape",%s*}'),
      "Move up writes the order:\n" .. read("nodes/start.lua"))
    -- the preview says which properties a save keeps, as the engine's onlr.save decides: values, and groups and lists of them, so
    -- onlr.saved's pick offers no image or node (DESIGN 7.3, 12.5)
    do
      local kept = {}
      for _, decl in ipairs((test.call("onlr.typeInfo", "thing") or {}).properties or {}) do
        kept[decl.name] = decl.kept
      end
      check(kept.speed and kept.box and kept.tags and kept.offset, "a save keeps thing's values, its group and its list")
      check(kept.picture == false and kept.target == false and kept.friend == false, "a save keeps no image, node or component")
    end
    -- adjacent width and height share a Size row with a proportional link, and component rows have a gap between them
    do
      local ordered = test.panel(panelOf(test, "onlr.inspector")).test.rects
      check(ordered["aaaaaa:thing:heading"].y < ordered["aaaaaa:onlr.shape:heading"].y, "the inspector shows thing above the shape")
      local kindRect = ordered["aaaaaa:onlr.shape:kind"]
      local width, height = ordered["aaaaaa:onlr.shape:width"], ordered["aaaaaa:onlr.shape:height"]
      local sizeLink = ordered["aaaaaa:onlr.shape:sizeLink"]
      check(kindRect and width and height and sizeLink and width.y == height.y and sizeLink.y == width.y,
        "the shape's Width, Height and sizeLink share the Size row")
      check(width.y - (kindRect.y + kindRect.height) >= 4, "component rows do not touch")
    end
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the move is one change, undone")
    -- linking onlr.shape's Size row scales height proportionally when width changes
    do
      local sx, sy = inspected("aaaaaa:onlr.shape:sizeLink")
      test.click(sx, sy)
      test.wait(0.1)
      local wx, wy = inspected("aaaaaa:onlr.shape:width", 0.3)
      test.click(wx, wy)
      test.key("Ctrl+A")
      test.text("64")
      test.key("Return")
      test.wait(0.2)
      save()
      check(read("nodes/start.lua"):find("height = 64") and read("nodes/start.lua"):find("width = 64"),
        "linked onlr.shape Size updates width and height atomically:\n" .. read("nodes/start.lua"))
      test.key("Ctrl+Z")
      save()
      check(read("nodes/start.lua") == start, "one undo restores both shape width and height")
      sx, sy = inspected("aaaaaa:onlr.shape:sizeLink")
      test.click(sx, sy)
      test.wait(0.1)
    end

    -- onlr.paint's lineWidth is hidden while mode is "fill" and shown when mode is "line" (DESIGN 6.2, when)
    do
      local rects = test.panel(panelOf(test, "onlr.inspector")).test.rects
      check(rects["aaaaaa:onlr.paint:mode"] ~= nil and rects["aaaaaa:onlr.paint:lineWidth"] == nil,
        "onlr.paint hides lineWidth while mode is fill")
      local mx, my = inspected("aaaaaa:onlr.paint:mode")
      test.click(mx, my)
      test.wait(0.1)
      test.choose("line")
      check(waitUntil(function()
        local r = test.panel(panelOf(test, "onlr.inspector")).test.rects
        return r and r["aaaaaa:onlr.paint:lineWidth"] ~= nil
      end, 2), "onlr.paint shows lineWidth when mode becomes line")
      test.key("Ctrl+Z")
      test.wait(0.1)
      save()
      check(read("nodes/start.lua") == start and test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:onlr.paint:lineWidth"] == nil,
        "Undo puts fill back and hides lineWidth again")
    end

    -- the heading's Open button opens the type's script with the command that console.editor names: here one that marks the file, so
    -- no code editor starts; the menu does not repeat it (DESIGN 13.4)
    test.setSetting("console.editor", "touch {file}.opened")
    hx, hy = inspected("aaaaaa:thing:heading", 0.2)
    test.click(hx, hy, 3)
    local entries = test.menu()
    test.match(entries and entries[1] and entries[1].label, "Move up", "the component's menu starts with Move up, not Open")
    test.key("Escape")
    test.click(inspected("aaaaaa:thing:open"))
    local opened = false
    for _ = 1, 20 do
      test.wait(0.1)
      opened = io.open("components/thing.lua.opened") ~= nil
      if opened then
        break
      end
    end
    check(opened, "Open opens components/thing.lua")
    os.remove("components/thing.lua.opened")
    test.setSetting("console.editor", nil)

    -- the lock keeps A in the inspector while B is chosen, until it is turned off (DESIGN 13.4)
    test.click(inspected("lock"))
    test.wait(0.2)
    rx, ry = row(3)
    test.click(rx, ry)
    test.wait(0.2)
    local locked = test.panel(panelOf(test, "onlr.inspector")).test
    check(locked.rects["aaaaaa:thing:heading"] and not locked.rects["bbbbbb:thing:heading"], "the locked inspector shows A")
    test.match(locked.lock, { file = "nodes/start.lua", paths = { "aaaaaa" } }, "the lock is kept in the panel's state")
    test.click(inspected("lock"))
    test.wait(0.2)
    check(test.panel(panelOf(test, "onlr.inspector")).test.rects["bbbbbb:thing:heading"], "unlocked, it shows B")

    -- a number with a range shows a slider: a drag to its end is one change, at the release (DESIGN 13.4)
    rx, ry = row(2)
    test.click(rx, ry)
    test.wait(0.2)
    local sx, sy = inspected("aaaaaa:thing:speed:slide", 0.05)
    local inspect = test.rect(panelOf(test, "onlr.inspector"))
    test.drag(sx, sy, inspect.x + inspect.width, sy)
    test.wait(0.2)
    save()
    check(read("nodes/start.lua"):find("speed = 100,"), "the slider sets the speed:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the slider's drag is one change, undone")

    -- A's paint and shape fold, which brings up thing's rows below them
    fold("aaaaaa:onlr.paint")
    fold("aaaaaa:onlr.shape")

    -- component heading tooltip reads explicit Component.description, not --- comments (DESIGN 6.2, 13.4)
    test.move(inspected("aaaaaa:thing:heading", 0.2))
    check(waitUntil(function()
      local tip = test.tooltip()
      return tip and tip.text == "A test component with every property kind. From components/thing.lua"
    end, 4), "thing heading tooltip uses explicit description: " .. tostring(test.tooltip() and test.tooltip().text))
    -- compact numeric group Thing.box has one row lock, no per-field locks (DESIGN 13.4)
    check(test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:box:lock"] ~= nil
      and test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:box.width:lock"] == nil,
      "compact numeric group keeps one lock at row start")
    -- a list starts folded, and a click on its heading opens it (DESIGN 13.4); its Add adds a tag, also when no instance marks its
    -- value, as one change
    fold("aaaaaa:thing:tags")
    test.click(inspected("aaaaaa:thing:tags:add"))
    test.wait(0.2)
    save()
    check(read("nodes/start.lua"):find("tags = {"), "Add puts a tag in the list:\n" .. read("nodes/start.lua"))
    -- an item's × is at the end of its row, and takes it out of the list
    local itemRect = test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:tags#1"]
    local removeRect = test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:tags#1:remove"]
    check(itemRect and removeRect and removeRect.x > itemRect.x + itemRect.width - 1 and math.abs(removeRect.y - itemRect.y) < 4,
      "a tag's × is beside its field")
    -- after the history's time for merging changes of one property, so the removal is a change of its own
    test.wait((test.setting("history.mergeTime") or 1) + 0.1)
    test.click(inspected("aaaaaa:thing:tags#1:remove"))
    test.wait(0.2)
    save()
    check(read("nodes/start.lua") == start, "× takes the tag out, and the list is as it was:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the added tag and its removal are each one change, undone")
    -- per-item list locks: locking #2 disables its remove, parent lock shows count in tooltip, removing #1 shifts lock to #1 (DESIGN 13.4)
    test.click(inspected("aaaaaa:thing:tags:add"))
    test.wait(0.15)
    test.click(inspected("aaaaaa:thing:tags:add"))
    test.wait(0.15)
    test.click(inspected("aaaaaa:thing:tags#2:lock"))
    test.wait(0.2)
    test.move(inspected("aaaaaa:thing:tags:lock"))
    check(waitUntil(function()
      local tip = test.tooltip()
      return tip and tip.text == "Lock value in Inspector (1 locked inside)"
    end, 4), "tags lock tooltip counts locked items inside: " .. tostring(test.tooltip() and test.tooltip().text))
    test.click(inspected("aaaaaa:thing:tags#2:remove"))
    test.wait(0.2)
    check(test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:tags#2"] ~= nil, "locked tag #2 cannot be removed")
    test.click(inspected("aaaaaa:thing:tags#1:remove"))
    test.wait(0.2)
    check(test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:tags#2"] == nil
      and test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:tags#1"] ~= nil, "removing #1 keeps one tag")
    test.move(inspected("aaaaaa:thing:tags#1:lock"))
    check(waitUntil(function()
      local tip = test.tooltip()
      return tip and tip.text == "Locked in Inspector (click to unlock)"
    end, 4), "removing #1 shifts lock from #2 down to #1")
    test.click(inspected("aaaaaa:thing:tags#1:lock"))
    test.wait(0.15)
    test.click(inspected("aaaaaa:thing:tags#1:remove"))
    test.wait(0.2)
    save()
    check(read("nodes/start.lua") == start, "list lock test restored start.lua")
    -- a list folds as a component does: a click on Tags' heading hides its items and Add, and another shows them (DESIGN 13.4)
    test.click(inspected("aaaaaa:thing:tags:heading", 0.2))
    test.wait(0.2)
    check(test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:tags:add"] == nil, "a click on Tags folds the list")
    test.click(inspected("aaaaaa:thing:tags:heading", 0.2))
    test.wait(0.2)
    check(test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:tags:add"] ~= nil, "and another opens it")

    -- an angle's field takes degrees, and the file keeps radians, as scripts read them: 45 in Turn is a quarter of pi; Lean is an
    -- angle only while mode is fly, so in walk a typed 2 stays 2 (DESIGN 6.2)
    local function typeInto(id, typed)
      test.click(inspected(id, 0.3))
      test.key("Ctrl+A")
      test.text(typed)
      test.key("Return")
      test.wait(0.2)
      save()
    end
    typeInto("aaaaaa:thing:turn", "45")
    local turned = tonumber(read("nodes/start.lua"):match("turn = ([-%d%.e]+)"))
    check(turned and math.abs(turned - math.pi / 4) < 1e-9, "45 degrees are written as radians:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save()
    typeInto("aaaaaa:thing:lean", "2")
    check(read("nodes/start.lua"):find("lean = 2,"), "a number that is not an angle now stays as typed:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "both are undone")

    -- a file's row is a path with a button for the system's dialog: a whole path in the project is kept from the project's
    -- folder, and one outside it is refused (DESIGN 13.4)
    test.click(inspected("aaaaaa:thing:picture:path", 0.3))
    test.key("Ctrl+A")
    test.text(os.getenv("PWD") .. "/images/coin.png")
    test.key("Return")
    test.wait(0.2)
    save()
    check(read("nodes/start.lua"):find('picture = "images/coin.png"'), "a whole path in the project is kept from its folder:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the path is undone")
    test.click(inspected("aaaaaa:thing:picture:path", 0.3))
    test.key("Ctrl+A")
    test.text("/outside/coin.png")
    test.key("Return")
    test.wait(0.2)
    save()
    check(read("nodes/start.lua") == start, "a path outside the project is refused")
    -- a file from outside the project dropped on a file's row is copied into the project first, after asking, as a drop on a node
    -- view is (DESIGN 13.4)
    local gem = os.getenv("PWD") .. "/../gem.png"
    local gemFile = assert(io.open(gem, "wb"))
    gemFile:write(read("images/coin.png"))
    gemFile:close()
    local gx, gy = inspected("aaaaaa:thing:picture:path", 0.3)
    test.dropFiles(gx, gy, { gem })
    test.match(test.dialog(), { title = "Copy into the project" }, "a file from outside dropped on a row asks")
    test.key("Return")
    test.wait(0.3)
    save()
    check(read("images/gem.png") == read("images/coin.png") and read("nodes/start.lua"):find('picture = "images/gem.png"'),
      "the copy is in images/, and the row names it:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save()
    os.remove("images/gem.png")
    os.remove(gem)
    check(read("nodes/start.lua") == start, "the drop on the row is undone")

    -- a sound's row has a Stream toggle beside its file, which the node file keeps with the path (DESIGN 6.2)
    test.click(inspected("aaaaaa:thing:sound:stream", 0.5))
    test.wait(0.2)
    save()
    check(read("nodes/start.lua"):find("sound = {%s*stream = true,?%s*}"), "Stream is kept with the sound:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "Stream is undone")

    -- a node's row has Pick, which waits for a click on a node: in the node view, A picks itself for its target, and the choice stays;
    -- in the node hierarchy, B is picked back (DESIGN 13.4)
    test.click(inspected("aaaaaa:thing:target:pick", 0.5))
    local px, py = at(70, 70)
    test.click(px, py)
    test.wait(0.2)
    save()
    check(read("nodes/start.lua"):find('friend = "bbbbbb",%s*speed = 25,%s*target = "aaaaaa"'), "Pick and a click in the view set the target:\n" .. read("nodes/start.lua"))
    test.match(chosen(), { "aaaaaa" }, "and A stays chosen")
    test.click(inspected("aaaaaa:thing:target:pick", 0.5))
    rx, ry = row(3)
    test.click(rx, ry)
    test.wait(0.2)
    save()
    check(read("nodes/start.lua") == start, "Pick and a click in the node hierarchy set it back:\n" .. read("nodes/start.lua"))
    test.match(chosen(), { "aaaaaa" }, "and A is still chosen")
    -- Escape ends a pick in every panel of ONLR's: with the Transform bar focused, a click on A afterwards only chooses it (DESIGN 13.4)
    test.click(inspected("aaaaaa:thing:target:pick", 0.5))
    local bar = test.rect(panelOf(test, "onlr.transform"))
    -- its corner, past its controls, which fill its one line
    test.click(bar.x + bar.width - 3, bar.y + 3)
    test.key("Escape")
    test.click(px, py)
    test.wait(0.2)
    save()
    check(read("nodes/start.lua") == start, "Escape in the Transform bar ends the pick:\n" .. read("nodes/start.lua"))

    -- Open, beside a reference's target button, opens what it names (DESIGN 13.4): a node's chooses B, which Ctrl+Z takes back; a file's
    -- that holds none is dimmed, and a click on it does nothing
    test.click(inspected("aaaaaa:thing:target:open", 0.5))
    test.wait(0.2)
    test.match(chosen(), { "bbbbbb" }, "a node reference's Open chooses the node that it names")
    test.key("Ctrl+Z")
    test.wait(0.2)
    test.match(chosen(), { "aaaaaa" }, "and Ctrl+Z chooses A again")
    test.click(inspected("aaaaaa:thing:picture:open", 0.5))
    test.wait(0.2)
    test.match(chosen(), { "aaaaaa" }, "an empty file reference's Open does nothing")

    do
      -- Add component, at the inspector's end, opens a core menu of the types, by where each comes from: My components, the project's
      -- marker, and Engine, onlr's, with a submenu for camera. Typing searches every submenu, Return adds the first match, and Escape
      -- clears the search, then closes the menu (DESIGN 13.4).
      do
        -- Thing.box is a 2-field plain numeric group: it renders inline on one row without a fold header (DESIGN 13.4)
        local r = test.panel(panelOf(test, "onlr.inspector")).test.rects or {}
        check(r["aaaaaa:thing:box.width"] and r["aaaaaa:thing:box.height"]
          and math.abs(r["aaaaaa:thing:box.width"].y - r["aaaaaa:thing:box.height"].y) <= 2,
          "Thing.box width and height render on one compact inline row")
      end
      fold("aaaaaa:thing")
      local function labels(entries)
        local out = {}
        for _, entry in ipairs(entries or {}) do
          out[#out + 1] = entry.label .. (entry.place and (" @ " .. entry.place) or "")
        end
        return table.concat(out, ", ")
      end
      test.click(inspected("aaaaaa:addComponent"))
      local top = labels(test.menu())
      check(top:find("My components", 1, true) and top:find("Engine", 1, true), "Add component opens a menu by where types come from: " .. top)
      test.choose("Engine")
      local engine = labels(test.menu())
      check(engine:find("camera", 1, true) and engine:find("sprite", 1, true), "Engine holds camera's submenu and sprite: " .. engine)
      -- each entry says at its end, dimmed where keys show, where its type comes from: engine, or script for the project's marker
      local function keysOf(label)
        for _, entry in ipairs(test.menu() or {}) do
          if entry.label == label then
            return entry.keys
          end
        end
      end
      test.match(keysOf("sprite"), "engine", "Engine's sprite says engine at its end")
      test.key("Escape")
      test.choose("My components")
      test.match(keysOf("marker"), "script", "the project's marker says script at its end")
      test.key("Escape")
      test.key("Escape")
      test.click(inspected("aaaaaa:addComponent"))
      test.text("view")
      local found = labels(test.menu())
      check(found:find("view @ Engine › camera", 1, true) and not found:find("marker", 1, true), "the search finds camera's view, with its place: " .. found)
      test.key("Escape")
      check(test.menu() ~= nil, "Escape clears the search first")
      test.key("Escape")
      check(test.menu() == nil, "then closes the menu")
      test.click(inspected("aaaaaa:addComponent"))
      test.text("mark")
      test.key("Return")
      test.wait(0.2)
      save()
      check(read("nodes/start.lua"):find("marker = {"), "Add component adds marker:\n" .. read("nodes/start.lua"))
      check(test.menu() == nil, "and closes its menu")
      test.key("Ctrl+Z")
      save()
      check(read("nodes/start.lua") == start, "the added component is undone")
      -- a component brings the types that it needs: follow needs view, so Add component adds both, as one change; each card says what
      -- it needs and what needs it, and view's Remove component is dimmed, as follow needs it (DESIGN 6.6, 13.4)
      test.click(inspected("aaaaaa:addComponent"))
      test.text("follow")
      test.key("Return")
      test.wait(0.3)
      save()
      local added = read("nodes/start.lua")
      -- a saved node file nests a type's dotted name, onlr = { camera = { follow = {}, view = {} } }
      check(added:find("camera = {%s*follow = {},%s*view = {}") ~= nil,
        "Add component adds follow and the view that it needs:\n" .. added)
      -- and says so in the console, as the editor says everything it adds on its own (DESIGN 13.6)
      local said = false
      for _, line in ipairs(test.panel(panelOf(test, "console.log")).test.order or {}) do
        said = said or line:find("Added onlr.camera.view with onlr.camera.follow, which needs it.", 1, true) ~= nil
      end
      check(said, "the console says that view came with follow")
      local rects = test.panel(panelOf(test, "onlr.inspector")).test.rects
      check(rects["aaaaaa:onlr.camera.follow:needs"] and rects["aaaaaa:onlr.camera.view:neededBy"],
        "follow's card says what it needs, and view's what needs it")
      -- Needs, Needed by, and Enabled all sit on the component's heading row (DESIGN 13.4)
      local followHead = rects["aaaaaa:onlr.camera.follow:heading"]
      local viewHead = rects["aaaaaa:onlr.camera.view:heading"]
      check(math.abs(rects["aaaaaa:onlr.camera.follow:needs"].y - followHead.y) <= 8
        and math.abs(rects["aaaaaa:onlr.camera.view:neededBy"].y - viewHead.y) <= 8
        and math.abs(rects["aaaaaa:onlr.camera.view:enabled"].y - viewHead.y) <= 8,
        "header Needs, Needed by, and Enabled sit in the component header row")
      test.move(inspected("aaaaaa:onlr.camera.follow:needs"))
      check(waitUntil(function()
        local tip = test.tooltip()
        return tip and tip.text:find("onlr.camera.view", 1, true) ~= nil
      end, 4), "follow's Needs header icon tooltip names view")
      test.move(inspected("aaaaaa:onlr.camera.view:neededBy"))
      check(waitUntil(function()
        local tip = test.tooltip()
        return tip and tip.text:find("onlr.camera.follow", 1, true) ~= nil
      end, 4), "view's Needed by header icon tooltip names follow")
      local vx, vy = inspected("aaaaaa:onlr.camera.view:heading", 0.2)
      test.click(vx, vy, 3)
      local removing
      for _, entry in ipairs(test.menu() or {}) do
        if entry.label == "Remove component" then
          removing = entry
        end
      end
      check(removing and removing.enabled == false, "view's Remove component is dimmed while follow needs it")
      test.key("Escape")
      -- and view stays on: its Enabled is dimmed, and its tooltip names follow (DESIGN 6.6, 13.4)
      test.click(inspected("aaaaaa:onlr.camera.view:enabled"))
      save()
      check(read("nodes/start.lua") == added, "a press on view's Enabled leaves it on while follow needs it")
      test.move(inspected("aaaaaa:onlr.camera.view:enabled"))
      check(waitUntil(function()
        local tip = test.tooltip()
        return tip and tip.text == "onlr.camera.follow needs it"
      end, 4), "view's Enabled tooltip names follow: " .. tostring(test.tooltip() and test.tooltip().text))
      test.key("Ctrl+Z")
      save()
      check(read("nodes/start.lua") == start, "the added component is undone")
      do
        -- a node that lacks a needed type, as when the type's needs grew after its component was added, warns on the card, and Add
        -- adds what it lacks; nothing is added by itself (DESIGN 6.6, 13.4)
        local lacking = added:gsub(",?%s*view = {}", "", 1)
        local written = assert(io.open("nodes/start.lua", "wb"))
        written:write(lacking)
        written:close()
        local addNeeds
        waitUntil(function()
          local shown = test.panel(panelOf(test, "onlr.inspector")).test.rects or {}
          addNeeds = shown["aaaaaa:onlr.camera.follow:addNeeds:onlr.camera.view"]
          return addNeeds
        end, 4)
        check(addNeeds ~= nil, "follow's card warns that the node lacks view:\n" .. lacking)
        check(read("nodes/start.lua") == lacking, "the warning adds nothing by itself")
        if addNeeds then
          test.click(inspected("aaaaaa:onlr.camera.follow:addNeeds:onlr.camera.view"))
          test.wait(0.2)
          save()
          check(read("nodes/start.lua"):find("view = {}", 1, true), "Add adds the view that follow needs:\n" .. read("nodes/start.lua"))
        end
        written = assert(io.open("nodes/start.lua", "wb"))
        written:write(start)
        written:close()
        settle()
      end
      -- an ira-script's Open button opens its blocks in the Script workspace's graph panel, not its code (DESIGN 13.4)
      test.call("onlr.newGraph", "ira-scripts/sum.lua")
      -- the new ira-script is a type once the preview has read it
      for _ = 1, 40 do
        if table.concat(test.call("onlr.typeNames") or {}, ","):find("%f[%w]sum%f[^%w]") then
          break
        end
        test.wait(0.1)
      end
      test.click(inspected("aaaaaa:addComponent"))
      test.text("sum")
      test.key("Return")
      test.wait(0.3)
      test.click(inspected("aaaaaa:sum:open"))
      test.wait(0.5)
      test.match(test.panel(panelOf(test, "onlr.graph", 2)).test.file, "ira-scripts/sum.lua", "an ira-script's Open opens its graph")
      test.call("ecs.workspace.switch1")
      test.wait(0.3)
      test.key("Ctrl+Z")
      save()
      check(read("nodes/start.lua") == start, "the added ira-script is undone")
      os.remove("ira-scripts/sum.lua")
      os.remove("ira-scripts")
      test.wait(0.3)
      fold("aaaaaa:thing")
      fold("aaaaaa:onlr.shape")
      fold("aaaaaa:onlr.paint")

      do
        -- New Lua script, at the top of Add component, makes a script named by what is typed into the search, in components/, adds it
        -- and opens it with the code editor; the console says nothing is wrong (DESIGN 13.4)
        test.setSetting("console.editor", "touch {file}.opened")
        test.click(inspected("aaaaaa:addComponent"))
        test.text("Enemy AI")
        local making
        for _, entry in ipairs(test.menu() or {}) do
          making = entry.label == "New Lua script" and entry or making
        end
        test.match(making, { place = "\u{201C}Enemy AI\u{201D}" }, "the search offers New Lua script, with the search after it")
        test.choose("New Lua script")
        check(waitUntil(function()
          return io.open("components/enemy_ai.lua.opened") ~= nil
        end, 4), "New Lua script makes components/enemy_ai.lua and opens it")
        save()
        check(read("nodes/start.lua"):find("enemy_ai = {}", 1, true), "and adds it:\n" .. read("nodes/start.lua"))
        test.key("Ctrl+Z")
        save()
        check(read("nodes/start.lua") == start, "the added script is undone")
        -- a second with the same name takes a number, so it never writes over a script
        test.click(inspected("aaaaaa:addComponent"))
        test.text("enemy ai")
        test.choose("New Lua script")
        check(waitUntil(function()
          return io.open("components/enemy_ai_2.lua") ~= nil
        end, 4), "a second Enemy AI is components/enemy_ai_2.lua")
        test.key("Ctrl+Z")
        save()
        os.remove("components/enemy_ai.lua")
        os.remove("components/enemy_ai.lua.opened")
        os.remove("components/enemy_ai_2.lua")
        os.remove("components/enemy_ai_2.lua.opened")
        test.setSetting("console.editor", nil)
        settle()

        -- a type of a package that the project lacks is under Packages, marked so; choosing it copies the package in and says so,
        -- then adds the component and what it needs, once the preview has read the package (DESIGN 11.2, 13.4)
        local manifest = read("manifest.lua")
        test.click(inspected("aaaaaa:addComponent"))
        test.choose("Packages")
        test.choose("flux")
        local tween
        for _, entry in ipairs(test.menu() or {}) do
          tween = entry.label == "tweens" and entry or tween
        end
        test.match(tween, { keys = "flux \u{B7} not in project" }, "flux's tweens is offered, marked as not in the project")
        test.key("Escape")
        test.key("Escape")
        test.key("Escape")
        test.click(inspected("aaaaaa:addComponent"))
        test.text("bump body")
        test.key("Return")
        check(waitUntil(function()
          save()
          return read("nodes/start.lua"):find("bump = {%s*body = {}") ~= nil and io.open("packages/bump/components/body.lua") ~= nil
        end, 10), "bump.body copies bump in and is added:\n" .. read("nodes/start.lua"))
        local said = false
        for _, line in ipairs(test.panel(panelOf(test, "console.log")).test.order or {}) do
          said = said or line:find("Added ONLR's bump package to the project, in packages/bump, for bump.body.", 1, true) ~= nil
        end
        check(said, "the console says that bump came with bump.body")

        -- bump.body needs a bump.world on some node, which the game does not add: its card says so, and Add puts one on the file's
        -- first node (DESIGN 6.6, 13.4)
        local inTree
        waitUntil(function()
          inTree = (test.panel(panelOf(test, "onlr.inspector")).test.rects or {})["aaaaaa:bump.body:addTree:bump.world"]
          return inTree
        end, 10)
        check(inTree ~= nil, "bump.body's card says no node has a bump.world")
        if inTree then
          test.click(inspected("aaaaaa:bump.body:addTree:bump.world"))
          test.wait(0.2)
          save()
          check(read("nodes/start.lua"):find("world = {}", 1, true), "its Add on root adds bump.world:\n" .. read("nodes/start.lua"))
          check(waitUntil(function()
            return (test.panel(panelOf(test, "onlr.inspector")).test.rects or {})["aaaaaa:bump.body:addTree:bump.world"] == nil
          end, 4), "and the notice goes")
        end
        local written = assert(io.open("nodes/start.lua", "wb"))
        written:write(start)
        written:close()
        os.execute("rm -rf packages/bump")
        written = assert(io.open("manifest.lua", "wb"))
        written:write(manifest)
        written:close()
        settle()

        -- shadows.light needs a shadows.world on its node or a node above it, as the game finds it there: its card says so while no node
        -- above has one, a world on a node beside it does not count, and one on the root does (DESIGN 6.6, 11.14, 13.4)
        test.click(inspected("aaaaaa:addComponent"))
        test.text("shadows light")
        test.key("Return")
        check(waitUntil(function()
          save()
          return read("nodes/start.lua"):find("light = {", 1, true) ~= nil and io.open("packages/shadows/components/light.lua") ~= nil
        end, 10), "shadows.light copies shadows in and is added:\n" .. read("nodes/start.lua"))
        local function above()
          return (test.panel(panelOf(test, "onlr.inspector")).test.rects or {})["aaaaaa:shadows.light:addRoot:shadows.world"]
        end
        check(waitUntil(above, 10), "shadows.light's card says no node above has a shadows.world")
        local function rewrite(text)
          local file = assert(io.open("nodes/start.lua", "wb"))
          file:write(text)
          file:close()
          settle()
        end
        local lit = read("nodes/start.lua")
        local beside, count = lit:gsub("\n        thing = {},\n", "\n        thing = {},\n        shadows = { world = {} },\n")
        check(count == 1, "B holds a thing alone:\n" .. lit)
        rewrite(beside)
        test.wait(0.5)
        check(above() ~= nil, "a shadows.world on B, beside A, does not count")
        local onRoot
        onRoot, count = lit:gsub("\n    marker = {},\n", "\n    marker = {},\n    shadows = { world = {} },\n")
        check(count == 1, "the root holds a marker:\n" .. lit)
        rewrite(onRoot)
        check(waitUntil(function()
          return above() == nil
        end, 4), "a shadows.world on the root, above A, does")
        rewrite(start)
        os.execute("rm -rf packages/shadows")
        written = assert(io.open("manifest.lua", "wb"))
        written:write(manifest)
        written:close()
        settle()

        -- a collider needs a physics.body on its node or above it, and its Add puts the body on the collider's own node; a joint needs
        -- one too, but a mouse joint, which holds the other body alone (DESIGN 6.6, 11.4, 13.4)
        local function bodyNotice(id, type)
          local r = test.panel(panelOf(test, "onlr.inspector")).test.rects or {}
          return r[id .. ":" .. type .. ":addHere:physics.body"]
        end
        local function bodyRootNotice(id, type)
          local r = test.panel(panelOf(test, "onlr.inspector")).test.rects or {}
          return r[id .. ":" .. type .. ":addRoot:physics.body"]
        end
        test.click(inspected("aaaaaa:addComponent"))
        test.text("physics collider")
        test.key("Return")
        check(waitUntil(function()
          save()
          return read("nodes/start.lua"):find("collider = {", 1, true) ~= nil and io.open("packages/physics/components/collider.lua") ~= nil
        end, 10), "physics.collider copies physics in and is added:\n" .. read("nodes/start.lua"))
        check(waitUntil(function()
          return bodyNotice("aaaaaa", "physics.collider") and bodyRootNotice("aaaaaa", "physics.collider")
        end, 10), "physics.collider's card offers Add here and Add on root for physics.body")
        test.click(inspected("aaaaaa:physics.collider:addHere:physics.body"))
        test.wait(0.2)
        save()
        local bodied = read("nodes/start.lua")
        check(bodied:match('id = "aaaaaa".-physics = {%s*body = {') and not bodied:match('id = "st4rt0",%s*name = "Start",%s*components = {[^}]*physics'),
          "its Add puts physics.body on A itself:\n" .. bodied)
        check(waitUntil(function()
          return bodyNotice("aaaaaa", "physics.collider") == nil
        end, 4), "and the notice goes")
        check(waitUntil(function()
          local r = test.panel(panelOf(test, "onlr.inspector")).test.rects or {}
          return r["aaaaaa:physics.body:neededBy"] ~= nil
        end, 4), "physics.body shows Needed by when only this node supplies physics.collider's body")
        test.move(inspected("aaaaaa:physics.body:enabled"))
        check(waitUntil(function()
          local tip = test.tooltip()
          return tip and tip.text == "physics.collider needs it"
        end, 4), "physics.body's Enabled tooltip names physics.collider")
        -- on the root node itself, a where = "above" need shows a single Add button (DESIGN 13.4)
        local rootCollider, rCount = start:gsub("\n    marker = {},\n", "\n    marker = {},\n    physics = { collider = {} },\n")
        check(rCount == 1, "the root holds a marker for root collider test")
        rewrite(rootCollider)
        test.call("onlr.choose", "nodes/start.lua", { "st4rt0" })
        check(waitUntil(function()
          local r = test.panel(panelOf(test, "onlr.inspector")).test.rects or {}
          return r["st4rt0:physics.collider:addHere:physics.body"] ~= nil
            and r["st4rt0:physics.collider:addRoot:physics.body"] == nil
        end, 6), "on the root node, physics.collider shows only Add (not Add on root)")
        test.call("onlr.choose", "nodes/start.lua", { "aaaaaa" })
        local joined, count = start:gsub("\n        thing = {},\n", "\n        thing = {},\n        physics = { joint = { other = \"aaaaaa\" } },\n")
        check(count == 1, "B holds a thing alone:\n" .. start)
        rewrite(joined)
        test.call("onlr.choose", "nodes/start.lua", { "bbbbbb" })
        check(waitUntil(function()
          return bodyNotice("bbbbbb", "physics.joint")
        end, 10), "a hinge joint without a body above it warns")
        rewrite((joined:gsub('joint = { other = "aaaaaa" }', 'joint = { kind = "mouse", other = "aaaaaa" }')))
        check(waitUntil(function()
          return bodyNotice("bbbbbb", "physics.joint") == nil
        end, 4), "a mouse joint needs no body")
        test.call("onlr.choose", "nodes/start.lua", { "aaaaaa" })
        rewrite(start)
        os.execute("rm -rf packages/physics")
        written = assert(io.open("manifest.lua", "wb"))
        written:write(manifest)
        written:close()
        settle()

        -- a script dropped on the inspector becomes a component of its nodes, as Add component makes it (DESIGN 13.4)
        local ix, iy = inspected("aaaaaa:addComponent")
        test.dropFiles(ix, iy - 40, { os.getenv("PWD") .. "/components/marker.lua" })
        test.wait(0.3)
        save()
        check(read("nodes/start.lua") ~= start and read("nodes/start.lua"):find("marker = {", 1, true),
          "a script dropped on the inspector is added:\n" .. read("nodes/start.lua"))
        test.key("Ctrl+Z")
        save()
        check(read("nodes/start.lua") == start, "the dropped script is undone")
        -- and one dropped on a node of the hierarchy becomes a component of that node, not a child of it
        local ax, ay = row(2)
        test.dropFiles(ax, ay, { os.getenv("PWD") .. "/components/marker.lua" })
        test.wait(0.3)
        save()
        local onA = read("nodes/start.lua")
        check(onA ~= start and onA:find("marker = {", 1, true) and select(2, onA:gsub('id = "', "")) == select(2, start:gsub('id = "', "")),
          "a script dropped on A in the hierarchy is added to A:\n" .. onA)
        test.key("Ctrl+Z")
        save()
        check(read("nodes/start.lua") == start, "the script dropped on the hierarchy is undone")
        waitUntil(function()
          return (test.panel(panelOf(test, "onlr.inspector")).test.rects or {})["aaaaaa:addComponent"] ~= nil
        end, 10)
      end

      -- a folder that goes and comes back, as git does when it changes branches, is watched again: a script written into it
      -- afterwards is a type that Add component offers (DESIGN 13.6)
      local function addLabels()
        test.click(inspected("aaaaaa:addComponent"))
        test.choose("My components")
        local shown = labels(test.menu())
        test.key("Escape")
        test.key("Escape")
        return shown
      end
      local function offered()
        return addLabels():find("extra", 1, true) ~= nil
      end
      local function notOffered()
        return not offered()
      end
      -- while the preview starts again for the new script, each card keeps its type's last answer, so the inspector's rows stay
      -- where they are (DESIGN 12.5)
      local inspector = panelOf(test, "onlr.inspector")
      local still = test.panel(inspector).test.rects["aaaaaa:addComponent"].y
      os.execute("mkdir components/extra && printf 'return {}\\n' > components/extra/one.lua")
      for _ = 1, 30 do
        test.wait(0.03)
        local now = test.panel(inspector).test.rects["aaaaaa:addComponent"].y
        check(now == still, ("the inspector's rows stay while the preview starts again: Add component at %s, then %s"):format(still, now))
      end
      check(waitUntil(offered), "a new folder's script is offered: " .. addLabels())
      os.execute("rm -rf components/extra")
      check(waitUntil(notOffered), "a removed folder's script is not: " .. addLabels())
      os.execute("mkdir components/extra")
      settle()
      os.execute("printf 'return {}\\n' > components/extra/two.lua")
      check(waitUntil(offered), "a script in a folder that came back is offered: " .. addLabels())
      os.execute("rm -rf components/extra")
      check(waitUntil(notOffered), "and not once it is removed again: " .. addLabels())
    end

    -- a folder that is moved away and made again with other files in it, before the editor reads the changes, as git can do when it
    -- changes branches: the editor reads the files that the new folder holds, so the node that part.lua gains shows in its instance, and
    -- the old folder brought back takes it away again (DESIGN 13.6). The editor runs only while the test waits, so it sees all at once.
    -- its clicks on A are apart, so no two make a double click, which would frame A (OpenECS-std DESIGN 5)
    local function instanceHasNew()
      test.wait(0.6)
      test.click(row(2))
      test.key("Ctrl+A")
      local all = chosen()
      test.wait(0.6)
      test.click(row(2))
      return has(all, "p4rt01/n3w000") == true
    end
    check(not instanceHasNew(), "Part's instance holds Tip only")
    assert(os.rename("nodes", "nodes.away"))
    os.execute("mkdir nodes")
    for _, name in ipairs({ "start.lua", "outer.lua", "part.lua" }) do
      local text = read("nodes.away/" .. name)
      if name == "part.lua" then
        text = text:gsub("\n  children = {\n", '\n  children = {\n    {\n      id = "n3w000",\n      name = "New",\n    },\n', 1)
      end
      local made = assert(io.open("nodes/" .. name, "wb"))
      made:write(text)
      made:close()
    end
    check(waitUntil(instanceHasNew), "the files of a folder made again are read: Part's instance holds its new node")
    os.execute("rm -rf nodes && mv nodes.away nodes")
    check(waitUntil(function()
      return not instanceHasNew()
    end), "the folder brought back is read again")

    -- a property with when shows only while the property that it names has one of its values: a rectangle shows its width,
    -- and a circle its radius in its place (DESIGN 6.2)
    -- the inspector shows A again once the folder brought back is read, which may take a frame more
    local panelState
    check(waitUntil(function()
      panelState = test.panel(panelOf(test, "onlr.inspector")).test
      return panelState.rects["aaaaaa:onlr.shape:width"] and not panelState.rects["aaaaaa:onlr.shape:radius"]
    end), "a rectangle shows its width only")

    -- the Shape tool's points (DESIGN 13.3): A becomes a polygon, whose points have handles. A double click adds a point after the
    -- last, also beside the shape, and one on the line between two points adds it between them; Delete removes the point clicked last.
    local function pointsOf(id)
      local tree = assert(load(read("nodes/start.lua")))()
      for _, node in ipairs(tree.children) do
        if node.id == id then
          local list = {}
          for _, p in ipairs(node.components.onlr.shape.points or {}) do
            list[#list + 1] = ("%g,%g"):format(p.x, p.y)
          end
          return table.concat(list, " ")
        end
      end
    end
    test.click(inspected("aaaaaa:onlr.shape:kind", 0.5))
    for _, letter in ipairs({ "p", "o", "l", "y" }) do
      test.key(letter)
    end
    test.key("Return")
    test.wait(0.3)
    test.call("onlr.toolShape")
    local function doubleClick(px, py)
      local sx, sy = at(px, py)
      test.click(sx, sy)
      test.click(sx, sy)
      test.wait(0.2)
    end
    doubleClick(40, 40)
    doubleClick(40, 140)
    doubleClick(100, 140)
    doubleClick(40, 90)
    save()
    check(pointsOf("aaaaaa") == "0,0 0,50 0,100 60,100", "double clicks add points, and one on a line between two:\n" .. read("nodes/start.lua"))
    test.click(at(100, 140))
    test.key("Delete")
    test.wait(0.2)
    save()
    check(pointsOf("aaaaaa") == "0,0 0,50 0,100", "Delete removes the point clicked last:\n" .. read("nodes/start.lua"))
    for _ = 1, 6 do
      test.key("Ctrl+Z")
    end
    test.call("onlr.toolMove")
    save()
    check(read("nodes/start.lua") == start, "the points and the kind are undone:\n" .. read("nodes/start.lua"))

    -- F2 renames the chosen node in a field above the tree, and Return takes the name
    rx, ry = row(2)
    test.click(rx, ry)
    test.key("F2")
    test.wait()
    test.key("Ctrl+A")
    test.text("Lead")
    test.key("Return")
    test.wait(0.2)
    save()
    check(read("nodes/start.lua") == start:gsub('name = "A"', 'name = "Lead"'), "F2 renames the node:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save()
    -- so does Rename, the second entry of the node's menu, after Add child
    test.click(rx, ry, 3)
    test.key("Down")
    test.key("Return")
    test.wait()
    test.key("Ctrl+A")
    test.text("Head")
    test.key("Return")
    test.wait(0.2)
    save()
    check(read("nodes/start.lua") == start:gsub('name = "A"', 'name = "Head"'), "the menu renames the node:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save()

    -- a node dragged in the node hierarchy moves in the tree: onto the upper quarter of a row before that node, and onto its middle into it
    -- (DESIGN 13.4); each move is one change
    local fromX, fromY = row(3)
    local toX, toY = row(2)
    test.drag(fromX, fromY, toX, toY - 8)
    test.wait(0.2)
    save()
    local moved = read("nodes/start.lua")
    check(moved:find('"bbbbbb"', 1, true) < moved:find('"aaaaaa"', 1, true), "B moves before A:\n" .. moved)
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the move is undone")
    fromX, fromY = row(2)
    toX, toY = row(3)
    test.drag(fromX, fromY, toX, toY)
    test.wait(0.2)
    save()
    moved = read("nodes/start.lua")
    check(moved:find('name = "B",.-children = {%s*{%s*id = "aaaaaa"'), "A moves into B:\n" .. moved)
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the move into B is undone")

    -- while a node is dragged, the tree marks where it lands, and never a landing inside the node itself: B held over A's middle draws a
    -- box around A, and Start held there, A's parent, draws none, so A's row differs between the two; it would be the same with a box in
    -- both (DESIGN 13.4)
    local ax, ay = row(2)
    local function held(i)
      local hx, hy = row(i)
      test.press(hx, hy)
      test.move(hx, hy + 12)
      test.move(ax, ay)
      local pixels = {}
      for x = tree.x + 2, tree.x + tree.width - 2 do
        pixels[#pixels + 1] = test.pixel(x, ay)
      end
      test.key("Escape")
      test.release(ax, ay)
      return pixels
    end
    local boxed, refused = held(3), held(1)
    local differs = false
    for i, pixel in ipairs(boxed) do
      differs = differs or pixel ~= refused[i]
    end
    check(differs, "a node held over its own child draws no box, as one held over another node does")
    save()
    check(read("nodes/start.lua") == start, "a drag that Escape ends moves nothing")

    test.wait(0.2)

    -- a deleted base breaks only its instance: the rest of the file still shows in the node hierarchy, and A is chosen there; the base back
    -- gives the instance back (DESIGN 9)
    local partText = read("nodes/part.lua")
    rx, ry = row(3)
    test.click(rx, ry)
    os.remove("nodes/part.lua")
    settle()
    rx, ry = row(2)
    test.click(rx, ry)
    test.match(chosen(), { "aaaaaa" }, "the node hierarchy works without the instance's base")
    test.wait(0.5)
    do
      local nodeView = test.panel(panelOf(test, "onlr.view", 1)).test
      check(nodeView.error == nil, "the node view draws the rest of the file without the instance's base: " .. tostring(nodeView.error))
    end
    local back = assert(io.open("nodes/part.lua", "wb"))
    back:write(partText)
    back:close()
    test.wait(0.5)

    -- Save as Node File, the last entry of a node's menu in the node hierarchy that A can use, writes the node to a new node file named after it, and
    -- puts an instance of it in its place; Up goes round from the menu's first entry to its last
    test.click(x, y)
    test.wait(0.2)
    rx, ry = row(2)
    test.click(rx, ry, 3)
    test.key("Up")
    test.key("Return")
    test.wait(0.3)
    local hero = read("nodes/a.lua")
    check(hero:find('id = "aaaaaa"') and hero:find("speed = 25"), "the new node file holds the node:\n" .. hero)
    check(not hero:find("bbbbbb"), "without the values that name a node outside it")
    test.click(x, y)
    save()
    local held = read("nodes/start.lua")
    check(held:find('base = "nodes/a.lua"'), "an instance is in the node's place:\n" .. held)
    check(held:find('%["aaaaaa"%] = {\n            components = {\n              thing = {\n                friend = "bbbbbb",\n                target = "bbbbbb",'),
      "and its change sets the values that name the node outside")
    -- the click chose the instance, a record of its own, so the second undo takes the node file back
    test.key("Ctrl+Z")
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start and read("nodes/a.lua") == "", "undoing it puts the node back, and deletes the new file")
    -- wait past the 50 ms folder watch so a deletion from the undo itself never drops its redo record before Ctrl+Y
    test.wait(0.1)
    -- a redo writes it again, and an undo deletes it again (DESIGN 13.5)
    do
      -- presses a key until the file holds a text, at most three times: a choice may be a record of its own before the change,
      -- as a slower computer joins it to the change or not; each press waits up to 3 seconds, as the checks' computer writes slower
      local function becomes(key, text)
        for _ = 1, 3 do
          test.key(key)
          for _ = 1, 30 do
            if read("nodes/a.lua") == text then
              return true
            end
            test.wait(0.1)
          end
        end
        return false
      end
      check(becomes("Ctrl+Y", hero), "a redo writes the new file again:\n" .. read("nodes/a.lua"))
      check(becomes("Ctrl+Z", ""), "the undo deletes it again")
    end

    -- a node dragged onto the files panel is saved as a node file in the folder that it lands on, or in nodes/ when that folder is outside
    -- it, as Save as node file does, and an instance takes its place, as one change (DESIGN 13.5)
    do
      local filesRect = showTab(test, "files.tree", "console.log", 30)
      fromX, fromY = row(3)
      -- dropped on the tree's top, the project's folder, it goes to nodes/
      local choiceBefore = test.call("onlr.chosen")
      test.drag(fromX, fromY, filesRect.x + 60, filesRect.y + 49)
      test.wait(0.3)
      save()
      check(read("nodes/b.lua") ~= "" and read("nodes/start.lua"):find('base = "nodes/b.lua"', 1, true),
        "B dropped on the files panel becomes nodes/b.lua, an instance in its place:\n" .. read("nodes/start.lua"))
      test.key("Ctrl+Z")
      save()
      check(read("nodes/start.lua") == start, "one change takes the drop back:\n" .. read("nodes/start.lua"))
      -- undoing it deletes the new file, as the menu's does
      check(read("nodes/b.lua") == "", "the undo deletes nodes/b.lua")
      -- the undo opens no view of outer.lua, which the change kept right (DESIGN 13.6)
      for _, panel in ipairs(test.panels()) do
        check(not (panel.type == "onlr.view" and test.panel(panel.id).test.file == "nodes/outer.lua"), "the undo opens no view of outer.lua")
      end
      -- with A and B chosen, a drag of B saves each of them, as one change
      test.call("onlr.choose", "nodes/start.lua", { "aaaaaa", "bbbbbb" })
      test.wait(0.1)
      test.drag(fromX, fromY, filesRect.x + 60, filesRect.y + 49)
      test.wait(0.3)
      save()
      local both = read("nodes/start.lua")
      check(read("nodes/a.lua"):find('id = "aaaaaa"', 1, true) and read("nodes/b.lua"):find('id = "bbbbbb"', 1, true)
        and both:find('base = "nodes/a.lua"', 1, true) and both:find('base = "nodes/b.lua"', 1, true),
        "a drag of B with A chosen saves both, an instance in each one's place:\n" .. both)
      test.key("Ctrl+Z")
      save()
      check(read("nodes/start.lua") == start and read("nodes/a.lua") == "" and read("nodes/b.lua") == "",
        "one change takes both back, and deletes their files:\n" .. read("nodes/start.lua"))
      test.wait(0.3)
      test.call("onlr.choose", choiceBefore.file, choiceBefore.paths)
      showTab(test, "console.log", "files.tree", 120)
    end

    -- a right click in the node view's empty space opens its menu, whose first entry adds a node at the pointer (DESIGN 13.3)
    local ex, ey = at(320, 300)
    test.click(ex, ey, 3)
    test.key("Return")
    save()
    local added = read("nodes/start.lua")
    check(added:find("posX = 320,\n%s*posY = 300"), "Add Node Here puts the node at the pointer:\n" .. added)
    test.key("Ctrl+Z")
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the added node is undone")

    -- OpenECS-std's History panel, the tab beside the inspector, lists every record, the newest first: a click on its last row, before
    -- every change, undoes them all, and Redo brings them back (DESIGN 13.6)
    save()
    local before = read("nodes/start.lua")
    local action = panelOf(test, "onlr.action")
    local function done()
      return test.panel(action).test.position
    end
    local held = done()
    check(held > 0, "the history holds the test's records")
    local history = panelOf(test, "history.list")
    local list = showTab(test, "history.list", "onlr.inspector", 150)
    -- the History panel shows the project's history, the default, as no panel with one of its own has had the focus (DESIGN 13.6)
    test.match(test.panel(history).test.shown, "onlr", "the History panel shows the project's history")
    do
      local records = test.panel(history).test.records
      -- the last row is below the list's end, so the wheel brings it into view
      for _ = 1, 40 do
        if test.panel(history).test.before then
          break
        end
        test.wheel(list.x + records.x + 60, list.y + records.y + records.height / 2, -3)
        test.wait(0.05)
      end
      local beforeAll = test.panel(history).test.before
      check(beforeAll ~= nil, "the History panel shows its last row, before every change")
      test.click(list.x + beforeAll.x + 60, list.y + beforeAll.y + beforeAll.height / 2)
      test.wait(0.3)
      check(done() == 0, "a click on the last row undoes every record: " .. done())
    end
    check(read("nodes/start.lua") == before, "undoing gives no unsaved file a new text on disk")
    for _ = 1, held do
      test.key("Ctrl+Y")
    end
    test.wait(0.3)
    check(done() == held, "Ctrl+Y in the History panel brings them back: " .. done())
    save()
    check(read("nodes/start.lua") == before, "as they were:\n" .. read("nodes/start.lua"))
    -- the Action bar's Undo and Redo act on the same history
    local function press(id)
      local bar, button = test.rect(action), test.panel(action).test[id]
      test.click(bar.x + button.x + button.width / 2, bar.y + button.y + button.height / 2)
    end
    press("undo")
    test.wait(0.2)
    check(done() == held - 1, "the Action bar's Undo undoes one record: " .. done())
    press("redo")
    test.wait(0.2)
    check(done() == held, "and its Redo redoes it: " .. done())
    -- the inspector shows again, for the rest of the test
    showTab(test, "onlr.inspector", "history.list", 40)

    -- a file that goes back to what is on disk takes out every record that changed it: after a change of start.lua is saved and the
    -- file is written outside the editor, undo does not change it (DESIGN 13.6)
    x, y = at(56, 56)
    test.drag(x, y, x + 32, y)
    test.wait(0.3)
    save()
    local outside = read("nodes/start.lua") .. "-- written outside the editor\n"
    file = assert(io.open("nodes/start.lua", "wb"))
    file:write(outside)
    file:close()
    settle()
    for _ = 1, done() do
      test.key("Ctrl+Z")
    end
    test.wait(0.3)
    check(done() == 0, "every record left is undone: " .. done())
    test.match(test.panel(panelOf(test, "onlr.view")), { unsaved = false }, "no undo changed start.lua")
    check(read("nodes/start.lua") == outside, "start.lua is as it was written")
    file = assert(io.open("nodes/start.lua", "wb"))
    file:write(before)
    file:close()
    settle()

    -- the files panel renames a file: every path that names it changes with it, and the files are saved (DESIGN 13.7)
    -- the files panel is the first tab beside the console, which the test showed
    local files = showTab(test, "files.tree", "console.log", 30)
    -- the grid's tiles show pictures of their kinds, which fs keeps: ONLR's for a shader, a package, a script, a node file and the manifest,
    -- by its name, and syntax's Lua source for the rest (DESIGN 13.7)
    do
      local function icons(path)
        test.call("files.reveal", path)
        test.wait(0.2)
        return test.panel(panelOf(test, "files.tree")).test.icons or {}
      end
      test.match(icons("manifest.lua"), { ["manifest.lua"] = "fileSettings", ["fade.glsl"] = "fileCode", ["main.lua"] = "fileCode", nodes = "folder" },
        "the top folder's pictures")
      test.match(icons("packages/check.lua"), { ["packages/onlr"] = "folderPackage", ["packages/check.lua"] = "fileCode" }, "a package's folder")
      test.match(icons("components/thing.lua"), { ["components/thing.lua"] = "fileCode" }, "a component's script")
      test.match(icons("nodes/part.lua"), { ["nodes/part.lua"] = "fileNode" }, "a node file")
    end
    -- the grid shows nodes/ when the panel followed the chosen nodes to their file; otherwise a click on nodes, the fourth row of the
    -- tree of folders after the top, components and images, shows it (OpenECS-std DESIGN 29)
    if test.panel(panelOf(test, "files.tree")).test.dir ~= "nodes/" then
      test.click(files.x + 60, files.y + 49 + 22 * 3)
      test.wait(0.2)
    end
    test.match(test.panel(panelOf(test, "files.tree")).test, { dir = "nodes/" }, "the files panel's grid shows nodes/")
    -- part.lua is the second tile of the grid, which starts beside the tree, 160 wide, and its divider
    local partX, partY = files.x + 216 + 88, files.y + 96
    -- a click on a file shows it in the inspector, and a second click soon after opens it (DESIGN 13.7)
    test.click(partX, partY)
    test.match(test.panel(panelOf(test, "onlr.inspector")).test, { file = "nodes/part.lua" }, "the inspector shows the clicked file")
    test.click(partX, partY)
    -- F2, as the menu's Rename, shows a field with the chosen file's name, which the new name replaces (OpenECS-std DESIGN 29); the
    -- second click opened the file, which gave a node view the focus, so a click later gives it back to the files panel
    test.wait(0.6)
    test.click(partX, partY)
    test.key("F2")
    test.wait()
    test.key("Ctrl+A")
    test.text("piece.lua")
    test.key("Return")
    test.wait(0.5)
    check(read("nodes/piece.lua") ~= "" and read("nodes/part.lua") == "", "the file has its new name")
    check(read("nodes/start.lua") == start:gsub("nodes/part.lua", "nodes/piece.lua"), "the instance names the file by its new name")
    -- the second click opened the file in a node view, which follows it to its new name
    local followed = false
    for _, panel in ipairs(test.panels()) do
      followed = followed or (panel.type == "onlr.view" and panel.title == "piece.lua")
    end
    check(followed, "the node view shows the file under its new name")
    -- the click owes a frame from the view, which closes at once, mostly before its frame comes; the preview draws no closed view,
    -- so the view owes it no more, and the preview, idle, is not ended after two seconds (DESIGN 12.1)
    test.click(at(300, 300))
    test.call("ecs.layout.close")
    test.wait(2.5)
    for _, line in ipairs(test.panel(panelOf(test, "console.log")).test.order or {}) do
      check(not line:find("did not answer", 1, true), "a view closed while it waits for a frame does not end the preview: " .. line)
    end
    os.rename("nodes/piece.lua", "nodes/part.lua")
    file = assert(io.open("nodes/start.lua", "wb"))
    file:write(start)
    file:close()
    test.wait(0.5)

    -- a file that changes on disk is read again
    local part = read("nodes/part.lua"):gsub('name = "Part"', 'name = "Piece"')
    file = assert(io.open("nodes/part.lua", "wb"))
    file:write(part)
    file:close()
    test.wait(0.5)
    -- the inspector's Name field, found by its id, as each row starts with its value's lock (DESIGN 13.4); left, its left part
    local function nameField(left)
      for id, rect in pairs(test.panel(panelOf(test, "onlr.inspector")).test.rects) do
        if id:match(":name$") and not id:find("%.") then
          return inspector.x + rect.x + (left and 20 or rect.width / 2), inspector.y + rect.y + rect.height / 2
        end
      end
      error("the inspector shows no Name field")
    end
    -- the instance's first node has the base's new name: renaming it writes a change over that name
    x, y = at(216, 56)
    test.click(x, y)
    test.wait(0.2)
    test.click(nameField())
    test.key("Ctrl+A")
    test.text("Mine")
    test.key("Return")
    test.wait(0.2)
    test.click(x, y)
    save()
    check(read("nodes/start.lua"):find('%["p4rt00"%] = {\n            name = "Mine",'), "the instance's change holds the name:\n" .. read("nodes/start.lua"))
    -- typing the base's name again takes the change out: a value that equals its default is left out
    test.click(nameField())
    test.key("Ctrl+A")
    test.text("Piece")
    test.key("Return")
    test.wait(0.2)
    test.click(x, y)
    save()
    check(read("nodes/start.lua") == start, "the base's own name leaves no change")

    -- a file with changes that are not saved asks when it is deleted on disk, and when the editor's are kept, a save writes it again
    -- (DESIGN 13.6)
    local function rename(name)
      test.click(x, y)
      test.wait(0.2)
      -- the field's left part: once the name differs from the base's, the inspector's Reset mark takes the field's right (DESIGN 13.5)
      test.click(nameField(true))
      test.key("Ctrl+A")
      test.text(name)
      test.key("Return")
      test.wait(0.2)
    end
    local function answer(title)
      local asked
      waitUntil(function()
        asked = test.dialog()
        return asked ~= nil
      end, 4)
      test.match(asked and asked.title, title, "the editor asks")
      test.key("Return")
      test.wait(0.3)
    end
    rename("Kept")
    os.remove("nodes/start.lua")
    answer("nodes/start.lua was deleted")
    save()
    check(read("nodes/start.lua"):find('name = "Kept"'), "the editor's changes are written again:\n" .. read("nodes/start.lua"))
    -- a person's comment that came while the editor held changes is the person's: the save asks before it writes over it (DESIGN 4.2)
    rename("Twice")
    local noted = read("nodes/start.lua") .. "-- a person's note\n"
    file = assert(io.open("nodes/start.lua", "wb"))
    file:write(noted)
    file:close()
    answer("nodes/start.lua changed on disk")
    test.key("Ctrl+S")
    answer("Save nodes/start.lua")
    check(read("nodes/start.lua"):find('name = "Twice"') and not read("nodes/start.lua"):find("a person's note"), "Replace writes the editor's")
    file = assert(io.open("nodes/start.lua", "wb"))
    file:write(start)
    file:close()
    settle()

    -- a node file that does not load, such as one with git's conflict marks, shows in its view with its error; a right click on it,
    -- Select all and Paste do nothing, and raise no error (DESIGN 4.2)
    test.click(at(56, 56))
    test.key("Ctrl+C")
    file = assert(io.open("nodes/start.lua", "wb"))
    file:write("<<<<<<< HEAD\n" .. start .. "=======\n" .. start .. ">>>>>>> other\n")
    file:close()
    -- the preview gets the text that fails too, so the view goes empty, not on with the nodes that the file no longer holds (DESIGN 12.2)
    local function redShows()
      return test.pixel(at(56, 56)) == "#FF0000"
    end
    local function waitFor(wanted)
      return waitUntil(function()
        return redShows() == wanted
      end, 4)
    end
    check(waitFor(false), "a node file that does not load empties its view")
    local before = #test.errors()
    local ex, ey = at(300, 300)
    test.click(ex, ey, 3)
    test.wait(0.2)
    test.key("Escape")
    test.click(ex, ey)
    test.key("Ctrl+A")
    test.key("Ctrl+V")
    test.wait(0.2)
    test.match(test.errors()[before + 1], nil, "a node file that does not load raises nothing")
    file = assert(io.open("nodes/start.lua", "wb"))
    file:write(start)
    file:close()
    check(waitFor(true), "the file written again on disk shows again")

    -- an instance's change that names no node is marked in the inspector, which offers to clear it; an instance whose base does not
    -- load is a node with an error, and the rest of the file loads (DESIGN 9, 13.6)
    file = assert(io.open("nodes/start.lua", "wb"))
    file:write((start:gsub('%["p4rt00"%] = {', '["ghost"] = {\n            posX = 1,\n          },\n          ["p4rt00"] = {', 1)))
    file:close()
    settle()
    test.click(at(210, 50))
    test.wait(0.3)
    local ghost
    for _ = 1, 10 do
      ghost = test.panel(panelOf(test, "onlr.inspector")).test.rects["unused:ghost"]
      if ghost then
        break
      end
      test.wait(0.2)
    end
    check(ghost, "the inspector marks the change that names no node")
    test.click(inspected("unused:ghost"))
    save()
    check(read("nodes/start.lua") == start, "Clear takes the change out:\n" .. read("nodes/start.lua"))
    before = #test.errors()
    file = assert(io.open("nodes/start.lua", "wb"))
    file:write((start:gsub('base = "nodes/part.lua"', 'base = "nodes/gone.lua"', 1)))
    file:close()
    settle()
    rx, ry = row(4)
    test.click(rx, ry)
    test.match(chosen(), { "p4rt01" }, "the node hierarchy shows Part, whose base does not load, among the file's nodes")
    test.match(test.errors()[before + 1], nil, "a base that does not load raises nothing")
    file = assert(io.open("nodes/start.lua", "wb"))
    file:write(start)
    file:close()
    settle()
    check(read("nodes/start.lua") == start, "the file is left as it was")

    -- F fits the view to the chosen node: node A's red square fills its middle, at a greater zoom
    test.click(at(56, 56))
    test.key("F")
    test.wait(0.5)
    local fitted = test.panel(panelOf(test, "onlr.view")).test
    check(fitted.zoom > 2, "F zooms in on the chosen node: " .. tostring(fitted.zoom))
    check(test.pixel(view.x + view.width / 2, view.y + view.height / 2) == "#FF0000", "and centres it")
    -- F also frames a node chosen in the node hierarchy, with the focus there: B, which lies apart from A, moves the view
    local onA = { x = fitted.x, y = fitted.y }
    rx, ry = row(3)
    test.click(rx, ry)
    test.key("F")
    test.wait(0.5)
    fitted = test.panel(panelOf(test, "onlr.view")).test
    check(fitted.x ~= onA.x or fitted.y ~= onA.y, "F in the node hierarchy frames B: " .. tostring(fitted.x) .. ", " .. tostring(fitted.y))
    -- a double click on a node in the node hierarchy frames it, as F does, gliding there (DESIGN 13.3): A again, then Return frames B
    local function near(to)
      local now = test.panel(panelOf(test, "onlr.view")).test
      return math.abs(now.x - to.x) < 0.01 and math.abs(now.y - to.y) < 0.01
    end
    local onB = { x = fitted.x, y = fitted.y }
    test.wait(0.5)
    rx, ry = row(2)
    test.click(rx, ry)
    test.click(rx, ry)
    check(not near(onA), "the double click's frame glides, so it is not there at once")
    test.wait(0.5)
    check(near(onA), "a double click in the node hierarchy frames A")
    test.wait(0.5)
    rx, ry = row(3)
    test.click(rx, ry)
    test.key("Return")
    test.wait(0.5)
    check(near(onB), "Return in the node hierarchy frames B")
    test.click(at(56, 56))

    -- Open Base, the last entry of an instance's menu in the node hierarchy, opens its base in a node view
    rx, ry = row(4)
    test.click(rx, ry, 3)
    test.key("Up")
    test.key("Return")
    test.wait(0.3)
    local opened = false
    for _, panel in ipairs(test.panels()) do
      opened = opened or (panel.type == "onlr.view" and test.panel(panel.id).title == "part.lua")
    end
    check(opened, "Open Base opens part.lua")

    -- Ctrl+K opens the search over everything in the palette (DESIGN 13.8): "tip" finds part.lua's node Tip first, and Return opens
    -- its file, chooses it and closes the palette; "marker:load" finds the function that the marker script defines, at its line
    test.key("Ctrl+K")
    test.wait(0.2)
    test.text("tip")
    test.wait(0.2)
    local found = test.call("onlr.paletteShown").shown
    check(found[1] == "Node Tip nodes/part.lua", "the search finds Tip: " .. tostring(found[1]))
    test.key("Return")
    test.wait(0.3)
    test.match(chosen(), { "t1p000" }, "Return chooses Tip")
    check(test.call("onlr.paletteShown") == nil, "Return closes the palette")
    -- the files panel follows: it chooses the node file of what is chosen (DESIGN 13.7)
    test.match(test.panel(panelOf(test, "files.tree")).test, { selected = "nodes/part.lua", dir = "nodes/" }, "the files panel shows part.lua in its grid")
    -- the title bar's box at its right, before the window's buttons, shows the keys; a click opens the palette below it, empty, with
    -- what was opened last, and Escape closes it
    do
      local items = test.titleBar()
      local box, boxAt, minimize
      for i, item in ipairs(items) do
        if item.look == "field" then
          box, boxAt = item, i
        elseif item.label == "minimize" then
          minimize = i
        end
      end
      test.match({ box and box.label, box and box.keys, box and box.side }, { "Search everything", "Ctrl+K", "right" }, "the title bar's search box")
      check(boxAt and minimize and boxAt < minimize, "the search box is before the window's buttons")
      check(math.abs(box.rect.width - 260) < 0.5, "the preset makes the box 260 wide: " .. box.rect.width)
      test.click(box.rect.x + box.rect.width / 2, box.rect.y + box.rect.height / 2)
      test.wait(0.2)
      local palette = test.popup(1)
      check(palette.y >= box.rect.y + box.rect.height - 1, "the palette opens below the box")
      test.match(test.call("onlr.paletteShown"), { query = "", shown = { "Node Tip nodes/part.lua" } }, "the empty palette shows what was opened last")
      test.key("Escape")
      test.wait(0.2)
      check(test.call("onlr.paletteShown") == nil, "Escape closes the palette")
      -- without the title bar, the palette opens at the middle of the window's top, which the preset opens 1920 wide
      test.setSetting("ecs.titleBar", false)
      test.wait(0.3)
      test.key("Ctrl+K")
      test.wait(0.2)
      palette = test.popup(1)
      check(palette.y < 2 and math.abs(palette.x + palette.width / 2 - 960) < 2, ("the palette at the window's top: %s, %s"):format(palette.x, palette.y))
      test.key("Escape")
      test.setSetting("ecs.titleBar", nil)
      test.wait(0.3)
    end
    test.key("Ctrl+K")
    test.wait(0.2)
    test.text("marker:load")
    test.wait(0.2)
    found = test.call("onlr.paletteShown").shown
    check(found[1] == "Function Marker:load components/marker.lua:8", "the search finds the function: " .. tostring(found[1]))
    test.key("Escape")
    test.wait(0.2)
    test.click(view.x + 5, view.y + view.height - 5)
    test.wait(0.2)

    -- a shader's values (DESIGN 6.7, 12.5): the inspector shows a row for each value that the GLSL file declares, as the preview
    -- read it: amount a number with a slider, of its note's range, and tint a colour, by its note. The file works on a computer
    -- and fails as GLSL ES, so the rows show a warning. A typed value goes into the node file, and an undo takes it out
    local shaded = read("nodes/shaded.lua")
    test.key("Ctrl+K")
    test.wait(0.2)
    test.text("shaded")
    test.wait(0.2)
    test.key("Return")
    test.wait(0.3)
    test.match(chosen(), { "sh4d00" }, "the search chooses Shaded")
    local values = "sh4d00:onlr.shader:passes#1.values"
    local function shown(id)
      return test.panel(panelOf(test, "onlr.inspector")).test.rects[id] ~= nil
    end
    -- the list of passes and each pass start folded, and open at a click on their headings (DESIGN 13.4)
    check(waitUntil(function()
      return shown("sh4d00:onlr.shader:passes:heading")
    end), "the inspector shows the shader's passes")
    fold("sh4d00:onlr.shader:passes")
    fold("sh4d00:onlr.shader:passes#1")
    check(waitUntil(function()
      return shown(values .. ".amount")
    end), "the inspector shows the shader's values")
    check(shown(values .. ".amount:slide") and shown(values .. ".tint:pick"), "amount has a slider, and tint a colour")
    check(shown(values .. ":warning"), "a shader that fails as GLSL ES shows a warning")
    typeInto(values .. ".amount", "0.25")
    check(read("nodes/shaded.lua"):find("amount = 0.25,", 1, true), "a typed value goes into the node file:\n" .. read("nodes/shaded.lua"))
    test.key("Ctrl+Z")
    save()
    check(read("nodes/shaded.lua") == shaded, "and its undo takes it out")
    -- Add effect, beside the list's +, offers the effects of the project's packages, moonshine's here, and adds each one's passes
    -- at once, as one change: a blur is two (DESIGN 6.2, 11.11)
    test.click(inspected("sh4d00:onlr.shader:passes:presets"))
    test.wait(0.3)
    local offered = {}
    for _, entry in ipairs(test.menu() or {}) do
      offered[#offered + 1] = entry.label
    end
    check(table.concat(offered, ","):find("Blur,Box blur,Glow", 1, true) ~= nil, "Add effect offers moonshine's effects: " .. table.concat(offered, ","))
    test.choose("Blur")
    test.wait(0.3)
    save()
    local _, blurs = read("nodes/shaded.lua"):gsub('packages/moonshine/effects/blur%.glsl', "")
    check(blurs == 2, "a blur adds its two passes:\n" .. read("nodes/shaded.lua"))
    test.key("Ctrl+Z")
    save()
    check(read("nodes/shaded.lua") == shaded, "and one undo takes both out")
    -- Panel's Search opens the Search panel, which stays open, and shows what was opened last too, the newest first
    test.call("onlr.search")
    test.wait(0.2)
    found = test.panel(panelOf(test, "onlr.search")).test.shown
    test.match({ found[1], found[2] }, { "Node Shaded nodes/shaded.lua", "Node Tip nodes/part.lua" }, "the Search panel shows what was opened last")
    test.call("ecs.layout.close")
    test.wait(0.2)


    -- the Game bar's window dropdown chooses the game's size for Play, such as a phone's; the manifest keeps its own. The bars' tools are
    -- icons, so at the window of 1920 by 1080 that the layout is made for, Transform and Game each fit their row of 40, the Game bar's
    -- Turn and Touch too (DESIGN 13.1)
    local game = test.rect(panelOf(test, "onlr.game"))
    local gameState = test.panel(panelOf(test, "onlr.game")).test
    local grid = test.panel(panelOf(test, "onlr.transform")).test.step
    check(gameState.playTouch.y + gameState.playTouch.height <= game.height and gameState.playTurned.y < gameState.playSize.y + gameState.playSize.height
      and grid.y + grid.height <= test.rect(panelOf(test, "onlr.transform")).height, ("Transform and Game each fit one line at 1920: Game %d wide, Touch at %d, %d; the step at %d"):format(game.width, gameState.playTouch.x, gameState.playTouch.y, grid.y))
    do
      -- an entry of the title bar's Panel menu gives the focus to the open panel of its type, as the console behind the files panel, and
      -- opens none twice (DESIGN 13.2)
      local function count(type)
        local n = 0
        for _, panel in ipairs(test.panels()) do
          -- in the Node workspace, which shows; the Script and Shader workspaces have their own (DESIGN 13.1)
          n = n + ((panel.type == type and panel.workspace == 1) and 1 or 0)
        end
        return n
      end
      -- std's panels are in the Panel menu by their plugin's category, as the core gives them (OpenECS DESIGN 6.8)
      local function fromPanelMenu(category, title)
        for _, part in ipairs(test.titleBar()) do
          if part.kind == "menu" and part.label == "Panel" then
            test.click(part.rect.x + part.rect.width / 2, part.rect.y + part.rect.height / 2)
          end
        end
        test.wait(0.2)
        test.choose("std")
        test.choose(category)
        test.choose(title)
        test.wait(0.2)
      end
      fromPanelMenu("Debug", "Console")
      check(count("console.log") == 1 and pcall(test.rect, panelOf(test, "console.log")), "Panel's Console shows the open console")
      fromPanelMenu("Project", "Files")
      check(count("files.tree") == 1 and pcall(test.rect, panelOf(test, "files.tree")), "Panel's Files shows the open files panel")
    end

    -- the Action bar's count of changes, many by now, stays on its one line, cut with an ellipsis (DESIGN 13.1)
    local action = test.panel(panelOf(test, "onlr.action")).test
    check(action.count >= 10 and action.countRect.y + action.countRect.height <= test.rect(panelOf(test, "onlr.action")).height,
      "the Action bar's count fits its line: " .. action.count .. " changes")
    -- the Game bar's window dropdown lists the sizes, and its check box Turn, beside it, swaps the window's width and height at Play,
    -- as a phone turned (DESIGN 14.3)
    test.click(game.x + gameState.playSize.x + gameState.playSize.width / 2, game.y + gameState.playSize.y + gameState.playSize.height / 2)
    test.wait(0.2)
    test.choose("360×800 phone")
    test.wait(0.2)
    test.click(game.x + gameState.playTurned.x + 8, game.y + gameState.playTurned.y + gameState.playTurned.height / 2)
    test.wait(0.2)
    -- Play saves the project and runs the game, whose marker writes a file. While it plays, the panels' frames take onlr.playTint
    os.remove("played.txt")
    os.remove("window.txt")
    test.key("F5")
    for _ = 1, 50 do
      test.wait(0.1)
      if read("played.txt") ~= "" then
        break
      end
    end
    check(read("played.txt") == "Start", "the game played")
    check(read("window.txt") == "800x360", "in the window's size that Play chose, turned: " .. read("window.txt"))
    check(read(".onlr/editor.lua"):find('playSize = "360x800"', 1, true) ~= nil and read(".onlr/editor.lua"):find("playTurned = true", 1, true) ~= nil,
      "which the project's editor settings keep")
    test.click(game.x + gameState.playTurned.x + 8, game.y + gameState.playTurned.y + gameState.playTurned.height / 2)
    test.wait(0.2)
    check(read(".onlr/editor.lua"):find("playTurned", 1, true) == nil, "Turn again turns it off")
    -- what the game prints shows in the console as the source game, which its checkbox shows apart from the editor's own entries
    local printed = false
    for _ = 1, 30 do
      test.wait(0.1)
      local sources = test.panel(panelOf(test, "console.log")).test.sources or {}
      printed = sources.game ~= nil
      if printed then
        break
      end
    end
    check(printed, "the game's print is in the console, from the source game")
    -- onlr.warn's text is a warning of the game's, not one of its lines, with a link to the node whose component said it (DESIGN 12.2)
    local warned = false
    for _ = 1, 30 do
      for _, line in ipairs(test.panel(panelOf(test, "console.log")).test.order or {}) do
        warned = warned or line == "The marker warns."
      end
      if warned then
        break
      end
      test.wait(0.1)
    end
    check(warned, "the game's warning is in the console")
    -- At Play the node view, the node hierarchy and the inspector show the running game (DESIGN 12.6): the view draws the running
    -- tree, a click there chooses a running node, and a drag moves it in the game alone, which Stop takes back
    -- the node view that shows, as another may be a tab behind it
    local viewPanel
    for _, panel in ipairs(test.panels()) do
      if panel.type == "onlr.view" and not viewPanel and pcall(test.rect, panel.id) then
        viewPanel = panel.id
      end
    end
    do
      for _ = 1, 30 do
        if test.panel(viewPanel).title == "Running game" then
          break
        end
        test.wait(0.1)
      end
      test.match(test.panel(viewPanel).title, "Running game", "the node view shows the running game at Play")
      local viewRect, viewState = test.rect(viewPanel), test.panel(viewPanel).test
      local function onView(wx, wy)
        return viewRect.x + (wx - viewState.x) * viewState.zoom, viewRect.y + (wy - viewState.y) * viewState.zoom
      end
      local function greenAt(wx, wy)
        local pixel = test.pixel(onView(wx, wy))
        return pixel:match("^#[0-3]%x[C-F]%x[0-3]%x$") ~= nil, pixel
      end
      -- B is green, 32 pixels wide from its place, 120, 40
      local seen = false
      for _ = 1, 30 do
        seen = greenAt(136, 56)
        if seen then
          break
        end
        test.wait(0.1)
      end
      check(seen, "the running game's B shows in the node view: " .. select(2, greenAt(136, 56)))
      local fromX, fromY = onView(136, 56)
      local toX, toY = onView(136, 136)
      test.drag(fromX, fromY, toX, toY)
      local moved = false
      for _ = 1, 30 do
        test.wait(0.1)
        moved = greenAt(136, 136) and not greenAt(136, 56)
        if moved then
          break
        end
      end
      check(moved, "a drag in the node view moves the running B: " .. select(2, greenAt(136, 136)))
      check(read("nodes/start.lua"):find("posY = 40,\n      components = {\n        onlr = {\n          paint = {\n            color = {\n              0,", 1, true) ~= nil,
        "the node file keeps B where it was")
      -- a click on the running B shows it in the inspector, its rows named by its running number, not the node file's (DESIGN 12.6);
      -- the inspector is shown first, as History is the tab in front here, and a panel behind a tab draws nothing
      test.call("onlr.showInspector")
      test.click(onView(136, 136))
      local runningRows = false
      for _ = 1, 30 do
        test.wait(0.1)
        for id in pairs(test.panel(panelOf(test, "onlr.inspector")).test.rects or {}) do
          runningRows = runningRows or id:match("^run%d+") ~= nil
        end
        if runningRows then
          break
        end
      end
      check(runningRows, "a click on the running B shows its rows in the inspector")
      -- the running card pairs a shape's width and height on one row, as a node file's card does (DESIGN 13.4)
      local width, height
      for id, rect in pairs(test.panel(panelOf(test, "onlr.inspector")).test.rects or {}) do
        width = id:match("^run%d+:onlr%.shape:width$") and rect or width
        height = id:match("^run%d+:onlr%.shape:height$") and rect or height
      end
      check(width and height and width.y == height.y and width.x < height.x,
        "the running shape's width and height share a row")
    end
    -- the Game menu's Play shows on while the game plays
    test.match(test.setting("onlr.playing"), true, "Play is on while the game plays")
    -- the panels, the tabs and the space around them take some of the tint while the game plays, and lose it at Stop
    local tinted = {}
    for _, name in ipairs({ "ecs.colorPanel", "ecs.colorTabRow", "ecs.colorBackground" }) do
      tinted[name] = test.setting(name)
    end
    test.key("Shift+F5")
    test.wait(0.5)
    for name, color in pairs(tinted) do
      test.match(test.setting(name) ~= color, true, name .. " takes the tint while the game plays, and loses it at Stop")
    end
    -- after Stop the node view shows its node file again
    test.match(test.panel(viewPanel).title, (test.panel(viewPanel).test.file or ""):match("[^/]*$"), "the node view shows its node file after Stop")
    do
      -- onlr.love may name LÖVE in double quotes and with spaces around, as Windows' Copy as path gives it (DESIGN 15.2)
      test.setSetting("onlr.love", '  "' .. (os.getenv("LOVE") or "love") .. '" ')
      os.remove("played.txt")
      test.key("F5")
      for _ = 1, 50 do
        test.wait(0.1)
        if read("played.txt") ~= "" then
          break
        end
      end
      check(read("played.txt") == "Start", "the game plays with LÖVE's path in quotes")
      test.key("Shift+F5")
      test.wait(0.5)
      -- a LÖVE that does not start says so in the console, with a link that opens the setting that names it (DESIGN 12.1)
      test.setSetting("onlr.love", "/no/such/love")
      test.key("F5")
      test.wait(0.5)
      -- the console's search shows that entry alone, at the top of its list: a right click chooses it, and its Go to follows its first link
      local log = showTab(test, "console.log", "files.tree", 120)
      test.click(log.x + 100, log.y + 18)
      test.text("did not start")
      test.wait(0.2)
      test.click(log.x + log.width / 2, log.y + 92, 3)
      test.wait(0.2)
      local chosen = test.panel(panelOf(test, "console.log")).test.chosen or ""
      check(chosen:find("^LÖVE did not start"), "the console says that LÖVE did not start: " .. chosen)
      local entries = test.menu()
      test.match(entries and entries[1], { label = "Go to", enabled = true }, "the entry has a link")
      test.choose("Go to")
      test.wait(0.3)
      local settings = false
      for _, panel in ipairs(test.panels()) do
        settings = settings or panel.type == "settings.window"
      end
      check(settings, "the link opens the Settings window")
      test.call("ecs.layout.close")
      test.wait(0.2)
      test.setSetting("onlr.love", nil)
      showTab(test, "files.tree", "console.log", 30)
    end

    -- Scale to the window, in the project settings, makes a top node and gives it the engine's onlr.screen of the window's size,
    -- 320 by 240, and copies no package; the node file and the manifest's change are one, which Ctrl+Z takes back (DESIGN 11.10)
    test.call("onlr.scaleToWindow")
    test.wait(0.3)
    save()
    check(read("packages/push/manifest.lua") == "", "no package is copied into the project")
    check(read("manifest.lua"):find('topNode = "nodes/top.lua"', 1, true), "the manifest names the top node:\n" .. read("manifest.lua"))
    local top = read("nodes/top.lua")
    check(top:find("onlr = {%s*screen = {%s*height = 240,%s*width = 320,"), "the top node has a screen of the window's size:\n" .. top)
    test.key("Ctrl+Z")
    save()
    check(not read("manifest.lua"):find("topNode"), "Ctrl+Z takes the top node out of the manifest:\n" .. read("manifest.lua"))

    -- a preview that ends shows in the console the last hundred lines that it printed, with the error that ended it, not every
    -- line since it started (DESIGN 12.1)
    local mainBefore = read("main.lua")
    local function previewCount()
      return (test.panel(panelOf(test, "console.log")).test.sources or {}).preview or 0
    end
    local function writeMain(text)
      local main = assert(io.open("main.lua", "wb"))
      main:write(text)
      main:close()
    end
    local before = previewCount()
    writeMain('for i = 1, 500 do print("line " .. i) end\nerror("the preview ends here")\n')
    test.call("onlr.restart")
    for _ = 1, 100 do
      test.wait(0.1)
      if previewCount() > before then
        break
      end
    end
    test.wait(0.5)
    local shown = previewCount() - before
    writeMain(mainBefore)
    test.call("onlr.restart")
    test.wait(1)
    -- main.lua's change on disk starts the preview again too, so it may end twice, each time with its last lines; without the
    -- limit one end shows all 500
    check(shown > 0 and shown <= 220, "the preview's last lines show when it ends, not all 500: " .. shown)

    -- a node file's getmetatable gives nothing for a text, so the file cannot reach the strings' table, which is the editor's
    -- string, and change it for the whole editor (DESIGN 4.1)
    local upper, partBefore = string.upper, read("nodes/part.lua")
    local function writePart(text)
      local part = assert(io.open("nodes/part.lua", "wb"))
      part:write(text)
      part:close()
      test.wait(1)
    end
    writePart('local strings = getmetatable("")\nif strings then strings.__index.upper = nil end\n' .. partBefore)
    local spoiled = string.upper == nil
    string.upper = upper
    writePart(partBefore)
    check(not spoiled, "a node file changes nothing of the editor's string")

    -- no panel failed
    for _, panel in ipairs(test.panels()) do
      check(not test.panel(panel.id).fault, panel.type .. " failed: " .. tostring(test.panel(panel.id).fault))
    end

    -- the session keeps what the panels read back alone, no test's data, such as the elements' rectangles or the Git panel's history,
    -- which their testState gives (OpenECS DESIGN 4.1)
    local function testData(value, path)
      if type(value) ~= "table" then
        return nil
      end
      for key, inner in pairs(value) do
        if key == "rects" or key == "history" or key == "marks" or key == "tiles" then
          return path .. "." .. tostring(key)
        end
        local found = testData(inner, path .. "." .. tostring(key))
        if found then
          return found
        end
      end
    end
    test.match(testData(test.session().workspaces, "workspaces"), nil, "the session keeps no test's data")
  end,
}
