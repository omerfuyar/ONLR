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
    {
      default = "lamp of room 18",
      kind = "string",
      name = "title",
    },
    {
      kind = "string",
      name = "room",
    },
    {
      kind = "number",
      name = "spot",
    },
    {
      kind = "sound",
      name = "click",
      options = {
        description = "What a click plays",
      },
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
      id = "gc0000",
      type = "property.get",
      x = -520,
      y = 820,
      values = {
        name = "click",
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
      y = 200,
      values = {
        name = "lit",
      },
    },
    {
      id = "gt0000",
      type = "property.get",
      x = 0,
      y = 900,
      values = {
        name = "title",
      },
    },
    {
      id = "mp0000",
      type = "event.mousepressed",
      x = -520,
      y = 520,
      flow = {
        out = "pl0000",
      },
    },
    {
      id = "mt0000",
      type = "text.match",
      x = 220,
      y = 900,
      inputs = {
        text = "gt0000.value",
      },
      values = {
        pattern = "room (%d+)",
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
      id = "pl0000",
      type = "call.function",
      x = -140,
      y = 520,
      call = {
        code = "play",
        inputs = {
          {
            kind = "love.Source",
            name = "source",
          },
        },
        label = "Source:play",
        method = true,
        outputs = {
          {
            kind = "bool",
            name = "success",
          },
        },
      },
      flow = {
        out = "dl0000",
      },
      inputs = {
        source = "gc0000.value",
      },
    },
    {
      id = "rn0000",
      type = "call.function",
      x = 660,
      y = 980,
      call = {
        code = "love.math.random",
        forms = {
          {
            inputs = {},
            label = "random()",
            outputs = {
              {
                kind = "number",
                name = "number",
              },
            },
          },
          {
            inputs = {
              {
                kind = "number",
                name = "max",
              },
            },
            label = "random(max)",
            outputs = {
              {
                kind = "number",
                name = "number",
              },
            },
          },
          {
            inputs = {
              {
                kind = "number",
                name = "min",
              },
              {
                kind = "number",
                name = "max",
              },
            },
            label = "random(min, max)",
            outputs = {
              {
                kind = "number",
                name = "number",
              },
            },
          },
        },
        inputs = {},
        label = "random",
        outputs = {
          {
            kind = "number",
            name = "number",
          },
        },
        pure = true,
      },
      values = {
        form = "random(min, max)",
        max = 6,
        min = 1,
      },
    },
    {
      id = "rp0000",
      type = "text.replace",
      x = 220,
      y = 1100,
      inputs = {
        text = "gt0000.value",
      },
      values = {
        pattern = "^lamp",
        replacement = "Lamp",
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
      id = "sp0000",
      type = "property.set",
      x = 1320,
      y = 780,
      inputs = {
        value = "rn0000.number",
      },
      values = {
        name = "spot",
      },
    },
    {
      id = "st0000",
      type = "event.start",
      x = 0,
      y = 780,
      flow = {
        out = "st0001",
      },
    },
    {
      id = "st0001",
      type = "property.set",
      x = 660,
      y = 780,
      flow = {
        out = "st0002",
      },
      inputs = {
        value = "mt0000.capture1",
      },
      values = {
        name = "room",
      },
    },
    {
      id = "st0002",
      type = "property.set",
      x = 880,
      y = 780,
      flow = {
        out = "sp0000",
      },
      inputs = {
        value = "rp0000.text",
      },
      values = {
        name = "title",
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
