-- An ira-shader that cannot be built: its block g0n300 gets a property that the graph does not have.
---@type onlr.Graph
return {
  format = 1,
  blocks = {
    {
      id = "0utput",
      type = "output.color",
      x = 240,
      y = 0,
      inputs = {
        color = "g0n300.value",
      },
    },
    {
      id = "g0n300",
      type = "property.get",
      x = 0,
      y = 0,
      values = {
        name = "gone",
      },
    },
  },
}
