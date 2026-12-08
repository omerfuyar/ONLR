-- The state machine sample: a guard that is idle, sees the player and chases, loses it, and is hit from any state.
---@type onlr.NodeFile
return {
  format = 1,
  id = "st4rt0",
  name = "Start",
  children = {
    {
      id = "gu4rd0",
      name = "Guard",
      components = {
        guard = {},
        statemachine = {
          machine = {
            initial = "idle",
            events = {
              { name = "see", from = "idle, patrol", to = "chase" },
              { name = "lose", from = "chase", to = "idle" },
              { name = "hit", from = "*", to = "hurt" },
              { name = "heal", from = "hurt", to = "idle" },
            },
          },
        },
      },
    },
  },
}
