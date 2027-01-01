-- The save sample's level: a player whose place, tags and coins are saved, two coins that stay taken, and a door that stays open.
---@type onlr.NodeFile
return {
  format = 1,
  id = "l3v3l0",
  name = "Level",
  children = {
    {
      id = "p1ay3r",
      name = "Player",
      tags = {
        "hero",
        "calm",
      },
      posX = 20,
      posY = 60,
      components = {
        player = {
          nextNode = "nodes/other.lua",
        },
        onlr = {
          saved = {
            properties = { "player.coins" },
            tags = true,
          },
          shape = { kind = "rectangle", width = 12, height = 12, origin = { x = 6, y = 6 } },
          paint = { color = { 0.3, 0.7, 1, 1 } },
        },
      },
    },
    {
      id = "c01n0a",
      name = "Coin A",
      posX = 70,
      posY = 60,
      components = {
        onlr = {
          saved = { place = false },
          shape = { kind = "circle", radius = 5 },
          paint = { color = { 1, 0.8, 0.2, 1 } },
        },
      },
    },
    {
      id = "c01n0b",
      name = "Coin B",
      posX = 100,
      posY = 60,
      components = {
        switch = {},
        onlr = {
          saved = { place = false, active = true },
          shape = { kind = "circle", radius = 5 },
          paint = { color = { 1, 0.8, 0.2, 1 } },
        },
      },
    },
    {
      id = "d00r00",
      name = "Door",
      posX = 140,
      posY = 60,
      components = {
        switch = {},
        onlr = {
          saved = { place = false, active = true },
          shape = { kind = "rectangle", width = 6, height = 30, origin = { x = 3, y = 15 } },
          paint = { color = { 0.6, 0.4, 0.2, 1 } },
        },
      },
    },
  },
}
