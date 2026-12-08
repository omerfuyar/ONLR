-- A sky through curves (DESIGN 6.8): the drawn place's height goes through the curve property light, which each node shapes in
-- the inspector, smooth on one and in steps on the other, then through a Gradient from night to dusk; a Curve block's own curve,
-- of the place's x, darkens both sides.
---@type onlr.Graph
return {
  format = 1,
  properties = {
    {
      default = {
        { x = 0, y = 0 },
        { slope = 0, x = 0.7, y = 0.85 },
        { x = 1, y = 1 },
      },
      kind = "curve",
      name = "light",
      options = {
        description = "how light the sky is from its top, at the left, to its bottom, at the right",
      },
    },
  },
  blocks = {
    {
      id = "0utput",
      type = "output.color",
      x = 1260,
      y = 0,
      inputs = {
        color = "mu1t00.result",
      },
    },
    {
      id = "edg300",
      type = "math.curve",
      x = 480,
      y = 280,
      values = {
        curve = {
          { x = 0, y = 0.35 },
          { slope = 0, x = 0.5, y = 1 },
          { x = 1, y = 0.35 },
        },
      },
    },
    {
      id = "gr4d00",
      type = "pattern.gradient",
      x = 720,
      y = 0,
      inputs = {
        value = "l1ght0.value",
      },
      values = {
        ramp = {
          blend = "smooth",
          stops = {
            { color = { 0.05, 0.05, 0.2, 1 }, position = 0 },
            { color = { 0.45, 0.2, 0.55, 1 }, position = 0.55 },
            { color = { 1, 0.6, 0.25, 1 }, position = 1 },
          },
        },
      },
    },
    {
      id = "l1ght0",
      type = "math.curve",
      x = 480,
      y = 0,
      inputs = {
        curve = "l1ghtp.value",
        value = "sp1t00.y",
      },
    },
    {
      id = "l1ghtp",
      type = "property.get",
      x = 240,
      y = 0,
      values = {
        name = "light",
      },
    },
    {
      id = "mu1t00",
      type = "math.multiply",
      x = 1020,
      y = 0,
      inputs = {
        a = "gr4d00.color",
        b = "edg300.value",
      },
    },
    {
      id = "sp1t00",
      type = "math.split",
      x = 240,
      y = 260,
      inputs = {
        value = "uv0000.uv",
      },
    },
    {
      id = "uv0000",
      type = "input.uv",
      x = 0,
      y = 260,
    },
  },
}
