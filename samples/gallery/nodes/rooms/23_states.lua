-- State machines: a guard whose statemachine.machine goes from idle to chase when the player comes near, back when it goes
-- away, and to hurt from any state on a click; a script fires the events and follows stateChanged, and its
-- animations follow the states by their names.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m23",
  name = "States",
  components = {
    room = {
      about = "statemachine.machine: arrows move the player near the guard, which chases; a click hits it, Space heals it. Its animations follow its states.",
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
      sclX = 2.5,
      sclY = 2.5,
      components = {
        anim8 = {
          animation = {
            animations = {
              { name = "idle", loop = true, frames = { { columns = "1-2", rows = "1", duration = 0.5 } } },
              { name = "chase", loop = true, frames = { { columns = "1-4", rows = "1", duration = 0.08 } } },
              { name = "hurt", loop = true, frames = { { columns = "1-4", rows = "2", duration = 0.05 } } },
            },
            followStates = true,
            grid = { frameHeight = 16, frameWidth = 16 },
          },
        },
        onlr = {
          shape = { height = 16, width = 16, origin = { x = 8, y = 8 } },
          sprite = { image = "images/sheet.png", origin = { x = 8, y = 8 } },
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
          posX = -8,
          posY = -18,
          sclX = 0.4,
          sclY = 0.4,
          components = {
            onlr = { text = { font = { size = 16 }, text = "idle" } },
          },
        },
      },
    },
  },
}
