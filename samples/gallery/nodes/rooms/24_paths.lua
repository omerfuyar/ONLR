-- Pathfinding: a level of two grids, its ground, with a swamp and a road, and its walls, whose astar.finder finds the cheapest path, and
-- a walker whose astar.mover walks it: round the swamp, whose tiles cost 4 times open ground, and along the road, whose tiles cost half.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m24",
  name = "Paths",
  components = {
    room = {
      about = "astar reads the level's grids: a click walks the ball there, round collidable walls and the swamp, whose tiles cost 4, along the road, which costs 0.5. A right click puts or takes a wall.",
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
                  "0 0 0 0 2 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 2",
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
  },
}
