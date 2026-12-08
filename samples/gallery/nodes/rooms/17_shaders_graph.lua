-- onlr.shader with ira-shaders: graphs of blocks that build GLSL when the game loads them (DESIGN 6.8): bands of a shared GLSL
-- function, a ripple that samples the drawn sprite at a moved place, and the patterns: noise, cells, checkers and value noise, each
-- through a gradient, and two skies through Curve blocks.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m1g",
  name = "Ira-shaders",
  components = {
    room = {
      about = "An ira-shader is a graph of blocks that builds GLSL when the game loads it. Bands, of a GLSL function of shared/bands.glsl, move down a sprite and a shape; a click turns the hero's off and on. Ripple samples an image at a moved place. The squares are Noise, Cells, Checkers and Value Noise, each through a Gradient's colours. The skies go through Curve blocks: one curve that each sky shapes, smooth or in steps, and one of the block's own that darkens their sides.",
      title = "Ira-shaders (graphs)",
    },
  },
  children = {
    {
      id = "ig01x0",
      name = "Hero",
      posX = 60,
      posY = 180,
      sclX = 2,
      sclY = 2,
      components = {
        bands = {},
        onlr = {
          shader = { passes = { { shader = "ira-shaders/bands.lua" } } },
          sprite = { image = "images/player.png", origin = { x = 16, y = 24 } },
        },
      },
    },
    {
      id = "ig02x0",
      name = "Disc",
      posX = 150,
      posY = 180,
      components = {
        onlr = {
          paint = { color = { 0.3, 0.6, 0.95, 1 } },
          shader = { passes = { { shader = "ira-shaders/bands.lua", values = { amount = 1, tint = { 0.2, 1, 0.6, 1 } } } } },
          shape = { kind = "circle", radius = 40 },
        },
      },
    },
    {
      id = "ig03x0",
      name = "Ripple",
      posX = 195,
      posY = 148,
      components = {
        onlr = {
          paint = {},
          shader = { passes = { { shader = "ira-shaders/ripple.lua", values = { picture = "images/sheet.png" } } } },
          shape = { height = 64, width = 96 },
        },
      },
    },
    {
      id = "ig04x0",
      name = "Clouds",
      posX = 310,
      posY = 95,
      components = {
        onlr = {
          paint = {},
          shader = { passes = { { shader = "ira-shaders/clouds.lua" } } },
          shape = { height = 110, width = 140 },
        },
      },
    },
    {
      id = "ig05x0",
      name = "Stones",
      posX = 470,
      posY = 95,
      components = {
        onlr = {
          paint = {},
          shader = { passes = { { shader = "ira-shaders/stones.lua" } } },
          shape = { height = 110, width = 140 },
        },
      },
    },
    {
      id = "ig06x0",
      name = "Board",
      posX = 310,
      posY = 225,
      components = {
        onlr = {
          paint = {},
          shader = { passes = { { shader = "ira-shaders/board.lua" } } },
          shape = { height = 110, width = 140 },
        },
      },
    },
    {
      id = "ig08x0",
      name = "Sky",
      posX = 20,
      posY = 250,
      components = {
        onlr = {
          paint = {},
          shader = { passes = { { shader = "ira-shaders/sky.lua" } } },
          shape = { height = 80, width = 120 },
        },
      },
    },
    {
      id = "ig09x0",
      name = "Banded sky",
      posX = 160,
      posY = 250,
      components = {
        onlr = {
          paint = {},
          shader = {
            passes = {
              {
                shader = "ira-shaders/sky.lua",
                values = {
                  light = {
                    { blend = "steps", x = 0, y = 0 },
                    { blend = "steps", x = 0.25, y = 0.35 },
                    { blend = "steps", x = 0.5, y = 0.65 },
                    { x = 0.75, y = 1 },
                    { x = 1, y = 1 },
                  },
                },
              },
            },
          },
          shape = { height = 80, width = 120 },
        },
      },
    },
    {
      id = "ig07x0",
      name = "Static",
      posX = 470,
      posY = 225,
      components = {
        onlr = {
          paint = {},
          shader = { passes = { { shader = "ira-shaders/static.lua" } } },
          shape = { height = 110, width = 140 },
        },
      },
    },
  },
}
