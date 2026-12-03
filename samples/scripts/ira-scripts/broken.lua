---@type onlr.Graph
return {
  format = 1,
  blocks = {
    {
      id = "b00m00",
      type = "event.message",
      x = 0,
      y = 0,
      flow = {
        out = "s3tc00",
      },
      values = {
        name = "explode",
      },
    },
    {
      id = "s3tc00",
      type = "property.set",
      x = 480,
      y = 0,
      inputs = {
        component = "gc0000.component",
      },
      values = {
        kind = "number",
        name = "open",
        value = 1,
      },
    },
    {
      id = "gc0000",
      type = "node.getComponent",
      x = 240,
      y = 0,
      values = {
        type = "door",
      },
    },
  },
}
