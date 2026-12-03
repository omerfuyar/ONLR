---@type onlr.Graph
return {
  format = 1,
  needs = {
    "watch",
  },
  properties = {
    {
      kind = "bool",
      name = "open",
    },
    {
      kind = "bool",
      name = "loaded",
    },
    {
      default = 2,
      kind = "number",
      name = "speed",
      options = {
        description = "A property with its options, as a script declares it",
        max = 10,
        min = 0,
      },
    },
    {
      kind = "number",
      name = "total",
    },
    {
      kind = "number",
      name = "a",
    },
    {
      kind = "number",
      name = "b",
    },
    {
      kind = "integer",
      name = "fromScript",
    },
    {
      kind = "number",
      name = "pinged",
    },
  },
  blocks = {
    {
      id = "ad0000",
      type = "math.add",
      x = 0,
      y = 0,
      inputs = {
        a = "gt0001.value",
        b = "up0000.dt",
      },
    },
    {
      id = "ad0001",
      type = "math.add",
      x = 240,
      y = 0,
      inputs = {
        a = "ga0000.value",
      },
      values = {
        b = 1,
      },
    },
    {
      id = "br0000",
      type = "flow.branch",
      x = 480,
      y = 0,
      inputs = {
        condition = "eq0000.result",
      },
      flow = {
        ifFalse = "sn0000",
        ifTrue = "so0000",
      },
    },
    {
      id = "eq0000",
      type = "math.equal",
      x = 720,
      y = 0,
      inputs = {
        a = "kp0000.key",
      },
      values = {
        b = "e",
      },
    },
    {
      id = "fe0000",
      type = "flow.forEach",
      x = 960,
      y = 0,
      flow = {
        ["do"] = "ns0000",
      },
    },
    {
      id = "ga0000",
      type = "property.get",
      x = 1200,
      y = 0,
      values = {
        name = "a",
      },
    },
    {
      id = "gc0000",
      type = "node.getComponent",
      x = 0,
      y = 140,
      values = {
        type = "watch",
      },
    },
    {
      id = "gw0000",
      type = "property.get",
      x = 0,
      y = 560,
      inputs = {
        component = "gc0000.component",
      },
      values = {
        kind = "integer",
        name = "calls",
      },
    },
    {
      id = "gt0001",
      type = "property.get",
      x = 240,
      y = 140,
      values = {
        name = "total",
      },
    },
    {
      id = "kp0000",
      type = "event.keypressed",
      x = 480,
      y = 140,
      flow = {
        out = "br0000",
      },
    },
    {
      id = "ld0000",
      type = "event.load",
      x = 720,
      y = 140,
      flow = {
        out = "sl0000",
      },
    },
    {
      id = "ms0000",
      type = "event.message",
      x = 960,
      y = 140,
      flow = {
        out = "sp0000",
      },
      values = {
        arguments = "value",
        name = "ping",
      },
    },
    {
      id = "mu0000",
      type = "math.multiply",
      x = 1200,
      y = 140,
      inputs = {
        a = "fe0000.index",
      },
      values = {
        b = 10,
      },
    },
    {
      id = "ns0000",
      type = "node.set",
      x = 0,
      y = 280,
      inputs = {
        node = "fe0000.child",
        value = "mu0000.result",
      },
      values = {
        name = "posX",
      },
    },
    {
      id = "pr0000",
      type = "debug.print",
      x = 240,
      y = 280,
      inputs = {
        value = "ms0000.value",
      },
    },
    {
      id = "sa0000",
      type = "property.set",
      x = 480,
      y = 280,
      flow = {
        out = "sb0000",
      },
      values = {
        name = "a",
        value = 1,
      },
    },
    {
      id = "sb0000",
      type = "property.set",
      x = 720,
      y = 280,
      inputs = {
        value = "ad0001.result",
      },
      values = {
        name = "b",
      },
    },
    {
      id = "sf0000",
      type = "property.set",
      x = 960,
      y = 280,
      inputs = {
        value = "gw0000.value",
      },
      values = {
        name = "fromScript",
      },
    },
    {
      id = "sl0000",
      type = "property.set",
      x = 1200,
      y = 280,
      values = {
        name = "loaded",
        value = true,
      },
    },
    {
      id = "sn0000",
      type = "node.send",
      x = 0,
      y = 420,
      inputs = {
        key = "kp0000.key",
      },
      values = {
        arguments = "key",
        name = "pressed",
      },
    },
    {
      id = "so0000",
      type = "property.set",
      x = 240,
      y = 420,
      values = {
        name = "open",
        value = true,
      },
    },
    {
      id = "sp0000",
      type = "property.set",
      x = 480,
      y = 420,
      inputs = {
        value = "ms0000.value",
      },
      flow = {
        out = "pr0000",
      },
      values = {
        name = "pinged",
      },
    },
    {
      id = "sq0000",
      type = "flow.sequence",
      x = 720,
      y = 420,
      flow = {
        then1 = "fe0000",
        then2 = "st0001",
        then3 = "sa0000",
        then4 = "sf0000",
      },
    },
    {
      id = "st0001",
      type = "property.set",
      x = 960,
      y = 420,
      inputs = {
        value = "ad0000.result",
      },
      values = {
        name = "total",
      },
    },
    {
      id = "up0000",
      type = "event.update",
      x = 1200,
      y = 420,
      flow = {
        out = "sq0000",
      },
    },
  },
}
