-- The ira-shader of effects/tint.glsl (DESIGN 6.7, 6.8): what is drawn, mixed with a colour by an amount. The test draws both
-- on the same squares and compares their pixels.
---@type onlr.Graph
return {
  format = 1,
  properties = {
    {
      default = 0.5,
      kind = "number",
      name = "amount",
      options = {
        description = "how much of the colour",
        max = 1,
        min = 0,
      },
    },
    {
      default = { 0, 0, 1, 1 },
      kind = "color",
      name = "tint",
    },
  },
  blocks = {
    {
      id = "0utput",
      type = "output.color",
      x = 720,
      y = 0,
      inputs = {
        color = "m1x000.result",
      },
    },
    {
      id = "4m0unt",
      type = "property.get",
      x = 240,
      y = 380,
      values = {
        name = "amount",
      },
    },
    {
      id = "c0l0r0",
      type = "input.color",
      x = 0,
      y = 220,
    },
    {
      id = "im4g30",
      type = "input.image",
      x = 0,
      y = 0,
    },
    {
      id = "m1x000",
      type = "math.mix",
      x = 480,
      y = 0,
      inputs = {
        a = "mu1t00.result",
        b = "t1nt00.value",
        t = "4m0unt.value",
      },
    },
    {
      id = "mu1t00",
      type = "math.multiply",
      x = 240,
      y = 0,
      inputs = {
        a = "im4g30.color",
        b = "c0l0r0.color",
      },
    },
    {
      id = "t1nt00",
      type = "property.get",
      x = 240,
      y = 240,
      values = {
        name = "tint",
      },
    },
  },
}
