-- Painting tiles (DESIGN 13.10): the tile tools, which act in the node view on the chosen node's onlr.grid, the stamp that they put,
-- the palette's tileset and the tiles that its inspector shows, and the edits: of a grid's cells, which go through the project as any
-- value of a component does, and of a tileset, a file of the editor's as a node file is, so Undo, Save and the node views follow both
-- (DESIGN 11.7, 13.6). The panels are in tilepanels.lua and palette.lua, and the tools' pointer in nodeview.lua.

local ecs = require("ecs")
local draw = require("draw")
local gpu = require("gpu")
local ffi = require("ffi")
local project = require("project")

local tile = {}

-- The tools, in the order of the Tiles bar, and their keys (DESIGN 13.10): Brush puts the stamp, Erase takes tiles, Fill fills the
-- cells alike that touch, Rectangle fills a dragged rectangle with the stamp, and Pick takes the tiles under the pointer as the stamp.
-- B and I start painting; E, F and R are these tools only while one of them is chosen, and the Scene's Turn, Frame and Scale else.
tile.TOOLS = {
  { id = "brush", icon = "onlr.brush", label = "Brush", key = "B", tooltip = "Brush: puts the stamp on the chosen grid" },
  { id = "erase", icon = "onlr.erase", label = "Erase", key = "E", tooltip = "Erase: takes tiles" },
  { id = "fill", icon = "onlr.fill", label = "Fill", key = "F", tooltip = "Fill: fills the cells alike that touch" },
  { id = "rectangle", icon = "rect", label = "Rectangle", key = "R", tooltip = "Rectangle: fills a dragged rectangle with the stamp" },
  { id = "pick", icon = "onlr.pick", label = "Pick", key = "I", tooltip = "Pick: takes the tiles under the pointer as the stamp; a right click picks with every tool" },
}
local IS_TOOL = {}
for _, t in ipairs(tile.TOOLS) do
  IS_TOOL[t.id] = true
end

---@class onlr.editor.Stamp the tiles that the tools put: a rectangle of cells' texts, row after row, "0" for none (DESIGN 11.7)
---@field width integer
---@field height integer
---@field cells string[]
---@field tileset string? the tileset whose tiles they are

local state = {
  stamp = nil, ---@type onlr.editor.Stamp?
  tileset = nil, ---@type string? the palette's tileset, which it shows and its inspector edits
  chosen = {}, ---@type integer[] the tiles of the palette's tileset that its inspector shows, by their numbers from 1
  stroke = 0, ---@type integer which stroke of a tool an edit is of, so a stroke is one change
}

ecs.event.declare("tile", "The tile tools' state changed: the stamp, the palette's tileset or its chosen tiles (DESIGN 13.10)")

local function changed()
  ecs.event.emit("onlr.tile")
end

---Whether a tool is a tile tool.
---@param id string?
function tile.isTool(id)
  return IS_TOOL[id or ""] == true
end

---The tile tool that is chosen, or nil while another of the node view's tools is.
---@return string?
function tile.tool()
  local t = project.tool()
  return IS_TOOL[t] and t or nil
end

---Chooses a tile tool, or leaves painting with nil, which gives the move tool.
---@param id string?
function tile.setTool(id)
  project.setTool(id or "move")
  changed()
end

-- Images

-- Images as the panels draw them, by their path in the project: made once, and again when the file changes on disk.
local textures = {} ---@type table<string, { texture: gpu.texture?, width: integer, height: integer, error: string? }>

---A texture of an image of the project, its colours multiplied by its alpha, as gpu takes them.
---@param path string
function tile.texture(path)
  local kept = textures[path]
  if kept then
    return kept
  end
  local loaded, why = require("image").load(project.folder() .. path, 1)
  if not loaded then
    kept = { width = 0, height = 0, error = why or "it cannot be read" }
  else
    local w, h = draw.imageSize(loaded)
    local pixels = draw.imagePixels(loaded)
    local n = w * h
    local out = ffi.new("uint32_t[?]", n)
    ffi.copy(out, pixels, n * 4)
    for i = 0, n - 1 do
      local p = out[i]
      local a = bit.rshift(p, 24)
      if a < 255 then
        local r = bit.band(bit.rshift(p, 16), 255) * a / 255
        local g = bit.band(bit.rshift(p, 8), 255) * a / 255
        local b = bit.band(p, 255) * a / 255
        out[i] = bit.bor(bit.lshift(a, 24), bit.lshift(math.floor(r + 0.5), 16), bit.lshift(math.floor(g + 0.5), 8), math.floor(b + 0.5))
      end
    end
    draw.freeImage(loaded)
    local texture, failure = gpu.texture(w, h, out)
    -- the palette draws the tiles at whole steps of their pixels, each a sharp square, as LÖVE's "nearest" filter (DESIGN 13.10)
    if texture then
      gpu.setTextureFilter(texture, "nearest")
    end
    kept = { texture = texture, width = w, height = h, error = (not texture) and failure or nil }
  end
  textures[path] = kept
  return kept
