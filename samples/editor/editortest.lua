-- The editor's test (DESIGN 16): an OpenECS test that opens this sample, acts as a user would, and checks the files
-- that the editor writes. test.sh runs it on a copy of the sample, in build/tests/work/editor/.

---A file's text, or an empty text when there is no such file.
---@return string
local function read(path)
  local file = io.open(path, "rb")
  if not file then
    return ""
  end
  local text = file:read("a")
  file:close()
  return text
end

local function check(condition, message)
  if not condition then
    error(message, 2)
  end
end

-- The id of the panel of a type, in a workspace: the Scene's when none is named, as the Script's and the Shader's have files
-- panels, consoles and Action bars too (DESIGN 13.1).
local function panelOf(test, type, workspace)
  for _, panel in ipairs(test.panels()) do
    if panel.type == type and panel.workspace == (workspace or 1) then
      return panel.id
    end
  end
  error("no panel " .. type)
end

-- Shows a panel that is a tab behind the panel shown, by a click on its tab, which is across pixels from the shown panel's left, and
-- gives its rectangle. The files panel, the console and the Git panel are tabs of one group (DESIGN 13.12), so when the panel named
-- shown is behind another of them, that one's left is the group's.
local function showTab(test, type, shown, across)
  local id = panelOf(test, type)
  local ok, rect = pcall(test.rect, id)
  if ok then
    return rect
  end
  local beside
  for _, other in ipairs({ shown, "git.view", "files.tree", "console.log" }) do
    local found, place = pcall(test.rect, panelOf(test, other))
    if found and not beside then
      beside = place
    end
  end
  beside = beside or test.rect(panelOf(test, shown))
  test.click(beside.x + across, beside.y - 14)
  test.wait(0.2)
  return test.rect(id)
end

-- A graph (DESIGN 6.8, 13.9), a function of its own, as the test's run holds as many locals as Lua allows.
-- A number's bytes, little endian.
local function le(n, bytes)
  local out = {}
  for i = 1, bytes do
    out[i] = string.char(math.floor(n / 256 ^ (i - 1)) % 256)
  end
  return table.concat(out)
end

