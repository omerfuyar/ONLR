-- anim8: balls of one sprite sheet that roll, and jump at a click.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m07",
  name = "Animation",
  components = {
    room = {
      about = "anim8.animation shows a sheet's frames in turn. A click plays jump once, then roll again. Marks on the jump's frames tell a script when it goes up and lands.",
      title = "Animation of a sprite sheet (anim8)",
    },
  },
  children = {
    {
      id = "r0ll71",
      name = "Ball",
      posX = 200,
      posY = 200,
      sclX = 4,
      sclY = 4,
      components = {
        anim8 = {
          animation = {
            animations = {
              { name = "roll", loop = true, frames = { { columns = "1-4", rows = "1", duration = 0.1 } } },
              {
                name = "jump",
                loop = false,
                frames = { { columns = "1-2", rows = "2", duration = 0.12, mark = "up" }, { columns = "3", rows = "2", duration = 0.12, mark = "land" } },
              },
            },
            grid = { frameHeight = 16, frameWidth = 16 },
          },
        },
        jumper = { label = "m4rk71" },
        onlr = {
          sprite = { image = "images/sheet.png", origin = { x = 8, y = 8 } },
        },
      },
    },
    {
      id = "m4rk71",
      name = "Mark",
      posX = 180,
      posY = 260,
      components = { onlr = { text = { font = { size = 16 }, text = "" } } },
    },
    {
      id = "r0ll72",
      name = "Slow ball",
      posX = 400,
      posY = 200,
      sclX = 4,
      sclY = 4,
      components = {
        anim8 = {
          animation = {
            animations = {
              { name = "roll", loop = true, frames = { { columns = "1-4", rows = "1", duration = 0.3 } } },
              {
                name = "jump",
                loop = false,
                frames = { { columns = "1-2", rows = "2", duration = 0.1, mark = "up" }, { columns = "3", rows = "2", duration = 0.6, mark = "land" } },
              },
            },
            grid = { frameHeight = 16, frameWidth = 16 },
          },
        },
        jumper = { label = "m4rk72" },
        onlr = {
          sprite = { color = { 0.6, 0.8, 1, 1 }, image = "images/sheet.png", origin = { x = 8, y = 8 } },
        },
      },
    },
    {
      id = "m4rk72",
      name = "Slow mark",
      posX = 380,
      posY = 260,
      components = { onlr = { text = { font = { size = 16 }, text = "" } } },
    },
  },
}
