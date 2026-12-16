-- State machines: a guard whose statemachine.machine goes from idle to chase when the player comes near, back when it goes
-- away, and to hurt from any state on a click; a script fires the events and follows stateChanged.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m23",
  name = "States",
  components = {
    room = {
      about = "statemachine.machine: idle, chase and hurt, by events that a script fires. Arrows move the player near the guard; a click hits it, Space heals it.",
      title = "State machines",
    },
  },
  children = {
    {
      id = "p1ay23",
      name = "Player",
      posX = 100,
      posY = 220,
      components = {
        arrows = {},
        onlr = {
          shape = { height = 48 },
          sprite = { image = "images/player.png" },
        },
      },
    },
    {
      id = "gu4r23",
      name = "Guard",
      posX = 460,
      posY = 220,
      components = {
        onlr = {
          paint = { color = { 0.5, 0.55, 0.65, 1 } },
          shape = { height = 40, width = 40, origin = { x = 20, y = 20 } },
        },
        statemachine = {
          machine = {
            initial = "idle",
            events = {
              { name = "see", from = "idle", to = "chase" },
              { name = "lose", from = "chase", to = "idle" },
              { name = "hit", from = "*", to = "hurt" },
              { name = "heal", from = "hurt", to = "idle" },
            },
          },
        },
        watcher = { label = "l4bl23", target = "p1ay23" },
      },
      children = {
        {
          id = "l4bl23",
          name = "State",
          posX = -20,
          posY = -44,
          components = {
            onlr = { text = { font = { size = 16 }, text = "idle" } },
          },
        },
      },
    },
  },
}