end

ecs.event.subscribe("onlr.disk", function(_, value)
  local kept = value and textures[value.path]
  if kept then
    if kept.texture then
      kept.texture:free()
    end
    textures[value.path] = nil
  end
end)

-- Tilesets

---@class onlr.editor.Tileset a tileset as the editor holds it, saved or not, with its image
---@field path string
---@field data table the file's table
---@field image string
---@field tileWidth integer
---@field tileHeight integer
---@field margin integer
---@field spacing integer
---@field columns integer
---@field count integer
---@field texture table the image's texture, from tile.texture

---A tileset of the project, as the editor holds it, with its image's texture and how many tiles it cuts, or nil and why not.
---@param path string?
---@return onlr.editor.Tileset?
---@return string? why
function tile.tileset(path)
  if not path or path == "" then
    return nil, "No tileset."
  end
  local file = project.file(path)
  local data = file and file.data
  if not data then
    return nil, file and file.error or (path .. " is not a tileset of the project.")
  end
  local tw, th = tonumber(data.tileWidth) or 0, tonumber(data.tileHeight) or 0
  if type(data.image) ~= "string" or data.image == "" then
    return nil, ("%s names no image: the inspector's Image names one."):format(path)
  elseif tw < 1 or th < 1 then
    return nil, ("%s: its tiles' size is not 1 or more."):format(path)
  end
  local t = tile.texture(data.image)
  if not t.texture then
    return nil, ("%s: %s"):format(data.image, tostring(t.error))
  end
  local margin, spacing = tonumber(data.margin) or 0, tonumber(data.spacing) or 0
  local columns = math.max(0, math.floor((t.width - 2 * margin + spacing) / (tw + spacing)))
  local rows = math.max(0, math.floor((t.height - 2 * margin + spacing) / (th + spacing)))
  return {
    path = path, data = data, image = data.image, tileWidth = tw, tileHeight = th, margin = margin, spacing = spacing,
    columns = columns, count = columns * rows, texture = t,
  }
end

---A tile's rectangle in its tileset's image, in pixels, by its number from 1.
function tile.tileRect(ts, n)
  local columns = math.max(1, ts.columns)
  local c, r = (n - 1) % columns, math.floor((n - 1) / columns)
  return ts.margin + c * (ts.tileWidth + ts.spacing), ts.margin + r * (ts.tileHeight + ts.spacing), ts.tileWidth, ts.tileHeight
end

---A tile's entry in a tileset's table, or nil.
function tile.entry(data, n)
  for _, entry in ipairs(type(data.tiles) == "table" and data.tiles or {}) do
    if entry.tile == n then
      return entry
    end
  end
end

---Changes a tileset as one change of the history (DESIGN 13.6); the changes of one merge are one, as a number field's drag.
---@param path string
---@param label string
---@param fn fun(data: table)
---@param merge string?
function tile.editTileset(path, label, fn, merge)
  return project.edit(label, function(touch)
    local data = touch(path)
    if data then
      fn(data)
    end
  end, merge and (path .. "\0" .. merge) or nil)
end

