-- The Tile workspace's state and its edits of maps (DESIGN 13.10): the map that its panels show, its chosen layer, the tool, the stamp
-- that the tools put, what the inspector shows, and every change of a map, which goes through the project's history as a node file's
-- does, so Undo, Save and the node views follow it (DESIGN 13.6). A map is Tiled's Lua export (DESIGN 11.7), which tiled.lua writes.

local ecs = require("ecs")
local fs = require("fs")
local project = require("project")
local format = require("format")

local tile = {}

-- The tools, in the order of the Tools bar, and their keys (DESIGN 13.10): Brush puts the stamp, Erase takes tiles, Fill fills the
-- tiles alike that touch, Rectangle fills a dragged rectangle with the stamp, and Pick takes the tiles under the pointer as the stamp.
tile.TOOLS = {
  { id = "brush", icon = "onlr.brush", label = "Brush", key = "B", tooltip = "Brush: puts the stamp" },
  { id = "erase", icon = "onlr.erase", label = "Erase", key = "E", tooltip = "Erase: takes tiles" },
  { id = "fill", icon = "onlr.fill", label = "Fill", key = "F", tooltip = "Fill: fills the tiles alike that touch" },
  { id = "rectangle", icon = "rect", label = "Rectangle", key = "R", tooltip = "Rectangle: fills a dragged rectangle with the stamp" },
  { id = "pick", icon = "onlr.pick", label = "Pick", key = "I", tooltip = "Pick: takes the tiles under the pointer as the stamp; a right click picks with every tool" },
}

-- The tools of an object layer, as the owner chose on 2026-12-09: Select chooses, moves and deletes objects, and Place puts the node
-- file that the palette's Nodes tab chose, a point at a click and a rectangle at a drag (DESIGN 13.10).
tile.OBJECT_TOOLS = {
  { id = "select", icon = "onlr.select", label = "Select", key = "S", tooltip = "Select: chooses objects, and moves them; Delete takes them" },
  { id = "place", icon = "onlr.place", label = "Place", key = "P", tooltip = "Place: puts the chosen node, a point at a click, a rectangle at a drag" },
}

---@class onlr.editor.Stamp the tiles that the tools put: a rectangle of gids, row after row, 0 for none
---@field width integer
---@field height integer
---@field gids integer[]

---@class onlr.editor.Inspected what the Tile workspace's inspector shows
---@field kind "map"|"layer"|"tiles"|"objects"
---@field tileset integer? for tiles: the tileset's place in the map's list
---@field ids integer[]? for tiles: their ids in the tileset; for objects: theirs in the map

local state = {
  map = nil, ---@type string? the map that the panels show: the one whose map view had the focus last
  tool = "brush",
  objectTool = "select",
  paletteTab = "tiles", ---@type "tiles"|"nodes" what the palette shows: the tileset's tiles, or the project's node files
  node = nil, ---@type string? the node file that Place puts, which the palette's Nodes tab chose
  chosen = {}, ---@type table<string, integer[]> the chosen objects' ids, by map
  layers = {}, ---@type table<string, integer> the chosen layer's id, by map
  tilesets = {}, ---@type table<string, integer> the palette's tileset, by map
  stamp = nil, ---@type onlr.editor.Stamp?
  inspected = { kind = "map" }, ---@type onlr.editor.Inspected
}

ecs.event.declare("tile", "The Tile workspace's state changed: its map, layer, tool, stamp or what its inspector shows (DESIGN 13.10)")

local function changed()
  ecs.event.emit("onlr.tile")
end

---The map that the Tile workspace's panels show, or nil.
---@return string?
function tile.map()
  local file = state.map and project.file(state.map)
  return file and file.data and state.map or nil
end

---Shows a map in the Tile workspace's panels.
---@param path string?
function tile.setMap(path)
  if state.map ~= path then
    state.map = path
    state.inspected = { kind = "map" }
    changed()
  end
end

---A map's table, as the editor holds it, or nil.
---@param path string?
---@return table?
function tile.data(path)
  local file = path and project.file(path)
  return file and file.kind == "map" and file.data or nil
end

