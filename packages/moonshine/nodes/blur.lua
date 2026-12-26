-- Two-pass Gaussian blur screen effect (across and down) using moonshine's blur.glsl (DESIGN 11.11).
---@type onlr.NodeFile
return {
  format = 1,
  id = "m5b1ur",
  name = "Blur",
  components = {
    onlr = {
      shader = {
        covers = "picture",
        passes = {
          { shader = "packages/moonshine/effects/blur.glsl", values = { direction = { 1, 0 }, sigma = 2 } },
          { shader = "packages/moonshine/effects/blur.glsl", values = { direction = { 0, 1 }, sigma = 2 } },
        },
      },
    },
  },
}
