-- Bands of a colour that move down what is drawn, with the engine's time (DESIGN 6.8): the band at each row of the screen is
-- the sine of the row and of time, smoothed from 0 to 1, times amount, which mixes the colour in. The row is the screen's, not
-- uv's, since a shape has no image for uv to cross. The drawn alpha is kept, through
-- split and combine, so a sprite's clear pixels stay clear.
---@type onlr.Graph
return {
  format = 1,
  properties = {
    {
      default = 0.8,
      kind = "number",
      name = "amount",
      options = {
        description = "how much of the colour in the bands",
        max = 1,
        min = 0,
      },
    },
    {
      default = { 1, 0.85, 0.2, 1 },
      kind = "color",
      name = "tint",
    },
  },
  blocks = {
    {
      id = "0utput",
      type = "output.color",
      x = 1680,
      y = 0,
      inputs = {
        color = "c0mb1n.xyzw",
      },
    },
    {
      id = "4m0unt",
      type = "property.get",
      x = 720,
      y = 360,
      values = {
        name = "amount",
      },
    },
    {
      id = "4m0vnt",
      type = "math.multiply",
      x = 960,
      y = 240,
      inputs = {
        a = "4m0unt.value",
        b = "sm00th.result",
      },
    },
    {
      id = "c0l0r0",
      type = "input.color",
      x = 0,
      y = 120,
    },
    {
      id = "c0mb1n",
      type = "math.combine",
      x = 1440,
      y = 0,
      inputs = {
        w = "sp1a00.w",
        x = "sp1rgb.x",
        y = "sp1rgb.y",
        z = "sp1rgb.z",
      },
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
      x = 960,
      y = 0,
      inputs = {
        a = "mu1t00.result",
        b = "t1nt00.value",
        t = "4m0vnt.result",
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
      id = "mu1t01",
      type = "math.multiply",
      x = 240,
      y = 360,
      inputs = {
        a = "sp1sc0.y",
      },
      values = {
        b = 0.08,
      },
    },
    {
      id = "mu1t02",
      type = "math.multiply",
      x = 240,
      y = 480,
      inputs = {
        a = "t1me00.seconds",
      },
      values = {
        b = 4,
      },
    },
    {
      id = "s1n000",
      type = "math.sin",
      x = 480,
      y = 360,
      inputs = {
        value = "sub000.result",
      },
    },
    {
      id = "sc4een",
      type = "input.screen",
      x = 0,
      y = 240,
    },
    {
      id = "sm00th",
      type = "math.smoothstep",
      x = 720,
      y = 240,
      inputs = {
        value = "s1n000.result",
      },
      values = {
        high = 1,
        low = -1,
      },
    },
    {
      id = "sp1a00",
      type = "math.split",
      x = 1200,
      y = 120,
      inputs = {
        value = "mu1t00.result",
      },
    },
    {
      id = "sp1rgb",
      type = "math.split",
      x = 1200,
      y = 0,
      inputs = {
        value = "m1x000.result",
      },
    },
    {
      id = "sp1sc0",
      type = "math.split",
      x = 0,
      y = 360,
      inputs = {
        value = "sc4een.position",
      },
    },
    {
      id = "sub000",
      type = "math.subtract",
      x = 480,
      y = 480,
      inputs = {
        a = "mu1t01.result",
        b = "mu1t02.result",
      },
    },
    {
      id = "t1me00",
      type = "input.time",
      x = 0,
      y = 480,
    },
    {
      id = "t1nt00",
      type = "property.get",
      x = 720,
      y = 120,
      values = {
        name = "tint",
      },
    },
  },
}
