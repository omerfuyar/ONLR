-- flux and tick: boxes that slide with eases, and change colour by a timer.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m10",
  name = "Tweens",
  components = {
    room = {
      about = "flux.tweens slides each box (scripted and declarative autoplay, previewed live in the node view), with named eases or a curve; tick.timers changes colour. The ring beats by a curve.",
      title = "Tweens and timers (flux, tick)",
    },
  },
  children = {
    {
      id = "tw01x0",
      name = "Linear",
      posX = 80,
      posY = 80,
      components = {
        bouncer = { ease = "linear" },
        flux = { tweens = {} },
        onlr = { paint = {}, shape = { height = 30, width = 30 } },
        tick = { timers = {} },
      },
    },
    {
      id = "tw02x0",
      name = "Quad",
      posX = 80,
      posY = 140,
      components = {
        bouncer = {},
        flux = { tweens = {} },
        onlr = { paint = {}, shape = { height = 30, width = 30 } },
        tick = { timers = {} },
      },
    },
    {
      id = "tw03x0",
      name = "Back",
      posX = 80,
      posY = 200,
      components = {
        bouncer = { ease = "backinout" },
        flux = { tweens = {} },
        onlr = { paint = {}, shape = { height = 30, width = 30 } },
        tick = { timers = {} },
      },
    },
    {
      id = "tw04x0",
      name = "Elastic",
      posX = 80,
      posY = 260,
      components = {
        bouncer = { ease = "elasticout" },
        flux = { tweens = {} },
        onlr = { paint = {}, shape = { height = 30, width = 30 } },
        tick = { timers = {} },
      },
    },
    {
      id = "tw05x0",
      name = "Expo",
      posX = 540,
      posY = 80,
      components = {
        bouncer = { ease = "expoout", to = { x = 0, y = 240 } },
        flux = { tweens = {} },
        onlr = { paint = {}, shape = { height = 30, kind = "circle", radius = 15, width = 30 } },
        tick = { timers = {} },
      },
    },
    {
      id = "tw07x0",
      name = "Drawn ease",
      posX = 80,
      posY = 320,
      components = {
        bouncer = { ease = "curve" },
        flux = { tweens = {} },
        onlr = { paint = {}, shape = { height = 30, width = 30 } },
        tick = { timers = {} },
      },
    },
    {
      id = "tw06x0",
      name = "Curve",
      posX = 320,
      posY = 320,
      components = {
        pulse = {},
        onlr = { paint = { color = { 0.9, 0.6, 0.2, 1 }, lineWidth = 3, mode = "line" }, shape = { kind = "circle", radius = 20 } },
      },
    },
    {
      id = "tw08x0",
      name = "Declarative",
      posX = 240,
      posY = 80,
      components = {
        flux = {
          tweens = {
            tweens = {
              {
                name = "glide",
                property = "position",
                relative = true,
                to = { x = 180, y = 0 },
                duration = 1.2,
                ease = "sineinout",
                loop = "pingpong",
                autoplay = true,
              },
              {
                name = "pulse",
                property = "alpha",
                alpha = 0.35,
                duration = 1.2,
                ease = "sineinout",
                loop = "pingpong",
                autoplay = true,
              },
            },
          },
        },
        onlr = { paint = { color = { 0.35, 0.85, 1, 1 } }, shape = { height = 24, width = 24 } },
      },
    },
  },
}
