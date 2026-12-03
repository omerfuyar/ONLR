---@type onlr.Graph
return {
  format = 1,
  properties = {
    {
      kind = "bool",
      name = "lit",
    },
    {
      kind = "integer",
      name = "echoes",
    },
  },
  blocks = {
    {
      id = "bp0000",
      type = "event.every",
      x = 0,
      y = 0,
      flow = {
        out = "sl0000",
      },
      values = {
        seconds = 0.5,
      },
    },
    {
      id = "br0000",
      type = "flow.branch",
      x = 660,
      y = 0,
      inputs = {
        condition = "gl0001.value",
      },
      flow = {
        ifFalse = "sx0001",
        ifTrue = "sx0000",
      },
    },
    {
      id = "dl0000",
      type = "flow.delay",
      x = 220,
      y = 520,
      flow = {
        done = "se0000",
      },
      values = {
        seconds = 1,
      },
    },
    {
      id = "ec0000",
      type = "math.add",
      x = 440,
      y = 640,
      inputs = {
        a = "ge0000.value",
      },
      values = {
        b = 1,
      },
    },
    {
      id = "ge0000",
      type = "property.get",
      x = 220,
      y = 640,
      values = {
        name = "echoes",
      },
    },
    {
      id = "gl0000",
      type = "property.get",
      x = 0,
      y = 160,
      values = {
        name = "lit",
      },
    },
    {
      id = "gl0001",
      type = "property.get",
      x = 440,
      y = 160,
      values = {
        name = "lit",
      },
    },
    {
      id = "mp0000",
      type = "event.mousepressed",
      x = 0,
      y = 520,
      flow = {
        out = "dl0000",
      },
    },
    {
      id = "nt0000",
      type = "math.not",
      x = 220,
      y = 160,
      inputs = {
        value = "gl0000.value",
      },
    },
    {
      id = "se0000",
      type = "property.set",
      x = 660,
      y = 520,
      inputs = {
        value = "ec0000.result",
      },
      values = {
        name = "echoes",
      },
    },
    {
      id = "sl0000",
      type = "property.set",
      x = 440,
      y = 0,
      inputs = {
        value = "nt0000.result",
      },
      flow = {
        out = "br0000",
      },
      values = {
        name = "lit",
      },
    },
    {
      id = "sx0000",
      type = "node.set",
      x = 880,
      y = 0,
      flow = {
        out = "sy0000",
      },
      values = {
        name = "sclX",
        value = 1.4,
      },
    },
    {
      id = "sx0001",
      type = "node.set",
      x = 880,
      y = 260,
      flow = {
        out = "sy0001",
      },
      values = {
        name = "sclX",
        value = 1,
      },
    },
    {
      id = "sy0000",
      type = "node.set",
      x = 1100,
      y = 0,
      values = {
        name = "sclY",
        value = 1.4,
      },
    },
    {
      id = "sy0001",
      type = "node.set",
      x = 1100,
      y = 260,
      values = {
        name = "sclY",
        value = 1,
      },
    },
  },
}
