-- The language sample's top node: the game's language, and a title that outlives the levels.
---@type onlr.NodeFile
return {
  format = 1,
  id = "t0p000",
  name = "Top",
  components = {
    hud = {},
    smiti18n = {
      language = {},
    },
  },
  children = {
    {
      id = "t1t1e0",
      name = "Title",
      posX = 10,
      posY = 10,
      components = {
        onlr = {
          text = { text = "menu.title" },
        },
        hud = {
          tips = { "hud.tips.jump", "hud.tips.run" },
        },
      },
    },
  },
}
