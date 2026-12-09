-- What the sti package's components share (DESIGN 11.7): the rectangles of a map that collide, as STI's own plugins for bump and
-- Box2D find them, by Tiled's property collidable: every tile of a layer that has it, every tile whose tileset gives it, the
-- collidable rectangles that a tile holds, and the rectangles of an object layer that has it, or that have it themselves. astar's
-- finder reads the same rule of a tile, so one wall blocks a body and a path (11.18).
local solid = {}

---@class sti.Solid
---@field x number the rectangle's corner, in the map's own pixels
---@field y number
---@field width number
---@field height number
---@field properties table what Tiled gives the tile, the layer or the object
---@field layer string the layer's name
---@field column integer? the tile's column, from 1, for a tile of a tile layer
---@field row integer? the tile's row, from 1

---Whether a tile of a tile layer collides whole: it, its tileset's tile or its layer has collidable.
---@param layer table STI's layer
---@param tile table STI's tile
---@return boolean
function solid.isCollidable(layer, tile)
  return layer.properties.collidable == true or (tile.properties ~= nil and tile.properties.collidable == true)
end

---The rectangles that a tile holds in Tiled's collision editor that have collidable.
---@param tile table STI's tile
---@return table[]
function solid.inside(tile)
  local out = {}
  for _, object in ipairs(tile.objectGroup and tile.objectGroup.objects or {}) do
    if object.properties.collidable == true then
      out[#out + 1] = object
    end
  end
  return out
end

---The rectangles of one tile of a tile layer that collide, in the map's own pixels, added to out: none when the place holds no tile.
---@param map sti.Map
---@param layer table STI's tile layer
---@param column integer from 1
---@param row integer from 1
---@param out sti.Solid[]? the list to add to
---@return sti.Solid[]
function solid.tile(map, layer, column, row, out)
  out = out or {}
  local tile = layer.data[row] and layer.data[row][column]
  if not tile then
    return out
  end
  local x, y = map:getLayerTilePosition(layer, tile, column, row)
  x, y = x + (map.offsetx or 0), y + (map.offsety or 0)
  for _, object in ipairs(solid.inside(tile)) do
    out[#out + 1] = { x = x + object.x, y = y + object.y, width = object.width, height = object.height, properties = object.properties,
      layer = layer.name, column = column, row = row }
  end
  if solid.isCollidable(layer, tile) then
    out[#out + 1] = { x = x, y = y, width = tile.width, height = tile.height, properties = tile.properties or layer.properties,
      layer = layer.name, column = column, row = row }
  end
  return out
end

---The rectangles of an object layer that collide, in the map's own pixels, added to out: every rectangle of a collidable layer,
---and each that is collidable itself.
---@param map sti.Map
---@param layer table STI's object layer
---@param out sti.Solid[]? the list to add to
---@return sti.Solid[]
function solid.objects(map, layer, out)
  out = out or {}
  local ox, oy = map.offsetx or 0, map.offsety or 0
  for _, object in ipairs(layer.objects) do
    if object.shape == "rectangle" and (layer.properties.collidable == true or object.properties.collidable == true) then
      local y = object.y + oy - (object.gid and object.height or 0)
      out[#out + 1] = { x = object.x + ox, y = y, width = object.width, height = object.height, properties = object.properties, layer = layer.name }
    end
  end
  return out
end

---The rectangles of a map that collide, in the map's own pixels, from its top left corner.
---@param map sti.Map
---@return sti.Solid[]
function solid.rectangles(map)
  local out = {}
  for _, layer in ipairs(map.layers) do
    if layer.type == "tilelayer" then
      for row, tiles in pairs(layer.data) do
        for column in pairs(tiles) do
          solid.tile(map, layer, column, row, out)
        end
      end
    elseif layer.type == "objectgroup" then
      solid.objects(map, layer, out)
    end
  end
  return out
end

---The map of an sti.map, loaded: the type that needs it loads after it (DESIGN 6.6).
---@param node onlr.Node
---@param who string the type that asks, for the message
---@return sti.Map
function solid.mapOf(node, who)
  local map = (node.components.sti.map --[[@as sti.map]]):get()
  if not map then
    error(("%s on %s: its sti.map names no map"):format(who, node.name), 0)
  end
  return map
end

return solid
