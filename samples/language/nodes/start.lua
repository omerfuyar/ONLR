-- The language sample's level: texts by their ids, one that only English has, one that no language has, and one with marks.
---@type onlr.NodeFile
return {
  format = 1,
  id = "l3v3l0",
  name = "Level",
  children = {
    {
      id = "st4rt0",
      name = "Start",
      posX = 10,
      posY = 40,
      components = {
        onlr = { text = { text = "menu.start" } },
      },
    },
    {
      id = "0n1y00",
      name = "Only",
      posX = 10,
      posY = 60,
      components = {
        onlr = { text = { text = "menu.onlyEnglish" } },
      },
    },
    {
      id = "m1ss00",
      name = "Missing",
      posX = 10,
      posY = 80,
      components = {
        onlr = { text = { text = "menu.nowhere" } },
      },
    },
    {
      id = "st0ry0",
      name = "Story",
      posX = 10,
      posY = 100,
      components = {
        onlr = { text = { text = "story.line" } },
      },
    },
  },
}