-- Whether a layer is one that the workspace edits: a tile layer with its data as a Lua list, or an object layer (DESIGN 13.10).
function tile.editable(layer)
  return layer.type == "tilelayer" and type(layer.data) == "table" and (layer.encoding == nil or layer.encoding == "lua")
    or layer.type == "objectgroup"
end

---The layer of a map with an id, and its place in the list.
---@return table? layer, integer? index
function tile.layerById(data, id)
  for i, layer in ipairs(data and data.layers or {}) do
    if layer.id == id then
      return layer, i
    end
  end
end

---The chosen layer of a map: the one chosen last, else its first tile layer, else its first layer.
---@param path string
---@return table? layer, integer? index
function tile.layer(path)
  local data = tile.data(path)
  if not data then
    return nil
  end
  local layer, i = tile.layerById(data, state.layers[path])
  if layer then
    return layer, i
  end
  for j, each in ipairs(data.layers or {}) do
    if each.type == "tilelayer" then
      return each, j
    end
  end
  return (data.layers or {})[1], (data.layers or {})[1] and 1 or nil
end

---Chooses a layer, by its id, and shows it in the inspector.
function tile.chooseLayer(path, id)
  state.layers[path] = id
  state.inspected = { kind = "layer" }
  changed()
end

---Whether the chosen layer of the shown map is an object layer, whose tools are Select and Place.
function tile.onObjects()
  local path = tile.map()
  local layer = path and tile.layer(path)
  return layer ~= nil and layer.type == "objectgroup"
end

---The tools that the Tools bar shows: an object layer's, or a tile layer's.
function tile.tools()
  return tile.onObjects() and tile.OBJECT_TOOLS or tile.TOOLS
end

---Makes an object layer the chosen one, as choosing one of its objects does, without showing it in the inspector.
function tile.chooseObjectLayer(path, id)
  state.layers[path] = id
end

---The chosen tool of the chosen layer's kind.
function tile.tool()
  return tile.onObjects() and state.objectTool or state.tool
end

function tile.setTool(id)
  for _, t in ipairs(tile.OBJECT_TOOLS) do
    if t.id == id then
      state.objectTool = id
      changed()
      return
    end
  end
  state.tool = id
  changed()
end

---What the palette shows: "tiles", the chosen tileset's, or "nodes", the project's node files, which Place puts (DESIGN 13.10).
function tile.paletteTab()
  return state.paletteTab
end

function tile.setPaletteTab(tab)
  state.paletteTab = tab
  changed()
end

---The node file that Place puts.
---@return string?
function tile.node()
  return state.node
end

function tile.setNode(path)
  state.node = path
  if path then
    state.objectTool = "place"
  end
  changed()
end

---The stamp that Brush and Rectangle put.
---@return onlr.editor.Stamp?
function tile.stamp()
  return state.stamp
end

---@param stamp onlr.editor.Stamp?
function tile.setStamp(stamp)
  state.stamp = stamp
  -- choosing tiles puts the Brush back after Pick and Erase, as Tiled does; Fill and Rectangle stay, and put them
  if state.tool == "pick" or state.tool == "erase" then
    state.tool = "brush"
  end
  changed()
end

---What the inspector shows.
---@return onlr.editor.Inspected
function tile.inspected()
  return state.inspected
end

---@param inspected onlr.editor.Inspected
function tile.inspect(inspected)
  state.inspected = inspected
  changed()
end

---The palette's tileset of a map: its place in the map's list.
function tile.tilesetIndex(path)
  local data = tile.data(path)
  local count = data and #(data.tilesets or {}) or 0
  local i = state.tilesets[path] or 1
  return count > 0 and math.min(i, count) or nil
end

function tile.setTileset(path, i)
  state.tilesets[path] = i
  changed()
end

-- The editor's marks of layers, as the node view's eye and lock (DESIGN 13.3): a hidden layer does not draw in the map view, and a
-- locked one takes no tile, kept in the project's settings by the map and the layer's id. They do not change the map: Tiled's own
-- visible is the layer's property in the inspector.
---@param kind "hidden"|"locked"
function tile.isMarked(kind, path, id)
  local all = project.setting(kind)
  return type(all) == "table" and type(all[path]) == "table" and all[path][tostring(id)] == true
