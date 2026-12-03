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
      x = 440,
      y = 180,
      inputs = {
        a = "gr0000.value",
        b = "mu0000.result",
      },
    },
    {
      id = "af0000",
      type = "math.add",
      x = 660,
      y = 700,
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
      x = 1100,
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
      x = 880,
      y = 0,
      flow = {
        ["do"] = "cr0000",
      },
    },
    {
      id = "gf0000",
      type = "property.get",
      x = 440,
      y = 840,
      values = {
        name = "flips",
      },
    },
    {
      id = "gr0000",
      type = "node.get",
      x = 220,
      y = 180,
      values = {
        name = "rot",
      },
    },
    {
      id = "gr0001",
      type = "node.get",
      x = 660,
      y = 200,
      values = {
        name = "rot",
      },
    },
    {
      id = "gs0000",
      type = "property.get",
      x = 0,
      y = 320,
      values = {
        name = "speed",
      },
    },
    {
      id = "gs0001",
      type = "property.get",
      x = 0,
      y = 700,
      values = {
        name = "speed",
      },
    },
    {
      id = "mp0000",
      type = "event.mousepressed",
      x = 0,
      y = 520,
      flow = {
        out = "sv0000",
      },
    },
    {
      id = "mu0000",
      type = "math.multiply",
      x = 220,
      y = 320,
      inputs = {
        a = "gs0000.value",
        b = "up0000.dt",
      },
    },
    {
      id = "mu0001",
      type = "math.multiply",
      x = 880,
      y = 200,
      inputs = {
        a = "gr0001.value",
        b = "fe0000.index",
      },
    },
    {
      id = "ng0000",
      type = "math.multiply",
      x = 220,
      y = 700,
      inputs = {
        a = "gs0001.value",
      },
      values = {
        b = -1,
      },
    },
    {
      id = "sf0000",
      type = "property.set",
      x = 660,
      y = 520,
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
      x = 220,
      y = 0,
      flow = {
        then1 = "sr0000",
        then2 = "fe0000",
      },
    },
    {
      id = "sr0000",
      type = "node.set",
      x = 660,
      y = 0,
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
      x = 440,
      y = 520,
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
      y = 0,
      flow = {
        out = "sq0000",
      },
    },
  },
}
