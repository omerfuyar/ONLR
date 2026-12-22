---@type onlr.Graph
return {
  format = 1,
  needs = {
    "baton.input",
  },
  properties = {
    {
      default = 150,
      kind = "number",
      name = "speed",
    },
  },
  blocks = {
    {
      id = "up0000",
      type = "event.update",
      x = 0,
      y = 0,
      flow = {
        out = "gt0000",
      },
    },
    {
      id = "gc0000",
      type = "node.getComponent",
      x = 0,
      y = 160,
      values = {
        type = "baton.input",
      },
    },
    {
      id = "gt0000",
      type = "call.function",
      x = 240,
      y = 0,
      call = {
        code = "get",
        inputs = {
          {
            kind = "baton.input",
            name = "input",
          },
          {
            kind = "string",
            name = "name",
          },
        },
        label = "input:get",
        method = true,
        outputs = {
          {
            kind = "number",
            name = "x",
          },
          {
            kind = "number",
            name = "y",
          },
        },
      },
      inputs = {
        input = "gc0000.component",
      },
      flow = {
        out = "sx0000",
      },
      values = {
        name = "move",
      },
    },
    {
      id = "cb0000",
      type = "math.combine",
      x = 480,
      y = 160,
      inputs = {
        x = "gt0000.x",
        y = "gt0000.y",
      },
    },
    {
      id = "gs0000",
      type = "property.get",
      x = 480,
      y = 360,
      values = {
        name = "speed",
      },
    },
    {
      id = "ms0000",
      type = "math.multiply",
      x = 720,
      y = 360,
      inputs = {
        a = "gs0000.value",
        b = "up0000.dt",
      },
    },
    {
      id = "mv0000",
      type = "math.multiply",
      x = 720,
      y = 160,
      inputs = {
        a = "cb0000.xy",
        b = "ms0000.result",
      },
    },
    {
      id = "sp0000",
      type = "math.split",
      x = 960,
      y = 160,
      inputs = {
        value = "mv0000.result",
      },
    },
    {
      id = "px0000",
      type = "node.get",
      x = 960,
      y = 360,
      values = {
        name = "posX",
      },
    },
    {
      id = "py0000",
      type = "node.get",
      x = 960,
      y = 480,
      values = {
        name = "posY",
      },
    },
    {
      id = "ax0000",
      type = "math.add",
      x = 1200,
      y = 160,
      inputs = {
        a = "px0000.value",
        b = "sp0000.x",
      },
    },
    {
      id = "ay0000",
      type = "math.add",
      x = 1200,
      y = 320,
      inputs = {
        a = "py0000.value",
        b = "sp0000.y",
      },
    },
    {
      id = "sx0000",
      type = "node.set",
      x = 1440,
      y = 0,
      inputs = {
        value = "ax0000.result",
      },
      flow = {
        out = "sy0000",
      },
      values = {
        name = "posX",
      },
    },
    {
      id = "sy0000",
      type = "node.set",
      x = 1680,
      y = 0,
      inputs = {
        value = "ay0000.result",
      },
      values = {
        name = "posY",
      },
    },
  },
}