end

function tile.toggleMark(kind, path, id)
  local all = format.copy(type(project.setting(kind)) == "table" and project.setting(kind) or {})
  local set = type(all[path]) == "table" and all[path] or {}
  set[tostring(id)] = not set[tostring(id)] or nil
  all[path] = next(set) and set or nil
  project.setSetting(kind, all)
  changed()
end

-- Tiles and gids

---The tileset of a gid, without its flags, and the tile's id in it.
---@return table? tileset, integer? id, integer? index
function tile.tilesetOf(data, gid)
  local bare = gid % 0x20000000
  local found, index
  for i, ts in ipairs(data.tilesets or {}) do
    if ts.firstgid <= bare and (not found or ts.firstgid > found.firstgid) then
      found, index = ts, i
    end
  end
  if found and bare - found.firstgid < (found.tilecount or math.huge) then
    return found, bare - found.firstgid, index
  end
end

---A tile's own table in its tileset, which holds its properties, or nil when it has none.
function tile.tileEntry(ts, id)
  for _, entry in ipairs(ts.tiles or {}) do
    if entry.id == id then
      return entry
    end
  end
end

---The gid of a tile layer's cell, by its column and row from 1, or nil outside the layer.
function tile.gidAt(layer, column, row)
  if column < 1 or row < 1 or column > layer.width or row > layer.height then
    return nil
  end
  return layer.data[(row - 1) * layer.width + column] or 0
end

-- Edits

---Makes one change of a map in the project's history (DESIGN 13.6). A merge key joins the strokes of one drag into one record.
---@param path string
---@param label string
---@param merge string?
---@param fn fun(data: table)
---@return boolean changed
function tile.edit(path, label, merge, fn)
  return project.edit(label, function(touch)
    local data = touch(path)
    if data then
      fn(data)
    end
  end, merge and (path .. "\0" .. merge) or nil)
end

-- Whether a layer takes tiles: an editable tile layer that is not locked.
local function takesTiles(path, layer)
  return layer and layer.type == "tilelayer" and tile.editable(layer) and not tile.isMarked("locked", path, layer.id)
end

---Puts gids in cells of the chosen layer: each cell is { column, row, gid }. Cells outside the layer are left.
---@param path string
---@param cells table[]
---@param label string
---@param merge string?
---@return boolean changed
function tile.put(path, cells, label, merge)
  local layer = tile.layer(path)
  if not takesTiles(path, layer) then
    return false
  end
  local id = assert(layer).id
  return tile.edit(path, label, merge, function(data)
    local l = tile.layerById(data, id)
    if not l then
      return
    end
    for _, cell in ipairs(cells) do
      local c, r = cell[1], cell[2]
      if c >= 1 and r >= 1 and c <= l.width and r <= l.height then
        l.data[(r - 1) * l.width + c] = cell[3]
      end
    end
  end)
end

