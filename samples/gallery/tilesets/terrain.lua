-- The Paths room's tileset: ground, a wall, which is collidable, a swamp that costs 4 and a road that costs 0.5 (DESIGN 11.18).
---@type onlr.TilesetFile
return {
  format = 1,
  image = "images/terrain.png",
  tileWidth = 24,
  tileHeight = 24,
  tiles = {
    {
      tile = 2,
      properties = { collidable = true },
    },
    {
      tile = 3,
      properties = { cost = 4 },
    },
    {
      tile = 4,
      properties = { cost = 0.5 },
    },
  },
}
