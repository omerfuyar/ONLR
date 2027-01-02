-- LÖVE's sound: buttons that play sounds, music that a checkbox pauses, and a hum that moves from ear to ear, which a checkbox pauses with its node.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m12",
  name = "Sound",
  components = {
    room = {
      about = "The hum slides past the listener, and each step sounds a little different. The songs are of a kind that plays one at a time, so they fade over, and the slider sets their volume.",
      title = "Sound (love.audio)",
    },
  },
  children = {
    {
      id = "e4rs12",
      name = "Ears",
      posX = 320,
      posY = 260,
      components = {
        onlr = {
          audio = {
            listener = { distanceModel = "linearclamped" },
          },
          paint = { color = { 0.6, 0.85, 1, 1 }, mode = "line" },
          shape = { kind = "circle", radius = 14 },
        },
      },
    },
    {
      id = "b33p12",
      name = "Beep",
      posX = 60,
      posY = 80,
      components = {
        onlr = {
          audio = {
            source = { kind = "effects", sound = "sounds/beep.wav" },
          },
          shape = { height = 28, width = 140 },
        },
        player = { sound = "b33p12" },
        suit = {
          button = { text = "Play a beep" },
        },
      },
    },
    {
      id = "mus1c2",
      name = "Music",
      components = {
        onlr = {
          audio = {
            source = {
              autoPlay = true,
              fade = 1,
              kind = "music",
              looping = true,
              sound = { path = "sounds/song.wav", stream = true },
              volume = 0.3,
            },
          },
        },
      },
    },
    {
      id = "b0ss12",
      name = "Boss song",
      components = {
        onlr = {
          audio = {
            source = {
              fade = 1,
              kind = "music",
              looping = true,
              part = { loopFrom = 0.5 },
              sound = { path = "sounds/boss.wav", stream = true },
              volume = 0.4,
            },
          },
        },
      },
    },
    {
      id = "st3p12",
      name = "Steps",
      posX = 230,
      posY = 80,
      components = {
        onlr = {
          audio = {
            source = {
              kind = "effects",
              sound = "sounds/blip.wav",
              variation = {
                more = { { chance = 0.3, sound = "sounds/beep.wav" } },
                pitch = 0.2,
                volume = 0.3,
              },
            },
          },
          shape = { height = 28, width = 140 },
        },
        player = { sound = "st3p12" },
        suit = {
          button = { text = "Take a step" },
        },
      },
    },
    {
      id = "c4lm12",
      name = "Play the calm song",
      posX = 430,
      posY = 80,
      components = {
        onlr = {
          shape = { height = 28, width = 160 },
        },
        player = { over = false, sound = "mus1c2" },
        suit = {
          button = { text = "Calm song" },
        },
      },
    },
    {
      id = "b0sb12",
      name = "Play the boss song",
      posX = 430,
      posY = 130,
      components = {
        onlr = {
          shape = { height = 28, width = 160 },
        },
        player = { over = false, sound = "b0ss12" },
        suit = {
          button = { text = "Boss song" },
        },
      },
    },
    {
      id = "sw1tc2",
      name = "Music on",
      posX = 60,
      posY = 130,
      components = {
        onlr = {
          shape = { height = 28, width = 140 },
        },
        suit = {
          checkbox = { checked = true, text = "Music" },
        },
        switch = { target = "mus1c2" },
      },
    },
    {
      id = "v0lum2",
      name = "Music volume",
      posX = 220,
      posY = 136,
      components = {
        onlr = {
          shape = { height = 16, width = 160 },
        },
        suit = {
          slider = { value = 1 },
        },
        volume = { kind = "music" },
      },
    },
    {
      id = "p4use2",
      name = "Pause the hum",
      posX = 60,
      posY = 180,
      components = {
        onlr = {
          shape = { height = 28, width = 160 },
        },
        suit = {
          checkbox = { checked = false, text = "Pause the hum" },
        },
        switch = { pause = true, target = "h0m012" },
      },
    },
    {
      id = "h0m012",
      name = "Hum",
      posX = 120,
      posY = 260,
      components = {
        bouncer = { time = 3, to = { x = 400, y = 0 } },
        flux = { tweens = {} },
        onlr = {
          audio = {
            source = {
              autoPlay = true,
              kind = "effects",
              looping = true,
              place = {
                attenuation = { max = 500, reference = 60 },
                positional = true,
              },
              sound = "sounds/hum.wav",
              volume = 0.6,
            },
          },
          paint = { color = { 1, 0.85, 0.4, 1 } },
          shape = { kind = "circle", radius = 10 },
        },
        tick = { timers = {} },
      },
    },
  },
}
