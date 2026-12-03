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
      type = "node.setComponent",
      x = 240,
      y = 0,
      values = {
        name = "open",
        type = "door",
        value = 1,
      },
    },
  },
}
