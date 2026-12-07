-- Clouds that drift (DESIGN 6.8): Noise of five octaves at the drawn place moved by time, through a Gradient's own ramp from
-- a night blue to white, so the noise's numbers become colours.
---@type onlr.Graph
return {
  blocks = {
    {
      id = "0utput",
      inputs = {
        color = "gr4d00.color",
      },
      type = "output.color",
      x = 1200,
      y = 140,
    },
    {
      id = "uv0000",
      type = "input.uv",
      x = 0,
      y = 140,
    },
    {
      id = "t1me00",
      type = "input.time",
      x = 0,
      y = 420,
    },
    {
      id = "dr1ft0",
      inputs = {
        t = "t1me00.seconds",
      },
      type = "math.expression",
      values = {
        expression = "t * 0.04",
      },
      x = 240,
      y = 120,
    },
    {
      id = "m0ved0",
      inputs = {
        a = "uv0000.uv",
        b = "dr1ft0.result",
      },
      type = "math.add",
      x = 600,
      y = 0,
    },
    {
      id = "n01se0",
      inputs = {
        uv = "m0ved0.result",
      },
      type = "pattern.noise",
      values = {
        octaves = "5",
        scale = 4,
      },
      x = 600,
      y = 240,
    },
    {
      id = "gr4d00",
      inputs = {
        value = "n01se0.value",
      },
      type = "pattern.gradient",
      values = {
        ramp = {
          blend = "smooth",
          stops = {
            {
              color = { 0.08, 0.12, 0.3, 1 },
              position = 0,
            },
            {
              color = { 0.3, 0.5, 0.85, 1 },
              position = 0.45,
            },
            {
              color = { 0.85, 0.9, 1, 1 },
              position = 0.7,
            },
            {
              color = { 1, 1, 1, 1 },
              position = 1,
            },
          },
        },
      },
      x = 860,
      y = 0,
    },
  },
  format = 1,
  properties = {
  },
}
