-- The gallery's top node: its screen draws every room at 640 by 360, scaled to the window, and its bar, over the
-- room, goes from room to room. Its mixer holds the volumes of the kinds of sound, for every room.
---@type onlr.NodeFile
return {
  format = 1,
  id = "t0p000",
  name = "Top",
  components = {
    smiti18n = {
      language = {},
    },
    gallery = {
      about = "b4r0ab",
      title = "b4r0t1",
    },
    text_effects = {},
    onlr = {
      audio = {
        mixer = {
          kinds = { { name = "music", volume = 1, single = true }, { name = "effects", volume = 1 } },
        },
      },
      screen = {
        height = 360,
        width = 640,
      },
    },
  },
  children = {
    {
      id = "b4r000",
      name = "Bar",
      z = 10,
      components = {
        onlr = {
          paint = {
            color = { 0.1, 0.1, 0.13, 0.9 },
          },
          shape = {
            height = 54,
            width = 640,
          },
        },
      },
      children = {
        {
          id = "b4r0pv",
          name = "Before",
          posX = 6,
          posY = 14,
          components = {
            onlr = {
              shape = { height = 24, width = 28 },
            },
            step = {
              by = -1,
            },
            suit = {
              button = { text = "<" },
            },
          },
        },
        {
          id = "b4r0nx",
          name = "After",
          posX = 38,
          posY = 14,
          components = {
            onlr = {
              shape = { height = 24, width = 28 },
            },
            step = {},
            suit = {
              button = { text = ">" },
            },
          },
        },
        {
          id = "b4r0t1",
          name = "Title",
          posX = 74,
          posY = 4,
          components = {
            onlr = {
              shape = { height = 18, width = 560 },
            },
            suit = {
              label = {},
            },
          },
        },
        {
          id = "b4r0ab",
          name = "About",
          posX = 74,
          posY = 22,
          components = {
            onlr = {
              shape = { height = 30, width = 560 },
            },
            suit = {
              label = { valign = "top" },
            },
          },
        },
      },
    },
  },
}
