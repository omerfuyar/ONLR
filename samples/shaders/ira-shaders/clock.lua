-- The ira-shader of effects/clock.glsl: a red as bright as the part of a second that the game has run, from the engine's time.
---@type onlr.Graph
return {
  format = 1,
  blocks = {
    {
      id = "0utput",
      type = "output.color",
      x = 720,
      y = 0,
      inputs = {
        color = "c0mb1n.xyzw",
      },
    },
    {
      id = "c0mb1n",
      type = "math.combine",
      x = 480,
      y = 0,
      inputs = {
        x = "fr4ct0.result",
      },
    },
    {
      id = "fr4ct0",
      type = "math.fract",
      x = 240,
      y = 0,
      inputs = {
        value = "t1me00.seconds",
      },
    },
    {
      id = "t1me00",
      type = "input.time",
      x = 0,
      y = 0,
    },
  },
}
