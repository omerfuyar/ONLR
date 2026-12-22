-- The audio package's sample: a mixer of the kinds music and effects; the ears at the window's middle; music that streams and
-- loops, a source with stream on; a beep, an effect, that a script plays; and a hum to the right that plays from its node's place.
---@type onlr.NodeFile
return {
  format = 1,
  id = "au0d00",
  name = "Start",
  children = {
    {
      id = "m1x000",
      name = "Mixer",
      components = {
        audio = {
          mixer = {
            kinds = {
              { name = "music", volume = 0.5 },
              { name = "effects", volume = 1 },
            },
            master = 0.5,
          },
        },
      },
    },
    {
      id = "e4rs00",
      name = "Ears",
      posX = 80,
      posY = 60,
      components = {
        audio = {
          listener = {
            distanceModel = "linearclamped",
          },
        },
      },
    },
    {
      id = "s0ng00",
      name = "Song",
      components = {
        audio = {
          source = {
            autoPlay = true,
            kind = "music",
            looping = true,
            sound = { path = "sounds/song.wav", stream = true },
            volume = 0.4,
          },
        },
      },
    },
    {
      id = "b33p00",
      name = "Beep",
      components = {
        audio = {
          source = {
            kind = "effects",
            sound = "sounds/beep.wav",
          },
        },
        probe = {},
      },
    },
    {
      id = "hum000",
      name = "Hum",
      posX = 280,
      posY = 60,
      components = {
        audio = {
          source = {
            autoPlay = true,
            looping = true,
            place = {
              attenuation = { max = 400, reference = 50 },
              positional = true,
            },
            sound = "sounds/hum.wav",
          },
        },
      },
    },
  },
}
