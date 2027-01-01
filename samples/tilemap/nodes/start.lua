-- The grid's sample (DESIGN 11.7): layers of tiles on nodes not at the world's corner, whose red tiles collide with a box
-- of bump and a ball of Box2D on separate nodes (no conflict warning), with a flag as a child instance; a top layer, drawn
-- after them by its z, with a flipped tile; and a lift of tiles on a kinematic body, which its node moves.
---@type onlr.NodeFile
return {
  format = 1,
  id = "t1le00",
  name = "Start",
  components = {
    bump = { world = {} },
    physics = { world = {} },
  },
  children = {
    {
      id = "m4p000",
      name = "Ground",
      posX = 16,
      posY = 8,
      components = {
        onlr = {
          grid = {
            cells = {
              "1 1 1 1",
              "0 2 0 0",
              "1 1 1 1",
            },
            columns = 4,
            properties = {
              { name = "zone", kind = "string", text = "cave" },
              { name = "damage", kind = "number", number = 10 },
              { name = "slippery", kind = "bool", flag = true },
            },
            rows = 3,
            tileset = "tilesets/tiles.lua",
          },
        },
        physics = {
          body = {
            type = "static",
          },
          collider = {},
        },
      },
      children = {
        {
          id = "0bj000",
          name = "Objects",
          children = {
            {
              id = "g0a100",
              instance = {
                base = "nodes/flag.lua",
                changes = {
                  f1ag00 = {
                    name = "Goal",
                    posX = 40,
                    posY = 24,
                  },
                },
              },
            },
          },
        },
      },
    },
    {
      id = "m4pb00",
      name = "GroundBump",
      posX = 16,
      posY = 8,
      components = {
        bump = {
          body = {},
        },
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
      },
    },
    {
      id = "t0p000",
      name = "Top",
      posX = 16,
      posY = 8,
      z = 1,
      components = {
        onlr = {
          grid = {
            cells = {
              "",
              "0 0 0 1h",
            },
            columns = 4,
            rows = 3,
            tileset = "tilesets/tiles.lua",
          },
        },
      },
    },
    {
      id = "l1ft00",
      name = "Lift",
      posX = 100,
      posY = 80,
      components = {
        onlr = {
          grid = {
            cells = {
              "1 1",
            },
            columns = 2,
            rows = 1,
            tileset = "tilesets/tiles.lua",
          },
        },
        physics = {
          body = {
            type = "kinematic",
          },
          collider = {},
        },
      },
    },
    {
      id = "b0x000",
      name = "Box",
      posX = 66,
      posY = -20,
      components = {
        bump = {
          body = {},
        },
        onlr = {
          shape = {
            height = 8,
            width = 8,
          },
        },
      },
    },
    {
      id = "ba11ab",
      name = "Ball",
      posX = 56,
      posY = -40,
      components = {
        onlr = {
          shape = {
            kind = "circle",
            radius = 4,
          },
        },
        physics = {
          body = {},
          collider = {},
        },
      },
    },
  },
}
