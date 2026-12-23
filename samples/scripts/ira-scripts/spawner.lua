---@type onlr.Graph
return {
  format = 1,
  blocks = {
    {
      id = "b00m01",
      type = "event.message",
      x = 0,
      y = 0,
      flow = {
        out = "spwn00",
      },
      values = {
        name = "explode",
      },
    },
    {
      id = "spwn00",
      type = "call.function",
      x = 240,
      y = 0,
      call = {
        code = "require(\"shared.bats\").spawn",
        inputs = {
          {
            kind = "string",
            name = "path",
          },
        },
        label = "bats.spawn",
        outputs = {},
      },
      values = {
        path = "nodes/none.lua",
      },
    },
  },
}