---The cells that the stamp covers with its top left at a cell, repeated to fill a rectangle of columns and rows when given.
function tile.stampCells(stamp, column, row, columns, rows)
  local cells = {}
  columns, rows = columns or stamp.width, rows or stamp.height
  for dy = 0, rows - 1 do
    for dx = 0, columns - 1 do
      local gid = stamp.gids[(dy % stamp.height) * stamp.width + dx % stamp.width + 1] or 0
      cells[#cells + 1] = { column + dx, row + dy, gid }
    end
  end
  return cells
end

---The cells of a fill from a cell: every cell that touches it, across edges, through cells of the same gid, each given the stamp's
---tile at its place, so a stamp of many tiles fills with its pattern.
function tile.fillCells(layer, column, row, stamp)
  local start = tile.gidAt(layer, column, row)
  if not start then
    return {}
  end
  local seen, cells, todo = {}, {}, { { column, row } }
  while #todo > 0 do
    local at = table.remove(todo)
    local c, r = at[1], at[2]
    local key = (r - 1) * layer.width + c
    if not seen[key] and tile.gidAt(layer, c, r) == start then
      seen[key] = true
      local gid = 0
      if stamp then
        gid = stamp.gids[((r - row) % stamp.height) * stamp.width + (c - column) % stamp.width + 1] or 0
      end
      cells[#cells + 1] = { c, r, gid }
      todo[#todo + 1] = { c + 1, r }
      todo[#todo + 1] = { c - 1, r }
      todo[#todo + 1] = { c, r + 1 }
      todo[#todo + 1] = { c, r - 1 }
    end
  end
  return cells
end

---The stamp of a rectangle of cells of a layer, as Pick takes it.
function tile.pickStamp(layer, column, row, columns, rows)
  local gids = {}
  for dy = 0, rows - 1 do
    for dx = 0, columns - 1 do
      gids[#gids + 1] = tile.gidAt(layer, column + dx, row + dy) or 0
    end
  end
  return { width = columns, height = rows, gids = gids }
end

-- Layers

-- The names that Tiled gives new layers.
local LAYER_NAMES = { tilelayer = "Tile Layer", objectgroup = "Object Layer" }

---Adds a layer above the chosen one: "tilelayer" or "objectgroup".
function tile.addLayer(path, kind)
  local data = tile.data(path)
  if not data then
    return
  end
  local _, at = tile.layer(path)
  local id = data.nextlayerid or 1
  for _, layer in ipairs(data.layers or {}) do
    id = math.max(id, (layer.id or 0) + 1)
  end
  local taken = {}
  for _, layer in ipairs(data.layers or {}) do
    taken[layer.name] = true
  end
  local number, name = 1, nil
  repeat
    name = ("%s %d"):format(LAYER_NAMES[kind], number)
    number = number + 1
  until not taken[name]
  local layer = {
    type = kind, id = id, name = name, class = "", visible = true, opacity = 1, offsetx = 0, offsety = 0, parallaxx = 1, parallaxy = 1,
    properties = {},
  }
  if kind == "tilelayer" then
    layer.x, layer.y, layer.width, layer.height, layer.encoding = 0, 0, data.width, data.height, "lua"
    layer.data = {}
    for i = 1, data.width * data.height do
      layer.data[i] = 0
    end
  else
    layer.draworder, layer.objects = "topdown", {}
  end
  tile.edit(path, "Add layer", nil, function(d)
    d.layers = d.layers or {}
    table.insert(d.layers, at and at + 1 or #d.layers + 1, layer)
    d.nextlayerid = id + 1
  end)
  tile.chooseLayer(path, id)
end

function tile.removeLayer(path, id)
  tile.edit(path, "Remove layer", nil, function(d)
    local _, i = tile.layerById(d, id)
    if i then
      table.remove(d.layers, i)
    end
  end)
  changed()
end

function tile.renameLayer(path, id, name)
  tile.edit(path, "Rename layer", nil, function(d)
    local layer = tile.layerById(d, id)
    if layer then
      layer.name = name
    end
  end)
end

---Moves a layer up the list, toward the top of the drawing, or down: steps of 1 or -1. The panel lists the top layer first, as Tiled
---does, while the map lists it last.
function tile.moveLayer(path, id, steps)
  tile.edit(path, "Move layer", nil, function(d)
    local _, i = tile.layerById(d, id)
    local to = i and i + steps
    if i and to and to >= 1 and to <= #d.layers then
      d.layers[i], d.layers[to] = d.layers[to], d.layers[i]
    end
  end)
end

---Sets a field of the map, of a layer, or of tiles of a tileset, by what the inspector shows.
---@param inspected onlr.editor.Inspected
---@param fn fun(t: table)
---@param label string
---@param merge string?
function tile.setOn(path, inspected, fn, label, merge)
  local layerId = tile.layer(path) and assert(tile.layer(path)).id
  tile.edit(path, label, merge, function(d)
    if inspected.kind == "map" then
      fn(d)
    elseif inspected.kind == "layer" then
      local layer = tile.layerById(d, layerId)
      if layer then
        fn(layer)
      end
    elseif inspected.kind == "tiles" then
      local ts = d.tilesets[inspected.tileset]
      for _, id in ipairs(ts and inspected.ids or {}) do
        local entry = tile.tileEntry(ts, id)
        if not entry then
          entry = { id = id }
          ts.tiles = ts.tiles or {}
          ts.tiles[#ts.tiles + 1] = entry
          table.sort(ts.tiles, function(a, b)
            return a.id < b.id
          end)
        end
        fn(entry)
        -- a tile's own table that holds nothing more is left out, as Tiled writes it
        if entry.properties and next(entry.properties) == nil then
          entry.properties = nil
        end
        if next(entry, nil) == "id" and next(entry, "id") == nil then
          for i, each in ipairs(ts.tiles) do
            if each == entry then
              table.remove(ts.tiles, i)
            end
          end
        end
      end
    end
  end)
end

---Resizes a map: columns and rows are added or taken at its right and its bottom, so every tile stays where it is (DESIGN 13.10).
function tile.resize(path, width, height)
  width, height = math.max(1, math.floor(width)), math.max(1, math.floor(height))
  tile.edit(path, "Resize map", nil, function(d)
    for _, layer in ipairs(d.layers or {}) do
      if layer.type == "tilelayer" and type(layer.data) == "table" then
        local out = {}
        for r = 1, height do
          for c = 1, width do
            out[#out + 1] = (c <= layer.width and r <= layer.height) and layer.data[(r - 1) * layer.width + c] or 0
          end
        end
        layer.data, layer.width, layer.height = out, width, height
      end
    end
    d.width, d.height = width, height
  end)
end

-- Tilesets

---Adds a tileset made from an image of the project, cut into tiles of a size (DESIGN 13.10). The image's path is written from the
---map's folder, as Tiled writes it, such as ../images/tiles.png.
---@return boolean ok, string? message
function tile.addTileset(path, image, settings)
  local data = tile.data(path)
  if not data then
    return false, "No map is open."
  end
  local loaded = require("image").load(project.folder() .. image, 1)
  if not loaded then
    return false, image .. " is not an image that the editor reads."
  end
  local iw, ih = require("draw").imageSize(loaded)
  require("draw").freeImage(loaded)
  local tw, th = math.floor(settings.tilewidth), math.floor(settings.tileheight)
  local margin, spacing = math.floor(settings.margin or 0), math.floor(settings.spacing or 0)
  if tw < 1 or th < 1 then
    return false, "A tile is at least 1 pixel across."
  end
  local columns = math.floor((iw - 2 * margin + spacing) / (tw + spacing))
  local rows = math.floor((ih - 2 * margin + spacing) / (th + spacing))
  if columns < 1 or rows < 1 then
    return false, ("%s, %d by %d, holds no tile of %d by %d."):format(image, iw, ih, tw, th)
  end
  -- the first gid after every tileset's last one
  local firstgid = 1
  for _, ts in ipairs(data.tilesets or {}) do
    firstgid = math.max(firstgid, ts.firstgid + (ts.tilecount or 0))
  end
  local tileset = {
    name = settings.name or image:match("([^/]*)%.[^.]*$"), firstgid = firstgid, class = "", tilewidth = tw, tileheight = th,
    spacing = spacing, margin = margin, columns = columns, image = tile.relative(path, image), imagewidth = iw, imageheight = ih,
    objectalignment = "unspecified", tilerendersize = "tile", fillmode = "stretch", tileoffset = { x = 0, y = 0 },
    grid = { orientation = "orthogonal", width = tw, height = th }, properties = {}, wangsets = {}, tilecount = columns * rows, tiles = {},
  }
  tile.edit(path, "Add tileset", nil, function(d)
    d.tilesets = d.tilesets or {}
    d.tilesets[#d.tilesets + 1] = tileset
  end)
  tile.setTileset(path, #data.tilesets)
  return true
end

---A file's path from the folder of another, as Tiled writes an image's: maps/level.lua and images/a.png give ../images/a.png.
function tile.relative(from, to)
  local fromDir = from:match("^(.*)/[^/]*$") or ""
  local a, b = {}, {}
  for part in fromDir:gmatch("[^/]+") do
    a[#a + 1] = part
  end
  for part in to:gmatch("[^/]+") do
    b[#b + 1] = part
  end
  local same = 0
  while same < #a and same < #b - 1 and a[same + 1] == b[same + 1] do
    same = same + 1
  end
  local out = {}
  for _ = same + 1, #a do
    out[#out + 1] = ".."
  end
  for i = same + 1, #b do
    out[#out + 1] = b[i]
  end
  return table.concat(out, "/")
end

---A tileset's image as a path in the project, from the map's folder.
function tile.imagePath(path, ts)
  local parts = {}
  for part in ((path:match("^(.*/)") or "") .. (ts.image or "")):gmatch("[^/]+") do
    if part == ".." and #parts > 0 then
      parts[#parts] = nil
    elseif part ~= "." then
      parts[#parts + 1] = part
    end
  end
  return table.concat(parts, "/")
end

-- Objects

---A path in the project from the map's folder, as Tiled writes a file's: maps/level.lua and ../nodes/coin.lua give nodes/coin.lua.
function tile.fromMap(path, file)
  local parts = {}
  for part in ((path:match("^(.*/)") or "") .. file):gmatch("[^/]+") do
    if part == ".." and #parts > 0 and parts[#parts] ~= ".." then
      parts[#parts] = nil
    elseif part ~= "." then
      parts[#parts + 1] = part
    end
  end
  return table.concat(parts, "/")
end

---An object of a map by its id, and its layer.
---@return table? object, table? layer
function tile.objectById(data, id)
  for _, layer in ipairs(data and data.layers or {}) do
    for _, o in ipairs(layer.type == "objectgroup" and layer.objects or {}) do
      if o.id == id then
        return o, layer
      end
    end
  end
end

---The node file that an object names, as a path in the project, which sti.objects makes an instance of, or nil (DESIGN 11.7).
function tile.nodeOf(path, object)
  local node = type(object.properties) == "table" and object.properties.node
  return type(node) == "string" and node ~= "" and tile.fromMap(path, node) or nil
end

---The chosen objects of a map, by their ids, those that are there.
---@return integer[]
function tile.chosen(path)
  local data, out = tile.data(path), {}
  for _, id in ipairs(state.chosen[path] or {}) do
    if tile.objectById(data, id) then
      out[#out + 1] = id
    end
  end
  return out
end

---Chooses objects of a map, and shows them in the inspector.
---@param ids integer[]
function tile.choose(path, ids)
  state.chosen[path] = ids
  state.inspected = #ids > 0 and { kind = "objects", ids = ids } or { kind = "layer" }
  changed()
end

-- Whether a layer takes objects: an object layer that is not locked.
local function takesObjects(path, layer)
  return layer and layer.type == "objectgroup" and not tile.isMarked("locked", path, layer.id)
end

---Adds an object to the chosen layer, as Tiled writes one, naming a node file of the project from the map's folder: a point, or a
---rectangle with a size, at a place in the map's pixels (DESIGN 13.10). It is chosen.
---@return integer? id
function tile.addObject(path, node, x, y, width, height)
  local layer = tile.layer(path)
  local data = tile.data(path)
  if not takesObjects(path, layer) or not data then
    return nil
  end
  local layerId = assert(layer).id
  local id = data.nextobjectid or 1
  for _, l in ipairs(data.layers or {}) do
    for _, o in ipairs(l.type == "objectgroup" and l.objects or {}) do
      id = math.max(id, o.id + 1)
    end
  end
  local rect = width and height and width > 0 and height > 0
  local object = {
    id = id, name = "", type = "", shape = rect and "rectangle" or "point", x = x, y = y, width = rect and width or 0,
    height = rect and height or 0, rotation = 0, visible = true, properties = { node = tile.relative(path, node) },
  }
  tile.edit(path, "Place object", nil, function(d)
    local l = tile.layerById(d, layerId)
    if l then
      l.objects = l.objects or {}
      l.objects[#l.objects + 1] = object
      d.nextobjectid = id + 1
    end
  end)
  tile.choose(path, { id })
  return id
end

---Moves objects by a distance, in the map's pixels. A merge key joins the steps of one drag into one record.
function tile.moveObjects(path, ids, dx, dy, merge)
  tile.edit(path, "Move objects", merge, function(d)
    for _, id in ipairs(ids) do
      local o, l = tile.objectById(d, id)
      if o and not tile.isMarked("locked", path, assert(l).id) then
        o.x, o.y = o.x + dx, o.y + dy
      end
    end
  end)
end

---Puts objects at places: each { id, x, y }, in the map's pixels, as a drag that snaps puts them.
function tile.placeObjects(path, places, merge)
  tile.edit(path, "Move objects", merge, function(d)
    for _, p in ipairs(places) do
      local o, l = tile.objectById(d, p[1])
      if o and not tile.isMarked("locked", path, assert(l).id) then
        o.x, o.y = p[2], p[3]
      end
    end
  end)
end

---Takes objects from the map.
function tile.removeObjects(path, ids)
  local gone = {}
  for _, id in ipairs(ids) do
    gone[id] = true
  end
  tile.edit(path, #ids == 1 and "Delete object" or "Delete objects", nil, function(d)
    for _, l in ipairs(d.layers or {}) do
      if l.type == "objectgroup" and not tile.isMarked("locked", path, l.id) then
        for i = #(l.objects or {}), 1, -1 do
          if gone[l.objects[i].id] then
            table.remove(l.objects, i)
          end
        end
      end
    end
  end)
  tile.choose(path, {})
end

---Sets a field of objects, by the inspector: fn gets each object's table.
function tile.setObjects(path, ids, fn, label, merge)
  tile.edit(path, label, merge, function(d)
    for _, id in ipairs(ids) do
      local o = tile.objectById(d, id)
      if o then
        fn(o)
      end
    end
  end)
end

-- A colour as Tiled writes it, #aarrggbb or #rrggbb, as a node file holds one, or nil.
local function color(text)
  local hex = type(text) == "string" and text:match("^#(%x+)$")
  if not hex or (#hex ~= 6 and #hex ~= 8) then
    return nil
  end
  local a = #hex == 8 and tonumber(hex:sub(1, 2), 16) / 255 or 1
  hex = hex:sub(-6)
  return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, a }
end
tile.color = color

-- Lays an object's property over an instance's changes of components, as sti.objects sets it (DESIGN 11.7): its name's parts,
-- split at the dots, are the tables of the node file's components, so coin.worth is components.coin.worth, and a class of Tiled's
-- names its members' so. A colour of Tiled's is a node file's colour where the value is one.
local function lay(components, name, value, base)
  if type(value) == "table" then
    for k, v in pairs(value) do
      lay(components, name .. "." .. k, v, base)
    end
    return
  end
  local parts = {}
  for part in name:gmatch("[^.]+") do
    parts[#parts + 1] = part
  end
  local t, b = components, base
  for i = 1, #parts - 1 do
    t[parts[i]] = type(t[parts[i]]) == "table" and t[parts[i]] or {}
    t = t[parts[i]]
    b = type(b) == "table" and b[parts[i]] or nil
  end
  local now = type(b) == "table" and b[parts[#parts]] or nil
  t[parts[#parts]] = type(now) == "table" and #now == 4 and color(value) or value
end

---The node file that a map view draws, which the editor makes of the map and sends the preview (DESIGN 13.10): its first node draws
---the layers that the view shows with sti.map, and each object that names a node file, on an object layer that it shows, is an
---instance of that file under it, with its place, turn, name, size and properties, as sti.objects makes it in the game. Its children's
---ids are the objects', o and the number, so the view's bounds name them.
---@param path string
---@param shown fun(layer: table): boolean
---@return string
function tile.viewNode(path, shown)
  local data = assert(tile.data(path))
  local names, children = {}, {}
  for _, layer in ipairs(data.layers or {}) do
    if shown(layer) and layer.type ~= "group" and layer.type ~= "objectgroup" then
      names[#names + 1] = layer.name
    end
    if shown(layer) and layer.type == "objectgroup" then
      for _, o in ipairs(layer.objects or {}) do
        local base = tile.nodeOf(path, o)
        local file = base and project.file(base)
        if base and file and file.kind == "node" and type(file.data) == "table" and type(file.data.id) == "string" then
          local rootId = file.data.id
          local first = project.tree(base).index[rootId]
          local components = {}
          local values = {}
          for typeName, c in pairs(first and first.components or {}) do
            local t = values
            for part in typeName:gmatch("[^.]+") do
              t[part] = t[part] or {}
              t = t[part]
            end
            for k, v in pairs(c.values or {}) do
              t[k] = v
            end
          end
          local shape = first and first.components["onlr.shape"]
          if o.shape == "rectangle" and not o.gid and shape and (shape.values.kind or "rectangle") == "rectangle" then
            components.onlr = { shape = { width = o.width, height = o.height } }
          end
          for name, value in pairs(o.properties or {}) do
            if name ~= "node" then
              lay(components, name, value, values)
            end
          end
          local change = {
            posX = o.x + (data.offsetx or 0) + (layer.offsetx or 0), posY = o.y + (data.offsety or 0) + (layer.offsety or 0),
            rot = math.rad(o.rotation or 0), components = next(components) and components or nil,
          }
          if o.name and o.name ~= "" then
            change.name = o.name
          end
          children[#children + 1] = { id = "o" .. o.id, instance = { base = base, changes = { [rootId] = change } } }
        end
      end
    end
  end
  local map = { map = path, layers = names }
  if #names == 0 then
    -- an empty list is every layer, so a view that shows no layer of tiles turns the map off
    map.enabled = false
  end
  return format.write({
    format = format.FORMAT, id = "m4pv1w", name = "Map", components = { sti = { map = map } }, children = children,
  }, "node")
end

-- New maps

---Makes a map in maps/, with one empty tile layer, and the sti package when the project lacks it (DESIGN 13.10).
---@return boolean ok, string? message
function tile.newMap(path, width, height, tilewidth, tileheight)
  path = path:gsub("%.lua$", "") .. ".lua"
  if not (path:match("^maps/") or path:match("^packages/[%w_]+/maps/")) then
    path = "maps/" .. path:match("[^/]*$")
  end
  if fs.info(project.folder() .. path) then
    return false, path .. " is there already."
  end
  local ok, message = project.addPackage("sti")
  if not ok then
    return false, message
  end
  local data = tile.blank(width, height, tilewidth, tileheight)
  fs.makeFolder(project.folder() .. path:match("^(.*)/[^/]*$"))
  format.writeFile(project.folder() .. path, format.write(data, "map"))
  project.added(path)
  return true, path
end

---The table of a new map, as Tiled makes one: orthogonal, drawn right then down, with one empty tile layer.
function tile.blank(width, height, tilewidth, tileheight)
  local data = {}
  for i = 1, width * height do
    data[i] = 0
  end
  return {
    version = "1.10", luaversion = "5.1", tiledversion = "1.10.2", class = "", orientation = "orthogonal", renderorder = "right-down",
    width = width, height = height, tilewidth = tilewidth, tileheight = tileheight, nextlayerid = 2, nextobjectid = 1, properties = {},
    tilesets = {},
    layers = {
      {
        type = "tilelayer", x = 0, y = 0, width = width, height = height, id = 1, name = "Tile Layer 1", class = "", visible = true,
        opacity = 1, offsetx = 0, offsety = 0, parallaxx = 1, parallaxy = 1, properties = {}, encoding = "lua", data = data,
      },
    },
  }
end

-- What changes the panels: a map that went, or a project that closed, leaves the workspace.
for _, name in ipairs({ "onlr.closed", "onlr.opened" }) do
  ecs.event.subscribe(name, function()
    state.map, state.layers, state.tilesets, state.stamp, state.chosen, state.node = nil, {}, {}, nil, {}, nil
    state.inspected = { kind = "map" }
    changed()
  end)
end
ecs.event.subscribe("onlr.changed", function()
  changed()
end)
ecs.event.subscribe("onlr.renamed", function(_, value)
  if state.map and (state.map == value.from or state.map:sub(1, #value.from + 1) == value.from .. "/") then
    state.map = value.to .. state.map:sub(#value.from + 1)
    changed()
  end
end)

return tile