-- The smallest executable of Windows, 64-bit, of one section that returns, and no resources.
local function smallestExe()
  local optional = le(0x20B, 2) .. ("\0"):rep(14) .. le(0x1000, 4) .. le(0x1000, 4) .. le(0x140000000, 8) .. le(0x1000, 4)
    .. le(0x200, 4) .. ("\0"):rep(8) .. le(6, 2) .. ("\0"):rep(6) .. le(0x2000, 4) .. le(0x200, 4) .. le(0, 4) .. le(2, 2)
    .. ("\0"):rep(2 + 32 + 4) .. le(16, 4) .. ("\0"):rep(128)
  local headers = "MZ" .. ("\0"):rep(0x3A) .. le(0x40, 4) .. "PE\0\0" .. le(0x8664, 2) .. le(1, 2) .. ("\0"):rep(12)
    .. le(#optional, 2) .. le(0x22, 2) .. optional .. ".text\0\0\0" .. le(0x10, 4) .. le(0x1000, 4) .. le(0x200, 4)
    .. le(0x200, 4) .. ("\0"):rep(12) .. le(0x60000020, 4)
  return headers .. ("\0"):rep(0x200 - #headers) .. "\195" .. ("\0"):rep(0x1FF)
end

-- Import (DESIGN 13.10): a map of Tiled's, as .tmx and as .tmj with a tileset of its own file, comes in as the same node file of nodes/,
-- a node for each layer: the layer of tiles a node with onlr.grid, its rows of tiles in cells, and the object layer, hidden, a node
-- whose object names a node file and is an instance of it. Its tileset comes in once, as a tileset of tilesets/ with its tile's
-- properties and its image named where it is in the project; the map's properties are told as left. New tileset makes one.
local function importTest(test)
  local here = assert(os.getenv("PWD"), "the test runs in a folder") .. "/"
  check(test.call("onlr.importMapFile", here .. "tiled/level.tmx") == "nodes/level.lua", "the .tmx comes in as nodes/level.lua")
  check(test.call("onlr.importMapFile", here .. "tiled/level.tmj") == "nodes/level 2.lua", "the .tmj comes in beside it")
  local level = read("nodes/level.lua")
  local function withoutIds(text)
    return (text:gsub('id = "%w+"', "id"):gsub("%[\"%w+\"%] = ", ""))
  end
  check(withoutIds(level) == withoutIds(read("nodes/level 2.lua")), "the .tmx and the .tmj of one map come in as the same node file:\n" ..
    level .. "\n" .. read("nodes/level 2.lua"))
  check(level:find('name = "Level"', 1, true) and level:find('name = "ground"', 1, true), "the map's node and its layer's")
  check(level:find('tileset = "tilesets/tiles.lua"', 1, true) and level:find('columns = 3', 1, true) and level:find('rows = 2', 1, true),
    "the layer of tiles is a grid of the map's size, of the tileset:\n" .. level)
  check(level:find('"1 2 0",', 1, true) and level:find('"0 1 2",', 1, true), "the layer's tiles, a row on a line")
  check(level:find('name = "things"', 1, true) and level:find("active = false", 1, true) and level:find("z = 1", 1, true),
    "the object layer is a node over the tiles, hidden as it is in Tiled")
  check(level:find('base = "nodes/part.lua"', 1, true) and level:find("posX = 16", 1, true) and level:find('name = "Goal"', 1, true),
    "the object that names a node file is an instance of it, at its place, by its name")
  local tileset = read("tilesets/tiles.lua")
  check(tileset:find('image = "tiled/tiles.png"', 1, true) and tileset:find("tileWidth = 16", 1, true),
    "the tileset of its own file is a tileset of tilesets/, whose image stays where it is in the project:\n" .. tileset)
  check(tileset:find("collidable = true", 1, true) and tileset:find("cost = 3", 1, true) and tileset:find("tile = 1,", 1, true),
    "the tile's properties, by its number from 1")
  check(read("tilesets/tiles 2.lua") == "", "the second map's tileset is the first one, not a copy")
  check(read("packages/sti/manifest.lua") == "", "Import brings no package")
  check(test.call("onlr.newTileset", "tilesets/rocks.lua") and read("tilesets/rocks.lua"):find("tileWidth = 16", 1, true),
    "New tileset makes a tileset in tilesets/")
  -- a tileset's name that leads elsewhere stays a name in tilesets/, and a path written with Windows's \ is read as one with /
  check(test.call("onlr.importMapFile", here .. "tiled/escape.tmj") == "nodes/escape.lua", "a map with a tileset named ../../../outside")
  local name = read("nodes/escape.lua"):match('tileset = "tilesets/([^"]+)%.lua"')
  check(name and not name:find("/", 1, true) and read("tilesets/" .. name .. ".lua"):find('image = "tiled/tiles.png"', 1, true),
    "its tileset is a file of tilesets/, whose image ..\\tiled\\tiles.png is the project's tiled/tiles.png: " .. tostring(name))
end

-- Painting (DESIGN 13.10): in the Tile workspace, a tile chosen in the palette and a click in the node view on the chosen grid paint it
-- with the Brush, which one Undo takes back; R's Rectangle fills a dragged rectangle, E's Erase takes a tile, and Escape leaves painting.
local function paintTest(test)
  local function waitUntil(condition, seconds)
    for _ = 1, (seconds or 10) / 0.05 do
      if condition() then
        return true
      end
      test.wait(0.05)
    end
    return condition() and true or false
  end
  local function save()
    test.key("Ctrl+S")
    test.wait()
  end
  local function shown(type)
    local found
    for _, panel in ipairs(test.panels()) do
      if panel.type == type and pcall(test.rect, panel.id) then
        found = panel.id
      end
    end
    return assert(found, "no shown panel " .. type)
  end
  local level = read("nodes/level.lua")
  local ground = level:match('id = "(%w+)",%s*name = "ground"')
  check(ground ~= nil, "the imported level has its ground:\n" .. level)
  test.call("onlr.openFile", "nodes/level.lua")
  test.wait(0.5)
  test.call("onlr.choose", "nodes/level.lua", { ground })
  -- opening the tileset shows it in the Tile workspace's single unified inspector and palette (DESIGN 13.1, 13.10)
  test.call("onlr.openProjectFile", "tilesets/tiles.lua")
  test.wait(0.3)
  local ws4Inspectors = 0
  for _, panel in ipairs(test.panels()) do
    if panel.workspace == 4 and panel.type == "onlr.inspector" then
      ws4Inspectors = ws4Inspectors + 1
    end
  end
  check(ws4Inspectors == 1, "the Tile workspace has one inspector, not a second one: " .. ws4Inspectors)
  local paletteShown = shown("onlr.palette")
  for _, panel in ipairs(test.panels()) do
    if panel.id == paletteShown then
      check(panel.workspace == 4, "a tileset opens in the Tile workspace's palette")
    end
  end
  local tileInspector = panelOf(test, "onlr.inspector", 4)
  check(waitUntil(function()
    local r = test.panel(tileInspector).state.rects
    return r and r["tile:image"] ~= nil and r["tile:tileWidth"] ~= nil
  end), "the single inspector shows the tileset's image reference and tile size")
  local paletteId = shown("onlr.palette")
  check(waitUntil(function()
    local tiles = test.panel(paletteId).state.tiles
    return tiles and tiles[2] ~= nil
  end), "the palette shows the chosen grid's tileset")
  -- choosing a node shows the node in the one inspector; clicking a tile in the palette switches the one inspector back to the tileset
  test.call("onlr.choose", "nodes/level.lua", { ground })
  check(waitUntil(function()
    local r = test.panel(tileInspector).state.rects
    return r and r[ground .. ":onlr.grid:tileset"] ~= nil
  end), "choosing a grid node shows its components in the one inspector")
  local palette, second = test.rect(paletteId), test.panel(paletteId).state.tiles[2]
  test.click(palette.x + second.x, palette.y + second.y)
  test.wait(0.1)
  check(test.call("onlr.tool") == "brush", "choosing a tile in the palette gives the Brush")
  check(waitUntil(function()
    local r = test.panel(tileInspector).state.rects
    return r and r["tile:tileWidth"] ~= nil and r["tile:tiles:add"] ~= nil
  end), "choosing a tile in the palette shows the tileset and tile properties in the one inspector")
  -- Shift and a click choose the rectangle from the last click's tile, and Ctrl and a click take a chosen tile or add one, as a list's
  -- items are chosen; the stamp's tiles are the ones that the inspector shows, one choice (DESIGN 13.10)
  local function chosenTiles()
    return table.concat(test.panel(paletteId).state.chosen or {}, " ")
  end
  local first = test.panel(paletteId).state.tiles[1]
  test.click(palette.x + first.x, palette.y + first.y, 1, "Shift")
  test.wait(0.1)
  check(chosenTiles() == "1 2", "Shift and a click choose from the last click's tile: " .. chosenTiles())
  test.click(palette.x + first.x, palette.y + first.y, 1, "Ctrl")
  test.wait(0.1)
  check(chosenTiles() == "2", "Ctrl and a click take a chosen tile: " .. chosenTiles())
  local viewId = shown("onlr.view")
  local view = test.rect(viewId)
  -- the middle button pans the view with every tile tool, as with every tool (DESIGN 13.3, 13.10), and paints nothing
  for _, key in ipairs({ "B", "E", "F", "R", "I" }) do
    test.key(key)
    local before = test.panel(viewId).state.x
    local mx, my = view.x + view.width / 2, view.y + view.height / 2
    test.press(mx, my, 2)
    test.move(mx - 20, my)
    test.move(mx - 40, my)
    test.release(mx - 40, my, 2)
    test.wait(0.1)
    check(test.panel(viewId).state.x > before, "the middle button pans the view with the tool " .. key)
  end
  test.key("B")
  save()
  check(read("nodes/level.lua") == level, "the middle button's pans paint nothing:\n" .. read("nodes/level.lua"))
  test.call("onlr.frame")
  test.wait(1)
  local state = test.panel(viewId).state
  local function cell(column, row)
    return view.x + ((column - 0.5) * 16 - state.x) * state.zoom, view.y + ((row - 0.5) * 16 - state.y) * state.zoom
  end
  -- the ground is "1 2 0" over "0 1 2"
  test.click(cell(3, 1))
  test.wait(0.2)
  save()
  check(read("nodes/level.lua"):find('"1 2 2",', 1, true), "the Brush puts the chosen tile on the grid:\n" .. read("nodes/level.lua"))
  test.key("Ctrl+Z")
  test.wait(0.1)
  save()
  check(read("nodes/level.lua") == level, "one Undo takes the tile back")
  test.key("R")
  check(test.call("onlr.tool") == "rectangle", "R is Rectangle while painting")
  local ax, ay = cell(1, 2)
  local bx, by = cell(2, 2)
  test.press(ax, ay)
  test.move((ax + bx) / 2, ay)
  test.move(bx, by)
  test.release(bx, by)
  test.wait(0.2)
  test.key("E")
  test.click(cell(1, 1))
  test.wait(0.2)
  save()
  check(read("nodes/level.lua"):find('"0 2 0",%s*"2 2 2",'), "Rectangle fills the dragged cells, and Erase takes a tile:\n" .. read("nodes/level.lua"))
  test.key("Escape")
  check(test.call("onlr.tool") == "move", "Escape leaves painting")
  test.key("Ctrl+Z")
  test.key("Ctrl+Z")
  save()
  check(read("nodes/level.lua") == level, "two Undos take both strokes back")

  -- resizing tileWidth in the tileset inspector remaps painted cells in grids and tileset entries atomically (DESIGN 13.10)
  do
    test.click(palette.x + second.x, palette.y + second.y)
    test.wait(0.2)
    local tilesBefore = read("tilesets/tiles.lua")
    local inspRect = test.rect(tileInspector)
    local tw = assert(test.panel(tileInspector).state.rects["tile:tileWidth"])
    test.click(inspRect.x + tw.x + tw.width * 0.3, inspRect.y + tw.y + tw.height / 2)
    test.key("Ctrl+A")
    test.text("32")
    test.key("Return")
    test.wait(0.3)
    save()
    check(read("tilesets/tiles.lua"):find("tileWidth = 32", 1, true), "resizing updates tileWidth:\n" .. read("tilesets/tiles.lua"))
    check(read("nodes/level.lua"):find('"1 1 0",', 1, true) and read("nodes/level.lua"):find('"0 1 1",', 1, true),
      "resizing remaps painted tile 2 to tile 1 by its centre:\n" .. read("nodes/level.lua"))
    test.key("Ctrl+Z")
    test.wait(0.2)
    save()
    check(read("tilesets/tiles.lua") == tilesBefore and read("nodes/level.lua") == level,
      "one Undo restores both the tileset and the painted cells")
  end
end

local function graphTest(test)
  local function save()
    test.key("Ctrl+S")
    test.wait()
  end
  local function waitUntil(condition, seconds)
    for _ = 1, (seconds or 10) / 0.05 do
      if condition() then
        return true
      end
      test.wait(0.05)
    end
    return condition() and true or false
  end
  -- a graph (DESIGN 6.8, 13.9): New Ira-Script makes it and shows it in the Script workspace's graph panel, whose list adds blocks;
  -- a drag from a pin to a pin wires them, a field sets a value, and each change is undone as one
  test.call("onlr.newGraph", "ira-scripts/sum.lua")
  test.call("onlr.openGraph", "ira-scripts/sum.lua")
  local graphPanel = panelOf(test, "onlr.graph", 2)
  check(waitUntil(function()
    return test.panel(graphPanel).state.file == "ira-scripts/sum.lua"
  end, 4), "the Script workspace's graph panel shows the new graph")
  local shownWorkspace
  for _, item in ipairs(test.titleBar()) do
    if item.kind == "workspace" then
      shownWorkspace = item.label or item.text
    end
  end
  check(shownWorkspace == nil or tostring(shownWorkspace):find("Script", 1, true), "the Script workspace shows: " .. tostring(shownWorkspace))
  check(read("ira-scripts/sum.lua"):find("format = 1", 1, true), "the graph's file is written:\n" .. read("ira-scripts/sum.lua"))
  -- an ira-script's Needs, under its properties, as a script's needs (DESIGN 6.6, 13.9): Add need offers the types in a core menu
  do
    local add
    check(waitUntil(function()
      add = test.panel(graphPanel).state.rects and test.panel(graphPanel).state.rects["need:add"]
      return add
    end, 4), "the list has Add need")
    local panelRect = test.rect(graphPanel)
    test.click(panelRect.x + add.x + add.width / 2, panelRect.y + add.y + add.height / 2)
    check(waitUntil(function()
      return test.menu() ~= nil
    end, 4), "Add need opens the menu of types")
    test.text("shape")
    test.wait(0.1)
    test.key("Return")
    test.wait(0.2)
    test.key("Ctrl+S")
    test.wait()
    check(read("ira-scripts/sum.lua"):find('needs = {%s*"onlr.shape"'), "Add need writes the needs:\n" .. read("ira-scripts/sum.lua"))
    test.key("Ctrl+Z")
    test.wait(0.2)
    test.key("Ctrl+S")
    test.wait()
    check(not read("ira-scripts/sum.lua"):find("needs", 1, true), "Ctrl+Z takes the need off")
  end
  local board = test.rect(graphPanel)
  local function rects()
    return test.panel(graphPanel).state.rects or {}
  end
  -- a right click on the board opens the list of blocks; the search finds Add, and Return adds it at the click
  local function addBlock(name, x, y)
    local before = {}
    for id in pairs(rects()) do
      before[id] = true
    end
    test.click(board.x + x, board.y + y, 3)
    test.wait(0.2)
    -- the right click opens the core's menu of blocks, which typing searches (DESIGN 13.9)
    check(waitUntil(function()
      return test.menu() ~= nil
    end, 4), "a right click opens the list of blocks")
    test.text(name)
    test.wait(0.1)
    test.key("Return")
    local made
    check(waitUntil(function()
      for id in pairs(rects()) do
        if not before[id] and id:match("^[^:]+:out:result$") then
          made = id:match("^[^:]+")
        end
      end
      return made ~= nil
    end, 4), "the list adds " .. name)
    return made
  end
  -- the graph shares its row with the node view (DESIGN 13.9), so the blocks go where the board shows them whole
  local first = addBlock("Add", 260, 80)
  local second = addBlock("Add", math.min(600, board.width - 240), 160)
  -- the second Add, unsaved, went to the preview, which draws no node view again for an ira-script, so no view owes it a frame,
  -- and the preview is not ended after two seconds (DESIGN 12.1). Each answer is timed on its own, so the view of a moving shader,
  -- which answers at every frame, does not hide the others. The owner saw the preview ended 17 times in five minutes, while each
  -- change of an ira-script owed a frame from every view.
  check(test.call("onlr.previewReady"), "the preview runs")
  test.wait(2.5)
  for _, line in ipairs(test.panel(panelOf(test, "console.log", 2)).state.order or {}) do
    check(not line:find("did not answer", 1, true), "an ira-script's change does not end the preview: " .. line)
  end
  local function centre(id)
    local r = rects()[id]
    check(r, "the board shows " .. id)
    return board.x + r.x + r.width / 2, board.y + r.y + r.height / 2
  end
  local fromX, fromY = centre(first .. ":out:result")
  local toX, toY = centre(second .. ":in:a")
  test.drag(fromX, fromY, toX, toY)
  test.wait(0.2)
  save()
  local text = read("ira-scripts/sum.lua")
  check(text:find('a = "' .. first .. '.result"', 1, true), "a drag from a pin to a pin wires them:\n" .. text)
  -- the second Add's b has no wire, so it shows a field
  local field = rects()[second .. ":value:b"]
  check(field, "an input without a wire shows a field")
  test.click(board.x + field.x + field.width / 2, board.y + field.y + field.height / 2)
  test.wait(0.1)
  test.key("Ctrl+A")
  test.text("5")
  test.key("Return")
  test.wait(0.2)
  save()
  text = read("ira-scripts/sum.lua")
  check(text:find("b = 5", 1, true), "the field sets the block's value:\n" .. text)
  test.screenshot("graph-wired.png")
  test.key("Ctrl+Z")
  save()
  text = read("ira-scripts/sum.lua")
  check(not text:find("b = 5", 1, true) and text:find('a = "' .. first .. '.result"', 1, true), "Ctrl+Z takes back the value only:\n" .. text)
  test.key("Ctrl+Z")
  save()
  check(not read("ira-scripts/sum.lua"):find(".result", 1, true), "and again, the wire")
  test.screenshot("graph.png")
  os.remove("ira-scripts/sum.lua")
  test.call("ecs.workspace.switch1")
  test.wait(0.2)
end


-- An ira-script (DESIGN 6.8, 13.9): the list adds an event and a flow block, a drag joins their flow, a second block of the event
-- and a wire of kinds that cannot meet are refused with why, a property dragged with Alt makes a block that sets it, Copy as Lua
-- Script writes the built script, and the Script workspace's node view plays the node file that its dropdown chose, alone.
local function scriptTest(test)
  local function save()
    test.key("Ctrl+S")
    test.wait()
  end
  local function waitUntil(condition, seconds)
    for _ = 1, (seconds or 10) / 0.05 do
      if condition() then
        return true
      end
      test.wait(0.05)
    end
    return condition() and true or false
  end
  test.call("onlr.newGraph", "ira-scripts/door.lua")
  test.call("onlr.openGraph", "ira-scripts/door.lua")
  local graphPanel = panelOf(test, "onlr.graph", 2)
  local function state()
    return test.panel(graphPanel).state
  end
  check(waitUntil(function()
    return state().file == "ira-scripts/door.lua"
  end, 4), "the Script workspace's graph panel shows the new ira-script")
  local board = test.rect(graphPanel)
  local function rects()
    return state().rects or {}
  end
  local function centre(id)
    local r = rects()[id]
    check(r, "the board shows " .. id)
    return board.x + r.x + r.width / 2, board.y + r.y + r.height / 2
  end
  local function count(pattern)
    return select(2, read("ira-scripts/door.lua"):gsub(pattern, ""))
  end
  -- a right click on empty board, where no block is, opens the list; the search finds the block, and Return adds it, whose pin
  -- of the pattern names it; a refused block adds nothing
  local function addBlock(name, x, y, pin)
    local before = {}
    for id in pairs(rects()) do
      before[id] = true
    end
    test.click(board.x + x, board.y + y, 3)
    test.wait(0.2)
    -- the right click opens the core's menu of blocks, which typing searches (DESIGN 13.9)
    check(waitUntil(function()
      return test.menu() ~= nil
    end, 4), "a right click on empty board opens the list of blocks")
    test.text(name)
    test.wait(0.1)
    test.key("Return")
    local made
    waitUntil(function()
      for id in pairs(rects()) do
        if not before[id] and id:match("^[^:]+:" .. pin .. "$") then
          made = id:match("^[^:]+")
        end
      end
      return made ~= nil
    end, 2)
    return made
  end
  local function consoleSays(text)
    for _, line in ipairs(test.panel(panelOf(test, "console.log", 2)).state.order or {}) do
      if line:find(text, 1, true) then
        return true
      end
    end
    return false
  end
  local key = addBlock("Key Pressed", 240, 40, "flow:out")
  check(key, "the list adds Key Pressed")
  local printer = addBlock("Print", math.min(560, board.width - 200), 40, "flowIn")
  check(printer, "the list adds Print")
  -- a drag from Key Pressed's flow to Print's joins them, and Key Pressed's key, which its flow gives, feeds Print's value
  local fromX, fromY = centre(key .. ":flow:out")
  local toX, toY = centre(printer .. ":flowIn")
  test.drag(fromX, fromY, toX, toY)
  test.wait(0.2)
  fromX, fromY = centre(key .. ":out:key")
  toX, toY = centre(printer .. ":in:value")
  test.drag(fromX, fromY, toX, toY)
  test.wait(0.2)
  save()
  local text = read("ira-scripts/door.lua")
  check(text:find('flow = {%s*out = "' .. printer .. '",'), "a drag from a flow pin to a block's joins their flow:\n" .. text)
  check(text:find('value = "' .. key .. '.key"', 1, true), "the key feeds Print's value:\n" .. text)
  -- a wire dropped on empty space opens the list of blocks with only those that can join it, as a core menu that typing searches;
  -- the chosen one is added there and joined (DESIGN 13.9). An event takes no wire, so the Event family is not offered.
  fromX, fromY = centre(key .. ":out:key")
  test.drag(fromX, fromY, board.x + 400, board.y + board.height - 60)
  check(waitUntil(function()
    return test.menu() ~= nil
  end, 4), "a wire dropped on empty space opens the list")
  local families = {}
  for _, entry in ipairs(test.menu() or {}) do
    families[entry.label] = true
  end
  check(families.Debug and not families.Event, "the list offers only what can join the wire")
  test.text("print")
  test.key("Return")
  test.wait(0.2)
  save()
  text = read("ira-scripts/door.lua")
  check(count('type = "debug.print"') == 2 and select(2, text:gsub('value = "' .. key .. '.key"', "")) == 2,
    "the chosen Print is added and joined to the wire:\n" .. text)
  test.key("Ctrl+Z")
  test.wait(0.2)
  save()
  check(count('type = "debug.print"') == 1, "Ctrl+Z takes it back")
  -- a second Key Pressed is refused, with why, as a graph holds one block of each event (DESIGN 6.8)
  check(not addBlock("Key Pressed", 240, board.height - 60, "flow:out"), "a second Key Pressed is refused")
  check(count('type = "event.keypressed"') == 1, "the graph keeps one Key Pressed")
  check(waitUntil(function()
    return consoleSays("Key Pressed cannot be added")
  end, 2), "the console says why a second Key Pressed is refused")
  -- a property dragged onto the board with Alt makes a block that sets it, as Unreal's variables do (DESIGN 13.9)
  local add = rects()["property:add"]
  check(add, "the properties' list has its button")
  test.click(board.x + add.x + add.width / 2, board.y + add.y + add.height / 2)
  test.wait(0.2)
  fromX, fromY = centre("property:1")
  test.drag(fromX, fromY, board.x + math.min(560, board.width - 200), board.y + 300, "Alt")
  test.wait(0.2)
  save()
  text = read("ira-scripts/door.lua")
  check(text:find('type = "property.set"', 1, true) and text:find('name = "value1"', 1, true), "Alt makes a Set of the property:\n" .. text)
  local set
  for id in pairs(rects()) do
    local block = id:match("^([^:]+):in:value$")
    if block and block ~= printer then
      set = block
    end
  end
  -- the key, a string, cannot feed the Set of a number: the wire is refused, and the console says why
  if set then
    fromX, fromY = centre(key .. ":out:key")
    toX, toY = centre(set .. ":in:value")
    test.drag(fromX, fromY, toX, toY)
    test.wait(0.2)
    check(waitUntil(function()
      return consoleSays("The wire is refused")
    end, 2), "the console says why the wire is refused")
  end
  save()
  test.screenshot("script.png")
  -- Copy as Lua script writes the built script into components/, where the save dialog starts
  local copy = rects().copyLua
  check(copy, "an ira-script's panel has Copy as Lua script")
  test.click(board.x + copy.x + copy.width / 2, board.y + copy.y + copy.height / 2)
  check(waitUntil(function()
    return test.fileDialog() ~= nil
  end, 8), "Copy as Lua script asks where to write")
  local target = test.fileDialog().location
  check(tostring(target):find("components/door_generated%.lua$"), "the dialog starts at <name>_generated.lua in components/: " .. tostring(target))
  test.fileDialog({ target })
  check(waitUntil(function()
    return read(target):find("keypressed", 1, true) ~= nil
  end, 4), "Copy as Lua script writes the built script:\n" .. read(target))
  check(read(target):find("Do not rename it to door.lua", 1, true), "and warns against the graph's name:\n" .. read(target))
  os.remove(target)
  -- the graph's own name is refused, as a script and an ira-script of one name stop the project loading
  test.click(board.x + copy.x + copy.width / 2, board.y + copy.y + copy.height / 2)
  check(waitUntil(function()
    return test.fileDialog() ~= nil
  end, 8), "Copy as Lua script asks again")
  local clash = target:gsub("door_generated%.lua$", "door.lua")
  test.fileDialog({ clash })
  test.wait(0.3)
  check(read(clash) == "", "Copy as Lua script does not write the graph's name")

  -- the Script workspace's node view follows the Scene at first; its dropdown chooses a node file of its own, which F5 plays alone,
  -- with the ira-script on its node (DESIGN 13.9)
  local file = assert(io.open("nodes/doortest.lua", "wb"))
  file:write('---@type onlr.NodeFile\nreturn {\n  format = 1,\n  id = "d00r00",\n  name = "DoorTest",\n  components = {\n    door = {},\n    marker = {},\n  },\n}\n')
  file:close()
  test.wait(0.5)
  local viewPanel = panelOf(test, "onlr.view", 2)
  test.match(test.panel(viewPanel).state.follow, true, "the Script workspace's node view follows the Scene")
  check(test.panel(viewPanel).title:find("^Follow Scene: "), "its title says so: " .. test.panel(viewPanel).title)
  local view = test.rect(viewPanel)
  test.click(view.x + 60, view.y + 16)
  test.wait(0.2)
  local labels = {}
  for _, entry in ipairs(test.menu() or {}) do
    labels[#labels + 1] = entry.label
  end
  -- it offers only the node files whose nodes use the ira-script shown, door, which start.lua's do not
  local listed = table.concat(labels, ",")
  check(labels[1] == "Follow Scene" and listed:find("nodes/doortest.lua", 1, true) and not listed:find("nodes/start.lua", 1, true),
    "its dropdown: " .. table.concat(labels, ", "))
  test.choose("nodes/doortest.lua")
  test.wait(0.3)
  test.match(test.panel(viewPanel).state, { follow = false, file = "nodes/doortest.lua" }, "the dropdown chooses a node file of its own")
  test.screenshot("script-view.png")
  os.remove("played.txt")
  test.key("F5")
  check(waitUntil(function()
    return read("played.txt") ~= ""
  end, 8), "Play plays in the Script workspace")
  check(read("played.txt") == "DoorTest", "Play plays the chosen node file alone: " .. read("played.txt"))
  test.wait(0.5)
  test.screenshot("script-play.png")
  test.key("Shift+F5")
  test.wait(0.5)
  -- following the Scene again, Play plays the game from its start
  test.click(view.x + 60, view.y + 16)
  test.wait(0.2)
  test.choose("Follow Scene")
  test.wait(0.3)
  test.match(test.panel(viewPanel).state.follow, true, "Follow Scene follows the Scene again")
  os.remove("played.txt")
  test.key("F5")
  check(waitUntil(function()
    return read("played.txt") ~= ""
  end, 8), "Play plays the game")
  check(read("played.txt") == "Start", "Play plays the game from its start while the view follows the Scene: " .. read("played.txt"))
  test.key("Shift+F5")
  test.wait(0.5)
  os.remove("played.txt")
  -- a node file opened while the Script workspace shows opens in the Scene's node views, and the Scene shows, as Unity opens a scene
  -- in its Scene view; the Script workspace's view stays as it was (DESIGN 13.3)
  test.call("onlr.openFile", "nodes/doortest.lua")
  local opened
  check(waitUntil(function()
    for _, panel in ipairs(test.panels()) do
      if panel.type == "onlr.view" and panel.workspace == 1 and test.panel(panel.id).state.file == "nodes/doortest.lua" then
        opened = panel.id
      end
    end
    return opened ~= nil
  end, 4), "a node file opened from the Script workspace opens in the Scene's node views")
  local shown
  for _, item in ipairs(test.titleBar()) do
    shown = item.kind == "workspace" and item.label or shown
  end
  check(tostring(shown):find("Scene", 1, true), "and the Scene workspace shows: " .. tostring(shown))
  test.match(test.panel(viewPanel).state.follow, true, "the Script workspace's node view still follows the Scene")
  test.screenshot("script-opens-scene.png")
  -- its view closes again, and the Script workspace shows, where the graph is
  test.call("ecs.layout.close")
  test.call("ecs.workspace.switch2")
  test.wait(0.2)
  -- the list's Event holds a submenu for each kind of event, as Keyboard (DESIGN 13.9)
  test.click(board.x + 240, board.y + board.height - 40, 3)
  test.wait(0.2)
  test.choose("Event")
  test.choose("Keyboard")
  test.choose("Key Released")
  test.wait(0.2)
  save()
  check(count('type = "event.keyreleased"') == 1, "Event › Keyboard › Key Released adds its block")
  -- a call's block follows its function's annotations when they change on disk, as one change that is undone (DESIGN 13.9)
  os.execute("mkdir shared")
  local calc = assert(io.open("shared/calc.lua", "wb"))
  calc:write("local calc = {}\n---Twice a number.\n---@param x number\n---@return number value\n---@pure\n"
    .. "function calc.twice(x)\n  return x * 2\nend\nreturn calc\n")
  calc:close()
  test.wait(1)
  local twice = addBlock("twice", 240, board.height - 120, "out:value")
  check(twice, "the search adds a call of shared/'s twice")
  save()
  calc = assert(io.open("shared/calc.lua", "wb"))
  calc:write("local calc = {}\n---A number times another.\n---@param x number\n---@param by number\n---@return number value\n"
    .. "---@pure\nfunction calc.twice(x, by)\n  return x * by\nend\nreturn calc\n")
  calc:close()
  check(waitUntil(function()
    return consoleSays("calc\").twice changed") or consoleSays("twice changed")
  end, 6), "the console says that the block takes its function's new pins")
  save()
  check(count('name = "by"') == 1, "the block takes the new parameter by")
  test.key("Ctrl+Z")
  test.wait(0.2)
  save()
  check(count('name = "by"') == 0, "Undo gives the block its pins back")
  os.remove("shared/calc.lua")
  -- Convert to script asks, then writes components/door.lua and moves the graph to the trash; the panel shows no graph then
  local convert = rects().convertLua
  check(convert, "an ira-script's panel has Convert to script")
  test.click(board.x + convert.x + convert.width / 2, board.y + convert.y + convert.height / 2)
  check(waitUntil(function()
    return test.dialog() ~= nil
  end, 4), "Convert to script asks first")
  check(test.dialog().message:find("components/door.lua", 1, true), "naming the script: " .. tostring(test.dialog().message))
  test.key("Return")
  check(waitUntil(function()
    return read("components/door.lua"):find("keypressed", 1, true) ~= nil and read("ira-scripts/door.lua") == ""
  end, 8), "Convert to script replaces the graph with the script")
  check(waitUntil(function()
    return state().file == nil
  end, 4), "and the graph panel shows no graph")
  test.screenshot("script-converted.png")
  os.remove("components/door.lua")
  os.remove("nodes/doortest.lua")
  os.remove("ira-scripts/door.lua")
  test.call("ecs.workspace.switch1")
  test.wait(0.2)
end


-- An ira-shader (DESIGN 13.9): the Shader workspace's graph panel starts with its Output, the Preview panel draws it, each block shows
-- a picture of its value, a block that names no property is red, and Copy as GLSL writes the whole shader.
local function shaderTest(test)
  local function save()
    test.key("Ctrl+S")
    test.wait()
  end
  local function waitUntil(condition, seconds)
    for _ = 1, (seconds or 10) / 0.05 do
      if condition() then
        return true
      end
      test.wait(0.05)
    end
    return condition() and true or false
  end
  test.call("onlr.newGraph", "ira-shaders/glow.lua")
  test.call("onlr.openGraph", "ira-shaders/glow.lua")
  local graphPanel, previewPanel = panelOf(test, "onlr.graph", 3), panelOf(test, "onlr.preview", 3)
  local function state()
    return test.panel(graphPanel).state
  end
  check(waitUntil(function()
    return state().file == "ira-shaders/glow.lua"
  end, 4), "the Shader workspace's graph panel shows the new ira-shader")
  check(read("ira-shaders/glow.lua"):find('type = "output.color"', 1, true), "a new ira-shader has its Output:\n" .. read("ira-shaders/glow.lua"))
  check(waitUntil(function()
    return test.panel(previewPanel).state.shown == true
  end, 8), "the Preview panel shows the shader")
  -- a new Output's colour is one for every pixel, so its picture starts folded (DESIGN 13.9); Drawn Pixel's wire unfolds it, below
  test.wait(0.5)
  check((state().pictures or 0) == 0, "a new Output's picture starts folded: " .. tostring(state().pictures))
  local board = test.rect(graphPanel)
  local function rects()
    return state().rects or {}
  end
  local output
  for id in pairs(rects()) do
    output = output or id:match("^([^:]+):in:color$")
  end
  check(output, "the Output block has its colour's pin")
  -- the list adds Image, whose colour is wired into the Output's
  local before = {}
  for id in pairs(rects()) do
    before[id] = true
  end
  test.click(board.x + 300, board.y + 80, 3)
  test.wait(0.2)
  -- the right click opens the core's menu of blocks, which typing searches (DESIGN 13.9)
  check(waitUntil(function()
    return test.menu() ~= nil
  end, 4), "a right click opens the list of blocks")
  test.text("Drawn Pixel")
  test.wait(0.1)
  test.key("Return")
  local image
  check(waitUntil(function()
    for id in pairs(rects()) do
      if not before[id] and id:match(":out:color$") then
        image = id:match("^[^:]+")
      end
    end
    return image ~= nil
  end, 4), "the list adds Image")
  local function centre(id)
    local r = rects()[id]
    check(r, "the board shows " .. id)
    return board.x + r.x + r.width / 2, board.y + r.y + r.height / 2
  end
  local fromX, fromY = centre(image .. ":out:color")
  local toX, toY = centre(output .. ":in:color")
  test.drag(fromX, fromY, toX, toY)
  test.wait(0.2)
  save()
  check(read("ira-shaders/glow.lua"):find('color = "' .. image .. '.color"', 1, true), "Image's colour feeds the Output:\n" .. read("ira-shaders/glow.lua"))
  check(waitUntil(function()
    return (state().pictures or 0) >= 2
  end, 8), "Drawn Pixel shows its picture too, and the Output, which it reaches")
  -- a right click on a block opens its menu (DESIGN 13.9): Disconnect takes its wires off, as one change that Ctrl+Z undoes
  local bx, by = centre(image)
  test.click(bx, by - rects()[image].height / 2 + 6, 3)
  check(waitUntil(function()
    return test.menu() ~= nil
  end, 4), "a right click on a block opens its menu")
  local labels = {}
  for _, entry in ipairs(test.menu() or {}) do
    labels[#labels + 1] = entry.label
  end
  check(table.concat(labels, ", ") == "Duplicate, Copy, Delete, Disconnect, Fold Picture", "the block's menu: " .. table.concat(labels, ", "))
  test.choose("Disconnect")
  test.wait(0.2)
  save()
  check(not read("ira-shaders/glow.lua"):find(image .. '.color"', 1, true), "Disconnect takes the wire off:\n" .. read("ira-shaders/glow.lua"))
  test.key("Ctrl+Z")
  test.wait(0.2)
  save()
  check(read("ira-shaders/glow.lua"):find('color = "' .. image .. '.color"', 1, true), "Ctrl+Z puts it back")
  -- a Get that names no property: the graph does not build, the block is red, and the Preview panel says why
  for id in pairs(rects()) do
    before[id] = true
  end
  -- below the blocks, which their pictures make tall
  test.click(board.x + 300, board.y + board.height - 60, 3)
  test.wait(0.2)
  -- the right click opens the core's menu of blocks, which typing searches (DESIGN 13.9)
  check(waitUntil(function()
    return test.menu() ~= nil
  end, 4), "the list opens again")
  test.text("Get")
  test.wait(0.1)
  test.key("Return")
  check(waitUntil(function()
    return state().problem ~= nil and state().problem ~= ""
  end, 8), "a Get that names no property is red: " .. tostring(state().problem))
  check(waitUntil(function()
    return test.panel(previewPanel).state.problem ~= nil
  end, 8), "the Preview panel says why")
  test.screenshot("shader-error.png")
  test.key("Ctrl+Z")
  check(waitUntil(function()
    return state().problem == nil and test.panel(previewPanel).state.problem == nil
  end, 8), "Ctrl+Z takes the Get away, and the graph builds again")
  test.screenshot("shader.png")
  -- Copy as GLSL writes the whole shader where the save dialog says
  local copy = rects().copyGlsl
  check(copy, "an ira-shader's panel has Copy as GLSL")
  test.click(board.x + copy.x + copy.width / 2, board.y + copy.y + copy.height / 2)
  check(waitUntil(function()
    return test.fileDialog() ~= nil
  end, 8), "Copy as GLSL asks where to write")
  local target = test.fileDialog().location
  check(tostring(target):find("ira%-shaders/glow%.glsl$"), "the dialog starts at a .glsl beside the graph: " .. tostring(target))
  test.fileDialog({ target })
  check(waitUntil(function()
    return read(target):find("vec4 effect", 1, true) ~= nil
  end, 4), "Copy as GLSL writes the whole shader:\n" .. read(target))
  os.remove(target)
  -- a graph with a change that is not saved, whose panel closes with Discard, goes back to what is on disk: opened again, it
  -- shows no change (DESIGN 13.6)
  local onDisk = read("ira-shaders/glow.lua")
  test.click(board.x + 300, board.y + board.height - 60, 3)
  check(waitUntil(function()
    return test.menu() ~= nil
  end, 4), "the list opens for a change to discard")
  test.text("Checkers")
  test.wait(0.1)
  test.key("Return")
  check(waitUntil(function()
    return test.call("onlr.text", "ira-shaders/glow.lua"):find("pattern.checkers", 1, true) ~= nil
  end, 4), "the graph holds a change that is not saved")
  test.key("Alt+W")
  test.key("X")
  check(waitUntil(function()
    return test.dialog() ~= nil
  end, 4), "closing the graph with a change asks first")
  check(test.dialog().buttons[2] == "Discard", "its second button discards: " .. tostring(test.dialog().buttons[2]))
  test.key("Right")
  test.key("Return")
  test.wait(0.3)
  check(not test.call("onlr.text", "ira-shaders/glow.lua"):find("pattern.checkers", 1, true), "Discard takes the change away")
  check(read("ira-shaders/glow.lua") == onDisk, "and writes nothing")
  test.call("onlr.openGraph", "ira-shaders/glow.lua")
  test.wait(0.3)
  os.remove("ira-shaders/glow.lua")
  test.call("ecs.workspace.switch1")
  test.wait(0.2)
end

-- After Play and Stop, the node view shows its file again, and a click chooses a node there: the view dropped the running game's
-- nodes, so it asks the preview for all of its file's bounds, which the preview sends only as they change (DESIGN 12.3, 12.6).
-- A function of its own, as the test's run holds as many locals as Lua allows.
local function playStopTest(test, waitUntil)
  -- The view has moved since the test began, so it is fitted to A, which it then shows in its middle.
  local function chooseA()
    test.call("onlr.showNodeView")
    test.call("onlr.choose", "nodes/start.lua", { "aaaaaa" })
    test.call("onlr.frame")
    test.call("onlr.choose", "nodes/start.lua", {})
    test.wait(0.3)
    local view = test.rect(panelOf(test, "onlr.view"))
    local x, y = view.x + view.width / 2, view.y + view.height / 2
    return waitUntil(function()
      test.click(x, y)
      test.wait(0.2)
      return (test.call("onlr.chosen").paths or {})[1] == "aaaaaa"
    end, 5)
  end
  check(chooseA(), "a click chooses A before Play")
  test.call("onlr.play")
  check(waitUntil(function()
    for _, panel in ipairs(test.panels()) do
      if panel.title == "Running game" then
        return true
      end
    end
    return false
  end, 10), "the node view shows the running game")
  test.call("onlr.stop")
  check(waitUntil(function()
    for _, panel in ipairs(test.panels()) do
      if panel.title == "Running game" then
        return false
      end
    end
    return true
  end, 10), "after Stop, the node view shows its file again")
  check(chooseA(), "after Stop, a click in the node view chooses A again")
end

-- File's New project closes the project and shows the Start panel (DESIGN 13.2): its form names the game and the folder that holds
-- it, whose folder takes the game's name in small letters; the window is 1280 by 720 at first, and every package of
-- ONLR's is ticked, so None and one click give one. Then the Packages panel (DESIGN 11.2, 13.11): Add copies a package in, an older
-- copy offers Update, Remove is refused while a node uses the package, and Remove unused takes the rest. The sample opens again.
-- A function of its own, as the test's run holds as many locals as Lua allows.
local function newProjectTest(test, save, waitUntil)
  save()
  local here = assert(os.getenv("PWD"), "the test runs in a folder")
  local beside = here:match("^(.*/)[^/]+/?$")
  local made = beside .. "new-game-2/"
  os.execute(("rm -rf '%s'"):format(made))
  local function shown(type)
    for _, panel in ipairs(test.panels()) do
      if panel.type == type and pcall(test.rect, panel.id) then
        return panel.id
      end
    end
  end
  test.call("onlr.newProject")
  check(waitUntil(function()
    return test.call("onlr.folder") == "" and shown("onlr.start") ~= nil
  end), "New project closes the project and shows the Start panel")
  local id = shown("onlr.start")
  local panel = test.rect(id)
  local function at(name)
    local r = assert(test.panel(id).state.rects[name], "the Start panel shows " .. name)
    return panel.x + r.x + r.width / 2, panel.y + r.y + r.height / 2
  end
  test.click(at("name"))
  test.key("Ctrl+A")
  test.text("New Game 2")
  test.click(at("location"))
  test.key("Ctrl+A")
  test.text(beside)
  test.click(at("none"))
  test.wait(0.1)
  test.click(at("package:push"))
  test.wait(0.1)
  test.click(at("create"))
  check(waitUntil(function()
    return test.call("onlr.folder") == made
  end), "Create makes the project and opens it: " .. tostring(test.call("onlr.folder")))
  local manifest = read(made .. "manifest.lua")
  for _, line in ipairs({ 'name = "New Game 2"', 'id = "newgame2"', 'startNode = "nodes/start.lua"', 'defaultFilter = "nearest"', "width = 1280",
    "height = 720" }) do
    check(manifest:find(line, 1, true), "the new project's manifest holds " .. line .. ":\n" .. manifest)
  end
  check(read(made .. "nodes/start.lua"):find('name = "Start"', 1, true), "the start node is an empty node named Start")
  check(read(made .. "packages/onlr/manifest.lua"):find('name = "onlr"', 1, true), "the new project holds the engine")
  check(read(made .. "packages/push/manifest.lua") ~= "" and read(made .. "packages/bump/manifest.lua") == "", "the new project holds the ticked package only")
  for _, dir in ipairs({ "components", "shared", "ira-scripts", "ira-shaders" }) do
    local handle = io.popen(("test -d '%s%s' && echo yes"):format(made, dir))
    check(handle and handle:read("*a"):find("yes", 1, true), "the new project has the folder " .. dir)
    if handle then
      handle:close()
    end
  end
  check(not shown("onlr.start"), "the Start panel goes when a project opens")

  -- the Packages panel: Add bump with its button
  test.call("onlr.showPackages")
  check(waitUntil(function()
    local p = shown("onlr.packages")
    return p and test.panel(p).state.rects.Addbump ~= nil
  end), "the Packages panel offers to add bump")
  local packagesId = shown("onlr.packages")
  local function click(name)
    local r = assert(test.panel(packagesId).state.rects[name], "the Packages panel shows " .. name)
    local p = test.rect(packagesId)
    test.click(p.x + r.x + r.width / 2, p.y + r.y + r.height / 2)
  end
  click("Addbump")
  check(waitUntil(function()
    return read(made .. "packages/bump/manifest.lua") ~= ""
  end), "Add copies bump into the project")
  -- a node with bump.body uses bump, so Remove is refused, and Remove unused keeps it
  local start = read(made .. "nodes/start.lua")
  local file = assert(io.open(made .. "nodes/start.lua", "w"))
  file:write((start:gsub('name = "Start",', 'name = "Start",\n  components = { bump = { body = {} } },', 1)))
  file:close()
  check(waitUntil(function()
    local uses = test.call("onlr.packageUses", "bump")
    return #uses == 1 and uses[1].file == "nodes/start.lua"
  end), "the start node uses bump: " .. #test.call("onlr.packageUses", "bump") .. "\n" .. read(made .. "nodes/start.lua"))
  check(not test.call("onlr.removePackage", "bump"), "Remove is refused while a node uses the package")
  -- an older copy of push offers Update, which puts ONLR's back
  local pushManifest = read(made .. "packages/push/manifest.lua")
  file = assert(io.open(made .. "packages/push/manifest.lua", "w"))
  file:write((pushManifest:gsub('version = "[%d.]+"', 'version = "0.0.1"', 1)))
  file:close()
  local function entry(name)
    for _, e in ipairs(test.call("onlr.packages")) do
      if e.name == name then
        return e
      end
    end
  end
  check(entry("push").older, "an older copy is told")
  check(test.call("onlr.updatePackage", "push") and read(made .. "packages/push/manifest.lua") == pushManifest, "Update puts ONLR's copy back")
  -- push is used by nothing: Remove unused asks, and takes it
  click("removeUnused")
  check(waitUntil(function()
    return test.dialog() ~= nil
  end, 4), "Remove unused asks first")
  check(test.dialog().message:find("push", 1, true) and not test.dialog().message:find("bump", 1, true), "naming the unused: " .. test.dialog().message)
  test.key("Return")
  check(waitUntil(function()
    return read(made .. "packages/push/manifest.lua") == "" and read(made .. "packages/bump/manifest.lua") ~= ""
  end), "Remove unused takes push and keeps bump")
  test.call("onlr.open", here)
  test.wait(0.5)
  os.execute(("rm -rf '%s'"):format(made))
end

-- The Git panel (DESIGN 13.12, OpenECS-std DESIGN 35): the project's copy becomes a repository of its own, and a changed node file shows in
-- Changes, with its letter, and as a mark in the files panel, a dot on its folder; the project's unsaved files are what the panel asks about.
-- The copy's .git goes at the end.
local function gitTest(test)
  local here = test.call("onlr.folder")
  local function git(...)
    local out, code = test.call("process.run", { "git", ... }, here, {}, "")
    check(code == 0, "git " .. table.concat({ ... }, " ") .. ": " .. tostring(out))
  end
  local gitPanel, filesPanel = panelOf(test, "git.view"), panelOf(test, "files.tree")
  local function state()
    return test.panel(gitPanel).state
  end
  local function settled(condition)
    for _ = 1, 200 do
      if state().idle and condition() then
        return true
      end
      test.wait(0.05)
    end
    return false
  end
  git("init", "-q")
  git("config", "user.name", "Tester")
  git("config", "user.email", "tester@example.com")
  git("config", "commit.gpgsign", "false")
  git("add", "-A")
  git("commit", "-q", "-m", "The sample")
  test.call("git.refresh")
  check(settled(function()
    return state().found and #state().changes == 0
  end), "the project is a repository with nothing changed")

  local start = read("nodes/start.lua")
  local file = assert(io.open("nodes/start.lua", "wb"))
  file:write(start .. "\n")
  file:close()
  test.call("git.refresh")
  check(settled(function()
    local changes = state().changes
    return #changes == 1 and changes[1].path == "nodes/start.lua" and changes[1].letter == "M"
  end), "Changes shows the node file, changed")
  showTab(test, "files.tree", "console.log", 30)
  -- the grid shows the project's top, with nodes/ and its dot, or nodes/ itself, where the chosen nodes' file is, with its letter
  local function marks()
    return test.panel(filesPanel).state.marks or {}
  end
  check(settled(function()
    return marks().nodes == "•" or marks()["nodes/start.lua"] == "M"
  end), "the files panel marks the node file, or the folder that holds it: " .. tostring(test.panel(filesPanel).state.dir))
  check(#test.call("onlr.unsavedFiles") == 0, "the project has no unsaved files")

  file = assert(io.open("nodes/start.lua", "wb"))
  file:write(start)
  file:close()
  test.wait(1)
  os.execute(("rm -rf '%s.git'"):format(here))
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    local start, outer = read("nodes/start.lua"), read("nodes/outer.lua")

    -- ONLR's packages, which the editor reads to offer a newer one (DESIGN 11.2): each has its own version, and one that wraps a library,
    -- which its library/ holds, names the library's version, source and licence in library; the engine wraps none
    for _, name in ipairs({ "anim8", "astar", "audio", "baton", "binser", "bump", "flux", "moonshine", "onlr", "particles", "physics", "push", "shadows", "smiti18n", "statemachine", "suit", "tick" }) do
      local text = read("../../../../packages/" .. name .. "/manifest.lua")
      local chunk = load(text, name, "t", {})
      local ok, manifest = pcall(assert(chunk, name .. "'s manifest loads"))
      check(ok and type(manifest) == "table" and manifest.name == name and manifest.source == nil, name .. "'s manifest")
      check(type(manifest.version) == "string" and manifest.version:match("^%d+%.%d+%.%d+$"), name .. "'s version is the package's own")
      local wraps = name ~= "onlr" and read("../../../../packages/" .. name .. "/init.lua") ~= ""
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
    -- the menus' entries have short names, as Unity's: Undo and Redo, not the history's descriptions, and the Game menu's names say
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
      -- Panel lists ONLR's panel types directly at the top sorted by title, separated from OpenECS-std's below, with a bullet on each
      -- type open in the current workspace; Window holds the layout's entries alone (DESIGN 13.2)
      test.click(parts[4].rect.x + parts[4].rect.width / 2, parts[4].rect.y + parts[4].rect.height / 2)
      test.wait(0.2)
      local byLabel, order = {}, {}
      for i, entry in ipairs(test.menu() or {}) do
        byLabel[entry.label] = { at = i, keys = entry.keys }
        order[#order + 1] = entry.label
      end
      test.key("Escape")
      test.wait(0.2)
      local panelMenu, window = ", " .. table.concat(order, ", ") .. ", ", menuLabels(parts[5])
      check(not panelMenu:find(", onlr, ", 1, true) and byLabel.Transform and byLabel.Console and byLabel.History
        and byLabel.Transform.at < byLabel.Console.at and byLabel.Console.at < byLabel.History.at, "the Panel menu: " .. panelMenu)
      check(byLabel.Inspector.keys == "\u{2022}" and byLabel["Project settings"].keys == nil, "open panel types in Scene are marked with a bullet")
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
      local bar, barState = test.rect(panelOf(test, "onlr.overlays")), test.panel(panelOf(test, "onlr.overlays")).state
      check(barState.grid.on == false and barState.frame.on == false and barState.gizmos.on == true, "the bar shows Grid and Frame off")
      local motion = barState.motion.rect
      test.click(bar.x + motion.x + motion.width / 2, bar.y + motion.y + motion.height / 2)
      test.wait(0.2)
      test.match(test.panel(panelOf(test, "onlr.view")).state.overlays, { grid = false, frame = false, motion = false }, "the view keeps its overlays")
      test.click(bar.x + motion.x + motion.width / 2, bar.y + motion.y + motion.height / 2)
      test.call("onlr.toggleOverlay", "grid")
      test.call("onlr.toggleOverlay", "frame")
      test.wait(0.2)
      check(gridLine() and frameLine() == framed and test.panel(panelOf(test, "onlr.view")).state.overlays == nil, "every overlay shows again")

      -- while Snap is off, the step's field is dimmed and takes no typing, as the owner chose on 2026-12-04 (DESIGN 13.3)
      local transform = test.rect(panelOf(test, "onlr.transform"))
      local field = test.panel(panelOf(test, "onlr.transform")).state.step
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
    local field = test.panel(panelOf(test, "onlr.transform")).state.step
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
      local rects = test.panel(panelOf(test, "onlr.inspector")).state.rects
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
    end

    -- a drag sideways on a number in the inspector shows each value in the preview at once, and the file and the history get only the
    -- release's, as one change (DESIGN 13.4): A's Position X dragged 100 units right moves its red square away before the release
    do
      local posX = test.panel(panelOf(test, "onlr.inspector")).state.rects["aaaaaa:posX"]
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
        for key in pairs(test.panel(panelOf(test, "onlr.inspector")).state.rects or {}) do
          browse = key:match("onlr%.sprite:image:browse$") and key or browse
        end
        return browse ~= nil
      end, 4)
      check(browse ~= nil, "the sprite's image has its dialog's button")
      if browse then
        local box, r = test.rect(panelOf(test, "onlr.inspector")), test.panel(panelOf(test, "onlr.inspector")).state.rects[browse]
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
      return test.panel(panelOf(test, "onlr.hierarchy")).state.chosen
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
      return test.panel(panelOf(test, "onlr.hierarchy")).state.chosen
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
    test.match(test.panel(panelOf(test, "onlr.hierarchy")).state.open, { p4rt01 = true }, "Right opens Part")
    test.key("Left")
    check(not test.panel(panelOf(test, "onlr.hierarchy")).state.open.p4rt01, "Left closes it")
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
      local r = assert(test.panel(panelOf(test, "onlr.hierarchy")).state.marks[id], "the node hierarchy shows " .. id)
      return tree.x + r.x + r.width / 2, tree.y + r.y + r.height / 2
    end
    for _, mark in ipairs({ "hidden", "locked" }) do
      local r = test.panel(panelOf(test, "onlr.hierarchy")).state.marks["bbbbbb:" .. mark]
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
        local r = test.panel(panel).state.rects[id]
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
      return tip ~= nil and tip.text == "From components/thing.lua"
    end, 4), "the heading's tooltip names its file: " .. tostring(test.tooltip() and test.tooltip().text))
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

    -- the menu's second entry, Move up, after Open script, moves A's thing above its shape: the node file keeps the order, which
    -- the inspector shows, and the move is one change (DESIGN 13.4)
    rx, ry = row(2)
    test.click(rx, ry)
    test.wait(0.2)
    hx, hy = inspected("aaaaaa:thing:heading", 0.2)
    test.click(hx, hy, 3)
    test.key("Down")
    test.key("Return")
    test.wait(0.2)
    save()
    check(read("nodes/start.lua"):find('componentOrder = {%s*"onlr.paint",%s*"thing",%s*"onlr.shape",%s*}'),
      "Move up writes the order:\n" .. read("nodes/start.lua"))
    local ordered = test.panel(panelOf(test, "onlr.inspector")).state.rects
    check(ordered["aaaaaa:thing:heading"].y < ordered["aaaaaa:onlr.shape:heading"].y, "the inspector shows thing above the shape")
    -- a component's rows have a gap between them, as the node's own rows do, so its fields do not touch
    local width, height = ordered["aaaaaa:onlr.shape:width"], ordered["aaaaaa:onlr.shape:height"]
    check(width and height and height.y - (width.y + width.height) >= 4, "the shape's Width and Height fields do not touch")
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the move is one change, undone")

    -- onlr.paint's lineWidth is hidden while mode is "fill" and shown when mode is "line" (DESIGN 6.2, when)
    do
      local rects = test.panel(panelOf(test, "onlr.inspector")).state.rects
      check(rects["aaaaaa:onlr.paint:mode"] ~= nil and rects["aaaaaa:onlr.paint:lineWidth"] == nil,
        "onlr.paint hides lineWidth while mode is fill")
      local mx, my = inspected("aaaaaa:onlr.paint:mode")
      test.click(mx, my)
      test.wait(0.1)
      test.choose("line")
      check(waitUntil(function()
        local r = test.panel(panelOf(test, "onlr.inspector")).state.rects
        return r and r["aaaaaa:onlr.paint:lineWidth"] ~= nil
      end, 2), "onlr.paint shows lineWidth when mode becomes line")
      test.key("Ctrl+Z")
      test.wait(0.1)
      save()
      check(read("nodes/start.lua") == start and test.panel(panelOf(test, "onlr.inspector")).state.rects["aaaaaa:onlr.paint:lineWidth"] == nil,
        "Undo puts fill back and hides lineWidth again")
    end

    -- the menu's first entry, Open script, opens the type's script with the command that console.editor names: here one that
    -- marks the file, so no code editor starts (DESIGN 13.4)
    test.setSetting("console.editor", "touch {file}.opened")
    hx, hy = inspected("aaaaaa:thing:heading", 0.2)
    test.click(hx, hy, 3)
    local entries = test.menu()
    test.match(entries and entries[1], { label = "Open script", enabled = true, chosen = true }, "the component's menu starts with Open script")
    test.key("Return")
    local opened = false
    for _ = 1, 20 do
      test.wait(0.1)
      opened = io.open("components/thing.lua.opened") ~= nil
      if opened then
        break
      end
    end
    check(opened, "Open script opens components/thing.lua")
    os.remove("components/thing.lua.opened")
    test.setSetting("console.editor", nil)

    -- the lock keeps A in the inspector while B is chosen, until it is turned off (DESIGN 13.4)
    test.click(inspected("lock"))
    test.wait(0.2)
    rx, ry = row(3)
    test.click(rx, ry)
    test.wait(0.2)
    local locked = test.panel(panelOf(test, "onlr.inspector")).state
    check(locked.rects["aaaaaa:thing:heading"] and not locked.rects["bbbbbb:thing:heading"], "the locked inspector shows A")
    test.match(locked.lock, { file = "nodes/start.lua", paths = { "aaaaaa" } }, "the lock is kept in the panel's state")
    test.click(inspected("lock"))
    test.wait(0.2)
    check(test.panel(panelOf(test, "onlr.inspector")).state.rects["bbbbbb:thing:heading"], "unlocked, it shows B")

    -- a number with a range shows a slider under its heading, Movement: a drag to its end is one change, at the release (DESIGN 13.4)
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

    -- a list starts folded, and a click on its heading opens it (DESIGN 13.4); its Add adds a tag, also when no instance marks its
    -- value, as one change
    fold("aaaaaa:thing:tags")
    test.click(inspected("aaaaaa:thing:tags:add"))
    test.wait(0.2)
    save()
    check(read("nodes/start.lua"):find("tags = {"), "Add puts a tag in the list:\n" .. read("nodes/start.lua"))
    -- an item's × is at the end of its row, and takes it out of the list
    local itemRect = test.panel(panelOf(test, "onlr.inspector")).state.rects["aaaaaa:thing:tags#1"]
    local removeRect = test.panel(panelOf(test, "onlr.inspector")).state.rects["aaaaaa:thing:tags#1:remove"]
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
    -- a list folds as a component does: a click on Tags' heading hides its items and Add, and another shows them (DESIGN 13.4)
    test.click(inspected("aaaaaa:thing:tags:heading", 0.2))
    test.wait(0.2)
    check(test.panel(panelOf(test, "onlr.inspector")).state.rects["aaaaaa:thing:tags:add"] == nil, "a click on Tags folds the list")
    test.click(inspected("aaaaaa:thing:tags:heading", 0.2))
    test.wait(0.2)
    check(test.panel(panelOf(test, "onlr.inspector")).state.rects["aaaaaa:thing:tags:add"] ~= nil, "and another opens it")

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
      local rects = test.panel(panelOf(test, "onlr.inspector")).state.rects
      check(rects["aaaaaa:onlr.camera.follow:needs"] and rects["aaaaaa:onlr.camera.view:neededBy"],
        "follow's card says what it needs, and view's what needs it")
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
          local shown = test.panel(panelOf(test, "onlr.inspector")).state.rects or {}
          addNeeds = shown["aaaaaa:onlr.camera.follow:addNeeds"]
          return addNeeds
        end, 4)
        check(addNeeds ~= nil, "follow's card warns that the node lacks view:\n" .. lacking)
        check(read("nodes/start.lua") == lacking, "the warning adds nothing by itself")
        if addNeeds then
          test.click(inspected("aaaaaa:onlr.camera.follow:addNeeds"))
          test.wait(0.2)
          save()
          check(read("nodes/start.lua"):find("view = {}", 1, true), "Add adds the view that follow needs:\n" .. read("nodes/start.lua"))
        end
        written = assert(io.open("nodes/start.lua", "wb"))
        written:write(start)
        written:close()
        settle()
      end
      -- an ira-script's Open graph, in place of Open script, opens its blocks in the Script workspace's graph panel, not its code (DESIGN 13.4)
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
      local sx, sy = inspected("aaaaaa:sum:heading", 0.2)
      test.click(sx, sy, 3)
      test.choose("Open graph")
      test.wait(0.5)
      test.match(test.panel(panelOf(test, "onlr.graph", 2)).state.file, "ira-scripts/sum.lua", "an ira-script's Open graph opens its graph")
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
      local still = test.panel(inspector).state.rects["aaaaaa:addComponent"].y
      os.execute("mkdir components/extra && printf 'return {}\\n' > components/extra/one.lua")
      for _ = 1, 30 do
        test.wait(0.03)
        local now = test.panel(inspector).state.rects["aaaaaa:addComponent"].y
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
      panelState = test.panel(panelOf(test, "onlr.inspector")).state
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
    -- so does Rename, the third entry of the node's menu, after Add child and Add grid
    test.click(rx, ry, 3)
    test.key("Down")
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
      local sceneView = test.panel(panelOf(test, "onlr.view", 1)).state
      check(sceneView.error == nil, "the node view draws the rest of the file without the instance's base: " .. tostring(sceneView.error))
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
        check(not (panel.type == "onlr.view" and test.panel(panel.id).state.file == "nodes/outer.lua"), "the undo opens no view of outer.lua")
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
      return test.panel(action).state.position
    end
    local held = done()
    check(held > 0, "the history holds the test's records")
    local history = panelOf(test, "history.list")
    local list = showTab(test, "history.list", "onlr.inspector", 150)
    -- the History panel shows the project's history, the default, as no panel with one of its own has had the focus (DESIGN 13.6)
    test.match(test.panel(history).state.shown, "onlr", "the History panel shows the project's history")
    do
      local records = test.panel(history).state.records
      -- the last row is below the list's end, so the wheel brings it into view
      for _ = 1, 40 do
        if test.panel(history).state.before then
          break
        end
        test.wheel(list.x + records.x + 60, list.y + records.y + records.height / 2, -3)
        test.wait(0.05)
      end
      local beforeAll = test.panel(history).state.before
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
      local bar, button = test.rect(action), test.panel(action).state[id]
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
        return test.panel(panelOf(test, "files.tree")).state.icons or {}
      end
      test.match(icons("manifest.lua"), { ["manifest.lua"] = "fileSettings", ["fade.glsl"] = "fileCode", ["main.lua"] = "fileCode", nodes = "folder" },
        "the top folder's pictures")
      test.match(icons("packages/check.lua"), { ["packages/onlr"] = "folderPackage", ["packages/check.lua"] = "fileCode" }, "a package's folder")
      test.match(icons("components/thing.lua"), { ["components/thing.lua"] = "fileCode" }, "a component's script")
      test.match(icons("nodes/part.lua"), { ["nodes/part.lua"] = "fileNode" }, "a node file")
    end
    -- the grid shows nodes/ when the panel followed the chosen nodes to their file; otherwise a click on nodes, the fourth row of the
    -- tree of folders after the top, components and images, shows it (OpenECS-std DESIGN 29)
    if test.panel(panelOf(test, "files.tree")).state.dir ~= "nodes/" then
      test.click(files.x + 60, files.y + 49 + 22 * 3)
      test.wait(0.2)
    end
    test.match(test.panel(panelOf(test, "files.tree")).state, { dir = "nodes/" }, "the files panel's grid shows nodes/")
    -- part.lua is the second tile of the grid, which starts beside the tree, 160 wide, and its divider
    local partX, partY = files.x + 216 + 88, files.y + 96
    -- a click on a file shows it in the inspector, and a second click soon after opens it (DESIGN 13.7)
    test.click(partX, partY)
    test.match(test.panel(panelOf(test, "onlr.inspector")).state, { file = "nodes/part.lua" }, "the inspector shows the clicked file")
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
    for _, line in ipairs(test.panel(panelOf(test, "console.log")).state.order or {}) do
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
      for id, rect in pairs(test.panel(panelOf(test, "onlr.inspector")).state.rects) do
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
      ghost = test.panel(panelOf(test, "onlr.inspector")).state.rects["unused:ghost"]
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
    local fitted = test.panel(panelOf(test, "onlr.view")).state
    check(fitted.zoom > 2, "F zooms in on the chosen node: " .. tostring(fitted.zoom))
    check(test.pixel(view.x + view.width / 2, view.y + view.height / 2) == "#FF0000", "and centres it")
    -- F also frames a node chosen in the node hierarchy, with the focus there: B, which lies apart from A, moves the view
    local onA = { x = fitted.x, y = fitted.y }
    rx, ry = row(3)
    test.click(rx, ry)
    test.key("F")
    test.wait(0.5)
    fitted = test.panel(panelOf(test, "onlr.view")).state
    check(fitted.x ~= onA.x or fitted.y ~= onA.y, "F in the node hierarchy frames B: " .. tostring(fitted.x) .. ", " .. tostring(fitted.y))
    -- a double click on a node in the node hierarchy frames it, as F does, gliding there (DESIGN 13.3): A again, then Return frames B
    local function near(to)
      local now = test.panel(panelOf(test, "onlr.view")).state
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
    test.match(test.panel(panelOf(test, "files.tree")).state, { selected = "nodes/part.lua", dir = "nodes/" }, "the files panel shows part.lua in its grid")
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
    check(found[1] == "Function Marker:load components/marker.lua:6", "the search finds the function: " .. tostring(found[1]))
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
      return test.panel(panelOf(test, "onlr.inspector")).state.rects[id] ~= nil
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
    -- Panel's Search opens the Search panel, which stays open, and shows what was opened last too, the newest first
    test.call("onlr.search")
    test.wait(0.2)
    found = test.panel(panelOf(test, "onlr.search")).state.shown
    test.match({ found[1], found[2] }, { "Node Shaded nodes/shaded.lua", "Node Tip nodes/part.lua" }, "the Search panel shows what was opened last")
    test.call("ecs.layout.close")
    test.wait(0.2)


    -- the Game bar's window dropdown chooses the game's size for Play, such as a phone's; the manifest keeps its own. The bars' tools are
    -- icons, so at the window of 1920 by 1080 that the layout is made for, Transform and Game each fit their row of 40, the Game bar's
    -- Turn and Touch too (DESIGN 13.1)
    local game = test.rect(panelOf(test, "onlr.game"))
    local gameState = test.panel(panelOf(test, "onlr.game")).state
    local grid = test.panel(panelOf(test, "onlr.transform")).state.step
    check(gameState.playTouch.y + gameState.playTouch.height <= game.height and gameState.playTurned.y < gameState.playSize.y + gameState.playSize.height
      and grid.y + grid.height <= test.rect(panelOf(test, "onlr.transform")).height, ("Transform and Game each fit one line at 1920: Game %d wide, Touch at %d, %d; the step at %d"):format(game.width, gameState.playTouch.x, gameState.playTouch.y, grid.y))
    do
      -- an entry of the title bar's Panel menu gives the focus to the open panel of its type, as the console behind the files panel, and
      -- opens none twice (DESIGN 13.2)
      local function count(type)
        local n = 0
        for _, panel in ipairs(test.panels()) do
          -- in the Scene, which shows; the Script and Shader workspaces have their own (DESIGN 13.1)
          n = n + ((panel.type == type and panel.workspace == 1) and 1 or 0)
        end
        return n
      end
      test.call("onlr.showConsole")
      test.wait(0.2)
      check(count("console.log") == 1 and pcall(test.rect, panelOf(test, "console.log")), "Panel's Console shows the open console")
      test.call("onlr.showFiles")
      test.wait(0.2)
      check(count("files.tree") == 1 and pcall(test.rect, panelOf(test, "files.tree")), "Panel's Files shows the open files panel")
    end

    -- the Action bar's count of changes, many by now, stays on its one line, cut with an ellipsis (DESIGN 13.1)
    local action = test.panel(panelOf(test, "onlr.action")).state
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
      local sources = test.panel(panelOf(test, "console.log")).state.sources or {}
      printed = sources.game ~= nil
      if printed then
        break
      end
    end
    check(printed, "the game's print is in the console, from the source game")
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
      local viewRect, viewState = test.rect(viewPanel), test.panel(viewPanel).state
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
    test.match(test.panel(viewPanel).title, (test.panel(viewPanel).state.file or ""):match("[^/]*$"), "the node view shows its node file after Stop")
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
      local chosen = test.panel(panelOf(test, "console.log")).state.chosen or ""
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

    -- Export: the Export panel is not in the layout, and the title bar's Panel menu shows it; showing it again gives the open one the
    -- focus, not a second one (DESIGN 13.2). The folder that exports are written to is typed into it
    local function count(type)
      local n = 0
      for _, panel in ipairs(test.panels()) do
        n = n + (panel.type == type and 1 or 0)
      end
      return n
    end
    test.match({ count("onlr.export"), count("onlr.settings") }, { 0, 0 }, "Project and Export wait in the Panel menu")
    -- the title bar's menus are the preset's, in its order, and the plugin fills File, Edit and Game (DESIGN 13.2)
    local menus = {}
    local game ---@type table
    for _, part in ipairs(test.titleBar()) do
      if part.kind == "menu" then
        menus[#menus + 1] = part.label
        game = part.label == "Game" and part or game
      end
    end
    test.match(menus, { "File", "Edit", "Game", "Panel", "Window" }, "the preset's menus, in its order")
    test.click(game.rect.x + game.rect.width / 2, game.rect.y + game.rect.height / 2)
    test.match(test.menu(), { { label = "Play", keys = "F5" }, { label = "Play this node" }, { label = "Pause" }, { label = "Step" }, { label = "Stop" },
      { label = "Restart LÖVE link" } }, "the menu Game, with its keys")
    test.key("Escape")
    test.call("onlr.showExport")
    test.wait(0.2)
    test.call("onlr.showExport")
    test.wait(0.2)
    test.match(count("onlr.export"), 1, "Export opens once")
    local export, folderField = test.rect(panelOf(test, "onlr.export")), (test.panel(panelOf(test, "onlr.export")).state.own or test.panel(panelOf(test, "onlr.export")).state).folder
    test.click(export.x + folderField.x + 20, export.y + folderField.y + folderField.height / 2)
    test.key("Ctrl+A")
    test.text("out")
    test.key("Return")
    test.wait(0.2)

    -- the .love file is a zip archive of the project, without what starts with a dot and without the export's folder
    test.call("onlr.exportLove")
    test.wait(0.3)
    local function list(command)
      local pipe = assert(io.popen(command))
      local text = pipe:read("a")
      pipe:close()
      return text
    end
    local love = list("unzip -l out/Editor.love")
    check(love:find(" main.lua\n") and love:find(" nodes/start.lua\n") and love:find(" packages/onlr/init.lua\n"), "the .love file holds the project:\n" .. love)
    check(not love:find("%.onlr") and not love:find("%d   out/"), "without .onlr/ and the export's folder")

    -- ./out names the same folder, which the next export leaves out too, so no export holds the ones before it (DESIGN 14.1)
    local function exportTo(folder)
      test.click(export.x + 100, export.y + 50)
      test.key("Ctrl+A")
      test.text(folder)
      test.key("Return")
      test.wait(0.2)
    end
    exportTo("./out")
    test.call("onlr.exportLove")
    test.wait(0.3)
    love = list("unzip -l out/Editor.love")
    check(love:find(" main.lua\n") and not love:find("%d   out/"), "./out is left out as out is:\n" .. love)
    -- the project's own folder is refused, since each export would hold the ones before it
    exportTo(".")
    test.call("onlr.exportLove")
    test.wait(0.3)
    check(read("Editor.love") == "", "no export into the project's own folder")
    exportTo("out")
    -- exclude's patterns name paths part by part: ** is any folders or none, and a folder's pattern takes all that it holds
    local manifest = read("manifest.lua")
    local file = assert(io.open("manifest.lua", "wb"))
    file:write((manifest:gsub("\n  format = 1,", '\n  exclude = { "images/", "**/outer.lua", "**/thing.lu" },\n  format = 1,', 1)))
    file:close()
    test.wait(0.5)
    test.call("onlr.exportLove")
    test.wait(0.3)
    love = list("unzip -l out/Editor.love")
    check(not love:find(" images/") and not love:find(" nodes/outer.lua\n") and love:find(" nodes/start.lua\n")
      and love:find(" components/thing.lua\n"), "exclude's patterns:\n" .. love)
    file = assert(io.open("manifest.lua", "wb"))
    file:write(manifest)
    file:close()
    test.wait(0.5)

    -- LÖVE's runtimes are downloaded from a server of the test's own, which ONLR_RUNTIMES names in place of LÖVE's releases
    -- (DESIGN 15.2, 16): small runtimes that hold files of LÖVE's names, a .zip for Windows and, for Linux, a stand-in for LÖVE's
    -- AppImage, a script that unpacks itself, served on this computer, with their hashes. Nothing is kept of an earlier run
    local server = "../editor-server/"
    -- the runtimes are in the tool's data folder, in OpenECS's folder in the test's home (OpenECS DESIGN 16, 17.5)
    local runtimes = os.getenv("XDG_DATA_HOME") .. "/OpenECS/tools/io.github.omerfuyar.ONLR/data/runtimes"
    os.execute("rm -rf " .. server .. ' "' .. runtimes .. '" "' .. runtimes:gsub("runtimes$", "android") .. '" && mkdir -p ' .. server .. "win/love-11.5-win64 && cd " .. server
      .. " && for f in love.dll license.txt; do echo $f > win/love-11.5-win64/$f; done"
      .. " && printf '#!/bin/sh\\n[ \"$1\" = --appimage-extract ] && mkdir -p squashfs-root/bin && for f in AppRun bin/love license.txt; do echo $f > squashfs-root/$f; done\\n' > love.AppImage")
    -- love.exe is the smallest executable of Windows, of one section and no resources, whose icon and details the export
    -- writes (DESIGN 14.2)
    file = assert(io.open(server .. "win/love-11.5-win64/love.exe", "wb"))
    file:write(smallestExe())
    file:close()
    os.execute("cd " .. server .. " && (cd win && zip -qr ../win.zip love-11.5-win64)")
    -- love-android's source and LÖVE's, for the Android build: a stand-in project whose gradlew writes what it was given into the
    -- .apk, so the test checks how the editor fills the project and runs Gradle, without Android's tools (DESIGN 14.3, 16)
    os.execute("cd " .. server .. " && mkdir -p la/love-android-x/app/src/embed/assets la/love-android-x/love/src/jni"
      .. " la/love-x/src && echo 'apply' > la/love-android-x/app/build.gradle && touch la/love-android-x/app/src/embed/assets/.gitkeep"
      .. " && echo 'int main;' > la/love-x/src/love.cpp"
      .. " && printf 'app.name=LOVE\\napp.application_id=org.love2d.android\\n\\n# No need to modify anything past this line!\\nandroid.useAndroidX=true\\n'"
      .. " > la/love-android-x/gradle.properties"
      .. " && for d in mdpi hdpi xhdpi xxhdpi xxxhdpi; do mkdir -p la/love-android-x/app/src/main/res/drawable-$d"
      .. " && echo love > la/love-android-x/app/src/main/res/drawable-$d/love.png; done"
      .. " && cat > la/love-android-x/gradlew << 'EOF'\n"
      -- each task writes its own output, as love-android's Gradle does
      .. "#!/bin/sh\ncase $1 in\n"
      .. "  assembleEmbedNoRecordDebug) out=app/build/outputs/apk/embedNoRecord/debug/app-embed-noRecord-debug.apk ;;\n"
      .. "  bundleEmbedRecordRelease) out=app/build/outputs/bundle/embedRecordRelease/app-embed-record-release.aab ;;\n"
      .. "  assembleEmbedNoRecordRelease) out=app/build/outputs/apk/embedNoRecord/release/app-embed-noRecord-release-unsigned.apk ;;\n"
      .. "  *) echo \"no task $1\"; exit 1 ;;\nesac\nmkdir -p \"$(dirname \"$out\")\"\necho \"> Task :app:$1\"\n"
      .. "{ echo \"task $1\"; echo \"java $JAVA_HOME\"; echo \"sdk $ANDROID_SDK_ROOT\"; cat gradle.properties;"
      .. " ls app/src/embed/assets; cksum < app/src/main/res/drawable-xxxhdpi/love.png; } > \"$out\"\n"
      .. "echo \"BUILD SUCCESSFUL\"\nEOF\n"
      .. "(cd la && tar -czf ../love-android.tar.gz love-android-x && tar -czf ../love-source.tar.gz love-x)")
    -- the server is a LÖVE program of no modules, which answers each GET with the file of its folder that it names, one at a
    -- time, with LÖVE's LuaSocket. It writes its port when it listens, and each request to log.txt; its pid is timeout's,
    -- which passes on the kill
    file = assert(io.open(server .. "conf.lua", "wb"))
    file:write([[
function love.conf(t)
  t.window = false
  for name in pairs(t.modules) do
    t.modules[name] = false
  end
end
]])
    file:close()
    file = assert(io.open(server .. "main.lua", "wb"))
    file:write([==[
local socket = require("socket")
io.stdout:setvbuf("line")
local listener = assert(socket.bind("127.0.0.1", 0))
local port = assert(io.open("port.part", "wb"))
port:write((select(2, listener:getsockname())))
port:close()
os.rename("port.part", "port")
while true do
  local client = listener:accept()
  client:settimeout(5)
  local line = client:receive("*l") or ""
  repeat
    local header = client:receive("*l")
  until not header or header == ""
  print(line)
  local path = line:match("^GET /([%w%-%._/]*) HTTP/1%.[01]$")
  local found = path and not path:find("..", 1, true) and io.open(path, "rb")
  local body = found and found:read("*a") or "not found\n"
  if found then
    found:close()
  end
  local response = ("HTTP/1.1 %s\r\nContent-Type: application/octet-stream\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s"):format(
    found and "200 OK" or "404 Not Found", #body, body)
  local sent, done, err = 0, nil, "timeout"
  while not done and err == "timeout" do
    done, err, sent = client:send(response, sent + 1)
    sent = done or sent
  end
  client:close()
end
]==])
    file:close()
    os.execute("cd " .. server .. ' && (sh -c \'echo $$ > pid; exec timeout 120 "$LOVE" .\' > log.txt 2>&1 &)')
    for _ = 1, 50 do
      if read(server .. "port") ~= "" then
        break
      end
      test.wait(0.1)
    end
    local port = read(server .. "port")
    check(port ~= "", "the test's server starts")
    local function sha(name)
      return (list("sha256sum " .. server .. name):match("^(%x+)"))
    end
    file = assert(io.open(assert(os.getenv("ONLR_RUNTIMES"), "shuild names the file of the runtimes in ONLR_RUNTIMES"), "wb"))
    file:write(("return {\n  [\"windows-x86_64\"] = { url = \"http://127.0.0.1:%s/win.zip\", file = \"win.zip\", sha256 = \"%s\", inside = \"love-11.5-win64/\" },\n"
      .. "  [\"linux-x86_64\"] = { url = \"http://127.0.0.1:%s/love.AppImage\", file = \"love.AppImage\", sha256 = \"%s\", inside = \"squashfs-root/\" },\n"
      .. "  android = {\n"
      .. "    { name = \"love-android\", url = \"http://127.0.0.1:%s/love-android.tar.gz\", sha256 = \"%s\", size = 1, inside = \"love-android-x/\", into = \"\" },\n"
      .. "    { name = \"LÖVE\", url = \"http://127.0.0.1:%s/love-source.tar.gz\", sha256 = \"%s\", size = 1, inside = \"love-x/\", into = \"love/src/jni/love/\" },\n"
      .. "  },\n}\n"):format(port, sha("win.zip"), port, sha("love.AppImage"), port, sha("love-android.tar.gz"), port, sha("love-source.tar.gz")))
    file:close()

    -- the Linux build is LÖVE's files with the .love file joined to LÖVE's executable. The build takes the runners' LÖVE when it
    -- is LÖVE's unpacked AppImage, as LOVE is in the checks: unpacked, its launcher runs the game. With another LÖVE, the
    -- runtime is downloaded, a .tar.gz, and the build holds its files (DESIGN 15.2, 16)
    local unpacked = list('d=$(dirname "$(readlink -f "$(command -v "$LOVE")")"); [ -x "$d/bin/love" ] && echo yes') ~= ""
    -- a build downloads nothing by itself: its runtime comes from its button in the Export panel (DESIGN 14.4)
    if not unpacked then
      test.call("onlr.exportLinux")
      test.wait(0.3)
      check(read("out/Editor-linux-x86_64.tar.gz") == "" and not read(server .. "log.txt"):find("GET /love.AppImage"),
        "a Linux build without its runtime downloads nothing")
      test.call("onlr.downloadLinuxRuntime")
      for _ = 1, 100 do
        test.wait(0.1)
        if list('ls "' .. runtimes .. '/11.5/linux-x86_64/love/bin" 2>/dev/null') ~= "" then
          break
        end
      end
    end
    os.remove("out/Editor.love")
    test.call("onlr.exportLinux")
    for _ = 1, 100 do
      test.wait(0.1)
      if read("out/Editor-linux-x86_64.tar.gz") ~= "" then
        break
      end
    end
    if unpacked then
      os.execute("mkdir -p out/linux && tar -xzf out/Editor-linux-x86_64.tar.gz -C out/linux && cd out/linux && "
        .. "SDL_VIDEODRIVER=offscreen ALSOFT_DRIVERS=null timeout 3 ./Editor/Editor > /dev/null 2>&1")
      check(read("out/linux/played.txt") == "Start", "the Linux build runs the game")
      check(read("out/linux/Editor/license.txt") ~= "", "and holds LÖVE's license.txt")
    else
      local linux = list("tar -tzf out/Editor-linux-x86_64.tar.gz")
      check(linux:find("Editor/Editor\n", 1, true) and linux:find("Editor/bin/love\n", 1, true) and linux:find("Editor/license.txt\n", 1, true),
        "the Linux build holds the downloaded runtime's files:\n" .. linux)
    end

    -- the Windows build is made from LÖVE's runtime, which its button downloads and checks against the hash that ONLR knows. What
    -- an unpack that was cut short left is taken away; two clicks while it downloads wait for one download
    -- the build's executable shows the window's icon, and the game's name and version
    manifest = read("manifest.lua")
    file = assert(io.open("manifest.lua", "wb"))
    file:write((manifest:gsub("\n  window = {", '\n  window = {\n    icon = "images/coin.png",', 1)))
    file:close()
    test.wait(0.5)
    os.execute('mkdir -p "' .. runtimes .. '/11.5/windows-x86_64/unpacking/love-11.5-win64" && '
      .. 'echo cut > "' .. runtimes .. '/11.5/windows-x86_64/unpacking/love-11.5-win64/love.exe"')
    test.call("onlr.exportWindows")
    test.wait(0.3)
    check(read("out/Editor-windows-x86_64.zip") == "" and not read(server .. "log.txt"):find("GET /win.zip"),
      "a Windows build without its runtime downloads nothing")
    test.call("onlr.downloadWindowsRuntime")
    test.call("onlr.downloadWindowsRuntime")
    for _ = 1, 300 do
      test.wait(0.1)
      if list('ls "' .. runtimes .. '/11.5/windows-x86_64/" 2>/dev/null') == "love\n" then
        break
      end
    end
    test.wait(0.3)
    test.call("onlr.exportWindows")
    for _ = 1, 100 do
      test.wait(0.1)
      if read("out/Editor-windows-x86_64.zip") ~= "" then
        break
      end
    end
    local served = select(2, read(server .. "log.txt"):gsub("GET /win.zip", ""))
    check(served == 1, "two clicks of Download download the Windows runtime once, not " .. served .. " times")
    check(list('ls "' .. runtimes .. '/11.5/windows-x86_64/"') == "love\n",
      "the runtime is kept whole, and nothing else:\n" .. list('ls "' .. runtimes .. '/11.5/windows-x86_64/"'))
    -- the Android build (DESIGN 14.3): a stand-in JDK 17 and Android SDK with its NDK, which the settings name. The build needs
    -- love-android, which it does not download by itself; its button downloads it, and the build fills it with the game and runs
    -- its gradlew, with JAVA_HOME and ANDROID_SDK_ROOT. The package id is filled once from the manifest's id, which Android takes
    os.execute("cd " .. server .. " && mkdir -p jdk/bin sdk/platform-tools sdk/ndk/25.2.9519653 && echo 'JAVA_VERSION=\"17.0.9\"' > jdk/release"
      .. " && touch jdk/bin/java sdk/ndk/25.2.9519653/source.properties")
    -- the key's tools, stand-ins that write what they were given: keytool makes a key that holds its password and checks it,
    -- jarsigner and apksigner add a line that names the key and the password, and zipalign one of its own. The password comes in
    -- ONLR_KEY_PASSWORD, never on the command line (DESIGN 14.3). The build tools 9.0.0 are older than 34.0.0, whose tools sign
    do
      local function tool(path, text)
        local script = assert(io.open(server .. path, "wb"))
        script:write("#!/bin/sh\n" .. text)
        script:close()
        os.execute("chmod +x " .. server .. path)
      end
      os.execute("mkdir -p " .. server .. "sdk/build-tools/34.0.0 " .. server .. "sdk/build-tools/9.0.0 " .. server .. "keys")
      tool("jdk/bin/keytool", 'case "$*" in *--*) echo "a password on the command line"; exit 1 ;; esac\n'
        .. 'for a; do case $prev in -keystore) ks=$a ;; -dname) dn=$a ;; esac; prev=$a; done\n'
        .. 'case "$*" in *-genkeypair*) echo "key $ONLR_KEY_PASSWORD $dn" > "$ks"; exit 0 ;; esac\n'
        .. 'grep -q "^key $ONLR_KEY_PASSWORD " "$ks" || { echo "keytool error: password was incorrect"; exit 1; }\n'
        .. 'printf "Alias name: upload\\nCreation date: today\\nEntry type: PrivateKeyEntry\\n"\n')
      tool("jdk/bin/jarsigner", 'for a; do case $prev in -signedjar) out=$a ;; esac; prev=$a; input=$alias; alias=$a; done\n'
        .. '{ cat "$input"; echo "jarsigned by $alias with $ONLR_KEY_PASSWORD"; } > "$out"\n')
      tool("sdk/build-tools/34.0.0/zipalign", 'for a; do input=$out; out=$a; done\n{ cat "$input"; echo aligned; } > "$out"\n')
      tool("sdk/build-tools/34.0.0/apksigner", 'for a; do case $prev in --out) out=$a ;; --ks-key-alias) alias=$a ;; esac; prev=$a; input=$a; done\n'
        .. '{ cat "$input"; echo "apksigned by $alias with $ONLR_KEY_PASSWORD"; } > "$out"\n')
      tool("sdk/build-tools/9.0.0/zipalign", "exit 1\n")
      tool("sdk/build-tools/9.0.0/apksigner", "exit 1\n")
    end
    local here = list("pwd"):gsub("\n$", "") .. "/"
    test.setSetting("onlr.jdk", here .. server .. "jdk")
    test.setSetting("onlr.androidSdk", here .. server .. "sdk")
    test.call("onlr.exportAndroid")
    test.wait(0.3)
    check(read("out/Editor-android.apk") == "" and not read(server .. "log.txt"):find("GET /love%-android"),
      "an Android build without love-android downloads nothing")
    test.call("onlr.downloadAndroid")
    local androidSource = os.getenv("XDG_DATA_HOME") .. "/OpenECS/tools/io.github.omerfuyar.ONLR/data/android/11.5a/love-android/"
    for _ = 1, 100 do
      test.wait(0.1)
      if read(androidSource .. "app/build.gradle") ~= "" then
        break
      end
    end
    check(read(androidSource .. "love/src/jni/love/src/love.cpp") ~= "", "LÖVE's source is love-android's submodule")
    -- the project settings' Phone faces and Window icon
    test.call("onlr.setManifest", "orientation", "any")
    test.call("onlr.setManifest", "window.icon", "images/coin.png")
    -- the sample's manifest holds a comment, so a save asks first: Return chooses Replace, as the user would
    test.key("Ctrl+S")
    test.wait(0.3)
    if test.dialog() then
      test.key("Return")
      test.wait(0.3)
    end
    -- a phone runs shaders as GLSL ES: the sample's fade.glsl fails as it, so the build is refused; with 1.0, it is made (DESIGN 6.7)
    test.call("onlr.exportAndroid")
    test.wait(2)
    check(read("out/Editor-android.apk") == "", "a shader that fails as GLSL ES refuses the Android build")
    local fade = read("fade.glsl")
    file = assert(io.open("fade.glsl", "wb"))
    file:write((fade:gsub("float one = 1;", "float one = 1.0;")))
    file:close()
    test.wait(0.5)
    test.call("onlr.exportAndroid")
    for _ = 1, 200 do
      test.wait(0.1)
      if read("out/Editor-android.apk") ~= "" then
        break
      end
    end
    local apk = read("out/Editor-android.apk")
    check(apk:find("task assembleEmbedNoRecordDebug", 1, true) and apk:find("java " .. here .. server .. "jdk\n", 1, true)
      and apk:find("sdk " .. here .. server .. "sdk\n", 1, true), "Gradle builds the debug .apk with the JDK and the SDK:\n" .. apk)
    check(apk:find("app.name_byte_array=69,100,105,116,111,114\n", 1, true) and apk:find("app.application_id=org.onlr.samples.editor\n", 1, true)
      and apk:find("app.orientation=fullUser\n", 1, true) and apk:find("app.version_code=100\n", 1, true)
      and apk:find("app.version_name=0.1.0\n", 1, true) and apk:find("# No need to modify anything past this line!", 1, true)
      and not apk:find("app.name=", 1, true), "gradle.properties holds the game's name, id, side and version:\n" .. apk)
    -- the stand-in's icon is the text love, whose cksum is 931631873 5: the build writes the window's icon in its place
    check(apk:find("game.love", 1, true) and not apk:find("931631873 5", 1, true), "the .love file is in the assets, and the icon is the window's")
    check(read("manifest.lua"):find('packageId = "org.onlr.samples.editor"', 1, true), "the first Android export keeps the package id")
    check(read("out/Editor.love") == "", "a build leaves only its own file, not the .love file that it is made from")
    -- the builds for the stores (DESIGN 14.3): a key that keytool makes, an .aab for Google Play of the variant that records the
    -- microphone, which the game's settings ask for, signed with jarsigner, and a release .apk aligned and signed with apksigner
    do
      local function waitFor(path)
        for _ = 1, 100 do
          test.wait(0.1)
          if read(path) ~= "" then
            break
          end
        end
        -- the file shows before its program ends, after which the next build may start
        test.wait(0.5)
        return read(path)
      end
      test.call("onlr.makeAndroidKey", here .. server .. "keys/short", "Ann", "five5")
      test.wait(0.5)
      check(read(server .. "keys/short.jks") == "", "a key's password needs 6 characters or more")
      test.call("onlr.makeAndroidKey", here .. server .. "keys/upload", 'Ann, "Studio"', "secret1")
      check(waitFor(server .. "keys/upload.jks") == 'key secret1 CN=Ann\\, \\"Studio\\"\n',
        "Make a key makes a .jks, whose certificate names the author:\n" .. read(server .. "keys/upload.jks"))
      test.call("onlr.makeAndroidKey", here .. server .. "keys/upload.jks", "Bob", "secret2")
      test.wait(0.5)
      check(read(server .. "keys/upload.jks"):find("secret1", 1, true), "a key is never written over")
      test.call("onlr.setManifest", "audio.mic", true)
      test.call("onlr.setSetting", "androidBuild", "play")
      test.call("onlr.exportAndroidSigned", "wrong1")
      test.wait(1)
      check(read("out/Editor-android.aab") == "", "a wrong password builds nothing")
      test.call("onlr.exportAndroidSigned", "secret1")
      local aab = waitFor("out/Editor-android.aab")
      check(aab:find("task bundleEmbedRecordRelease", 1, true) and aab:find("jarsigned by upload with secret1", 1, true),
        "the .aab records the microphone and is signed with the key:\n" .. aab)
      test.call("onlr.setManifest", "audio.mic", nil)
      test.call("onlr.setSetting", "androidBuild", "store")
      test.call("onlr.exportAndroidSigned", "secret1")
      local release = waitFor("out/Editor-android-release.apk")
      check(release:find("task assembleEmbedNoRecordRelease", 1, true) and release:find("aligned\napksigned by upload with secret1", 1, true),
        "the release .apk is aligned, then signed with the newest build tools:\n" .. release)
      test.call("onlr.setSetting", "androidBuild", nil)
      test.call("onlr.setSetting", "androidKey", nil)
    end
    file = assert(io.open("fade.glsl", "wb"))
    file:write(fade)
    file:close()
    test.call("onlr.setManifest", "orientation", nil)
    test.call("onlr.setManifest", "window.icon", nil)
    test.call("onlr.setManifest", "android", nil)
    save()
    test.setSetting("onlr.jdk", nil)
    test.setSetting("onlr.androidSdk", nil)
    os.execute("kill $(cat " .. server .. "pid)")
    local windows = list("unzip -l out/Editor-windows-x86_64.zip")
    check(windows:find(" Editor/Editor.exe\n") and windows:find(" Editor/love.dll\n") and windows:find(" Editor/license.txt\n"),
      "the Windows build holds the game's executable, LÖVE's libraries and its license.txt:\n" .. windows)
    os.execute("cd out && unzip -q -o Editor-windows-x86_64.zip")
    check(list("unzip -l out/Editor/Editor.exe 2>&1"):find(" main.lua\n"), "the .love file is joined to the executable's end")
    do
      local function utf16(text)
        return (text:gsub(".", "%0\0"))
      end
      local built = read("out/Editor/Editor.exe")
      -- a detail's name and its value, with the name's end and the padding to four bytes between them
      local function detail(name, value)
        local key, text = utf16(name) .. "\0\0", utf16(value) .. "\0\0"
        return built:find(key .. text, 1, true) or built:find(key .. "\0\0" .. text, 1, true)
      end
      check(detail("ProductName", "Editor") and detail("ProductVersion", "0.1.0"),
        "the executable's details are the game's name and version")
      check(built:find(le(40, 4) .. le(256, 4) .. le(512, 4), 1, true) and built:find(le(40, 4) .. le(16, 4) .. le(32, 4), 1, true),
        "the executable's icon is the window's, from 16 to 256 pixels")
    end
    file = assert(io.open("manifest.lua", "wb"))
    file:write(manifest)
    file:close()
    test.wait(0.5)
    -- onlr.windowsRuntime may name the runtime's folder in double quotes and with spaces around, as Windows' Copy as path gives
    -- it: the export uses that folder, and downloads nothing (DESIGN 15.2)
    os.remove("out/Editor-windows-x86_64.zip")
    test.setSetting("onlr.windowsRuntime", '  "' .. runtimes .. '/11.5/windows-x86_64/love/" ')
    test.call("onlr.exportWindows")
    for _ = 1, 100 do
      test.wait(0.1)
      if read("out/Editor-windows-x86_64.zip") ~= "" then
        break
      end
    end
    test.setSetting("onlr.windowsRuntime", nil)
    check(list("unzip -l out/Editor-windows-x86_64.zip"):find(" Editor/love.dll\n"), "the export uses the runtime that the setting names in quotes")

    -- Scale to the window, in the project settings, copies the push package into the project, makes a top node and gives it a
    -- push.screen of the window's size, 320 by 240; the node file and the manifest's change are one, which Ctrl+Z takes back
    -- (DESIGN 11.10)
    test.call("onlr.scaleToWindow")
    test.wait(0.3)
    save()
    check(read("packages/push/components/screen.lua") ~= "", "the push package is copied into the project")
    check(read("manifest.lua"):find('topNode = "nodes/top.lua"', 1, true), "the manifest names the top node:\n" .. read("manifest.lua"))
    local top = read("nodes/top.lua")
    check(top:find("push = {%s*screen = {%s*height = 240,%s*width = 320,"), "the top node has a screen of the window's size:\n" .. top)
    test.key("Ctrl+Z")
    save()
    check(not read("manifest.lua"):find("topNode"), "Ctrl+Z takes the top node out of the manifest:\n" .. read("manifest.lua"))

    -- a preview that ends shows in the console the last hundred lines that it printed, with the error that ended it, not every
    -- line since it started (DESIGN 12.1)
    local mainBefore = read("main.lua")
    local function previewCount()
      return (test.panel(panelOf(test, "console.log")).state.sources or {}).preview or 0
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

    graphTest(test)
    importTest(test)
    paintTest(test)
    scriptTest(test)
    shaderTest(test)
    gitTest(test)

    playStopTest(test, waitUntil)
    newProjectTest(test, save, waitUntil)

    -- no panel failed
    for _, panel in ipairs(test.panels()) do
      check(not test.panel(panel.id).fault, panel.type .. " failed: " .. tostring(test.panel(panel.id).fault))
    end
  end,
}
