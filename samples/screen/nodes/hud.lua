-- What the anchors' test spawns (DESIGN 10): a score, a bar, a background, a dialog with a button in its corner, and groups.
---@type onlr.NodeFile
return {
  format = 1,
  id = "hud000",
  name = "Hud",
  children = {
    {
      id = "back00",
      name = "Back",
      z = -1,
      components = {
        onlr = {
          anchor = {
            align = "stretch",
            safeArea = false,
            valign = "stretch",
          },
          shape = {},
        },
      },
    },
    {
      id = "score0",
      name = "Score",
      posX = -10,
      posY = 10,
      components = {
        onlr = {
          anchor = {
            align = "right",
          },
          shape = {
            height = 10,
            width = 40,
          },
        },
      },
    },
    {
      id = "heart0",
      name = "Hearts",
      posX = 5,
      posY = -5,
      components = {
        onlr = {
          anchor = {
            valign = "bottom",
          },
          shape = {
            height = 10,
            width = 30,
          },
        },
      },
    },
    {
      id = "bar000",
      name = "Bar",
      posX = 20,
      posY = -5,
      components = {
        onlr = {
          anchor = {
            align = "stretch",
            valign = "bottom",
          },
          shape = {
            height = 20,
            width = 50,
          },
        },
      },
    },
    {
      id = "dialog",
      name = "Dialog",
      components = {
        onlr = {
          anchor = {
            align = "center",
            valign = "middle",
          },
          shape = {
            height = 60,
            origin = { x = 50, y = 30 },
            width = 100,
          },
        },
      },
      children = {
        {
          id = "close0",
          name = "Close",
          posX = -4,
          posY = 4,
          components = {
            onlr = {
              anchor = {
                align = "right",
              },
              shape = {
                height = 10,
                width = 10,
              },
            },
          },
        },
      },
    },
    {
      id = "menu00",
      name = "Menu",
      posY = 20,
      components = {
        onlr = {
          anchor = {
            align = "center",
            valign = "middle",
          },
        },
      },
      children = {
        {
          id = "title0",
          name = "Title",
          posY = 10,
          components = {
            onlr = {
              anchor = {
                align = "center",
              },
              shape = {
                height = 10,
                width = 60,
              },
            },
          },
        },
      },
    },
    {
      id = "large0",
      name = "Large",
      sclX = 2,
      sclY = 2,
      children = {
        {
          id = "twice0",
          name = "Twice",
          posX = -10,
          posY = 10,
          components = {
            onlr = {
              anchor = {
                align = "right",
              },
              shape = {
                height = 10,
                width = 10,
              },
            },
          },
        },
      },
    },
  },
}
