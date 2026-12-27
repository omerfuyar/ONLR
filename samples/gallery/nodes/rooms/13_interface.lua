-- SUIT: a button, a checkbox, a slider and a text field, which tell their nodes, and a script that shows it. The button
-- has a theme of its own.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m13",
  name = "Interface",
  components = {
    room = {
      about = "suit's widgets on nodes: each tells its node of a click or a change, and relay passes it to the shown node. A suit.theme on the button's node gives it colours of its own.",
      title = "An interface inside the game (SUIT)",
    },
  },
  children = {
    {
      id = "sh0wn3",
      name = "Shown",
      posX = 460,
      posY = 200,
      components = {
        onlr = {
          paint = { color = { 0.3, 0.6, 0.95, 1 } },
          shape = { kind = "circle", radius = 30 },
          text = { align = "center", text = "Type below", width = 200 },
        },
        widgets = { paint = "sh0wn3", shape = "sh0wn3", text = "sh0wn3" },
      },
    },
    {
      id = "s1ze13",
      name = "Size",
      posX = 60,
      posY = 80,
      components = {
        onlr = {
          shape = { height = 20, width = 200 },
        },
        relay = { call = "grow", to = "sh0wn3" },
        suit = {
          slider = { max = 80, min = 5, value = 30 },
        },
      },
    },
    {
      id = "v1s113",
      name = "Visible",
      posX = 60,
      posY = 120,
      components = {
        onlr = {
          shape = { height = 24, width = 200 },
        },
        relay = { call = "show", to = "sh0wn3" },
        suit = {
          checkbox = { checked = true, text = "Show the circle" },
        },
      },
    },
    {
      id = "f1eld3",
      name = "Field",
      posX = 60,
      posY = 160,
      components = {
        onlr = {
          shape = { height = 26, width = 200 },
        },
        relay = { call = "say", to = "sh0wn3" },
        suit = {
          input = { text = "Hello" },
        },
      },
    },
    {
      id = "b4tt13",
      name = "Button",
      posX = 60,
      posY = 200,
      components = {
        onlr = {
          shape = { height = 28, width = 200 },
        },
        relay = { call = "say", to = "sh0wn3" },
        suit = {
          button = { text = "Say nothing" },
          theme = {
            active = { bg = { 0.9, 0.9, 0.3, 1 }, fg = { 0.1, 0.1, 0.1, 1 } },
            hovered = { bg = { 0.75, 0.45, 0.9, 1 }, fg = { 1, 1, 1, 1 } },
            normal = { bg = { 0.5, 0.25, 0.65, 1 }, fg = { 1, 1, 1, 1 } },
          },
        },
      },
    },
  },
}
