-- The flux and tick packages' sample: two nodes that slide right in a second, and tick every quarter of a second.
---@type onlr.NodeFile
return {
  format = 1,
  id = "tw0r00",
  name = "Start",
  children = {
    {
      id = "m0ver1",
      name = "One",
      components = {
        flux = { tweens = {} },
        mover = {
          hop = {
            { blend = "steps", x = 0, y = 0.25 },
            { blend = "linear", x = 0.5, y = 0.25 },
            { x = 1, y = 1 },
          },
        },
        tick = { timers = {} },
      },
    },
    {
      id = "m0ver2",
      name = "Two",
      posY = 20,
      components = {
        flux = { tweens = {} },
        mover = {},
        tick = { timers = {} },
      },
    },
  },
}
