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

---A tile of a tileset's file.
---@class onlr.TilesetTile
---@field tile integer its number, from 1
---@field properties table<string, any>? the game's own values by their names, such as collidable = true and cost = 4
---@field animation {tile: integer, duration: number}[]? the frames that it shows in turn, each a tile and its seconds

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
