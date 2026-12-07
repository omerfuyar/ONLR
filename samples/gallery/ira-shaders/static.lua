-- A screen's static (DESIGN 6.8): Value Noise, blocky, at a place that jumps with time, through a Gradient's own ramp from black
-- to white held in four steps.
---@type onlr.Graph
return {
  blocks = {
    {
      id = "0utput",
      inputs = {
        color = "gr4d00.color",
      },
      type = "output.color",
      x = 1160,
      y = 520,
    },
    {
      id = "uv0000",
      type = "input.uv",
      x = 0,
      y = 520,
    },
    {
      id = "t1me00",
      type = "input.time",
      x = 0,
      y = 1000,
    },
    {
      id = "j0mp00",
      inputs = {
        t = "t1me00.seconds",
      },
      type = "math.expression",
      values = {
        expression = "floor(t * 12) * 7.13",
      },
      x = 240,
      y = 120,
    },
    {
      id = "m0ved0",
      inputs = {
        a = "uv0000.uv",
        b = "j0mp00.result",
      },
      type = "math.add",
      x = 600,
      y = 440,
    },
    {
      id = "va1ue0",
      inputs = {
        uv = "m0ved0.result",
      },
      type = "pattern.valueNoise",
      values = {
        scale = 24,
      },
      x = 600,
      y = 680,
    },
    {
      id = "gr4d00",
      inputs = {
        value = "va1ue0.value",
      },
      type = "pattern.gradient",
      values = {
        ramp = {
          blend = "steps",
          stops = {
            {
              color = { 0.05, 0.05, 0.05, 1 },
              position = 0,
            },
            {
              color = { 0.35, 0.35, 0.35, 1 },
              position = 0.4,
            },
            {
              color = { 0.7, 0.7, 0.7, 1 },
              position = 0.6,
            },
            {
              color = { 1, 1, 1, 1 },
              position = 0.8,
            },
          },
        },
      },
      x = 820,
      y = 500,
    },
  },
  format = 1,
  properties = {
  },
}
