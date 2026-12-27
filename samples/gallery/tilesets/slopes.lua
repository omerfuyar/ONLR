-- Sloped and half-tile collision shapes for the Tile map gallery room (DESIGN 11.7).
---@type onlr.TilesetFile
return {
  format = 1,
  image = "images/slopes.png",
  tileWidth = 16,
  tileHeight = 16,
  tiles = {
    {
      tile = 1,
      shapes = {
        { kind = "polygon", points = { { x = 0, y = 0 }, { x = 16, y = 8 }, { x = 16, y = 16 }, { x = 0, y = 16 } } },
      },
    },
    {
      tile = 2,
      shapes = {
        { kind = "rectangle", x = 0, y = 8, width = 16, height = 8 },
      },
    },
  },
}
