-- Text with marks, and dialogue that types itself: onlr.text's marks, onlr.typing's speed, pauses, waits and sounds, and a
-- script that moves the lines on with Space. [ghost] and [pop] are registered by components/text_effects.lua on the top node.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m20",
  name = "Text",
  components = {
    room = {
      about = "Marks colour and move parts of a text; components/text_effects.lua adds ghost and pop. onlr.typing types the box's lines, with [[pause] and [[wait]; Space moves on.",
      title = "Text with marks, and typing",
    },
  },
  children = {
    {
      id = "m4rk20",
      name = "Marks",
      posX = 40,
      posY = 70,
      components = {
        onlr = {
          text = {
            font = { size = 24 },
            text = "[shake]shake[/shake]   [wave]wave[/wave]   [rainbow]rainbow[/rainbow]   [color=#ff7050]colour[/color]   [shake amplitude=1][wave amplitude=2 frequency=2][color=#80c0ff]all at once[/color][/wave][/shake]",
          },
        },
      },
    },
    {
      id = "0wn020",
      name = "Own marks",
      posX = 40,
      posY = 125,
      components = {
        onlr = {
          text = {
            color = { 0.75, 0.9, 1, 1 },
            font = { size = 24 },
            text = "[ghost]a ghost of your own[/ghost]   [ghost=12][rainbow]and a wilder one[/rainbow][/ghost]",
          },
        },
      },
    },
    {
      id = "b0x020",
      name = "Box",
      posX = 40,
      posY = 190,
      components = {
        onlr = {
          paint = { color = { 0.08, 0.1, 0.16, 0.9 } },
          shape = { height = 120, width = 560 },
        },
      },
      children = {
        {
          id = "b0rd20",
          name = "Border",
          components = {
            onlr = {
              paint = { color = { 0.5, 0.6, 0.85, 1 }, lineWidth = 2, mode = "line" },
              shape = { height = 120, width = 560 },
            },
          },
        },
        {
          id = "l1ne20",
          name = "Line",
          posX = 18,
          posY = 14,
          components = {
            dialogue = {
              hint = "h1nt20",
              lines = {
                "Welcome, [color=#ffd040]traveller[/color]![pause=0.4] This box types itself,[pause=0.3] with a blip for each letter.[wait] It waited for Space there.",
                "Marks move parts of a line: [shake]shaking[/shake], [wave]waving[/wave], [rainbow]a rainbow[/rainbow], and [fade time=0.6]letters that fade in[/fade].",
                "[speed=0.3]Slowly...[/speed][pause=0.5] [speed=3]or very fast, as the speed mark says![/speed]",
                "[voice=sounds/beep.wav]Another voice for another speaker,[/voice] and back to the blip.",
                "And an effect of your own: [pop]each letter pops in as it is typed.[/pop]",
              },
            },
            onlr = {
              text = {
                font = { size = 16 },
                text = "Welcome, [color=#ffd040]traveller[/color]! Press [wave]Space[/wave].",
                width = 524,
              },
              typing = { autoPlay = false, kind = "effects", sound = "sounds/blip.wav" },
            },
          },
        },
        {
          id = "h1nt20",
          name = "Hint",
          posX = 470,
          posY = 92,
          components = {
            onlr = {
              text = { color = { 0.7, 0.8, 1, 1 }, text = "[wave amplitude=2 frequency=1.5]Space[/wave]" },
            },
          },
        },
      },
    },
  },
}
