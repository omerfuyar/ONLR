-- The input family of blocks (DESIGN 6.8): what LÖVE gives an ira-shader's effect function, and the engine's time (DESIGN 6.7).
-- graph.glsl names effect's arguments color, tex, uv and screen, and declares extern number time when a time block is used.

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
return {
  -- the colour of the drawn image at the place being drawn: a sprite's pixel, or white for a shape, which LÖVE draws with a
  -- white texture
  given("image", "Image", "color", "color", "Texel(tex, uv)"),
  -- that place in the image, from 0 to 1 across it
  given("uv", "UV", "uv", "vector", "uv"),
  -- the drawn thing's own colour, love.graphics.setColor's or a sprite's tint
  given("color", "Color", "color", "color", "color"),
  -- the place on the screen in pixels, from the top left, as LÖVE's screen_coords
  given("screen", "Screen", "position", "vector", "screen"),
  -- the seconds that the game has run (DESIGN 6.7)
  given("time", "Time", "seconds", "number", "time", "extern number time;"),
}
