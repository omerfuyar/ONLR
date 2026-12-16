-- A line of dialogue that types itself, with a sound and a wait, and a text with marks beside it.
---@type onlr.NodeFile
return {
  format = 1,
  id = "t3xt00",
  name = "Start",
  children = {
    {
      id = "d1alog",
      name = "Dialogue",
      posX = 4,
      posY = 4,
      components = {
        listener = {},
        onlr = {
          text = { text = "Hi[pause=0.5] you.[wait] [speed=2]Bye[/speed]!" },
          typing = { sound = "sounds/blip.wav", soundEvery = 1, speed = 10 },
        },
      },
    },
    {
      id = "m4rks0",
      name = "Marks",
      posX = 4,
      posY = 60,
      components = {
        onlr = {
          text = { text = "[color=#ff0000]RED[/color] [wave]wave[/wave]" },
        },
      },
    },
  },
}
