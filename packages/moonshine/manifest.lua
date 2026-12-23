-- The package's manifest. Data only: the editor reads it, and the game never loads it.
---@type onlr.Package
return {
  format = 1,
  name = "moonshine",
  description = "Screen effects as shader files: blur, glow, CRT, vignette, and more",
  -- The package's own version, which grows when ONLR changes the package, and the licence of ONLR's files in it.
  version = "0.4.1",
  license = "0BSD",
  -- The library that its shaders come from. ONLR's ports, in effects/, are GLSL files that onlr.shader's passes take, and
  -- library/ holds moonshine's licence; library/ONLR.md says how they were made. moonshine names no version: this is its
  -- last commit.
  library = {
    version = "d39271e",
    commit = "d39271e0c000e2fedbc2e3ad286b78b5a5146065",
    source = "https://github.com/vrld/moonshine",
    license = "MIT",
  },
  -- The effects that onlr.shader's Add effect offers, each the passes that it adds at once (DESIGN 11.11).
  effects = {
    {
      name = "Blur",
      description = "Softens the picture, across and down",
      items = {
        { shader = "packages/moonshine/effects/blur.glsl", values = { direction = { 1, 0 }, sigma = 2 } },
        { shader = "packages/moonshine/effects/blur.glsl", values = { direction = { 0, 1 }, sigma = 2 } },
      },
    },
    {
      name = "Box blur",
      description = "A cheaper, blockier blur, across and down",
      items = {
        { shader = "packages/moonshine/effects/boxblur.glsl", values = { direction = { 1, 0 } } },
        { shader = "packages/moonshine/effects/boxblur.glsl", values = { direction = { 0, 1 } } },
      },
    },
    {
      name = "Glow",
      description = "Makes what is bright shine around it; needs Covers set to picture",
      items = {
        { shader = "packages/moonshine/effects/glow-bright.glsl" },
        { shader = "packages/moonshine/effects/blur.glsl", values = { direction = { 1, 0 }, sigma = 5 } },
        { shader = "packages/moonshine/effects/blur.glsl", values = { direction = { 0, 1 }, sigma = 5 } },
        { shader = "packages/moonshine/effects/nodes.glsl", blend = "add" },
      },
    },
    { name = "Chromatic split", description = "Splits red and blue apart", items = { { shader = "packages/moonshine/effects/chromasep.glsl" } } },
    { name = "Colour grade", description = "Multiplies each colour", items = { { shader = "packages/moonshine/effects/colorgrade.glsl" } } },
    { name = "CRT", description = "Bends the picture as an old curved screen", items = { { shader = "packages/moonshine/effects/crt.glsl" } } },
    { name = "Desaturate", description = "Takes the colour away", items = { { shader = "packages/moonshine/effects/desaturate.glsl" } } },
    { name = "Game Boy", description = "Four greens by brightness", items = { { shader = "packages/moonshine/effects/dmg.glsl" } } },
    { name = "Film grain", description = "Moving grain, as on film", items = { { shader = "packages/moonshine/effects/filmgrain.glsl" } } },
    { name = "God rays", description = "Rays of light through what is bright", items = { { shader = "packages/moonshine/effects/godsray.glsl" } } },
    { name = "Pixelate", description = "Big square pixels", items = { { shader = "packages/moonshine/effects/pixelate.glsl" } } },
    { name = "Posterize", description = "Few colours, in bands", items = { { shader = "packages/moonshine/effects/posterize.glsl" } } },
    { name = "Scanlines", description = "Dark lines across, as an old screen", items = { { shader = "packages/moonshine/effects/scanlines.glsl" } } },
    { name = "Sketch", description = "Shakes each pixel a little, as a pencil", items = { { shader = "packages/moonshine/effects/sketch.glsl" } } },
    { name = "Vignette", description = "Darkens the edges", items = { { shader = "packages/moonshine/effects/vignette.glsl" } } },
  },
}
