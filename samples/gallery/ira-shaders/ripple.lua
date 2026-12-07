-- A ripple (DESIGN 6.8): Sample Image reads the image property picture at a place moved sideways by a wave down it, sin of uv's
-- y and of time, so the picture wobbles as through water. Without a wire, Sample Image reads the drawn sprite.
---@type onlr.Graph
return {
  blocks = {
    {
      id = "0utput",
      inputs = {
        color = "s4mpl0.color",
      },
      type = "output.color",
      x = 1200,
      y = 0,
    },
    {
      id = "uv0000",
      type = "input.uv",
      x = 0,
      y = 0,
    },
    {
      id = "t1me00",
      type = "input.time",
      x = 0,
      y = 160,
    },
    {
      id = "sp1it0",
      inputs = {
        value = "uv0000.uv",
      },
      type = "math.split",
      x = 240,
      y = 0,
    },
    {
      id = "w4ve00",
      inputs = {
        t = "t1me00.seconds",
        y = "sp1it0.y",
      },
      type = "math.expression",
      values = {
        expression = "sin(y * 18 + t * 5) * 0.04",
      },
      x = 480,
      y = 80,
    },
    {
      id = "c0mb1n",
      inputs = {
        x = "w4ve00.result",
      },
      type = "math.combine",
      x = 720,
      y = 80,
    },
    {
      id = "m0ved0",
      inputs = {
        a = "uv0000.uv",
        b = "c0mb1n.xy",
      },
      type = "math.add",
      x = 720,
      y = 0,
    },
    {
      id = "p1ct00",
      type = "property.get",
      values = {
        name = "picture",
      },
      x = 720,
      y = 240,
    },
    {
      id = "s4mpl0",
      inputs = {
        image = "p1ct00.value",
        uv = "m0ved0.result",
      },
      type = "input.sample",
      x = 960,
      y = 0,
    },
  },
  format = 1,
  properties = {
    {
      kind = "image",
      name = "picture",
      options = {
        description = "the image that ripples",
      },
    },
  },
}