---Gives the chosen tiles' entries a property, or takes it with nil, as one change: an entry with nothing left goes.
---@param path string
---@param ids integer[]
---@param name string
---@param value any
function tile.setTileProperty(path, ids, name, value)
  return tile.editTileset(path, value == nil and ("Remove " .. name) or ("Change " .. name), function(data)
    data.tiles = type(data.tiles) == "table" and data.tiles or {}
    for _, n in ipairs(ids) do
      local entry = tile.entry(data, n)
      if not entry and value ~= nil then
        entry = { tile = n }
        data.tiles[#data.tiles + 1] = entry
      end
      if entry then
        entry.properties = type(entry.properties) == "table" and entry.properties or {}
        entry.properties[name] = value
        if next(entry.properties) == nil then
          entry.properties = nil
        end
      end
    end
    for i = #data.tiles, 1, -1 do
      local e = data.tiles[i]
      if not e.properties and not e.animation then
        table.remove(data.tiles, i)
      end
    end
    table.sort(data.tiles, function(a, b)
      return (a.tile or 0) < (b.tile or 0)
    end)
  end)
end

-- Grids

---@class onlr.editor.Grid a node's onlr.grid, as its node file holds it, and where
---@field file string
---@field path string the node's path in the file
---@field node table the node of the file's tree
---@field tileset string
---@field columns integer
---@field rows integer
---@field cells string[]

---The grid of a node of a node file, its values with their defaults (DESIGN 10), or nil when the node has none.
---@param file string
---@param path string
---@return onlr.editor.Grid?
function tile.gridOf(file, path)
  local t = project.tree(file)
  local node = t and t.index and t.index[path]
  local c = node and node.components["onlr.grid"]
  if not c then
    return nil
  end
  local v = c.values
  return {
    file = file, path = path, node = node, tileset = type(v.tileset) == "string" and v.tileset or "",
    columns = math.max(1, math.floor(tonumber(v.columns) or 20)), rows = math.max(1, math.floor(tonumber(v.rows) or 15)),
    cells = type(v.cells) == "table" and v.cells or {},
  }
end

---The grid that the tools paint: that of the one chosen node, or nil.
---@return onlr.editor.Grid?
function tile.chosenGrid()
  local chosen = project.chosen()
  if chosen.file and #chosen.paths == 1 then
    return tile.gridOf(chosen.file, chosen.paths[1])
  end
end

---The palette's tileset: the one that it chose, else the chosen grid's.
---@return string?
function tile.paletteTileset()
  if state.tileset then
    return state.tileset
  end
  local grid = tile.chosenGrid()
  return grid and grid.tileset ~= "" and grid.tileset or nil
end

---@param path string?
function tile.setPaletteTileset(path)
  state.tileset = path
  state.chosen = {}
  changed()
end

---The tiles that the tileset's inspector shows, by their numbers from 1.
---@return integer[]
function tile.chosenTiles()
  return state.chosen
end

---@param ids integer[]
function tile.chooseTiles(ids)
  state.chosen = ids
  changed()
end

---A cell's text, "0" when it is empty, by its column and row from 1; nil outside the grid.
function tile.cellAt(grid, column, row)
  if column < 1 or row < 1 or column > grid.columns or row > grid.rows then
    return nil
  end
  local line = grid.cells[row]
  if type(line) ~= "string" then
    return "0"
  end
  local i = 0
  for word in line:gmatch("%S+") do
    i = i + 1
    if i == column then
      return word
    end
  end
  return "0"
end

---A cell's tile number and flips, from its text.
function tile.split(word)
  local n, flips = tostring(word):match("^(%d+)([hvd]*)$")
  return tonumber(n) or 0, flips or ""
end

---Puts cells' texts into a grid's rows, as one change of the stroke: each { column, row, text }, the cells outside the grid left out.
---A row is written whole, its cells from the left, as the grid's set writes it (DESIGN 11.7).
---@param grid onlr.editor.Grid
---@param cells table[]
---@param label string?
---@return boolean changed
function tile.paint(grid, cells, label)
  local rows, touched = {}, false
  for _, cell in ipairs(cells) do
    local c, r, word = cell[1], cell[2], cell[3]
    local old = tile.cellAt(grid, c, r)
    if old and old ~= word then
      if not rows[r] then
        rows[r] = {}
        for i = 1, grid.columns do
          rows[r][i] = tile.cellAt(grid, i, r)
        end
      end
      rows[r][c] = word
      touched = true
    end
  end
  if not touched then
    return false
  end
  local out, last = {}, 0
  for r = 1, grid.rows do
    out[r] = rows[r] and table.concat(rows[r], " ") or (type(grid.cells[r]) == "string" and grid.cells[r] or "")
    if out[r] ~= "" then
      last = r
    end
  end
  -- the empty rows at the end are left out, as the grid reads a missing row as empty
  for r = #out, last + 1, -1 do
    out[r] = nil
  end
  project.setValues(grid.file, { grid.path }, "onlr.grid", { cells = out }, label or "Paint tiles", "tile:" .. state.stroke)
  return true
end

---Starts a stroke of a tool: its edits merge into one change, until the next stroke.
function tile.newStroke()
  state.stroke = state.stroke + 1
end

-- The stamp

function tile.stamp()
  return state.stamp
end

---@param stamp onlr.editor.Stamp?
function tile.setStamp(stamp)
  state.stamp = stamp
  -- the tiles that the inspector shows are the stamp's, when it is of the palette's tileset, so the palette, the inspector and the tools
  -- show one choice (DESIGN 13.10)
  if stamp and stamp.tileset == tile.paletteTileset() then
    local ids, seen = {}, {}
    for _, word in ipairs(stamp.cells) do
      local n = tile.split(word)
      if n > 0 and not seen[n] then
        ids[#ids + 1], seen[n] = n, true
      end
    end
    state.chosen = ids
  end
  -- choosing tiles gives the Brush, after Pick and Erase too, as Tiled does; Fill and Rectangle stay, and put them
  local t = tile.tool()
  if not t or t == "pick" or t == "erase" then
    project.setTool("brush")
  end
  changed()
end

-- A cell's flips as Tiled's three bits, h 4, v 2 and d 1, and back.
local function bits(flips)
  return (flips:find("h") and 4 or 0) + (flips:find("v") and 2 or 0) + (flips:find("d") and 1 or 0)
end
local function letters(b)
  return (b >= 4 and "h" or "") .. (b % 4 >= 2 and "v" or "") .. (b % 2 == 1 and "d" or "")
end
-- A quarter turn clockwise of a tile's flips, as Tiled's rotateRight: the diagonal first, then across and down
local TURN = { [0] = 5, 4, 1, 0, 7, 6, 3, 2 }

---Flips the stamp across ("x") or down ("y"), or turns it a quarter clockwise ("turn"), its tiles with it, as Tiled's X, Y and Z.
---@param how "x"|"y"|"turn"
function tile.transformStamp(how)
  local s = state.stamp
  if not s then
    return
  end
  local out = {}
  local w, h = s.width, s.height
  local nw, nh = how == "turn" and h or w, how == "turn" and w or h
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      local n, flips = tile.split(s.cells[y * w + x + 1] or "0")
      local b = bits(flips)
      local tx, ty
      if how == "x" then
        tx, ty, b = w - 1 - x, y, bit.bxor(b, 4)
      elseif how == "y" then
        tx, ty, b = x, h - 1 - y, bit.bxor(b, 2)
      else
        tx, ty, b = h - 1 - y, x, TURN[b]
      end
      out[ty * nw + tx + 1] = n > 0 and (n .. letters(b)) or "0"
    end
  end
  state.stamp = { width = nw, height = nh, cells = out, tileset = s.tileset }
  changed()
end

---The cells that the stamp covers with its top left at a cell, repeated to fill a rectangle of columns and rows when given.
function tile.stampCells(stamp, column, row, columns, rows)
  local cells = {}
  columns, rows = columns or stamp.width, rows or stamp.height
  for dy = 0, rows - 1 do
    for dx = 0, columns - 1 do
      cells[#cells + 1] = { column + dx, row + dy, stamp.cells[(dy % stamp.height) * stamp.width + dx % stamp.width + 1] or "0" }
    end
  end
  return cells
end

---The cells of a fill from a cell: every cell that touches it, across edges, through cells of the same text, each given the stamp's
---tile at its place, so a stamp of many tiles fills with its pattern; without a stamp, "0".
function tile.fillCells(grid, column, row, stamp)
  local start = tile.cellAt(grid, column, row)
  if not start then
    return {}
  end
  local seen, cells, todo = {}, {}, { { column, row } }
  while #todo > 0 do
    local at = table.remove(todo)
    local c, r = at[1], at[2]
    local key = (r - 1) * grid.columns + c
    if not seen[key] and tile.cellAt(grid, c, r) == start then
      seen[key] = true
      local word = "0"
      if stamp then
        word = stamp.cells[((r - row) % stamp.height) * stamp.width + (c - column) % stamp.width + 1] or "0"
      end
      cells[#cells + 1] = { c, r, word }
      todo[#todo + 1] = { c + 1, r }
      todo[#todo + 1] = { c - 1, r }
      todo[#todo + 1] = { c, r + 1 }
      todo[#todo + 1] = { c, r - 1 }
    end
  end
  return cells
end

---The stamp of a rectangle of a grid's cells, as Pick takes it.
function tile.pickStamp(grid, column, row, columns, rows)
  local cells = {}
  for dy = 0, rows - 1 do
    for dx = 0, columns - 1 do
      cells[#cells + 1] = tile.cellAt(grid, column + dx, row + dy) or "0"
    end
  end
  return { width = columns, height = rows, cells = cells, tileset = grid.tileset }
end

return tile
