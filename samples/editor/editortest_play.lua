-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
local help = dofile("editorhelp.lua")
local read, check, panelOf, showTab = help.read, help.check, help.panelOf, help.showTab

-- Play from the editor (DESIGN 12.1, 12.2, 12.6): the window's size, the game's prints and warnings, the running game in the node view and the
-- inspector, a LÖVE that does not start, Scale to the window, and what a preview that ends leaves in the console.
local function playTest(test)
  local function save()
    help.save(test)
  end
  -- the gizmo is at a node's own place, so it does not cover the middle of B, whose colour the checks read
  test.call("onlr.pivotOwn")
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
    -- a file that is gone, as a link of the console may name one, opens no panel
    local views = count("onlr.view")
    test.call("onlr.openFile", "nodes/gone.lua")
    test.call("onlr.openGraph", "ira-scripts/gone.lua")
    test.wait(0.2)
    check(count("onlr.view") == views and count("onlr.graph") == 0, "a file that is gone opens no panel")
    fromPanelMenu("Debug", "Console")
    check(count("console.log") == 1 and pcall(test.rect, panelOf(test, "console.log")), "Panel's Console shows the open console")
    fromPanelMenu("Project", "Files")
    check(count("files.tree") == 1 and pcall(test.rect, panelOf(test, "files.tree")), "Panel's Files shows the open files panel")
  end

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
  -- the Game bar says the frames a second on its first line, in place of a second line that nobody sees, and what cannot run is dimmed
  check(help.waitUntil(test, function()
    return test.panel(panelOf(test, "onlr.game")).test.note:find("^%d+ fps$") ~= nil
  end, 10), "the Game bar shows the frames a second")
  local stats = test.panel(panelOf(test, "onlr.game")).test.stats
  check(stats.width > 30 and stats.y + stats.height <= game.height, ("on its first line: %d wide at %d"):format(stats.width, stats.y))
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
    -- the inspector is shown first, as a panel behind a tab draws nothing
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
    -- a closed node of the running tree opens while a node in it is chosen, as one of a node file's tree does (DESIGN 13.4)
    local hierarchy = panelOf(test, "onlr.hierarchy")
    local start
    for _, node in ipairs(test.call("onlr.running").tree) do
      start = node.root and tostring(node.n) or start
    end
    local function isOpen()
      local tree = test.panel(hierarchy).test
      return tree.lent[start] == true
    end
    check(not isOpen(), "the running nodes are open at first, by themselves")
    local arrow, treeRect = test.panel(hierarchy).test.marks[start .. ":arrow"], test.rect(hierarchy)
    test.click(treeRect.x + arrow.x + arrow.width / 2, treeRect.y + arrow.y + arrow.height / 2)
    test.wait(0.2)
    check(not isOpen(), "its arrow closes the running Start")
    test.click(onView(136, 136))
    check(help.waitUntil(test, isOpen, 5), "a click on the running B opens Start in the tree")
    test.click(onView(300, 260))
    check(help.waitUntil(test, function() return not isOpen() end, 5), "it closes again when B is chosen no more")
    test.click(onView(136, 136))
    check(help.waitUntil(test, isOpen, 5), "and opens again")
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
  -- the game is a program of its own, which ends when it has read that it should
  local function stop()
    test.key("Shift+F5")
    check(help.waitUntil(test, function()
      return not test.call("onlr.running").playing
    end, 20), "the game stops")
    test.wait(0.1)
  end
  stop()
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
    stop()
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
  check(not help.exists("nodes/top.lua"), "and the node file that it made goes too")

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
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    playTest(test)
    help.noFault(test)
  end,
}
