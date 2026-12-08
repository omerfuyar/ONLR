-- An ira-shader of curves (DESIGN 6.7, 6.8): red is the drawn place's x through a curve property, which the node sets, and green
-- through a Curve block's own curve, built into the code; the test reads both along the square.
---@type onlr.Graph
return {
  format = 1,
  properties = {
    {
      default = {
        { x = 0, y = 0 },
        { x = 1, y = 1 },
      },
      kind = "curve",
      name = "bend",
    },
  },
  blocks = {
    {
      id = "0utput",
      type = "output.color",
      x = 720,
      y = 0,
      inputs = {
        color = "c0mb00.xyzw",
      },
    },
    {
      id = "b3nd00",
      type = "property.get",
      x = 0,
      y = 0,
      values = {
        name = "bend",
      },
    },
    {
      id = "c0mb00",
      type = "math.combine",
      x = 480,
      y = 0,
      inputs = {
        x = "cvp000.value",
        y = "cv0wn0.value",
      },
    },
    {
      id = "cv0wn0",
      type = "math.curve",
      x = 240,
      y = 160,
      values = {
        curve = {
          { blend = "steps", x = 0, y = 0.2 },
          { slope = 0, x = 0.5, y = 0.8 },
          { x = 1, y = 1 },
        },
      },
    },
    {
      id = "cvp000",
      type = "math.curve",
      x = 240,
      y = 0,
      inputs = {
        curve = "b3nd00.value",
      },
    },
  },
}
