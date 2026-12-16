-- Tiles: a level's ground and its top, two nodes with onlr.grid, drawn by their z with coins between them, which are child instances
-- of the ground's Objects node, as a flag is. The ground's collidable cells are fixtures of Box2D, which a ball falls onto.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m09",
  name = "Tile map",
  components = {
    room = {
      about = "Each layer of tiles is a node with onlr.grid, drawn by its z: the coins, child instances of the ground's Objects, are between the ground and the top. physics.collider makes the ground's collidable cells fixtures, which the ball falls onto.",
      title = "Tiles as nodes",
    },
  },
  children = {
    {
      id = "gr0nd9",
      name = "Ground",
      posX = 192,
      posY = 90,
      sclX = 4,
      sclY = 4,
      components = {
        onlr = {
          grid = {
            cells = {
              "1 1 1 1",
              "0 2 0 0",
              "1 1 1 1",
            },
            columns = 4,
            rows = 3,
            tileset = "tilesets/tiles.lua",
          },
        },
        physics = {
          body = { type = "static" },
          collider = {},
        },
      },
      children = {
        {
          id = "0bj009",
          name = "Objects",
          children = {
            {
              id = "g0a109",
              instance = {
                base = "nodes/parts/flag.lua",
                changes = {
                  f1ag09 = {
                    components = {
                      onlr = {
                        paint = { color = { 1, 0.8, 0.2, 1 } },
                      },
                    },
                    name = "Goal",
                    posX = 40,
                    posY = 24,
                  },
                },
              },
            },
            {
              id = "c01n91",
              instance = {
                base = "nodes/parts/coin.lua",
                changes = {
                  c01n00 = {
                    posX = 8,
                    posY = 24,
                    sclX = 0.5,
                    sclY = 0.5,
                  },
                },
              },
            },
            {
              id = "c01n92",
              instance = {
                base = "nodes/parts/coin.lua",
                changes = {
                  c01n00 = {
                    posX = 56,
                    posY = 24,
                    sclX = 0.5,
                    sclY = 0.5,
                  },
                },
              },
            },
          },
        },
      },
    },
    {
      id = "ba1109",
      name = "Ball",
      posX = 236,
      posY = -20,
      components = {
        onlr = {
          paint = {
            color = { 0.95, 0.6, 0.2, 1 },
          },
          shape = {
            kind = "circle",
            radius = 12,
          },
        },
        physics = {
          body = {},
          collider = { restitution = 0.4 },
        },
      },
    },
    {
      id = "t0p009",
      name = "Top",
      posX = 192,
      posY = 90,
      sclX = 4,
      sclY = 4,
      z = 1,
      components = {
        onlr = {
          grid = {
            cells = {
              "",
              "0 0 0 1",
            },
            columns = 4,
            rows = 3,
            tileset = "tilesets/tiles.lua",
          },
        },
      },
    },
  },
}
