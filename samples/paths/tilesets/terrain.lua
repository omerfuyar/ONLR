-- The paths sample's tileset: ground, a wall, which is collidable, a swamp that costs 3, a road that costs 0.5, and thorns that cost 7
-- (DESIGN 11.18).
---@type onlr.TilesetFile
return {
  format = 1,
  image = "images/terrain.png",
  tileWidth = 10,
  tileHeight = 10,
  tiles = {
    {
      tile = 2,
      properties = { collidable = true },
    },
    {
      tile = 3,
      properties = { cost = 3 },
    },
    {
      tile = 4,
      properties = { cost = 0.5 },
    },
    {
      tile = 5,
      properties = { cost = 7 },
    },
  },
}
