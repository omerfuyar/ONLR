-- The paths sample: a Tiled map of 8 by 6 tiles of 10 pixels, with a wall, a swamp that costs more to cross, and a walker; and an
-- open map of 12 by 12, whose tiles the test sets at random.
---@type onlr.NodeFile
return {
  format = 1,
  id = "st4rt0",
  name = "Start",
  children = {
    {
      id = "l3v3l0",
      name = "Level",
      posX = 20,
      posY = 10,
      components = {
        astar = { finder = {} },
        sti = { map = { map = "maps/level.lua" } },
      },
    },
    {
      id = "0p3n00",
      name = "Open",
      posX = 0,
      posY = 200,
      components = {
        astar = { finder = { layers = { "ground" } } },
        sti = { map = { map = "maps/open.lua" } },
      },
    },
    {
      id = "wa1k30",
      name = "Walker",
      posX = 25,
      posY = 15,
      components = {
        astar = { mover = { finder = "l3v3l0", speed = 100 } },
        walker = {},
      },
    },
  },
}
