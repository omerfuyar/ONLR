-- The paths sample: a level's grid of 8 by 6 cells of 10 pixels, with a wall, a swamp that costs more to cross, and a walker.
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
        astar = {
          finder = {
            costs = {
              { cell = 0, cost = 1 },
              { cell = 2, cost = 3 },
            },
          },
        },
        onlr = {
          grid = {
            cellSize = { x = 10, y = 10 },
            columns = 8,
            rows = 6,
            cells = {
              "0 0 0 1 0 0 0 0",
              "0 1 0 1 0 2 2 0",
              "0 1 0 1 0 2 2 0",
              "0 1 0 0 0 2 2 0",
              "0 0 0 0 0 0 0 0",
              "0 0 0 0 0 0 0 0",
            },
          },
        },
      },
    },
    {
      id = "wa1k30",
      name = "Walker",
      posX = 25,
      posY = 15,
      components = {
        astar = { mover = { speed = 100 } },
        walker = {},
      },
    },
  },
}
