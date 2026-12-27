-- A tileset, as a tileset property gives it (DESIGN 6.2, 11.7): a data file of tilesets/ read, its image loaded and cut into a LÖVE
-- quad for each tile, and each tile's properties and animation. onlr.grid draws its cells with it, and the packages read a tile's
-- properties through it, such as collidable and cost, which bump, physics and astar read (11.3, 11.4, 11.18).
-- Tiles are numbered from 1, from the image's top left, along its rows; 0 is no tile.
local tileset = {}

---A tileset's file, in tilesets/ (DESIGN 11.7).
---@class onlr.TilesetFile
---@field format integer
---@field image string the image, a path of the project
---@field tileWidth number a tile's width in the image's pixels, which is a grid's cell's
---@field tileHeight number
---@field margin number? the pixels around the tiles, at the image's edges
---@field spacing number? the pixels between two tiles
---@field tiles onlr.TilesetTile[]? the tiles that have properties or an animation

---A collision shape on a tile of a tileset, in tile-local pixels (DESIGN 11.7).
---@class onlr.TileShape
---@field kind "rectangle"|"circle"|"polygon"|"line"
---@field x number? top-left x for rectangle, or centre x for circle
---@field y number? top-left y for rectangle, or centre y for circle
---@field width number? rectangle width in pixels
---@field height number? rectangle height in pixels
---@field radius number? circle radius in pixels
---@field points {x: number, y: number}[]? polygon or line vertices in tile pixels
---@field loop boolean? closes a line shape into a loop

---A tile of a tileset's file.
---@class onlr.TilesetTile
---@field tile integer its number, from 1
---@field properties table<string, any>? the game's own values by their names, such as collidable = true and cost = 4
---@field animation {tile: integer, duration: number}[]? the frames that it shows in turn, each a tile and its seconds
---@field shapes onlr.TileShape[]? collision shapes in tile pixels (replaces the full-tile box)

---A tile of a loaded tileset, with its animation's length in seconds.
---@class onlr.LoadedTile : onlr.TilesetTile
---@field length number?

---A tileset, loaded.
---@class onlr.Tileset
---@field path string its file
---@field image love.Image
---@field tileWidth number
---@field tileHeight number
---@field margin number
---@field spacing number
---@field columns integer the tiles in a row of the image
---@field count integer the tiles that the image holds
---@field quads love.Quad[] each tile's, by its number
---@field tiles table<integer, onlr.LoadedTile> the tiles that have properties or an animation, by their numbers
local Tileset = {}
Tileset.__index = Tileset

-- What a tile without properties has, shared, which no one changes.
local NONE = setmetatable({}, { __newindex = function()
  error("a tile without properties has none to set: give them in its tileset's file", 2)
end })

---A tile's properties, as its tileset's file gives them, or an empty table that no one changes: tileset:getProperties(n).collidable.
---@param tile integer from 1
---@return table<string, any>
function Tileset:getProperties(tile)
  local t = self.tiles[tile]
  return t and t.properties or NONE
end

---A tile's custom collision shapes in tile pixels, or nil when it has none.
---@param tile integer from 1
---@return onlr.TileShape[]?
function Tileset:getShapes(tile)
  local t = self.tiles[tile]
  return t and t.shapes or nil
end

