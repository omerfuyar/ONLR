-- The Tile map room's tileset: two tiles of 16 pixels, a red one that collides and a blue one that turns red and back every tenth of
-- a second (DESIGN 11.7).
---@type onlr.TilesetFile
return {
  format = 1,
  image = "images/tiles.png",
  tileWidth = 16,
  tileHeight = 16,
  tiles = {
    {
      tile = 1,
      properties = { collidable = true },
    },
    {
      tile = 2,
      animation = {
        { tile = 2, duration = 0.1 },
        { tile = 1, duration = 0.1 },
      },
      properties = { collidable = true },
    },
  },
}
