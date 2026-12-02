---@type onlr.Graph
return {
  format = 1,
  properties = {
    {
      default = 0.5,
      kind = "number",
      name = "strength",
    },
    {
      default = { 1, 0.5, 0, 1 },
      kind = "color",
      name = "tint",
    },
  },
  blocks = {
    {
      id = "cl4mp0",
      type = "math.clamp",
      x = 480,
      y = 0,
      inputs = {
        value = "mu1t00.result",
      },
    },
    {
      id = "mu1t00",
      type = "math.multiply",
      x = 240,
      y = 0,
      inputs = {
        a = "t1nt00.value",
        b = "str3n0.value",
      },
    },
    {
      id = "str3n0",
      type = "property.get",
      x = 0,
      y = 120,
      values = {
        name = "strength",
      },
    },
    {
      id = "t1nt00",
      type = "property.get",
      x = 0,
      y = 0,
      values = {
        name = "tint",
      },
    },
  },
}
