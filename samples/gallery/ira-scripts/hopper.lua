---@type onlr.Graph
return {
  format = 1,
  properties = {
    {
      item = "vector",
      kind = "list",
      name = "places",
    },
    {
      default = 1,
      kind = "integer",
      name = "at",
    },
  },
  blocks = {
    {
      id = "ev0000",
      type = "event.every",
      x = 0,
      y = 0,
      flow = {
        out = "sa0000",
      },
      values = {
        seconds = 0.6,
      },
    },
    {
      id = "ex0000",
      type = "math.expression",
      x = 440,
      y = 160,
      inputs = {
        at = "ga0000.value",
        count = "ln0000.length",
      },
      values = {
        expression = "at % count + 1",
      },
    },
    {
      id = "ga0000",
      type = "property.get",
      x = 220,
      y = 160,
      values = {
        name = "at",
      },
    },
    {
      id = "ga0001",
      type = "property.get",
      x = 760,
      y = 440,
      values = {
        name = "at",
      },
    },
    {
      id = "gi0000",
      type = "table.item",
      x = 1000,
      y = 280,
      inputs = {
        index = "ga0001.value",
        table = "gp0001.value",
      },
    },
    {
      id = "gp0000",
      type = "property.get",
      x = 0,
      y = 300,
      values = {
        name = "places",
      },
    },
    {
      id = "gp0001",
      type = "property.get",
      x = 760,
      y = 280,
      values = {
        name = "places",
      },
    },
    {
      id = "ln0000",
      type = "table.length",
      x = 220,
      y = 300,
      inputs = {
        table = "gp0000.value",
      },
    },
    {
      id = "sa0000",
      type = "property.set",
      x = 760,
      y = 0,
      flow = {
        out = "sp0000",
      },
      inputs = {
        value = "ex0000.result",
      },
      values = {
        name = "at",
      },
    },
    {
      id = "sp0000",
      type = "node.set",
      x = 1220,
      y = 0,
      inputs = {
        value = "gi0000.item",
      },
      values = {
        name = "pos",
      },
    },
  },
}
