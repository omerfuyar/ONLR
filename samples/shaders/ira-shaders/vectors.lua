-- The vector blocks and the toggles of an ira-shader, as an ira-script's (DESIGN 6.8): red is the length of a vector at length
-- 1, green the angle of a vector turned a quarter turn, divided by pi, and blue Not of And, of 1 and 0.
---@type onlr.Graph
return {
  format = 1,
  blocks = {
    {
      id = "0utput",
      type = "output.color",
      x = 960,
      y = 0,
      inputs = {
        color = "c0mb1n.xyzw",
      },
    },
    {
      id = "4nd000",
      type = "math.and",
      x = 480,
      y = 280,
      values = {
        a = 1,
        b = 0,
      },
    },
    {
      id = "4ngle0",
      type = "math.angle",
      x = 480,
      y = 140,
      inputs = {
        value = "r0tate.result",
      },
    },
    {
      id = "c0mb1n",
      type = "math.combine",
      x = 720,
      y = 0,
      inputs = {
        x = "l3ngth.result",
        y = "mult00.result",
        z = "n0t000.result",
      },
    },
    {
      id = "l3ngth",
      type = "math.length",
      x = 480,
      y = 0,
      inputs = {
        value = "n0rmal.result",
      },
    },
    {
      id = "mult00",
      type = "math.multiply",
      x = 720,
      y = 140,
      inputs = {
        a = "4ngle0.result",
      },
      values = {
        b = 0.31830988618379,
      },
    },
    {
      id = "n0rmal",
      type = "math.normalize",
      x = 240,
      y = 0,
      inputs = {
        value = "v3ct0r.xy",
      },
    },
    {
      id = "n0t000",
      type = "math.not",
      x = 720,
      y = 280,
      inputs = {
        value = "4nd000.result",
      },
    },
    {
      id = "r0tate",
      type = "math.rotate",
      x = 240,
      y = 140,
      values = {
        angle = 1.5707963267949,
        value = { 1, 0 },
      },
    },
    {
      id = "v3ct0r",
      type = "math.combine",
      x = 0,
      y = 0,
      values = {
        x = 3,
        y = 4,
      },
    },
  },
}
