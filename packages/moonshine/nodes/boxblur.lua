-- Two-pass box blur screen effect (across and down) using moonshine's boxblur.glsl (DESIGN 11.11).
---@type onlr.NodeFile
return {
  format = 1,
  id = "m5b0xb",
  name = "Box blur",
  components = {
    onlr = {
      shader = {
        covers = "picture",
        passes = {
          { shader = "packages/moonshine/effects/boxblur.glsl", values = { direction = { 1, 0 } } },
          { shader = "packages/moonshine/effects/boxblur.glsl", values = { direction = { 0, 1 } } },
        },
      },
    },
  },
}
