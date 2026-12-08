-- Translation: texts that hold ids, which smiti18n.language on the top node turns into the chosen language's texts, and
-- buttons that choose it.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m22",
  name = "Language",
  components = {
    room = {
      about = "Each text holds an id; smiti18n.language on the top node gives the engine its texts in languages/. The buttons change the language, and every text follows.",
      title = "Translation",
    },
  },
  children = {
    {
      id = "gr33t2",
      name = "Greeting",
      posX = 40,
      posY = 80,
      components = {
        onlr = { text = { font = { size = 28 }, text = "language.greeting" } },
      },
    },
    {
      id = "b0dy22",
      name = "Body",
      posX = 40,
      posY = 130,
      components = {
        onlr = { text = { font = { size = 16 }, text = "language.body", width = 560 } },
      },
    },
    {
      id = "c0unt2",
      name = "Count",
      posX = 40,
      posY = 200,
      components = {
        counted = {},
        onlr = { text = { font = { size = 16 }, color = { 1, 0.85, 0.3, 1 } } },
      },
    },
    {
      id = "suit22",
      name = "Suit",
      posX = 40,
      posY = 240,
      components = {
        suit = {
          label = { height = 24, text = "language.button", width = 260 },
        },
      },
    },
    {
      id = "en0022",
      name = "English",
      posX = 40,
      posY = 300,
      components = {
        speak = { language = "en" },
        suit = { button = { height = 28, text = "English", width = 120 } },
      },
    },
    {
      id = "de0022",
      name = "Deutsch",
      posX = 170,
      posY = 300,
      components = {
        speak = { language = "de" },
        suit = { button = { height = 28, text = "Deutsch", width = 120 } },
      },
    },
    {
      id = "tr0022",
      name = "Turkce",
      posX = 300,
      posY = 300,
      components = {
        speak = { language = "tr" },
        suit = { button = { height = 28, text = "Türkçe", width = 120 } },
      },
    },
  },
}
