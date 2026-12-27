-- Pathfinding: a level of two grids, its ground, with a swamp and a road, and its walls, whose astar.finder finds the cheapest path, and
-- a walker whose astar.mover walks it: round the swamp, whose tiles cost 4 times open ground, and along the road, whose tiles cost half.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m24",
  name = "Paths",
  components = {
    room = {
      about = "astar reads the grids: left click walks 1x1 and 2x2 units round walls and swamp (cost 4) along roads (0.5). Right click toggles walls; walking units repath live.",
      title = "Paths",
    },
  },
  children = {
    {
      id = "l3v3l4",
      name = "Level",
      posX = 32,
      posY = 64,
      components = {
        astar = { finder = {} },
      },
      children = {
        {
          id = "gr0nd4",
          name = "Ground",
          components = {
            onlr = {
              grid = {
                cells = {
                  "1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1",
                  "1 1 1 1 1 1 1 1 1 1 1 1 3 3 3 3 1 1 1 1 1 1 1 1",
                  "1 1 1 1 1 1 1 1 1 1 1 3 3 3 3 3 3 1 1 1 1 1 1 1",
                  "1 1 1 1 1 1 1 1 1 1 1 3 3 3 3 3 3 1 1 1 1 1 1 1",
                  "1 1 1 1 1 1 1 1 1 1 1 3 3 3 3 3 3 1 1 1 1 1 1 1",
                  "4 4 4 4 4 4 4 4 4 4 1 1 3 3 3 3 1 1 1 1 1 1 1 1",
                  "1 1 1 1 1 1 1 1 1 4 1 1 1 1 1 1 1 1 1 1 1 1 1 1",
                  "1 1 1 1 1 1 1 1 1 4 1 1 1 1 1 1 1 1 1 1 1 1 1 1",
                  "1 1 1 1 1 1 1 1 1 4 1 1 1 1 1 1 1 1 1 1 1 1 1 1",
                  "1 1 1 1 1 1 1 1 1 4 4 4 4 4 4 4 4 4 4 4 4 4 4 4",
                  "1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1",
                  "1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1",
                },
                columns = 24,
                rows = 12,
                tileset = "tilesets/terrain.lua",
              },
            },
          },
        },
        {
          id = "wa11s4",
          name = "Walls",
          z = 1,
          components = {
            onlr = {
              grid = {
                cells = {
                  "0 0 0 0 0 0 2",
                  "0 0 0 0 0 0 2",
                  "0 0 2 2 2 0 2 0 0 0 0 0 0 0 0 0 0 0 0 0 2",
                  "0 0 0 0 2 0 2 0 0 0 0 0 0 0 0 0 0 0 0 0 2",
                  "0 0 0 0 2 0 2 0 0 0 0 0 0 0 0 0 0 0 0 0 2",
                  "0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 2",
                  "0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 2",
                  "0 0 0 0 2 0 0 0 0 0 0 0 2 2 2 2 2 2 2 2 2",
                  "0 0 0 0 2 0 2",
                  "0 0 0 0 0 0 2",
                  "0 0 0 0 0 0 2",
                  "0 0 0 0 0 0 2",
                },
                columns = 24,
                rows = 12,
                tileset = "tilesets/terrain.lua",
              },
            },
            walls = {},
          },
        },
      },
    },
    {
      id = "wa1k24",
      name = "Walker",
      posX = 44,
      posY = 76,
      z = 2,
      components = {
        onlr = {
          paint = { color = { 1, 0.8, 0.3, 1 } },
          shape = { kind = "circle", radius = 8 },
        },
        astar = { mover = { speed = 140 } },
        walkto = {},
      },
    },
    {
      id = "b1gw24",
      name = "Big walker",
      posX = 56,
      posY = 304,
      z = 2,
      components = {
        onlr = {
          paint = { color = { 0.35, 0.8, 1, 1 } },
          shape = { kind = "rectangle", width = 36, height = 36, origin = { x = 18, y = 18 } },
        },
        astar = { mover = { width = 2, height = 2, speed = 110 } },
        walkto = { color = { 0.35, 0.8, 1, 0.7 } },
      },
    },
  },
}
