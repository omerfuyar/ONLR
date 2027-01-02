-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
-- Painting works on the map that the import brings in, so the two are one part.
local help = dofile("editorhelp.lua")
local read, check, panelOf = help.read, help.check, help.panelOf

-- Import (DESIGN 13.10): a map of Tiled's, as .tmx and as .tmj with a tileset of its own file, comes in as the same node file of nodes/,
-- a node for each layer: the layer of tiles a node with onlr.grid, its rows of tiles in cells, and the object layer, hidden, a node
-- whose object names a node file and is an instance of it. Its tileset comes in once, as a tileset of tilesets/ with its tile's
-- properties and its image named where it is in the project; the map's properties are told as left. New tileset makes one.
local function importTest(test)
  local here = help.here(test)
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
  -- tile collision shapes (rectangles, circles, polygons, lines) and layer parallax import identically from .tmx and .tmj (DESIGN 11.7, 13.10)
  check(test.call("onlr.importMapFile", here .. "tiled/shaped.tmx") == "nodes/shaped.lua", "shaped .tmx imports")
  check(test.call("onlr.importMapFile", here .. "tiled/shaped.tmj") == "nodes/shaped 2.lua", "shaped .tmj imports")
  local shapedNode = read("nodes/shaped.lua")
  check(withoutIds(shapedNode) == withoutIds(read("nodes/shaped 2.lua")), "shaped .tmx and .tmj import identically:\n" .. shapedNode)
  check(shapedNode:find("parallax = {", 1, true) and shapedNode:find("x = 0.5", 1, true) and shapedNode:find("y = 0.75", 1, true)
    and shapedNode:find("origin = {", 1, true) and shapedNode:find("x = 100", 1, true) and shapedNode:find("y = 50", 1, true),
    "layer parallax and map parallax origin become onlr.parallax:\n" .. shapedNode)
  check(shapedNode:find("x = 0.25", 1, true) and shapedNode:find("sprite = {", 1, true),
    "image layer keeps both onlr.parallax and onlr.sprite:\n" .. shapedNode)
  local shapedTs = read("tilesets/shaped.lua")
  check(shapedTs:find('kind = "rectangle"', 1, true) and shapedTs:find("height = 8", 1, true)
    and shapedTs:find('kind = "circle"', 1, true) and shapedTs:find("radius = 2", 1, true)
    and shapedTs:find('kind = "polygon"', 1, true) and shapedTs:find('kind = "line"', 1, true),
    "tile collision shapes import into tilesets/shaped.lua:\n" .. shapedTs)
  -- Import refuses a Lua file that is not a Tiled map (such as a node file or a tileset) and makes nothing (DESIGN 13.10)
  check(test.call("onlr.importMapFile", here .. "nodes/part.lua") == nil, "a node file is refused by Import map")
  check(read("nodes/part 2.lua") == "", "a refused Lua file writes no node file")
  check(test.call("onlr.importMapFile", here .. "tilesets/tiles.lua") == nil, "a tileset file is refused by Import map")
  check(read("nodes/tiles.lua") == "", "a refused tileset writes no node file")
  -- Undo takes back the node file and new tileset that Import map made, and Redo restores both (DESIGN 13.6, 13.10)
  local external = "../" .. here:match("([^/]+)/$") .. "-ext-import/"
  help.remove(test, external)
  help.makeFolder(test, external)
  help.write(external .. "ext_tile.png", read("tiled/tiles.png") .. "\0")
  help.write(external .. "extmap.lua", [[return {
  orientation = "orthogonal",
  width = 2, height = 1, tilewidth = 16, tileheight = 16,
  tilesets = { { name = "exttiles", firstgid = 1, tilewidth = 16, tileheight = 16, columns = 2, image = "ext_tile.png" } },
  layers = { {
    type = "tilelayer", name = "base", width = 2, height = 1, data = { 1, 2 },
    properties = { damage = 12, slippery = true, zone = "ice" },
  } },
}]])
  check(test.call("onlr.importMapFile", help.full(test, external .. "extmap.lua")) == "nodes/extmap.lua",
    "a Tiled Lua map imports with its tileset and copies its external image")
  local extNode = read("nodes/extmap.lua")
  check(extNode ~= "" and read("tilesets/exttiles.lua") ~= "" and read("images/ext_tile.png") ~= "",
    "imported node file, tileset, and copied image exist")
  check(extNode:find('name = "damage"', 1, true) and extNode:find('kind = "number"', 1, true) and extNode:find("number = 12", 1, true)
    and extNode:find('name = "slippery"', 1, true) and extNode:find('kind = "bool"', 1, true) and extNode:find("flag = true", 1, true)
    and extNode:find('name = "zone"', 1, true) and extNode:find('text = "ice"', 1, true),
    "Tiled tile-layer properties import straight into onlr.grid.properties:\n" .. extNode)
  test.key("Ctrl+Z")
  check(help.waitUntil(test, function()
    return read("nodes/extmap.lua") == "" and read("tilesets/exttiles.lua") == ""
  end, 5), "one Undo removes both the imported node file and its new tileset")
  check(read("images/ext_tile.png") ~= "", "Undo leaves the copied external image on disk")
  test.key("Ctrl+Y")
  check(help.waitUntil(test, function()
    return read("nodes/extmap.lua") ~= "" and read("tilesets/exttiles.lua") ~= ""
  end, 5), "Redo restores both the imported node file and its new tileset")
  test.key("Ctrl+Z")
  check(help.waitUntil(test, function()
    return read("nodes/extmap.lua") == "" and read("tilesets/exttiles.lua") == ""
  end, 5), "Undo cleans up the test import before painting tests")
  help.remove(test, external)
end