---Whether a tile collides (has custom collision shapes or properties.collidable == true).
---@param tile integer from 1
---@return boolean
function Tileset:isCollidable(tile)
  local t = self.tiles[tile]
  if not t then
    return false
  end
  return (t.shapes ~= nil and #t.shapes > 0) or (t.properties ~= nil and t.properties.collidable == true)
end

---The tile that a tile shows at a time, in seconds from the start of its animation: itself when it has none.
---@param tile integer from 1
---@param time number
---@return integer
function Tileset:frameAt(tile, time)
  local t = self.tiles[tile]
  local frames = t and t.animation
  if not frames or #frames == 0 then
    return tile
  end
  local at = time % (t.length or 1)
  for _, frame in ipairs(frames) do
    if at < frame.duration then
      return frame.tile
    end
    at = at - frame.duration
  end
  return frames[#frames].tile
end

---Whether a tile has an animation.
---@param tile integer
---@return boolean
function Tileset:isAnimated(tile)
  local t = self.tiles[tile]
  return t ~= nil and t.animation ~= nil and #t.animation > 0
end

local function fail(path, message)
  error(("%s: %s"):format(path, message), 0)
end

local function isFinite(v)
  return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- Checks one tile collision shape and returns a clean copy (DESIGN 11.7).
local function readShape(path, n, index, raw)
  if type(raw) ~= "table" then
    fail(path, ("shape %d of tile %d must be a table"):format(index, n))
  end
  local kind = raw.kind
  if kind == "rectangle" then
    if not isFinite(raw.x) or not isFinite(raw.y) or not isFinite(raw.width) or not isFinite(raw.height)
      or raw.width <= 0 or raw.height <= 0 then
      fail(path, ("shape %d of tile %d (rectangle) needs finite x, y and width, height > 0"):format(index, n))
    end
    return { kind = "rectangle", x = raw.x, y = raw.y, width = raw.width, height = raw.height }
  elseif kind == "circle" then
    if not isFinite(raw.x) or not isFinite(raw.y) or not isFinite(raw.radius) or raw.radius <= 0 then
      fail(path, ("shape %d of tile %d (circle) needs finite x, y and radius > 0"):format(index, n))
    end
    return { kind = "circle", x = raw.x, y = raw.y, radius = raw.radius }
  elseif kind == "polygon" or kind == "line" then
    local minPoints = kind == "polygon" and 3 or 2
    if type(raw.points) ~= "table" or #raw.points < minPoints then
      fail(path, ("shape %d of tile %d (%s) needs at least %d points"):format(index, n, kind, minPoints))
    end
    local pts = {}
    for k, p in ipairs(raw.points) do
      if type(p) ~= "table" or not isFinite(p.x) or not isFinite(p.y) then
        fail(path, ("point %d of shape %d of tile %d needs finite x and y"):format(k, index, n))
      end
      pts[k] = { x = p.x, y = p.y }
    end
    local out = { kind = kind, points = pts }
    if kind == "line" and raw.loop ~= nil then
      if type(raw.loop) ~= "boolean" then
        fail(path, ("shape %d of tile %d (line) loop must be true or false"):format(index, n))
      end
      out.loop = raw.loop
    end
    return out
  end
  fail(path, ("shape %d of tile %d has unknown kind %q (expected rectangle, circle, polygon or line)"):format(
    index, n, tostring(kind)))
end

---Makes a tileset of a tileset file's table, with its image loaded.
---@param t onlr.TilesetFile
---@param path string the file's, for the messages
---@param image love.Image the image that t names, loaded
---@return onlr.Tileset
function tileset.new(t, path, image)
  local w, h = tonumber(t.tileWidth) or 0, tonumber(t.tileHeight) or 0
  if w <= 0 or h <= 0 then
    fail(path, "tileWidth and tileHeight are numbers more than 0")
  end
  local margin, spacing = tonumber(t.margin or 0) or -1, tonumber(t.spacing or 0) or -1
  if margin < 0 or spacing < 0 then
    fail(path, "margin and spacing are numbers, 0 or more")
  end
  local iw, ih = image:getDimensions()
  local columns = math.floor((iw - 2 * margin + spacing) / (w + spacing))
  local rows = math.floor((ih - 2 * margin + spacing) / (h + spacing))
  if columns < 1 or rows < 1 then
    fail(path, ("its image, of %d by %d pixels, holds no tile of %g by %g"):format(iw, ih, w, h))
  end
  local self = setmetatable({
    path = path, image = image, tileWidth = w, tileHeight = h, margin = margin, spacing = spacing,
    columns = columns, count = columns * rows, quads = {}, tiles = {},
  }, Tileset)
  for n = 1, self.count do
    local c, r = (n - 1) % columns, math.floor((n - 1) / columns)
    self.quads[n] = love.graphics.newQuad(margin + c * (w + spacing), margin + r * (h + spacing), w, h, iw, ih)
  end
  for i, tile in ipairs(t.tiles or {}) do
    local n = tile.tile
    if type(n) ~= "number" or n < 1 or n % 1 ~= 0 then
      fail(path, ("the tile %d of tiles names %s, and a tile is a whole number of 1 or more"):format(i, tostring(n)))
    end
    -- a tileset resized to larger tiles may leave old higher-numbered entries in tiles, which are skipped cleanly (DESIGN 11.7)
    if n <= self.count then
      if tile.properties ~= nil and type(tile.properties) ~= "table" then
        fail(path, ("the tile %d's properties are a table"):format(n))
      end
      local entry = { tile = n, properties = tile.properties }
      if tile.animation ~= nil then
        local frames, length = {}, 0
        for j, frame in ipairs(tile.animation) do
          local f, d = frame.tile, frame.duration
          if type(f) ~= "number" or f < 1 or f % 1 ~= 0 or type(d) ~= "number" or d <= 0 then
            fail(path, ("the frame %d of the tile %d's animation is { tile = 1 or more, duration = seconds more than 0 }"):format(j, n))
          end
          if f <= self.count then
            frames[#frames + 1] = frame
            length = length + d
          end
        end
        if #frames > 0 then
          entry.animation, entry.length = frames, length
        end
      end
      if tile.shapes ~= nil then
        if type(tile.shapes) ~= "table" then
          fail(path, ("the tile %d's shapes must be a list"):format(n))
        end
        local shapes = {}
        for j, raw in ipairs(tile.shapes) do
          shapes[j] = readShape(path, n, j, raw)
        end
        if #shapes > 0 then
          entry.shapes = shapes
        end
      end
      self.tiles[n] = entry
    end
  end
  return self
end

---Whether a value is a loaded tileset.
---@param value any
---@return boolean
function tileset.isTileset(value)
  return getmetatable(value) == Tileset
end

return tileset
