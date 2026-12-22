-- An explosion: an emitter that emits at once and stops, and goes when its last particle dies.
---@type onlr.NodeFile
return {
  format = 1,
  id = "bur5t0",
  name = "Burst",
  components = {
    burst = {},
    particles = {
      emitter = {
        emission = {
          lifetime = 0.1,
          particleLifetime = { max = 0.8, min = 0.4 },
          rate = 400,
        },
        look = {
          colors = {
            blend = "smooth",
            stops = {
              { color = { 1, 0.95, 0.6, 1 }, position = 0 },
              { color = { 1, 0.5, 0.1, 1 }, position = 0.3 },
              { color = { 0.6, 0.1, 0.05, 0 }, position = 1 },
            },
          },
          size = 1.6,
          sizes = {
            { x = 0, y = 0.3 },
            { x = 0.15, y = 1 },
            { x = 1, y = 0.2 },
          },
        },
        motion = {
          speed = { max = 220, min = 80 },
          spread = 6.2832,
        },
      },
    },
  },
}
