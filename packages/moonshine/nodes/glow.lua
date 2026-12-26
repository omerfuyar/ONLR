-- Four-pass glow screen effect: bright pass, horizontal and vertical blur, and additive original nodes (DESIGN 11.11).
---@type onlr.NodeFile
return {
  format = 1,
  id = "m5g10w",
  name = "Glow",
  components = {
    onlr = {
      shader = {
        covers = "picture",
        passes = {
          { shader = "packages/moonshine/effects/glow-bright.glsl" },
          { shader = "packages/moonshine/effects/blur.glsl", values = { direction = { 1, 0 }, sigma = 5 } },
          { shader = "packages/moonshine/effects/blur.glsl", values = { direction = { 0, 1 }, sigma = 5 } },
          { shader = "packages/moonshine/effects/nodes.glsl", blend = "add" },
        },
      },
    },
  },
}
