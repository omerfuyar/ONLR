-- SUIT: a suit.layout column with a nested row places widgets without hand-typed coordinates, rich-text marks style labels,
-- checkboxes and buttons, and a suit.theme gives a button its own colours.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m13",
  name = "Interface",
  components = {
    room = {
      about = "suit.layout arranges widgets in columns and rows, with rich-text marks on labels, checkboxes and buttons. A suit.theme gives a button colours of its own.",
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
      id = "m3nu13",
      name = "Menu",
      posX = 60,
      posY = 76,
      components = {
        onlr = {
          shape = { height = 150, width = 200 },
        },
        suit = {
          layout = { align = "stretch", direction = "column", gap = 12 },
        },
      },
      children = {
        {
          id = "h3ad13",
          name = "Heading",
          components = {
            suit = {
              label = { align = "left", text = "[color=#ffd966]Controls[/color] [wave amplitude=2]live[/wave]" },
            },
          },
        },
        {
          id = "s1ze13",
          name = "Size",
          components = {
            relay = { call = "grow", to = "sh0wn3" },
            suit = {
              slider = { max = 80, min = 5, value = 30 },
            },
          },
        },
        {
          id = "v1s113",
          name = "Visible",
          components = {
            relay = { call = "show", to = "sh0wn3" },
            suit = {
              checkbox = { checked = true, text = "Show the [color=#66b3ff]circle[/color]" },
            },
          },
        },
        {
          id = "f1eld3",
          name = "Field",
          components = {
            relay = { call = "say", to = "sh0wn3" },
            suit = {
              input = { text = "Hello" },
            },
          },
        },
        {
          id = "a6ts13",
          name = "Actions",
          components = {
            suit = {
              layout = { align = "stretch", direction = "row", gap = 8 },
            },
          },
          children = {
            {
              id = "b4tt13",
              name = "Button",
              components = {
                onlr = {
                  shape = { height = 28, width = 112 },
                },
                relay = { call = "say", to = "sh0wn3" },
                suit = {
                  button = { text = "[color=#ffe680]Say[/color] nothing" },
                  theme = {
                    active = { bg = { 0.9, 0.9, 0.3, 1 }, fg = { 0.1, 0.1, 0.1, 1 } },
                    hovered = { bg = { 0.75, 0.45, 0.9, 1 }, fg = { 1, 1, 1, 1 } },
                    normal = { bg = { 0.5, 0.25, 0.65, 1 }, fg = { 1, 1, 1, 1 } },
                  },
                },
              },
            },
            {
              id = "r3st13",
              name = "Reset",
              components = {
                onlr = {
                  shape = { height = 28, width = 80 },
                },
                relay = { call = "reset", to = "sh0wn3" },
                suit = {
                  button = { text = "Reset" },
                },
              },
            },
          },
        },
      },
    },
  },
}
