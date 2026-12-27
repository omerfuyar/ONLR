-- LÖVE's sound: buttons that play sounds, music that a checkbox pauses, and a hum that moves from ear to ear, which a checkbox pauses with its node.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m12",
  name = "Sound",
  components = {
    room = {
      about = "audio.source, decoded whole or streamed, and audio.listener. The hum slides past the listener, from the left to the right. The slider sets the music's kind in the top node's audio.mixer. Pause the hum holds its sound and its slide.",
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
        audio = {
          listener = { distanceModel = "linearclamped" },
        },
        onlr = {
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
        audio = {
          source = { kind = "effects", sound = "sounds/beep.wav" },
        },
        onlr = {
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
        audio = {
          source = {
            autoPlay = true,
            kind = "music",
            looping = true,
            sound = { path = "sounds/song.wav", stream = true },
            volume = 0.3,
          },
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
        bouncer = { time = 3, to = { x = 400, y = 0 } },
        flux = { tweens = {} },
        onlr = {
          paint = { color = { 1, 0.85, 0.4, 1 } },
          shape = { kind = "circle", radius = 10 },
        },
        tick = { timers = {} },
      },
    },
  },
}
