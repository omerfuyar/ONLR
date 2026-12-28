-- shadows: the room is dark but where two lights reach, and shapes in their way cast shadows.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m15",
  name = "Lights",
  components = {
    room = {
      about = "shadows.world darkens the room. A lamp circles and a red beam sweeps; glass casts blue for the lamp only (ghost layer), and a cookie lights a window.",
      title = "Light and shadows (shadows)",
    },
    shadows = {
      world = {
        color = { 0.08, 0.08, 0.12, 1 },
      },
    },
  },
  children = {
    {
      id = "gr0d15",
      name = "Ground",
      posY = 54,
      components = {
        onlr = {
          paint = {
            color = { 0.85, 0.85, 0.8, 1 },
          },
          shape = {
            height = 306,
            width = 640,
          },
        },
      },
    },
    {
      id = "b0x015",
      name = "Box",
      posX = 260,
      posY = 170,
      components = {
        onlr = {
          paint = {
            color = { 0.3, 0.5, 0.8, 1 },
          },
          shape = {
            height = 40,
            width = 40,
          },
        },
        shadows = {
          caster = {},
        },
      },
    },
    {
      id = "c1rc15",
      name = "Circle",
      posX = 380,
      posY = 260,
      components = {
        onlr = {
          paint = {
            color = { 0.8, 0.5, 0.3, 1 },
          },
          shape = {
            kind = "circle",
            radius = 22,
          },
        },
        shadows = {
          caster = {},
        },
      },
    },
    {
      id = "p0ly15",
      name = "Triangle",
      posX = 420,
      posY = 150,
      components = {
        onlr = {
          paint = {
            color = { 0.4, 0.7, 0.4, 1 },
          },
          shape = {
            kind = "polygon",
            points = { { x = 0, y = -24 }, { x = 22, y = 16 }, { x = -22, y = 16 } },
          },
        },
        shadows = {
          caster = {},
        },
      },
    },
    -- Glass lets blue light through, so its shadow is blue.
    {
      id = "gl4s15",
      name = "Glass",
      posX = 480,
      posY = 200,
      components = {
        onlr = {
          paint = {
            color = { 0.5, 0.85, 1, 0.5 },
          },
          shape = {
            height = 70,
            width = 8,
          },
        },
        shadows = {
          caster = {
            layer = "ghost",
            transmission = { 0.1, 0.7, 0.9, 1 },
          },
        },
      },
    },
    -- The lamp is a child of a node that turns, so it circles the middle.
    {
      id = "sw1n15",
      name = "Swing",
      posX = 340,
      posY = 205,
      components = {
        spin = { speed = 0.6 },
      },
      children = {
        {
          id = "l4mp15",
          name = "Lamp",
          posX = 130,
          components = {
            shadows = {
              light = { radius = 260 },
            },
          },
        },
      },
    },
    -- A beam turns with its node.
    {
      id = "b34m15",
      name = "Beam",
      posX = 60,
      posY = 330,
      components = {
        shadows = {
          light = {
            arc = 0.87,
            color = { 1, 0.3, 0.2, 1 },
            layer = "beam",
            radius = 420,
          },
        },
        spin = { speed = 0.4 },
      },    },
    -- A light through a window: its cookie is the window's frame.
    {
      id = "w1nd15",
      name = "Window",
      posX = 570,
      posY = 120,
      components = {
        shadows = {
          light = {
            color = { 1, 0.9, 0.6, 1 },
            cookie = {
              angle = 0.3,
              image = "images/window.png",
            },
            radius = 70,
          },
        },
      },
    },
  },
}
