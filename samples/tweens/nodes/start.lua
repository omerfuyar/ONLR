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
    {
      id = "d3cl00",
      name = "Declared",
      posX = 10,
      posY = 40,
      components = {
        onlr = {
          shape = { width = 20, height = 20 },
          paint = { color = { 1, 0, 0, 1 } },
        },
        flux = {
          tweens = {
            tweens = {
              {
                name = "slide",
                property = "position",
                relative = true,
                to = { x = 60, y = 0 },
                duration = 0.5,
                ease = "linear",
                loop = "pingpong",
                autoplay = true,
              },
              {
                name = "spin",
                property = "rotation",
                relative = true,
                angle = 1.5,
                duration = 0.5,
                ease = "linear",
              },
              {
                name = "grow",
                property = "scale",
                relative = false,
                to = { x = 2, y = 2 },
                duration = 0.5,
                ease = "linear",
              },
              {
                name = "fade",
                property = "alpha",
                alpha = 0.2,
                duration = 0.5,
                ease = "linear",
              },
              {
                name = "fadeIn",
                property = "alpha",
                alpha = 1,
                duration = 0.25,
                ease = "linear",
              },
            },
          },
        },
      },
    },
  },
}
