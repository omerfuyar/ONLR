-- The packages together (DESIGN 11.3): a sky drawn first, then a camera that holds a world of light, which holds a node of
-- onlr.shader with moonshine's desaturate, with a red box and a button of suit, and a node of onlr.shader with a green box. Each group changes only its
-- own nodes, and the button takes the pointer where it shows, through every group above it and the top node's screen.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m17",
  name = "Together",
  components = {
    room = {
      about = "Groups nested: a camera, shadows.world, two onlr.shader, one with moonshine's desaturate, and suit's button under them all. Each changes only its own nodes.",
      title = "The packages together",
    },
  },
  children = {
    {
      id = "sky017",
      name = "Sky",
      posY = 54,
      components = {
        onlr = {
          paint = { color = { 0.2, 0.4, 0.9, 1 } },
          shape = { height = 306, width = 640 },
        },
      },
    },
    {
      id = "st4g17",
      name = "Stage",
      components = {
        onlr = {
          camera = { view = { height = 360, posX = 320, posY = 180, width = 640 } },
        },
      },
      children = {
        {
          id = "l1t017",
          name = "Lit",
          components = {
            shadows = {
              world = { color = { 0.35, 0.35, 0.35, 1 } },
            },
          },
          children = {
            {
              id = "l4mp17",
              name = "Lamp",
              posX = 440,
              posY = 200,
              components = {
                shadows = {
                  light = { blur = false, radius = 160 },
                },
              },
            },
            {
              id = "gl4s17",
              name = "Glass",
              components = {
                onlr = {
                  shader = {
                    covers = "picture",
                    passes = { { shader = "packages/moonshine/effects/desaturate.glsl", values = { strength = 1 } } },
                  },
                },
              },
              children = {
                {
                  id = "r3d017",
                  name = "Red box",
                  posX = 420,
                  posY = 180,
                  components = {
                    onlr = {
                      paint = { color = { 0.9, 0.1, 0.1, 1 } },
                      shape = { height = 40, width = 40 },
                    },
                  },
                },
                {
                  id = "pr3s17",
                  name = "Press",
                  posX = 100,
                  posY = 280,
                  components = {
                    onlr = {
                      shape = { height = 30, width = 120 },
                    },
                    suit = {
                      button = { text = "Press" },
                    },
                    tally = {},
                  },
                },
              },
            },
            {
              id = "gr4y17",
              name = "Gray",
              components = {
                onlr = {
                  shader = { passes = { { shader = "effects/gray.glsl", values = { amount = 1 } } } },
                },
              },
              children = {
                {
                  id = "gr3n17",
                  name = "Green box",
                  posX = 220,
                  posY = 180,
                  components = {
                    onlr = {
                      paint = { color = { 0.1, 0.8, 0.2, 1 } },
                      shape = { height = 40, width = 40 },
                    },
                  },
                },
              },
            },
          },
        },
      },
    },
  },
}
