-- The moonshine package's sample: a red square under a node that shades its nodes as one picture through moonshine's
-- desaturate, at a place that is not the window's corner.
---@type onlr.NodeFile
return {
  format = 1,
  id = "eff000",
  name = "Start",
  children = {
    {
      id = "sc3ne0",
      name = "Effects",
      posX = 40,
      posY = 30,
      components = {
        onlr = {
          shader = {
            covers = "picture",
            passes = {
              { shader = "packages/moonshine/effects/desaturate.glsl", values = { strength = 1 } },
            },
          },
        },
      },
      children = {
        {
          id = "squ4re",
          name = "Square",
          components = {
            onlr = {
              paint = {
                color = { 1, 0, 0, 1 },
              },
              shape = {
                height = 10,
                width = 10,
              },
            },
          },
        },
      },
    },
  },
}
