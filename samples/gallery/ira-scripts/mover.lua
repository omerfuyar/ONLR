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
        out = "mb0000",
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
      id = "mb0000",
      type = "function.fn0000",
      x = 960,
      y = 0,
      inputs = {
        by = "mv0000.result",
      },
    },
  },
  functions = {
    {
      blocks = {
        {
          flow = {
            out = "sp0000",
          },
          id = "fi0000",
          type = "function.in",
          x = 0,
          y = 0,
        },
        {
          id = "fo0000",
          type = "function.out",
          x = 960,
          y = 0,
        },
        {
          id = "ad0000",
          type = "math.add",
          x = 480,
          y = 160,
          inputs = {
            a = "gp0000.value",
            b = "fi0000.by",
          },
        },
        {
          id = "gp0000",
          type = "node.get",
          x = 240,
          y = 160,
          values = {
            name = "pos",
          },
        },
        {
          id = "sp0000",
          type = "node.set",
          x = 720,
          y = 0,
          flow = {
            out = "fo0000",
          },
          inputs = {
            value = "ad0000.result",
          },
          values = {
            name = "pos",
          },
        },
      },
      flow = true,
      id = "fn0000",
      inputs = {
        {
          kind = "vector",
          name = "by",
        },
      },
      name = "Move By",
    },
  },
}
