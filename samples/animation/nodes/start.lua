-- The anim8 package's sample: three balls of one sprite sheet. The first rolls, as its first animation does; the second
-- starts with a jump, named by first, which plays once and stops on its last frame; the third walks the end of the first
-- row, then the start of the second, whose frames show longer.
---@type onlr.NodeFile
return {
  format = 1,
  id = "an1m00",
  name = "Start",
  children = {
    {
      id = "r0ller",
      name = "Roller",
      posX = 40,
      posY = 60,
      components = {
        anim8 = {
          animation = {
            animations = {
              {
                frames = {
                  {
                    columns = "1-4",
                    duration = 0.1,
                    rows = "1",
                  },
                },
                loop = true,
                name = "roll",
              },
              {
                frames = {
                  {
                    columns = "1-3",
                    duration = 0.1,
                    rows = "2",
                  },
                },
                loop = false,
                name = "jump",
              },
            },
            frameHeight = 16,
            frameWidth = 16,
          },
        },
        onlr = {
          sprite = {
            image = "images/sheet.png",
            origin = {
              x = 8,
              y = 8,
            },
          },
        },
        probe = {},
      },
    },
    {
      id = "jump3r",
      name = "Jumper",
      posX = 80,
      posY = 60,
      components = {
        anim8 = {
          animation = {
            animations = {
              {
                frames = {
                  {
                    columns = "1-4",
                    duration = 0.1,
                    rows = "1",
                  },
                },
                loop = true,
                name = "roll",
              },
              {
                frames = {
                  {
                    columns = "4-1",
                    duration = 0.2,
                    rows = "2",
                  },
                },
                loop = false,
                name = "jump",
              },
            },
            first = "jump",
            frameHeight = 16,
            frameWidth = 16,
          },
        },
        onlr = {
          sprite = {
            image = "images/sheet.png",
            origin = {
              x = 8,
              y = 8,
            },
          },
        },
        probe = {},
      },
    },
    {
      id = "wa1ker",
      name = "Walker",
      posX = 120,
      posY = 60,
      components = {
        anim8 = {
          animation = {
            animations = {
              {
                frames = {
                  {
                    columns = "3-4",
                    duration = 0.1,
                    rows = "1",
                  },
                  {
                    columns = "1-2",
                    duration = 0.3,
                    rows = "2",
                  },
                },
                loop = true,
                name = "walk",
              },
            },
            frameHeight = 16,
            frameWidth = 16,
          },
        },
        onlr = {
          sprite = {
            image = "images/sheet.png",
            origin = {
              x = 8,
              y = 8,
            },
          },
        },
        probe = {},
      },
    },
  },
}
