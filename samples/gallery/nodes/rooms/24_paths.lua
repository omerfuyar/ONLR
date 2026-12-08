-- Pathfinding: a level's onlr.grid of walls, a swamp and a road, whose astar.finder finds the cheapest path, and a walker whose
-- astar.mover walks it: round the swamp, which costs 4 times open ground, and along the road, which costs half.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m24",
  name = "Paths",
  components = {
    room = {
      about = "onlr.grid and astar: a click walks the ball there, round walls and the swamp, along the road. A right click puts or takes a wall.",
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
        astar = {
          finder = {
            costs = {
              { cell = 0, cost = 1 },
              { cell = 2, cost = 4 },
              { cell = 3, cost = 0.5 },
            },
          },
        },
        cells = {},
        onlr = {
          grid = {
            cellSize = { x = 24, y = 24 },
            columns = 24,
            rows = 12,
            cells = {
              "0 0 0 0 0 0 1 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0",
              "0 0 0 0 0 0 1 0 0 0 0 0 2 2 2 2 0 0 0 0 0 0 0 0",
              "0 0 1 1 1 0 1 0 0 0 0 2 2 2 2 2 2 0 0 0 1 0 0 0",
              "0 0 0 0 1 0 1 0 0 0 0 2 2 2 2 2 2 0 0 0 1 0 0 0",
              "0 0 0 0 1 0 1 0 0 0 0 2 2 2 2 2 2 0 0 0 1 0 0 0",
              "3 3 3 3 3 3 3 3 3 3 0 0 2 2 2 2 0 0 0 0 1 0 0 0",
              "0 0 0 0 1 0 0 0 0 3 0 0 0 0 0 0 0 0 0 0 1 0 0 0",
              "0 0 0 0 1 0 0 0 0 3 0 0 1 1 1 1 1 1 1 1 1 0 0 0",
              "0 0 0 0 1 0 1 0 0 3 0 0 0 0 0 0 0 0 0 0 0 0 0 0",
              "0 0 0 0 0 0 1 0 0 3 3 3 3 3 3 3 3 3 3 3 3 3 3 3",
              "0 0 0 0 0 0 1 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0",
              "0 0 0 0 0 0 1 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0",
            },
          },
        },
      },
    },
    {
      id = "wa1k24",
      name = "Walker",
      posX = 44,
      posY = 76,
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
