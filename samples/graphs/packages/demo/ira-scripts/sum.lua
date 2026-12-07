---@type onlr.Graph
return {
  format = 1,
  properties = {
    {
      default = 3,
      kind = "number",
      name = "speed",
    },
    {
      default = {
        x = 1,
        y = 2,
      },
      kind = "vector",
      name = "offset",
    },
  },
  blocks = {
    {
      id = "add001",
      type = "math.add",
      x = 240,
      y = 0,
      inputs = {
        a = "sp33d0.value",
      },
      values = {
        b = 2,
      },
    },
    {
      id = "addv06",
      type = "math.add",
      x = 240,
      y = 280,
      inputs = {
        a = "offs05.value",
      },
      values = {
        b = {
          x = 3,
          y = 4,
        },
      },
    },
    {
      id = "clp003",
      type = "math.clamp",
      x = 720,
      y = 0,
      inputs = {
        value = "mul002.result",
      },
      values = {
        max = 10,
        min = 0,
      },
    },
    {
      id = "eq0004",
      type = "math.equal",
      x = 960,
      y = 0,
      inputs = {
        a = "clp003.result",
      },
      values = {
        b = 10,
      },
    },
    {
      id = "free07",
      type = "math.add",
      x = 480,
      y = 280,
    },
    {
      flow = {
        out = "s3tsp0",
      },
      id = "b00st0",
      type = "event.message",
      values = {
        name = "boost",
      },
      x = 0,
      y = 480,
    },
    {
      id = "mul002",
      type = "math.multiply",
      x = 480,
      y = 0,
      inputs = {
        a = "add001.result",
      },
      values = {
        b = 4,
      },
    },
    {
      id = "offs05",
      type = "property.get",
      x = 0,
      y = 280,
      values = {
        name = "offset",
      },
    },
    {
      id = "s3tsp0",
      type = "property.set",
      values = {
        name = "speed",
        value = 9,
      },
      x = 240,
      y = 480,
    },
    {
      id = "sp33d0",
      type = "property.get",
      x = 0,
      y = 0,
      values = {
        name = "speed",
      },
    },
  },
}
