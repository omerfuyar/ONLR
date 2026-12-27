-- Tiles: a level's ground and its top, two nodes with onlr.grid, drawn by their z with coins between them, which are child instances
-- of the Objects node beside the ground, as a flag is, so their places and sizes are in pixels, not in the grids' scale. The ground's collidable cells are fixtures of Box2D, which a ball falls onto.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m09",
  name = "Tile map",
  components = {
    physics = { world = {} },
    room = {
      about = "Layers of tiles are nodes with onlr.grid, sorted by z. physics.collider merges boxes and supports slopes and half-tiles.",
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
    },
    {
      id = "0bj009",
      name = "Objects",
      posX = 192,
      posY = 90,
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
                posX = 160,
                posY = 96,
                sclX = 4,
                sclY = 4,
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
                posX = 32,
                posY = 96,
                sclX = 2,
                sclY = 2,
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
                posX = 224,
                posY = 96,
                sclX = 2,
                sclY = 2,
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
              "0 0 0 0",
              "0 0 0 1",
              "0 0 0 0",
            },
            columns = 4,
            rows = 3,
            tileset = "tilesets/tiles.lua",
          },
        },
      },
    },
    {
      id = "r4mp09",
      name = "Ramp",
      posX = 464,
      posY = 218,
      sclX = 4,
      sclY = 4,
      components = {
        onlr = {
          grid = {
            cells = {
              "1 2 2",
            },
            columns = 3,
            rows = 1,
            tileset = "tilesets/slopes.lua",
          },
        },
        physics = {
          body = { type = "static" },
          collider = {},
        },
      },
    },
    {
      id = "r01109",
      name = "Roller",
      posX = 480,
      posY = 170,
      components = {
        onlr = {
          paint = {
            color = { 0.3, 0.85, 0.95, 1 },
          },
          shape = {
            kind = "circle",
            radius = 10,
          },
        },
        physics = {
          body = { linearDamping = 1.2 },
          collider = { friction = 0.2, restitution = 0.15 },
        },
      },
    },
  },
}
