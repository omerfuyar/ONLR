-- An ira-shader of a gradient property (DESIGN 6.7, 6.8): the drawn place's colour along its ramp, from left to right, which
-- the node sets in steps of red and blue; the test reads both halves.
---@type onlr.Graph
return {
  format = 1,
  properties = {
    {
      default = {
        blend = "smooth",
        stops = {
          { color = { 0, 0, 0, 1 }, position = 0 },
          { color = { 1, 1, 1, 1 }, position = 1 },
        },
      },
      kind = "gradient",
      name = "ramp",
    },
  },
  blocks = {
    {
      id = "0utput",
      type = "output.color",
      x = 480,
      y = 0,
      inputs = {
        color = "gr4d00.color",
      },
    },
    {
      id = "r4mp00",
      type = "property.get",
      x = 0,
      y = 0,
      values = {
        name = "ramp",
      },
    },
    {
      id = "gr4d00",
      type = "pattern.gradient",
      x = 240,
      y = 0,
      inputs = {
        ramp = "r4mp00.value",
      },
    },
  },
}