-- Painting (DESIGN 13.10): in the Tile workspace, a tile chosen in the palette and a click in the node view on the chosen grid paint it
-- with the Brush, which one Undo takes back; R's Rectangle fills a dragged rectangle, E's Erase takes a tile, and Escape leaves painting.
local function paintTest(test)
  local function waitUntil(condition, seconds)
    return help.waitUntil(test, condition, seconds)
  end
  local function save()
    test.key("Ctrl+S")
    test.wait()
  end
  -- saves until the node file holds what a stroke painted: a stroke is an edit of the editor, made as its loop handles the input
  local function savedUntil(pattern, message)
    test.waitUntil(function()
      save()
      return read("nodes/level.lua"):find(pattern)
    end, 10, message .. ":\n" .. read("nodes/level.lua"))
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
    local r = test.panel(tileInspector).test.rects
    return r and r["tile:image"] ~= nil and r["tile:tileWidth"] ~= nil
  end), "the single inspector shows the tileset's image reference and tile size")
  local paletteId = shown("onlr.palette")
  check(waitUntil(function()
    local tiles = test.panel(paletteId).test.tiles
    return tiles and tiles[2] ~= nil
  end), "the palette shows the chosen grid's tileset")
  -- choosing a node shows the node in the one inspector; clicking a tile in the palette switches the one inspector back to the tileset
  test.call("onlr.choose", "nodes/level.lua", { ground })
  check(waitUntil(function()
    local r = test.panel(tileInspector).test.rects
    return r and r[ground .. ":onlr.grid:tileset"] ~= nil
  end), "choosing a grid node shows its components in the one inspector")
  local palette, second = test.rect(paletteId), test.panel(paletteId).test.tiles[2]
  test.click(palette.x + second.x, palette.y + second.y)
  test.wait(0.1)
  check(test.call("onlr.tool") == "brush", "choosing a tile in the palette gives the Brush")
  check(waitUntil(function()
    local r = test.panel(tileInspector).test.rects
    return r and r["tile:tileWidth"] ~= nil and r["tile:tiles:add"] ~= nil
  end), "choosing a tile in the palette shows the tileset and tile properties in the one inspector")
  -- Shift and a click choose the rectangle from the last click's tile, and Ctrl and a click take a chosen tile or add one, as a list's
  -- items are chosen; the stamp's tiles are the ones that the inspector shows, one choice (DESIGN 13.10)
  local function chosenTiles()
    return table.concat(test.panel(paletteId).test.chosen or {}, " ")
  end
  local first = test.panel(paletteId).test.tiles[1]
  test.click(palette.x + first.x, palette.y + first.y, 1, "Shift")
  test.wait(0.1)
  check(chosenTiles() == "1 2", "Shift and a click choose from the last click's tile: " .. chosenTiles())
  test.click(palette.x + first.x, palette.y + first.y, 1, "Ctrl")
  test.wait(0.1)
  check(chosenTiles() == "2", "Ctrl and a click take a chosen tile: " .. chosenTiles())
  -- Shift and the wheel scroll the palette across, as every panel that scrolls sideways (DESIGN 13.10)
  do
    local before = test.panel(paletteId).test.tiles[1].x
    test.wheel(palette.x + palette.width / 2, palette.y + palette.height / 2, -1, "Shift")
    test.wait(0.1)
    check(test.panel(paletteId).test.tiles[1].x == before - 48, "Shift and the wheel scroll the palette across: " .. test.panel(paletteId).test.tiles[1].x)
    test.wheel(palette.x + palette.width / 2, palette.y + palette.height / 2, 1, "Shift")
    test.wait(0.1)
    check(test.panel(paletteId).test.tiles[1].x == before, "and back")
    -- the wheel alone zooms around the pointer, the middle button moves the tileset, and F shows all of its width again
    local whole, second = test.panel(paletteId).test, test.panel(paletteId).test.tiles[2]
    test.wheel(palette.x + second.x, palette.y + second.y, 1)
    local now = test.panel(paletteId).test
    check(now.zoom > whole.zoom and math.abs(now.tiles[2].x - second.x) <= 1 and math.abs(now.tiles[2].y - second.y) <= 1,
      ("the wheel zooms the palette around the pointer: %g to %g"):format(whole.zoom, now.zoom))
    test.press(palette.x + second.x, palette.y + second.y, 2)
    test.move(palette.x + second.x + 20, palette.y + second.y + 10)
    test.release(palette.x + second.x + 20, palette.y + second.y + 10, 2)
    check(math.abs(test.panel(paletteId).test.tiles[2].x - second.x - 20) <= 1, "the middle button moves the palette")
    check(chosenTiles() == "2", "and neither changes the chosen tiles: " .. chosenTiles())
    test.key("f")
    test.match(test.panel(paletteId).test.tiles, whole.tiles, "F shows the palette's whole width")
  end
  local viewId = shown("onlr.view")
  local view = test.rect(viewId)
  -- and the node view's sideways, at the same zoom (DESIGN 13.3)
  do
    local s = test.panel(viewId).test
    test.wheel(view.x + view.width / 2, view.y + view.height / 2, -1, "Shift")
    test.wait(0.1)
    local moved = test.panel(viewId).test
    check(moved.zoom == s.zoom and math.abs(moved.x - (s.x + 48 / s.zoom)) < 0.01 and moved.y == s.y,
      "Shift and the wheel move the node view sideways: " .. moved.x .. " from " .. s.x)
    test.wheel(view.x + view.width / 2, view.y + view.height / 2, 1, "Shift")
    test.wait(0.1)
  end
  -- the middle button pans the view with every tile tool, as with every tool (DESIGN 13.3, 13.10), and paints nothing
  for _, key in ipairs({ "B", "E", "F", "R", "I" }) do
    test.key(key)
    local before = test.panel(viewId).test.x
    local mx, my = view.x + view.width / 2, view.y + view.height / 2
    test.press(mx, my, 2)
    test.move(mx - 20, my)
    test.move(mx - 40, my)
    test.release(mx - 40, my, 2)
    test.wait(0.1)
    check(test.panel(viewId).test.x > before, "the middle button pans the view with the tool " .. key)
  end
  test.key("B")
  save()
  check(read("nodes/level.lua") == level, "the middle button's pans paint nothing:\n" .. read("nodes/level.lua"))
  -- F glides to the chosen ground, 48 by 32 at the world's start, over timers; a frame asked before the preview's bounds came does
  -- nothing, so it is asked again once the view stood still for a moment away from the ground's middle
  test.call("onlr.frame")
  test.waitUntil(function()
    local s = test.panel(viewId).test
    local mx, my = s.x + view.width / 2 / s.zoom, s.y + view.height / 2 / s.zoom
    if math.abs(mx - 24) < 0.5 and math.abs(my - 16) < 0.5 then
      return true
    end
    test.wait(0.1)
    local now = test.panel(viewId).test
    if now.x == s.x and now.y == s.y and now.zoom == s.zoom then
      test.call("onlr.frame")
    end
  end, 10, "F frames the ground")
  local state = test.panel(viewId).test
  local function cell(column, row)
    return view.x + ((column - 0.5) * 16 - state.x) * state.zoom, view.y + ((row - 0.5) * 16 - state.y) * state.zoom
  end
  -- the ground is "1 2 0" over "0 1 2"
  test.click(cell(3, 1))
  savedUntil('"1 2 2",', "the Brush puts the chosen tile on the grid")
  test.key("Ctrl+Z")
  test.waitUntil(function()
    save()
    return read("nodes/level.lua") == level
  end, 10, "one Undo takes the tile back")
  test.key("R")
  check(test.call("onlr.tool") == "rectangle", "R is Rectangle while painting")
  local ax, ay = cell(1, 2)
  local bx, by = cell(2, 2)
  test.press(ax, ay)
  test.move((ax + bx) / 2, ay)
  test.move(bx, by)
  test.release(bx, by)
  savedUntil('"2 2 2",', "Rectangle fills the dragged cells")
  test.key("E")
  test.click(cell(1, 1))
  savedUntil('"0 2 0",%s*"2 2 2",', "Rectangle fills the dragged cells, and Erase takes a tile")
  -- Releasing a Brush drag over the 32 px picker header must finish the drag cleanly without sticking.
  test.key("B")
  local px0, py0 = cell(1, 1)
  local px1, py1 = cell(3, 1)
  test.press(px0, py0)
  test.move(px0, view.y + 10)
  test.release(px0, view.y + 10)
  test.move(px1, py1)
  save()
  check(read("nodes/level.lua"):find('"2 2 0",', 1, true) ~= nil,
    "releasing a Brush drag over the picker header ends the drag instead of painting on hover:\n" .. read("nodes/level.lua"))
  test.key("Ctrl+Z")
  test.key("Escape")
  check(test.call("onlr.tool") == "move", "Escape leaves painting")
  test.key("Ctrl+Z")
  test.key("Ctrl+Z")
  save()
  check(read("nodes/level.lua") == level, "two Undos take both strokes back")

  -- Multi-grid painting and rotated/flipped stamp preview (DESIGN 13.10)
  do
    -- Rotate ground 90° clockwise and verify Brush stamp preview draws blue tile 2 over empty cell (3, 1)
    test.call("onlr.choose", "nodes/level.lua", { ground })
    test.click(palette.x + second.x, palette.y + second.y)
    test.wait(0.1)
    check(test.call("onlr.tool") == "brush", "Brush active for rotated stamp preview test")
    local levelBefore = read("nodes/level.lua")
    check(test.call("onlr.setFields", "nodes/level.lua", { [ground] = { rot = math.pi / 2 } }, "Rotate grid"), "rotate ground 90 deg")
    test.call("onlr.frame")
    test.waitUntil(function()
      local s = test.panel(viewId).test
      local mx, my = s.x + view.width / 2 / s.zoom, s.y + view.height / 2 / s.zoom
      if math.abs(mx - (-16)) < 1 and math.abs(my - 24) < 1 then
        return true
      end
      test.wait(0.1)
      local now = test.panel(viewId).test
      if now.x == s.x and now.y == s.y and now.zoom == s.zoom then
        test.call("onlr.frame")
      end
    end, 10, "F frames the rotated ground")
    local rs = test.panel(viewId).test
    -- Under rot = +pi/2 around (0, 0), node local (lx, ly) maps to world (-ly, lx); cell (3, 1) center is (40, 8) -> world (-8, 40)
    local hx, hy = view.x + (-8 - rs.x) * rs.zoom, view.y + (40 - rs.y) * rs.zoom
    test.move(view.x + 4, view.y + 4)
    test.waitUntil(function()
      return test.pixel(hx, hy) ~= "#0000FF"
    end, 10, "rotated grid frame shows empty cell (3, 1) before hover")
    local beforeHex = test.pixel(hx, hy)
    test.move(hx, hy)
    test.waitUntil(function()
      return test.pixel(hx, hy) == "#0000FF"
    end, 10, ("rotated grid draws blue stamp preview at hovered empty cell: before=%s after=%s"):format(
      tostring(beforeHex), tostring(test.pixel(hx, hy))))
    -- Flip ground horizontally (sclX = -1, rot = 0): cell (3, 1) center (40, 8) -> world (-40, 8)
    check(test.call("onlr.setFields", "nodes/level.lua", { [ground] = { rot = 0, sclX = -1 } }, "Flip grid"), "flip ground horizontally")
    test.call("onlr.frame")
    test.waitUntil(function()
      local s = test.panel(viewId).test
      local mx, my = s.x + view.width / 2 / s.zoom, s.y + view.height / 2 / s.zoom
      if math.abs(mx - (-24)) < 1 and math.abs(my - 16) < 1 then
        return true
      end
      test.wait(0.1)
      local now = test.panel(viewId).test
      if now.x == s.x and now.y == s.y and now.zoom == s.zoom then
        test.call("onlr.frame")
      end
    end, 10, "F frames the flipped ground")
    local fs = test.panel(viewId).test
    local fx, fy = view.x + (-40 - fs.x) * fs.zoom, view.y + (8 - fs.y) * fs.zoom
    test.move(view.x + 4, view.y + 4)
    test.waitUntil(function()
      return test.pixel(fx, fy) ~= "#0000FF"
    end, 10, "flipped grid frame shows empty cell (3, 1) before hover")
    local flipBefore = test.pixel(fx, fy)
    test.move(fx, fy)
    test.waitUntil(function()
      return test.pixel(fx, fy) == "#0000FF"
    end, 10, ("flipped grid draws blue stamp preview at hovered empty cell: before=%s after=%s"):format(
      tostring(flipBefore), tostring(test.pixel(fx, fy))))
    test.key("Ctrl+Z")
    test.key("Ctrl+Z")
    test.waitUntil(function()
      save()
      return read("nodes/level.lua") == levelBefore
    end, 10, "two Undos restore ground transform")
    test.call("onlr.frame")
    test.waitUntil(function()
      local s = test.panel(viewId).test
      local mx, my = s.x + view.width / 2 / s.zoom, s.y + view.height / 2 / s.zoom
      if math.abs(mx - 24) < 0.5 and math.abs(my - 16) < 0.5 then
        return true
      end
      test.wait(0.1)
      local now = test.panel(viewId).test
      if now.x == s.x and now.y == s.y and now.zoom == s.zoom then
        test.call("onlr.frame")
      end
    end, 10, "F re-frames upright ground")
    state = test.panel(viewId).test

    -- Multi-grid painting: add a second grid at the same origin, select both, paint with Brush, Rectangle, Fill and Erase (one Undo each)
    local topId = level:match('id = "(%w+)",%s*name = "Level"')
    local added = help.act(test, "addNode", "nodes/level.lua", topId, {
      name = "overlay",
      z = 2,
      components = { onlr = { grid = { tileset = "tilesets/tiles.lua", columns = 3, rows = 2, cells = { "0 0 0", "0 0 0" } } } },
    })
    check(added and added.ok and added.id, "added second grid node overlay: " .. tostring(added and added.error))
    local overlay = added.id
    test.wait(0.2)
    save()
    local withOverlay = read("nodes/level.lua")
    test.call("onlr.choose", "nodes/level.lua", { ground, overlay })
    test.wait(0.15)
    test.key("B")
    check(test.call("onlr.tool") == "brush", "Brush active with two grids chosen")
    -- Brush paints cell (3, 1) on both ground ("1 2 2") and overlay ("0 0 2")
    test.click(cell(3, 1))
    test.waitUntil(function()
      save()
      local txt = read("nodes/level.lua")
      return txt:find('"1 2 2",', 1, true) and txt:find('"0 0 2",', 1, true)
    end, 10, "Brush paints both chosen grids at once:\n" .. read("nodes/level.lua"))
    test.key("Ctrl+Z")
    test.waitUntil(function()
      save()
      return read("nodes/level.lua") == withOverlay
    end, 10, "one Undo reverts multi-grid Brush stroke on both grids")
    -- Brush drag across two cells paints both chosen grids in one merged undoable stroke
    local dx0, dy0 = cell(3, 1)
    local dx1, dy1 = cell(2, 1)
    test.press(dx0, dy0)
    test.move(dx1, dy1)
    test.release(dx1, dy1)
    test.waitUntil(function()
      save()
      local txt = read("nodes/level.lua")
      return txt:find('"1 2 2",', 1, true) and txt:find('"0 2 2",', 1, true)
    end, 10, "Brush drag paints both chosen grids across cells:\n" .. read("nodes/level.lua"))
    test.key("Ctrl+Z")
    test.waitUntil(function()
      save()
      return read("nodes/level.lua") == withOverlay
    end, 10, "one Undo reverts multi-grid Brush drag across cells")
    -- Rectangle paints (1, 2)..(2, 2) on both ground ("2 2 2") and overlay ("2 2 0")
    test.key("R")
    local rax, ray = cell(1, 2)
    local rbx, rby = cell(2, 2)
    test.press(rax, ray)
    test.move((rax + rbx) / 2, ray)
    test.move(rbx, rby)
    test.release(rbx, rby)
    test.waitUntil(function()
      save()
      local txt = read("nodes/level.lua")
      return txt:find('"2 2 2",', 1, true) and txt:find('"2 2 0",', 1, true)
    end, 10, "Rectangle paints both chosen grids at once:\n" .. read("nodes/level.lua"))
    -- Erase at (1, 2) clears both back to 0 at column 1 of row 2
    test.key("E")
    test.click(cell(1, 2))
    test.waitUntil(function()
      save()
      local txt = read("nodes/level.lua")
      return txt:find('"0 2 2",', 1, true) and txt:find('"0 2 0",', 1, true)
    end, 10, "Erase clears both chosen grids at once:\n" .. read("nodes/level.lua"))
    test.key("Ctrl+Z")
    test.key("Ctrl+Z")
    test.waitUntil(function()
      save()
      return read("nodes/level.lua") == withOverlay
    end, 10, "two Undos revert multi-grid Erase and Rectangle")
    -- Fill at (3, 1) (empty on both) fills empty region on ground and all of overlay in one undoable step
    test.key("F")
    test.click(cell(3, 1))
    test.waitUntil(function()
      save()
      local txt = read("nodes/level.lua")
      return txt:find('"1 2 2",', 1, true) and txt:find('"2 2 2",%s*"2 2 2",')
    end, 10, "Fill floods both chosen grids at once:\n" .. read("nodes/level.lua"))
    test.key("Ctrl+Z")
    test.waitUntil(function()
      save()
      return read("nodes/level.lua") == withOverlay
    end, 10, "one Undo reverts multi-grid Fill")
    -- Remove temporary overlay grid so level.lua returns to its original state
    check(help.act(test, "removeNode", "nodes/level.lua", overlay).ok, "remove temporary overlay grid")
    test.waitUntil(function()
      save()
      return read("nodes/level.lua") == level
    end, 10, "removing temporary overlay grid restores level.lua")
    test.call("onlr.choose", "nodes/level.lua", { ground })
    test.key("Escape")
    test.wait(0.1)
  end

  -- the tile tools paint in the Tile workspace's view only: in the Node workspace's, B chooses no tool, F frames, and a click paints nothing,
  -- with a tile tool chosen too (DESIGN 13.10)
  do
    test.call("ecs.workspace.switch1")
    test.wait(0.2)
    local nodeId = shown("onlr.view")
    check(nodeId ~= viewId, "the Node workspace shows its own node view")
    local nodeRect = test.rect(nodeId)
    test.click(nodeRect.x + 4, nodeRect.y + nodeRect.height - 4)
    test.call("onlr.choose", "nodes/level.lua", { ground })
    test.wait(0.1)
    test.key("B")
    check(test.call("onlr.tool") ~= "brush", "B chooses no tile tool in the Node workspace: " .. tostring(test.call("onlr.tool")))
    test.call("onlr.tileBrush")
    test.key("F")
    check(test.call("onlr.tool") ~= "fill", "F frames in the Node workspace, as it does with no tile tool")
    test.waitUntil(function()
      local st = test.panel(nodeId).test
      return math.abs(st.x + nodeRect.width / 2 / st.zoom - 24) < 0.5
    end, 10, "F frames the ground in the Node workspace")
    test.click(nodeRect.x + nodeRect.width / 2, nodeRect.y + nodeRect.height / 2)
    test.wait(0.2)
    save()
    check(read("nodes/level.lua") == level, "a click in the Node workspace's view paints nothing:\n" .. read("nodes/level.lua"))
    test.key("Escape")
    test.call("ecs.workspace.switch4")
    test.wait(0.2)
  end

  -- resizing tileWidth in the tileset inspector remaps painted cells in grids and tileset entries atomically (DESIGN 13.10)
  do
    test.click(palette.x + second.x, palette.y + second.y)
    test.wait(0.2)
    local tilesBefore = read("tilesets/tiles.lua")
    local inspRect = test.rect(tileInspector)
    local tw = assert(test.panel(tileInspector).test.rects["tile:tileWidth"])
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
    -- linking Tile size scales both tileWidth and tileHeight proportionally in one change
    test.click(palette.x + second.x, palette.y + second.y)
    test.wait(0.2)
    local sizeLink = assert(test.panel(tileInspector).test.rects["tile:sizeLink"], "Tileset shows tile:sizeLink")
    test.click(inspRect.x + sizeLink.x + sizeLink.width / 2, inspRect.y + sizeLink.y + sizeLink.height / 2)
    test.wait(0.1)
    tw = assert(test.panel(tileInspector).test.rects["tile:tileWidth"])
    test.click(inspRect.x + tw.x + tw.width * 0.3, inspRect.y + tw.y + tw.height / 2)
    test.key("Ctrl+A")
    test.text("32")
    test.key("Return")
    test.wait(0.3)
    save()
    check(read("tilesets/tiles.lua"):find("tileWidth = 32", 1, true) and read("tilesets/tiles.lua"):find("tileHeight = 32", 1, true),
      "linked Tile size updates both tileWidth and tileHeight:\n" .. read("tilesets/tiles.lua"))
    test.key("Ctrl+Z")
    test.wait(0.2)
    save()
    check(read("tilesets/tiles.lua") == tilesBefore and read("nodes/level.lua") == level,
      "one Undo restores linked Tile size and painted cells")
    test.click(palette.x + second.x, palette.y + second.y)
    test.wait(0.2)
    sizeLink = assert(test.panel(tileInspector).test.rects["tile:sizeLink"])
    test.click(inspRect.x + sizeLink.x + sizeLink.width / 2, inspRect.y + sizeLink.y + sizeLink.height / 2)
    test.wait(0.1)
  end
  -- Tileset Inspector Collision preset dropdown writes shapes and undoes in one step (DESIGN 11.7, 13.10)
  do
    test.click(palette.x + second.x, palette.y + second.y)
    test.wait(0.2)
    local tilesBefore = read("tilesets/tiles.lua")
    local inspRect = test.rect(tileInspector)
    local coll = assert(test.panel(tileInspector).test.rects["tile:collision"], "Tileset inspector shows Collision dropdown")
    test.click(inspRect.x + coll.x + coll.width / 2, inspRect.y + coll.y + coll.height / 2)
    test.wait(0.15)
    -- Dropdown choices: 1=None, 2=Full box, 3=Top half, ... move down 2 steps from None (1 -> 3 = Top half)
    test.key("Down")
    test.key("Down")
    test.key("Return")
    test.wait(0.2)
    save()
    local after = read("tilesets/tiles.lua")
    check(after:find('kind = "rectangle"', 1, true) and after:find("height = 8", 1, true),
      "choosing Top half in Collision writes a half-tile shape:\n" .. after)
    test.key("Ctrl+Z")
    test.wait(0.2)
    save()
    check(read("tilesets/tiles.lua") == tilesBefore, "one Undo restores tile collision")
    -- Resizing tileWidth scales per-tile collision shapes proportionally so presets stay aligned, and Undo restores originals (DESIGN 13.10)
    test.click(palette.x + first.x, palette.y + first.y)
    test.wait(0.2)
    coll = assert(test.panel(tileInspector).test.rects["tile:collision"])
    test.click(inspRect.x + coll.x + coll.width / 2, inspRect.y + coll.y + coll.height / 2)
    test.wait(0.15)
    -- Tile 1 starts at Full box (choice 2); press Down 5 times to reach Slope right (/) (choice 7)
    for _ = 1, 5 do
      test.key("Down")
    end
    test.key("Return")
    test.wait(0.2)
    save()
    local slopedBefore = read("tilesets/tiles.lua")
    check(slopedBefore:find('kind = "polygon"', 1, true) and slopedBefore:find("x = 16", 1, true),
      "choosing Slope right (/) writes 16px slope polygon:\n" .. slopedBefore)
    local tw = assert(test.panel(tileInspector).test.rects["tile:tileWidth"])
    test.click(inspRect.x + tw.x + tw.width * 0.3, inspRect.y + tw.y + tw.height / 2)
    test.key("Ctrl+A")
    test.text("32")
    test.key("Return")
    test.wait(0.3)
    save()
    local slopedResized = read("tilesets/tiles.lua")
    check(slopedResized:find("tileWidth = 32", 1, true) and slopedResized:find("x = 32", 1, true) and not slopedResized:find("x = 16", 1, true),
      "resizing tileWidth 16 -> 32 scales slope polygon X coordinates 16 -> 32:\n" .. slopedResized)
    test.key("Ctrl+Z")
    test.wait(0.2)
    save()
    check(read("tilesets/tiles.lua") == slopedBefore, "one Undo restores unscaled slope coordinates")
    test.key("Ctrl+Z")
    test.wait(0.2)
    save()
    check(read("tilesets/tiles.lua") == tilesBefore, "second Undo restores original tile collision")
  end
  -- Tileset Inspector Animation editor: + Add frame, reorder, duration edit, Clear, Pick frames from Palette, and multi-select Animate (DESIGN 11.7, 13.10)
  do
    test.click(palette.x + first.x, palette.y + first.y)
    test.wait(0.2)
    local tilesBefore = read("tilesets/tiles.lua")
    local inspRect = test.rect(tileInspector)
    local function clickInsp(id, label)
      local r = test.waitUntil(function()
        return (test.panel(tileInspector).test.rects or {})[id]
      end, 5, label or ("inspector shows " .. id))
      test.click(inspRect.x + r.x + r.width / 2, inspRect.y + r.y + r.height / 2)
      test.wait(0.15)
    end
    -- + Add frame twice on tile 1 appends frame 1 (tile 1) and auto-incremented frame 2 (tile 2)
    clickInsp("tile:anim:add", "Animation section shows + Add frame")
    clickInsp("tile:anim:add", "Animation section adds second frame")
    save()
    local afterAdd = read("tilesets/tiles.lua")
    check(afterAdd:find("animation = {", 1, true) and afterAdd:find("tile = 1,", 1, true)
      and afterAdd:find("tile = 2,", 1, true) and afterAdd:find("duration = 0.15", 1, true),
      "+ Add frame writes sequential frames to tilesets/tiles.lua:\n" .. afterAdd)
    -- Reorder frame 1 after frame 2 by dragging its grip handle (replacing ↑/↓ buttons, matching Inspector lists)
    do
      local r = test.panel(tileInspector).test.rects or {}
      check(r["tile:anim:up:1"] == nil and r["tile:anim:down:1"] == nil and r["tile:anim:drag:1"] ~= nil,
        "animation frames use drag grip handle instead of up/down buttons")
      test.screenshot("tileset-inspector.png")
      local drag1 = assert(r["tile:anim:drag:1"])
      local row2 = assert(r["tile:anim:row:2"])
      test.drag(inspRect.x + drag1.x + drag1.width / 2, inspRect.y + drag1.y + drag1.height / 2,
        inspRect.x + row2.x + row2.width / 2, inspRect.y + row2.y + row2.height * 0.85)
      test.wait(0.2)
    end
    save()
    local afterSwap = read("tilesets/tiles.lua")
    local p2 = afterSwap:find("duration = 0.15,\n%s+tile = 2") or afterSwap:find("tile = 2,\n%s+duration = 0.15")
    local p1 = afterSwap:find("duration = 0.15,\n%s+tile = 1") or afterSwap:find("tile = 1,\n%s+duration = 0.15")
    check(p2 and p1 and p2 < p1, "dragging frame 1 after frame 2 swaps frame order:\n" .. afterSwap)
    -- Right-click Move up on frame 2 swaps back, then Move down puts tile 2 first again
    do
      local row2 = assert(test.panel(tileInspector).test.rects["tile:anim:row:2"])
      test.click(inspRect.x + row2.x + 8, inspRect.y + row2.y + row2.height / 2, 3)
      check(test.waitUntil(function() return test.menu() ~= nil end, 4), "right-click on animation frame opens reorder menu")
      test.choose("Move up")
      test.wait(0.15)
      local row1 = assert(test.panel(tileInspector).test.rects["tile:anim:row:1"])
      test.click(inspRect.x + row1.x + 8, inspRect.y + row1.y + row1.height / 2, 3)
      check(test.waitUntil(function() return test.menu() ~= nil end, 4), "right-click on frame 1 opens reorder menu")
      test.choose("Move down")
      test.wait(0.15)
    end
    -- Edit duration of frame 1 to 0.25
    local dur1 = assert(test.panel(tileInspector).test.rects["tile:anim:dur:1"])
    test.click(inspRect.x + dur1.x + dur1.width * 0.3, inspRect.y + dur1.y + dur1.height / 2)
    test.key("Ctrl+A")
    test.text("0.25")
    test.key("Return")
    test.wait(0.2)
    save()
    check(read("tilesets/tiles.lua"):find("duration = 0.25", 1, true), "editing duration updates frame:\n" .. read("tilesets/tiles.lua"))
    -- Remove frame 2 with ×, then Clear removes animation cleanly
    clickInsp("tile:anim:rm:2", "Remove frame 2")
    clickInsp("tile:anim:clear", "Clear animation")
    save()
    check(read("tilesets/tiles.lua") == tilesBefore, "Clear restores tileset without animation:\n" .. read("tilesets/tiles.lua"))
    -- Pick frames from Palette appends clicked tiles without changing the selected tile, and Escape exits pick mode
    -- even immediately while focus stays in Inspector (without dropping the active tile tool).
    test.click(palette.x + first.x, palette.y + first.y)
    test.wait(0.1)
    check(test.call("onlr.tool") == "brush", "Brush active before Pick frames")
    clickInsp("tile:anim:pick", "Start Pick frames mode from Inspector")
    check(test.waitUntil(function()
      local p = test.panel(paletteId).test.pickingAnimation
      return p and p.tile == 1
    end, 5), "Palette enters animation pick mode for tile 1")
    test.key("Escape")
    check(test.waitUntil(function()
      return test.panel(paletteId).test.pickingAnimation == nil
    end, 5), "Escape while focused in Inspector exits animation pick mode")
    check(test.call("onlr.tool") == "brush", "and keeps the active Brush tool")
    clickInsp("tile:anim:pick", "Re-start Pick frames mode")
    check(test.waitUntil(function()
      local p = test.panel(paletteId).test.pickingAnimation
      return p and p.tile == 1
    end, 5), "Palette enters animation pick mode again")
    test.click(palette.x + second.x, palette.y + second.y)
    test.wait(0.15)
    test.click(palette.x + first.x, palette.y + first.y)
    test.wait(0.15)
    check(chosenTiles() == "1", "clicking tiles during Pick frames keeps tile 1 selected: " .. chosenTiles())
    test.key("Escape")
    test.wait(0.15)
    check(test.panel(paletteId).test.pickingAnimation == nil, "Escape exits animation pick mode from Palette too")
    -- Done picking button also exits animation pick mode
    clickInsp("tile:anim:pick", "Re-enter Pick frames mode")
    check(test.panel(paletteId).test.pickingAnimation ~= nil, "Pick frames re-enters pick mode")
    clickInsp("tile:anim:pick", "Click Done picking button")
    check(test.panel(paletteId).test.pickingAnimation == nil, "Done picking button exits animation pick mode")
    save()
    local afterPick = read("tilesets/tiles.lua")
    check(afterPick:find("animation = {", 1, true) and afterPick:find("tile = 2", 1, true),
      "Pick frames wrote clicked tiles as animation frames:\n" .. afterPick)
    clickInsp("tile:anim:clear", "Clear picked animation")
    save()
    check(read("tilesets/tiles.lua") == tilesBefore, "Clear resets before multi-select test")
    -- Multi-select tiles 1 and 2 in Palette and click Animate on tile 1
    test.click(palette.x + first.x, palette.y + first.y)
    test.wait(0.1)
    test.click(palette.x + second.x, palette.y + second.y, 1, "Shift")
    test.wait(0.15)
    check(chosenTiles() == "1 2", "Shift+Click selects tiles 1 and 2: " .. chosenTiles())
    clickInsp("tile:anim:fromSelection", "Multi-select shows Animate on tile 1")
    check(chosenTiles() == "1", "Animate on tile 1 selects tile 1 to edit its new animation: " .. chosenTiles())
    save()
    local afterMulti = read("tilesets/tiles.lua")
    check(afterMulti:find("animation = {", 1, true) and afterMulti:find("tile = 1", 1, true) and afterMulti:find("tile = 2", 1, true),
      "Animate on tile 1 creates animation from selected tiles:\n" .. afterMulti)
    test.key("Ctrl+Z")
    test.wait(0.2)
    save()
    check(read("tilesets/tiles.lua") == tilesBefore, "one Undo removes multi-select animation cleanly")
  end
  -- Multi-selected tiles whose properties differ show mixed controls (dash toggle, empty number/text) and edits set all (DESIGN 13.4, 13.10)
  do
    local tilesBefore = read("tilesets/tiles.lua")
    local inspRect = test.rect(tileInspector)
    local accent = test.setting("ecs.colorAccent")
    local function inspAt(id, fx, fy)
      local r = test.waitUntil(function()
        return (test.panel(tileInspector).test.rects or {})[id]
      end, 5, "inspector shows " .. id)
      return inspRect.x + r.x + r.width * (fx or 0.5), inspRect.y + r.y + r.height * (fy or 0.5)
    end
    local function box(id)
      test.move(inspRect.x + 4, inspRect.y + 4)
      test.wait()
      return test.pixel(inspAt(id, 0.5, 0.25)) == accent, test.pixel(inspAt(id, 0.5, 0.5)) == accent
    end
    -- Collision card alone holds tile collision: collidable is not duplicated in Properties (DESIGN 13.10).
    -- Add a custom boolean property to tile 1, then Shift+Click tile 2 to verify mixed boolean & number controls.
    test.click(palette.x + first.x, palette.y + first.y)
    test.wait(0.15)
    check(test.waitUntil(function()
      local r = test.panel(tileInspector).test.rects
      return r and r["tile:tiles:v:cost"] ~= nil and r["tile:tiles:add"] ~= nil
    end, 5), "tile 1 shows cost property and Add property dropdown")
    check((test.panel(tileInspector).test.rects or {})["tile:tiles:v:collidable"] == nil,
      "collidable is not duplicated in Properties (Collision card alone holds it)")
    -- Add property offers what the project's packages say that they read of a tile, and no package's in a project without it (DESIGN 11.2)
    test.match(test.call("onlr.declared", "tileProperties"), {}, "no package of the project reads a property of a tile")
    os.execute(package.config:sub(1, 1) == "\\" and "mkdir packages\\demo" or "mkdir -p packages/demo")
    help.write("packages/demo/manifest.lua", [[
return {
  format = 1, name = "demo", version = "0.1.0", license = "0BSD", description = "Steps",
  tileProperties = {
    { name = "cost", value = 1, doc = "What a step costs" },
    { name = "sound", value = "", doc = "What a step sounds like" },
    { name = "wrong" },
  },
}
]])
    check(test.waitUntil(function()
      return #test.call("onlr.declared", "tileProperties") == 3
    end, 5), "the package's manifest is read")
    test.wait(0.2)
    test.click(inspAt("tile:tiles:add"))
    test.wait(0.15)
    local offered = {}
    for _, item in ipairs(test.menu() or {}) do
      offered[#offered + 1] = item.label
    end
    test.match(offered, { "sound: a text", "A text", "A number", "On or off" }, "the package's property comes first, but not one that the tile has")
    test.key("Escape")
    test.wait(0.15)
    -- Add a custom boolean property ("On or off") on tile 1
    test.click(inspAt("tile:tiles:add"))
    test.wait(0.15)
    test.choose("On or off")
    check(test.waitUntil(function()
      local r = test.panel(tileInspector).test.rects
      return r and r["tile:tiles:v:property"] ~= nil
    end, 5), "Add property adds custom boolean property on tile 1")
    -- Toggle tile 1's custom boolean on so tile 1 has property = true while tile 2 lacks it
    test.click(inspAt("tile:tiles:v:property"))
    test.wait(0.15)
    save()
    local withCustomBool = read("tilesets/tiles.lua")
    check(withCustomBool:find("property = true", 1, true) ~= nil, "tile 1 holds custom boolean property = true")
    -- Select tile 2 (no properties) then Shift+Click tile 1 (property = true, cost = 3): both appear mixed
    test.click(palette.x + second.x, palette.y + second.y)
    test.wait(0.1)
    test.click(palette.x + first.x, palette.y + first.y, 1, "Shift")
    test.wait(0.15)
    check(chosenTiles() == "1 2", "Shift+Click selects tiles 1 and 2 for mixed property test: " .. chosenTiles())
    check(test.waitUntil(function()
      local r = test.panel(tileInspector).test.rects
      return r and r["tile:tiles:v:property"] ~= nil and r["tile:tiles:v:cost"] ~= nil and r["tile:tiles:v:collidable"] == nil
    end, 5), "both differing properties show in the tile inspector without duplicating collidable")
    test.match({ box("tile:tiles:v:property") }, { true, false }, "differing boolean property shows a mixed dash")
    -- Clicking the mixed toggle sets property = true on both tiles
    test.click(inspAt("tile:tiles:v:property"))
    test.wait(0.2)
    save()
    local afterToggle = read("tilesets/tiles.lua")
    local _, propCount = afterToggle:gsub("property = true", "")
    check(propCount == 2, "clicking a mixed toggle sets property = true on both chosen tiles:\n" .. afterToggle)
    -- Submitting a number in the mixed cost field sets cost = 5 on both tiles
    test.click(inspAt("tile:tiles:v:cost", 0.3))
    test.key("Ctrl+A")
    test.text("5")
    test.key("Return")
    test.wait(0.2)
    save()
    local afterCost = read("tilesets/tiles.lua")
    local _, costCount = afterCost:gsub("cost = 5", "")
    check(costCount == 2, "typing into a mixed number field sets cost on both chosen tiles:\n" .. afterCost)
    for _ = 1, 4 do
      test.key("Ctrl+Z")
    end
    test.wait(0.2)
    save()
    check(read("tilesets/tiles.lua") == tilesBefore, "four Undos restore custom boolean and mixed property edits:\n" .. read("tilesets/tiles.lua"))
  end
end

-- A package's nodes/ holds node files as the project's does (DESIGN 11.2), and its kind's opener opens one in a node view, not in the
-- code editor (DESIGN 13.7)
local function packageNodeTest(test)
  help.makeFolder(test, "packages/extra/nodes")
  local file = assert(io.open("packages/extra/nodes/thing.lua", "wb"))
  file:write(read("nodes/part.lua"))
  file:close()
  test.waitUntil(function()
    return test.call("onlr.isNodeFile", "packages/extra/nodes/thing.lua") and test.call("onlr.file", "packages/extra/nodes/thing.lua")
  end, 10, "the editor reads a package's node file")
  test.call("onlr.openProjectFile", "packages/extra/nodes/thing.lua")
  test.waitUntil(function()
    for _, panel in ipairs(test.panels()) do
      if panel.type == "onlr.view" and test.panel(panel.id).test.file == "packages/extra/nodes/thing.lua" then
        return true
      end
    end
  end, 10, "a package's node file opens in a node view")

  -- onlr.openFile on a non-node file opens it where it is edited (never in an empty node view), and ignores missing files (DESIGN 13.7).
  test.call("onlr.openFile", "tilesets/tiles.lua")
  test.waitUntil(function()
    local pal = panelOf(test, "onlr.palette", 4)
    return pal and test.panel(pal).test.tileset == "tilesets/tiles.lua"
  end, 10, "onlr.openFile of a tileset opens it in the palette")
  for _, panel in ipairs(test.panels()) do
    if panel.type == "onlr.view" then
      check(test.panel(panel.id).test.file ~= "tilesets/tiles.lua", "onlr.openFile of a tileset opens no node view for it")
    end
  end
  local viewsBefore = 0
  for _, panel in ipairs(test.panels()) do
    if panel.type == "onlr.view" then
      viewsBefore = viewsBefore + 1
    end
  end
  test.call("onlr.openFile", "tilesets/gone.lua")
  test.wait(0.2)
  local viewsAfter = 0
  for _, panel in ipairs(test.panels()) do
    if panel.type == "onlr.view" then
      viewsAfter = viewsAfter + 1
    end
  end
  check(viewsAfter == viewsBefore, "onlr.openFile of a missing non-node file opens no node view")
end

-- New tileset's form (DESIGN 13.1, 13.10): the Tileset bar's button opens it below the bar, with the project's first image chosen and the
-- name's field taking the keys; a name and Enter make the tileset, the palette shows it, and the popup closes, as Export's forms do.
local function formTest(test)
  local bar = panelOf(test, "onlr.tilesets", 4)
  test.call("onlr.showTilesets")
  local r = test.waitUntil(function()
    return test.panel(bar).test.newTileset
  end, 10, "the Tileset bar shows New tileset")
  local at = test.rect(bar)
  test.click(at.x + r.x + r.width / 2, at.y + r.y + r.height / 2)
  local function popup()
    return (pcall(test.popup, 1))
  end
  check(test.waitUntil(popup, 5), "New tileset opens a popup")
  test.text("cliffs")
  test.key("Return")
  check(test.waitUntil(function()
    return not popup()
  end, 5), "Enter in the form closes the popup")
  check(read("tilesets/cliffs.lua"):find('image = "', 1, true), "and makes tilesets/cliffs.lua of the project's first image")
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    importTest(test)
    paintTest(test)
    formTest(test)
    packageNodeTest(test)
    help.noFault(test)
  end,
}
