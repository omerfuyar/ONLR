-- The paths sample: a level of 8 by 6 cells of 10 pixels, its ground with a swamp that costs more to cross and its walls two grids
-- under its node, which its finder reads; a walker; and an open grid of 12 by 12, whose tiles the test sets at random.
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
      },
      children = {
        {
          id = "gr0und",
          name = "Ground",
          components = {
            onlr = {
              grid = {
                cells = {
                  "1 1 1 1 1 1 1 1",
                  "1 1 1 1 1 3 3 1",
                  "1 1 1 1 1 3 3 1",
                  "1 1 1 1 1 3 3 1",
                  "1 1 1 1 1 1 1 1",
                  "1 1 1 1 1 1 1 1",
                },
                columns = 8,
                rows = 6,
                tileset = "tilesets/terrain.lua",
              },
            },
          },
        },
        {
          id = "wa11s0",
          name = "Walls",
          z = 1,
          components = {
            onlr = {
              grid = {
                cells = {
                  "0 0 0 2",
                  "0 2 0 2",
                  "0 2 0 2",
                  "0 2",
                },
                columns = 8,
                rows = 6,
                tileset = "tilesets/terrain.lua",
              },
            },
          },
        },
      },
    },
    {
      id = "0p3n00",
      name = "Open",
      posX = 0,
      posY = 200,
      components = {
        astar = { finder = { grids = { "0p3ng0" } } },
      },
      children = {
        {
          id = "0p3ng0",
          name = "Open ground",
          components = {
            onlr = {
              grid = {
                columns = 12,
                rows = 12,
                tileset = "tilesets/terrain.lua",
              },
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
        astar = { mover = { finder = "l3v3l0", speed = 100 } },
        walker = {},
      },
    },
  },
}
