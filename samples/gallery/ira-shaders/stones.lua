-- Stones (DESIGN 6.8): Cells' distance to each stone's middle through the ramp of a gradient property, heat, held in steps,
-- which the inspector edits as a bar of colours; each stone darkened by its own number, Cell, its alpha kept by Combine's w.
---@type onlr.Graph
return {
  blocks = {
    {
      id = "0utput",
      inputs = {
        color = "d4rk00.result",
      },
      type = "output.color",
      x = 1680,
      y = 1460,
    },
    {
      id = "c3lls0",
      type = "pattern.cells",
      values = {
        scale = 4,
      },
      x = 0,
      y = 0,
    },
    {
      id = "h3at00",
      type = "property.get",
      values = {
        name = "heat",
      },
      x = 0,
      y = 200,
    },
    {
      id = "gr4d00",
      inputs = {
        ramp = "h3at00.value",
        value = "c3lls0.distance",
      },
      type = "pattern.gradient",
      x = 240,
      y = 2840,
    },
    {
      id = "sh4de0",
      inputs = {
        c = "c3lls0.cell",
      },
      type = "math.expression",
      values = {
        expression = "0.6 + c * 0.4",
      },
      x = 1140,
      y = 160,
    },
    {
      id = "c0mb1n",
      inputs = {
        x = "sh4de0.result",
        y = "sh4de0.result",
        z = "sh4de0.result",
      },
      type = "math.combine",
      x = 1500,
      y = 760,
    },
    {
      id = "d4rk00",
      inputs = {
        a = "gr4d00.color",
        b = "c0mb1n.xyzw",
      },
      type = "math.multiply",
      x = 1500,
      y = 80,
    },
  },
  format = 1,
  properties = {
    {
      default = {
        blend = "steps",
        stops = {
          {
            color = { 1, 0.9, 0.4, 1 },
            position = 0,
          },
          {
            color = { 1, 0.55, 0.1, 1 },
            position = 0.35,
          },
          {
            color = { 0.75, 0.2, 0.1, 1 },
            position = 0.6,
          },
          {
            color = { 0.25, 0.05, 0.05, 1 },
            position = 0.85,
          },
        },
      },
      kind = "gradient",
      name = "heat",
      options = {
        description = "the colours from each stone's middle to its edge",
      },
    },
  },
}
