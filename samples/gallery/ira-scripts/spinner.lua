---@type onlr.Graph
return {
  format = 1,
  properties = {
    {
      default = 1,
      kind = "number",
      name = "speed",
      options = {
        angle = true,
        description = "Radians a second; a click turns it the other way",
      },
    },
    {
      kind = "integer",
      name = "flips",
      options = {
        description = "How many times a click turned it",
      },
    },
  },
  blocks = {
    {
      id = "ad0000",
      type = "math.add",
      x = 0,
      y = 0,
      inputs = {
        a = "gr0000.value",
        b = "mu0000.result",
      },
    },
    {
      id = "af0000",
      type = "math.add",
      x = 240,
      y = 0,
      inputs = {
        a = "gf0000.value",
      },
      values = {
        b = 1,
      },
    },
    {
      id = "cr0000",
      type = "node.set",
      x = 480,
      y = 0,
      inputs = {
        node = "fe0000.child",
        value = "mu0001.result",
      },
      values = {
        name = "rot",
      },
    },
    {
      id = "fe0000",
      type = "flow.forEach",
      x = 720,
      y = 0,
      flow = {
        ["do"] = "cr0000",
      },
    },
    {
      id = "gf0000",
      type = "property.get",
      x = 960,
      y = 0,
      values = {
        name = "flips",
      },
    },
    {
      id = "gr0000",
      type = "node.get",
      x = 0,
      y = 140,
      values = {
        name = "rot",
      },
    },
    {
      id = "gs0000",
      type = "property.get",
      x = 240,
      y = 140,
      values = {
        name = "speed",
      },
    },
    {
      id = "mp0000",
      type = "event.mousepressed",
      x = 480,
      y = 140,
      flow = {
        out = "sv0000",
      },
    },
    {
      id = "mu0000",
      type = "math.multiply",
      x = 720,
      y = 140,
      inputs = {
        a = "gs0000.value",
        b = "up0000.dt",
      },
    },
    {
      id = "mu0001",
      type = "math.multiply",
      x = 960,
      y = 140,
      inputs = {
        a = "gr0000.value",
        b = "fe0000.index",
      },
    },
    {
      id = "ng0000",
      type = "math.multiply",
      x = 0,
      y = 280,
      inputs = {
        a = "gs0000.value",
      },
      values = {
        b = -1,
      },
    },
    {
      id = "sf0000",
      type = "property.set",
      x = 240,
      y = 280,
      inputs = {
        value = "af0000.result",
      },
      values = {
        name = "flips",
      },
    },
    {
      id = "sq0000",
      type = "flow.sequence",
      x = 480,
      y = 280,
      flow = {
        then1 = "sr0000",
        then2 = "fe0000",
      },
    },
    {
      id = "sr0000",
      type = "node.set",
      x = 720,
      y = 280,
      inputs = {
        value = "ad0000.result",
      },
      values = {
        name = "rot",
      },
    },
    {
      id = "sv0000",
      type = "property.set",
      x = 960,
      y = 280,
      inputs = {
        value = "ng0000.result",
      },
      flow = {
        out = "sf0000",
      },
      values = {
        name = "speed",
      },
    },
    {
      id = "up0000",
      type = "event.update",
      x = 0,
      y = 420,
      flow = {
        out = "sq0000",
      },
    },
  },
}
