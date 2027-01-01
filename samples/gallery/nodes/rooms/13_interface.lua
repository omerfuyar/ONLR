-- SUIT: a suit.layout column with a nested row places widgets without hand-typed coordinates, rich-text marks style labels,
-- checkboxes and buttons, and a suit.theme gives the buttons pictures. suit.focus lets the keys and a gamepad use the menu, and
-- an onlr.anchor keeps the score and the hint at their sides of the screen. The menu's picture stretches, its corners do not. With Fit, the
-- menu is as large as what it holds, and its row of colors scrolls.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m13",
  name = "Interface",
  components = {
    room = {
      about = "suit.layout arranges the widgets and scrolls the colors, suit.theme gives the buttons pictures, suit.focus lets keys use them, and onlr.anchor keeps the score and the hint at their sides.",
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
        },
        widgets = { paint = "sh0wn3", shape = "sh0wn3", text = "sa1d13" },
      },
      children = {
        {
          id = "sa1d13",
          name = "Said",
          posX = -100,
          posY = 86,
          components = {
            onlr = {
              text = { align = "center", text = "Type in the menu", width = 200 },
            },
          },
        },
      },
    },
    {
      id = "m3nu13",
      name = "Menu",
      posX = 48,
      posY = 76,
      components = {
        onlr = {
          paint = { edge = 8, image = "images/panel.png" },
          shape = { height = 176, width = 232 },
        },
        suit = {
          focus = {},
          layout = {
            align = "stretch",
            direction = "column",
            fit = true,
            gap = 12,
            padding = { x = 16, y = 14 },
          },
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
          id = "c0l013",
          name = "Colors",
          components = {
            onlr = {
              shape = { height = 32, width = 200 },
            },
            suit = {
              layout = { align = "start", direction = "row", gap = 6, scroll = true },
            },
          },
          children = {
            {
              id = "r3dd13",
              name = "Red",
              components = {
                onlr = {
                  shape = { height = 24, width = 56 },
                },
                suit = {
                  button = { text = "Red" },
                  theme = { normal = { bg = { 0.85, 0.3, 0.3, 1 }, fg = { 0.1, 0.1, 0.12, 1 } } },
                },
                swatch = { to = "sh0wn3" },
              },
            },
            {
              id = "0rng13",
              name = "Orange",
              components = {
                onlr = {
                  shape = { height = 24, width = 56 },
                },
                suit = {
                  button = { text = "Orange" },
                  theme = { normal = { bg = { 0.9, 0.55, 0.2, 1 }, fg = { 0.1, 0.1, 0.12, 1 } } },
                },
                swatch = { to = "sh0wn3" },
              },
            },
            {
              id = "y3ll13",
              name = "Yellow",
              components = {
                onlr = {
                  shape = { height = 24, width = 56 },
                },
                suit = {
                  button = { text = "Yellow" },
                  theme = { normal = { bg = { 0.9, 0.8, 0.3, 1 }, fg = { 0.1, 0.1, 0.12, 1 } } },
                },
                swatch = { to = "sh0wn3" },
              },
            },
            {
              id = "gr3n13",
              name = "Green",
              components = {
                onlr = {
                  shape = { height = 24, width = 56 },
                },
                suit = {
                  button = { text = "Green" },
                  theme = { normal = { bg = { 0.35, 0.7, 0.4, 1 }, fg = { 0.1, 0.1, 0.12, 1 } } },
                },
                swatch = { to = "sh0wn3" },
              },
            },
            {
              id = "b1ue13",
              name = "Blue",
              components = {
                onlr = {
                  shape = { height = 24, width = 56 },
                },
                suit = {
                  button = { text = "Blue" },
                  theme = { normal = { bg = { 0.3, 0.6, 0.95, 1 }, fg = { 0.1, 0.1, 0.12, 1 } } },
                },
                swatch = { to = "sh0wn3" },
              },
            },
            {
              id = "v10l13",
              name = "Violet",
              components = {
                onlr = {
                  shape = { height = 24, width = 56 },
                },
                suit = {
                  button = { text = "Violet" },
                  theme = { normal = { bg = { 0.6, 0.4, 0.9, 1 }, fg = { 0.1, 0.1, 0.12, 1 } } },
                },
                swatch = { to = "sh0wn3" },
              },
            },
            {
              id = "p1nk13",
              name = "Pink",
              components = {
                onlr = {
                  shape = { height = 24, width = 56 },
                },
                suit = {
                  button = { text = "Pink" },
                  theme = { normal = { bg = { 0.9, 0.45, 0.7, 1 }, fg = { 0.1, 0.1, 0.12, 1 } } },
                },
                swatch = { to = "sh0wn3" },
              },
            },
          },
        },
        {
          id = "a6ts13",
          name = "Actions",
          components = {
            suit = {
              layout = { align = "stretch", direction = "row", gap = 8 },
              theme = {
                edge = 5,
                hovered = { image = "images/button_over.png" },
                normal = { fg = { 1, 1, 1, 1 }, image = "images/button.png" },
              },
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
    {
      id = "sc0r13",
      name = "Score",
      posX = -12,
      posY = 64,
      components = {
        onlr = {
          anchor = { align = "right" },
          text = { text = "Score 120" },
        },
      },
    },
    {
      id = "h1nt13",
      name = "Hint",
      posY = -12,
      components = {
        onlr = {
          anchor = { align = "center", valign = "bottom" },
          text = { align = "center", text = "Arrows and Enter, or a gamepad, use the menu", width = 400 },
        },
      },
    },
  },
}
