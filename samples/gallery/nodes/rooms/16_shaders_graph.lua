-- onlr.shader with ira-shaders: graphs of blocks that build GLSL when the game loads them (DESIGN 6.8).
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m1g",
  name = "Ira-shaders",
  components = {
    room = {
      about = "An ira-shader is a graph of blocks that builds GLSL when the game loads it. Bands mixes a colour in, in bands that move with time down each thing, a sprite or a shape, as uv crosses both, which a GLSL function of the gallery's shared/bands.glsl gives; its properties are values in the inspector. A click turns the hero's bands off and on.",
      title = "Ira-shaders (graphs)",
    },
  },
  children = {
    {
      id = "ig01x0",
      name = "Hero",
      posX = 200,
      posY = 200,
      sclX = 4,
      sclY = 4,
      components = {
        bands = {},
        onlr = {
          shader = { passes = { { shader = "ira-shaders/bands.lua" } } },
          sprite = { image = "images/player.png", origin = { x = 16, y = 24 } },
        },
      },
    },
    {
      id = "ig02x0",
      name = "Disc",
      posX = 440,
      posY = 200,
      components = {
        onlr = {
          paint = { color = { 0.3, 0.6, 0.95, 1 } },
          shader = { passes = { { shader = "ira-shaders/bands.lua", values = { amount = 1, tint = { 0.2, 1, 0.6, 1 } } } } },
          shape = { kind = "circle", radius = 60 },
        },
      },
    },
  },
}
