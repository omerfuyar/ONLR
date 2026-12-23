-- Saving the game: onlr.saved on the player keeps its place and its coins, on each coin that it stays taken, and on the status its
-- text; the saver script writes and reads them with the binser package's save.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m21",
  name = "Save",
  components = {
    bump = { world = {} },
    room = {
      about = "onlr.saved keeps the player's place and coins, and the coins that were taken. Arrows move; S saves, L loads, R starts again.",
      title = "Saving the game",
    },
    saver = {
      room = "nodes/rooms/21_save.lua",
      status = "st4t21",
    },
  },
  children = {
    {
      id = "p1ay21",
      name = "Player",
      posX = 80,
      posY = 220,
      tags = { "player" },
      components = {
        arrows = {},
        bump = {
          body = {},
        },
        keeper = {
          label = "c0un21",
        },
        onlr = {
          saved = {
            properties = { "keeper.coins" },
          },
          shape = { height = 48 },
          sprite = { image = "images/player.png" },
        },
      },
    },
    {
      id = "c01n21",
      name = "Coin",
      posX = 240,
      posY = 220,
      components = {
        bump = {
          body = { solid = false },
        },
        onlr = {
          saved = { place = false },
          shape = { height = 16, width = 16 },
          sprite = { image = "images/coin.png" },
        },
        pickup = {},
      },
    },
    {
      id = "c01n22",
      name = "Coin 2",
      posX = 360,
      posY = 160,
      components = {
        bump = {
          body = { solid = false },
        },
        onlr = {
          saved = { place = false },
          shape = { height = 16, width = 16 },
          sprite = { image = "images/coin.png" },
        },
        pickup = {},
      },
    },
    {
      id = "c01n23",
      name = "Coin 3",
      posX = 480,
      posY = 260,
      components = {
        bump = {
          body = { solid = false },
        },
        onlr = {
          saved = { place = false },
          shape = { height = 16, width = 16 },
          sprite = { image = "images/coin.png" },
        },
        pickup = {},
      },
    },
    {
      id = "c0un21",
      name = "Count",
      posX = 40,
      posY = 80,
      components = {
        onlr = {
          text = { font = { size = 20 }, text = "Coins: 0" },
        },
      },
    },
    {
      id = "st4t21",
      name = "Status",
      posX = 40,
      posY = 110,
      components = {
        onlr = {
          saved = {
            place = false,
            properties = { "onlr.text.text" },
          },
          text = { font = { size = 16 }, color = { 0.7, 0.8, 1, 1 }, text = "Nothing saved yet: press S" },
        },
      },
    },
  },
}
