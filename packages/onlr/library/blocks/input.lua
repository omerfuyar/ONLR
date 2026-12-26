-- The input family of blocks (DESIGN 6.8): what LÖVE gives an ira-shader's effect function, and what the engine fills, time and dpiscale
-- (DESIGN 6.7).
-- graph.glsl names effect's arguments color, tex, uv and screen, and declares extern number time when a time block is used.
-- Sample Image reads an image at a place: the drawn one, tex, when no wire gives a property's.

-- A block of an ira-shader that gives one value of GLSL's, an argument of effect or an extern.
local function given(name, label, output, kind, code, declares)
  return {
    declares = declares,
    name = name,
    label = label,
    graphs = { "shader" },
    inputs = {},
    outputs = { { name = output, kind = kind } },
    build = function()
      return code
    end,
  }
end

---@type onlr.BlockType[]
local types = {
  -- the colour of the drawn image at the place being drawn: a sprite's pixel, or white for a shape, which LÖVE draws with a
  -- white texture
  given("image", "Drawn Pixel", "color", "color", "Texel(tex, uv)"),
  -- that place in the image, from 0 to 1 across it
  given("uv", "UV", "uv", "vector", "uv"),
  -- the drawn thing's own colour, love.graphics.setColor's or a sprite's tint
  given("color", "Tint", "color", "color", "color"),
  -- the place on the screen in the game's pixels, from the top left: LÖVE's screen_coords, which count the screen's own, by how many of
  -- those each of the game's is (DESIGN 6.7)
  given("screen", "Screen", "position", "vector", "(screen / dpiscale)", "extern number dpiscale;"),
  -- the seconds that the game has run (DESIGN 6.7)
  given("time", "Time", "seconds", "number", "time", "extern number time;"),
  -- another image's colour at a place, or the drawn one's at a moved place, as a wave or an outline reads it (DESIGN 6.8)
  {
    name = "sample",
    label = "Sample Image",
    graphs = { "shader" },
    inputs = {
      { name = "image", kind = "image", given = "tex", givenLabel = "the drawn one" },
      { name = "uv", kind = "vector", given = "uv", givenLabel = "the drawn place" },
    },
    outputs = { { name = "color", kind = "color" } },
    build = function(ctx)
      return ("Texel(%s, %s)"):format(ctx.inputs.image, ctx.inputs.uv)
    end,
  },
}

-- what each type does, which the editor shows as its block's tooltip and its entry's in the list of blocks (DESIGN 13.9)
local DOCS = {
  image = "The color of the sprite's pixel being drawn, or white on a shape. LÖVE gives it for each pixel: nothing sets it",
  uv = "Where in the sprite the pixel being drawn is, from 0, 0 at its top left to 1, 1 at its bottom right",
  color = "The color that the game draws with, love.graphics.setColor's or the node's tint. LÖVE gives it: nothing in the graph sets it",
  screen = "Where on the screen the pixel being drawn is, in the game's pixels from the top left",
  time = "The seconds since the game started: with Sin, something that moves",
  sample = "The color of an image at a place: the drawn one when no wire gives one, so a moved UV makes waves, shakes and outlines",
}
for _, t in ipairs(types) do
  t.doc = t.doc or DOCS[t.name]
end

return types
