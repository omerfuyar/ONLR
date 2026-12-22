-- LÖVE's particles: a fountain, a ring that turns with its node, and a burst at each click.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m08",
  name = "Particles",
  components = {
    room = {
      about = "particles.emitter: a fountain in the world, whose drops grow, then shrink and fade by a curve and a gradient, a ring in its node's space, and balls from a sprite sheet that roll through its frames as they fall. A click makes a burst, which ends itself.",
      title = "Particles",
    },
    spawner = {
      file = "nodes/parts/burst.lua",
    },
  },
  children = {
    {
      id = "f0unt8",
      name = "Fountain",
      posX = 160,
      posY = 320,
      components = {
        particles = {
          emitter = {
            emission = {
              particleLifetime = { max = 1.4, min = 1 },
              rate = 120,
            },
            look = {
              colors = {
                blend = "smooth",
                stops = {
                  { color = { 0.85, 0.95, 1, 1 }, position = 0 },
                  { color = { 0.4, 0.7, 1, 1 }, position = 0.4 },
                  { color = { 0.2, 0.3, 0.9, 0 }, position = 1 },
                },
              },
              size = 1.4,
              sizes = {
                { x = 0, y = 0.4 },
                { x = 0.3, y = 1 },
                { x = 1, y = 0.25 },
              },
            },
            motion = {
              direction = -1.5708,
              linearAcceleration = { max = { x = 0, y = 300 }, min = { x = 0, y = 300 } },
              speed = { max = 260, min = 200 },
              spread = 0.4,
            },
          },
        },
      },
    },
    {
      id = "sh33t8",
      name = "Rolling balls",
      posX = 300,
      posY = 120,
      components = {
        particles = {
          emitter = {
            emission = {
              particleLifetime = { max = 1.6, min = 1.6 },
              rate = 6,
            },
            frames = {
              columns = "1-4",
              height = 16,
              rows = "1",
              width = 16,
            },
            image = "images/sheet.png",
            look = {
              size = 2,
            },
            motion = {
              direction = 1.5708,
              speed = { max = 60, min = 60 },
              spread = 0.6,
            },
          },
        },
      },
    },
    {
      id = "r1ng08",
      name = "Ring",
      posX = 460,
      posY = 200,
      components = {
        particles = {
          emitter = {
            emission = {
              area = { distribution = "borderellipse", dx = 60, dy = 60 },
              particleLifetime = { max = 0.6, min = 0.4 },
              rate = 80,
            },
            look = {
              colors = {
                blend = "smooth",
                stops = {
                  { color = { 1, 0.9, 0.4, 1 }, position = 0 },
                  { color = { 1, 0.5, 0.2, 0 }, position = 1 },
                },
              },
            },
            space = "local",
          },
        },
        spin = { speed = 2 },
      },
    },
  },
}
