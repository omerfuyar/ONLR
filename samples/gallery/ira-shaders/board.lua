-- A board (DESIGN 6.8): Checkers of two colour properties, six squares across, as the drawn place gives them.
---@type onlr.Graph
return {
  blocks = {
    {
      id = "0utput",
      inputs = {
        color = "ch3ck0.color",
      },
      type = "output.color",
      x = 720,
      y = 0,
    },
    {
      id = "d4rk00",
      type = "property.get",
      values = {
        name = "dark",
      },
      x = 0,
      y = 0,
    },
    {
      id = "l1ght0",
      type = "property.get",
      values = {
        name = "light",
      },
      x = 0,
      y = 140,
    },
    {
      id = "ch3ck0",
      inputs = {
        a = "d4rk00.value",
        b = "l1ght0.value",
      },
      type = "pattern.checkers",
      values = {
        count = 6,
      },
      x = 240,
      y = 0,
    },
  },
  format = 1,
  properties = {
    {
      default = { 0.2, 0.25, 0.35, 1 },
      kind = "color",
      name = "dark",
    },
    {
      default = { 0.85, 0.85, 0.75, 1 },
      kind = "color",
      name = "light",
    },
  },
}
