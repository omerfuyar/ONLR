-- Ira-scripts: a graph of blocks that is a component type, built into Lua when the game loads it (DESIGN 6.8).
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m1s",
  name = "Ira-scripts",
  components = {
    room = {
      about = "An ira-script is a graph of blocks that the engine builds into a script. Spinner turns its node at its speed, and turns each child by its index; a click sets its speed the other way. A plain script beside it reads its count. Lamp grows and shrinks each half second, by an Every, and a click echoes a second later, by a Delay, which the count shows. Mover walks by baton's move pair, the arrows, WASD or a stick: Get Component gives the input, its get the pair's x and y, Combine a vector, Multiply it by the speed and the frame's time, and Move By, a function of the graph's own, adds it to the node's pos, by Get Node Field, Add and Set Node Field: a double click on it shows them. At its start, Match finds its room in its title, and Replace writes the title with a capital, and a call of LÖVE's love.math.random, in its form random(min, max) that the block's dropdown chose, rolls a die, which the count shows too.",
      title = "Ira-scripts (graphs)",
    },
  },
  children = {
    {
      id = "sp1nn0",
      name = "Spinner",
      posX = 320,
      posY = 190,
      components = {
        onlr = {
          paint = { color = { 0.95, 0.75, 0.3, 1 } },
          shape = { kind = "circle", radius = 14 },
        },
        spinner = { speed = 0.8 },
      },
      children = {
        {
          id = "sp1n01",
          name = "First",
          posX = 60,
          components = {
            onlr = {
              paint = { color = { 0.9, 0.35, 0.4, 1 } },
              shape = { height = 24, origin = { x = 12, y = 12 }, width = 24 },
            },
          },
        },
        {
          id = "sp1n02",
          name = "Second",
          posX = 110,
          components = {
            onlr = {
              paint = { color = { 0.35, 0.8, 0.5, 1 } },
              shape = { height = 24, origin = { x = 12, y = 12 }, width = 24 },
            },
          },
        },
        {
          id = "sp1n03",
          name = "Third",
          posX = 160,
          components = {
            onlr = {
              paint = { color = { 0.35, 0.6, 0.95, 1 } },
              shape = { height = 24, origin = { x = 12, y = 12 }, width = 24 },
            },
          },
        },
      },
    },
    {
      id = "l4mp00",
      name = "Lamp",
      posX = 540,
      posY = 190,
      components = {
        lamp = {},
        onlr = {
          paint = { color = { 1, 0.9, 0.45, 1 } },
          shape = { kind = "circle", radius = 18 },
        },
      },
    },
    {
      id = "m0v3r0",
      name = "Mover",
      posX = 120,
      posY = 190,
      components = {
        baton = {
          input = {
            controls = {
              { name = "left", sources = "key:left, key:a, axis:leftx-, button:dpleft" },
              { name = "right", sources = "key:right, key:d, axis:leftx+, button:dpright" },
              { name = "up", sources = "key:up, key:w, axis:lefty-, button:dpup" },
              { name = "down", sources = "key:down, key:s, axis:lefty+, button:dpdown" },
            },
            pairs = {
              { name = "move", left = "left", right = "right", up = "up", down = "down" },
            },
          },
        },
        mover = {},
        onlr = {
          paint = { color = { 0.55, 0.85, 0.95, 1 } },
          shape = { height = 28, origin = { x = 14, y = 14 }, width = 28 },
        },
      },
    },
    {
      id = "fl1ps0",
      name = "Count",
      posX = 40,
      posY = 320,
      components = {
        flips = { lamp = "l4mp00", spinner = "sp1nn0" },
        onlr = {
          text = { color = { 0.6, 0.85, 1, 1 }, width = 560 },
        },
      },
    },
  },
}
