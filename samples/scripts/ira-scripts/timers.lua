---@type onlr.Graph
return {
  format = 1,
  properties = {
    {
      kind = "integer",
      name = "fired",
    },
    {
      kind = "integer",
      name = "ticks",
    },
  },
  blocks = {
    {
      id = "ad0000",
      type = "math.add",
      x = 480,
      y = 120,
      inputs = {
        a = "gt0000.value",
      },
      values = {
        b = 1,
      },
    },
    {
      id = "ad0001",
      type = "math.add",
      x = 480,
      y = 420,
      inputs = {
        a = "gt0001.value",
      },
      values = {
        b = 1,
      },
    },
    {
      id = "dl0000",
      type = "flow.delay",
      x = 240,
      y = 0,
      flow = {
        done = "st0000",
      },
      values = {
        seconds = 1,
      },
    },
    {
      id = "ev0000",
      type = "event.every",
      x = 0,
      y = 300,
      flow = {
        out = "st0001",
      },
      values = {
        seconds = 0.5,
      },
    },
    {
      id = "gt0000",
      type = "property.get",
      x = 240,
      y = 120,
      values = {
        name = "fired",
      },
    },
    {
      id = "gt0001",
      type = "property.get",
      x = 240,
      y = 420,
      values = {
        name = "ticks",
      },
    },
    {
      id = "ms0000",
      type = "event.message",
      x = 0,
      y = 0,
      flow = {
        out = "dl0000",
      },
      values = {
        name = "wait",
      },
    },
    {
      id = "st0000",
      type = "property.set",
      x = 720,
      y = 0,
      inputs = {
        value = "ad0000.result",
      },
      values = {
        name = "fired",
      },
    },
    {
      id = "st0001",
      type = "property.set",
      x = 720,
      y = 300,
      inputs = {
        value = "ad0001.result",
      },
      values = {
        name = "ticks",
      },
    },
  },
}
