-- moonshine: the room is drawn through screen effects, passes of onlr.shader, which checkboxes turn on and off.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m14",
  name = "Effects",
  components = {
    onlr = {
      shader = {
        covers = "picture",
        passes = {
          { shader = "packages/moonshine/effects/pixelate.glsl", values = { size = { 3, 3 } } },
          { shader = "packages/moonshine/effects/crt.glsl" },
          { shader = "packages/moonshine/effects/scanlines.glsl", values = { opacity = 0.3 } },
          { shader = "packages/moonshine/effects/vignette.glsl" },
        },
      },
    },
    room = {
      about = "onlr.shader draws the room through moonshine's shader files, one pass each. Each checkbox turns one on or off.",
      title = "Screen effects (moonshine)",
    },
  },
  children = {
    {
      id = "0rb1t4",
      name = "Orbit",
      posX = 460,
      posY = 210,
      components = {
        onlr = {
          paint = { color = { 0.95, 0.75, 0.3, 1 } },
          shape = { kind = "circle", radius = 30 },
        },
        spin = {},
      },
      children = {
        {
          id = "m00n14",
          name = "Moon",
          posX = 90,
          components = {
            onlr = {
              sprite = { image = "images/coin.png", origin = { x = 8, y = 8 } },
            },
          },
        },
      },
    },
    {
      id = "fx0114",
      name = "Pixelate",
      posX = 60,
      posY = 80,
      components = {
        effect = { pass = 1 },
        onlr = { shape = { height = 24, width = 160 } },
        suit = { checkbox = { checked = true, text = "pixelate" } },
      },
    },
    {
      id = "fx0214",
      name = "CRT",
      posX = 60,
      posY = 116,
      components = {
        effect = { pass = 2 },
        onlr = { shape = { height = 24, width = 160 } },
        suit = { checkbox = { checked = true, text = "crt" } },
      },
    },
    {
      id = "fx0314",
      name = "Scanlines",
      posX = 60,
      posY = 152,
      components = {
        effect = { pass = 3 },
        onlr = { shape = { height = 24, width = 160 } },
        suit = { checkbox = { checked = true, text = "scanlines" } },
      },
    },
    {
      id = "fx0414",
      name = "Vignette",
      posX = 60,
      posY = 188,
      components = {
        effect = { pass = 4 },
        onlr = { shape = { height = 24, width = 160 } },
        suit = { checkbox = { checked = true, text = "vignette" } },
      },
    },
  },
}
