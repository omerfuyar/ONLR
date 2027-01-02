-- Makes the samples' small assets: PNG files that LÖVE's ImageData writes, and short WAV files.
-- Run it from the repository's folder: love .github/scripts/assets
-- The files are committed, so this runs again only when an asset changes.

local function write(path, bytes)
  local file = assert(io.open(path, "wb"))
  file:write(bytes)
  file:close()
end

-- An image of one colour, drawn by a function that says which pixels are inside the shape.
local function image(path, width, height, color, inside)
  local data = love.image.newImageData(width, height)
  data:mapPixel(function(x, y)
    if not inside or inside(x + 0.5, y + 0.5) then
      return color[1], color[2], color[3], color[4] or 1
    end
    return 0, 0, 0, 0
  end)
  write(path, data:encode("png"):getString())
end

local function circle(cx, cy, radius)
  return function(x, y)
    return (x - cx) ^ 2 + (y - cy) ^ 2 <= radius ^ 2
  end
end

local function u16(n)
  return string.char(n % 256, math.floor(n / 256) % 256)
end

local function u32(n)
  return u16(n % 65536) .. u16(math.floor(n / 65536))
end

-- A WAV file of 16 bits, from a function that gives each sample from -1 to 1: of one channel, or of two, the same.
local function wav(path, seconds, wave, channels)
  channels = channels or 1
  local rate = 11025
  local samples = {}
  for i = 0, math.floor(seconds * rate) - 1 do
    local value = math.max(-1, math.min(1, wave(i / rate)))
    for _ = 1, channels do
      samples[#samples + 1] = u16(math.floor(value * 32767) % 65536)
    end
  end
  local body = table.concat(samples)
  write(path, "RIFF" .. u32(36 + #body) .. "WAVEfmt " .. u32(16) .. u16(1) .. u16(channels) .. u32(rate) .. u32(rate * 2 * channels)
    .. u16(2 * channels) .. u16(16) .. "data" .. u32(#body) .. body)
end

local function tone(frequency, seconds)
  return function(t)
    return math.sin(t * frequency * 2 * math.pi) * 0.4 * math.min(1, (seconds - t) * 20)
  end
end

function love.load()
  os.execute("mkdir -p samples/properties/images samples/properties/sounds samples/coinrun/images samples/coinrun/sounds samples/speed/images samples/loading/images samples/drawing/images samples/animation/images samples/tilemap/images samples/audio/sounds samples/text/sounds samples/gallery/sounds samples/paths/images samples/gallery/images packages/suit/images")

  image("samples/properties/images/dot.png", 4, 4, { 1, 0, 0 })
  wav("samples/properties/sounds/beep.wav", 0.05, tone(880, 0.05))
  wav("samples/audio/sounds/beep.wav", 0.1, tone(660, 0.1))
  wav("samples/audio/sounds/hum.wav", 0.5, tone(110, 0.5))
  wav("samples/audio/sounds/song.wav", 1, tone(330, 1))
  wav("samples/audio/sounds/wide.wav", 0.2, tone(440, 0.2), 2)
  -- a blip for each letter that onlr.typing types
  wav("samples/text/sounds/blip.wav", 0.04, tone(990, 0.04))
  wav("samples/gallery/sounds/blip.wav", 0.04, tone(990, 0.04))
  wav("samples/gallery/sounds/boss.wav", 1.5, function(t)
    -- a rising beep for 0.5 s, its intro, then four low notes that loop
    if t < 0.5 then
      return math.sin(2 * math.pi * (200 + 300 * t) * t) * 0.3 * math.min(1, t * 10, (0.5 - t) * 10)
    end
    local note = math.floor((t - 0.5) * 4)
    local at = (t - 0.5) * 4 - note
    return math.sin(2 * math.pi * ({ 110, 110, 147, 131 })[note + 1] * t) * 0.5 * (1 - at) * math.min(1, at * 20)
  end)

  image("samples/loading/images/one.png", 2, 2, { 1, 0, 0 })
  image("samples/loading/images/two.png", 2, 2, { 0, 1, 0 })
  image("samples/loading/images/three.png", 2, 2, { 0, 0, 1 })

  image("samples/drawing/images/red.png", 8, 8, { 1, 0, 0 })

  image("samples/speed/images/dot.png", 4, 4, { 1, 1, 1 }, circle(2, 2, 2))

  -- the gallery's window, a shadows.light's cookie: four panes that let the light through, in a frame that blocks it
  image("samples/gallery/images/window.png", 32, 32, { 1, 1, 1 }, function(x, y)
    local function pane(v)
      return v > 3 and v < 29 and math.abs(v - 16) > 1.5
    end
    return pane(x) and pane(y)
  end)
  image("samples/coinrun/images/player.png", 32, 48, { 0.3, 0.5, 0.9 })
  image("samples/coinrun/images/shadow.png", 32, 8, { 0, 0, 0, 0.4 }, function(x, y)
    return ((x - 16) / 16) ^ 2 + ((y - 4) / 4) ^ 2 <= 1
  end)
  image("samples/coinrun/images/coin.png", 16, 16, { 1, 0.8, 0.1 }, circle(8, 8, 8))
  image("samples/coinrun/images/glint.png", 4, 4, { 1, 1, 1 }, circle(2, 2, 2))
  image("samples/coinrun/images/flag.png", 8, 12, { 0.9, 0.2, 0.2 }, function(x, y)
    return x <= 2 or y <= 6
  end)
  wav("samples/coinrun/sounds/jump.wav", 0.12, function(t)
    return math.sin(t * (400 + t * 3000) * 2 * math.pi) * 0.4 * math.min(1, (0.12 - t) * 20)
  end)
  -- The theme: four notes, which the music loops.
  wav("samples/coinrun/sounds/theme.wav", 1.2, function(t)
    local notes = { 262, 330, 392, 330 }
    local note = notes[math.floor(t / 0.3) % 4 + 1]
    return math.sin(t * note * 2 * math.pi) * 0.25 * math.min(1, (0.3 - t % 0.3) * 20)
  end)

  -- A sprite sheet of two rows of four frames, 16 pixels square: a ball that rolls across each frame, red in the first
  -- row and blue in the second, and lighter in each column.
  local sheet = love.image.newImageData(64, 32)
  sheet:mapPixel(function(x, y)
    local column, row = math.floor(x / 16), math.floor(y / 16)
    local cx, cy = column * 16 + 4 + column * 2 + 0.5, row * 16 + 8
    if (x + 0.5 - cx) ^ 2 + (y + 0.5 - cy) ^ 2 > 16 then
      return 0, 0, 0, 0
    end
    local light = 0.4 + column * 0.2
    return row == 0 and light or 0.2, 0.2, row == 1 and light or 0.2, 1
  end)
  write("samples/animation/images/sheet.png", sheet:encode("png"):getString())

  -- A small hero, 16 pixels square, as Aseprite would save it (DESIGN 6.9): of a palette, with a layer for the legs under one for the body, and
  -- the tags idle, two slow frames, and walk, four quick ones. Each letter is a color: . none, o outline, s skin, h hat, r shirt, b trousers.
  local COLORS = { o = 1, s = 2, h = 3, r = 4, b = 5 }
  local BODY = {
    ".....oooo.....", "....ohhhho....", "...ohhhhhhoo..", "...oooooooohh.", "....osssoso...", "....ossssso...", ".....ossso....",
    "....orrrro....", "...osrrrrso...", "...osrrrrso...", "....orrrro....",
  }
  local LEGS = {
    { "....obbbbo....", "....obobbo....", "....oo..oo...." },
    { "....obbbbo....", "...obbobbo....", "...oo....oo..." },
    { "....obbbbo....", ".....obbo.....", ".....oooo....." },
    { "....obbbbo....", "....obbobbo...", "...oo....oo..." },
  }
  local function art(rows)
    local bytes = {}
    for _, row in ipairs(rows) do
      for x = 1, 14 do
        bytes[#bytes + 1] = string.char(COLORS[row:sub(x, x)] or 0)
      end
    end
    return { width = 14, height = #rows, pixels = table.concat(bytes), x = 1 }
  end
  local function part(rows, layer, y)
    local cel = art(rows)
    cel.layer, cel.y = layer, y
    return cel
  end
  local hero = {
    width = 16, height = 16, depth = 8, layers = { { name = "Legs" }, { name = "Body" } },
    palette = { { 0, 0, 0, 0 }, { 34, 32, 52 }, { 238, 195, 154 }, { 217, 87, 99 }, { 99, 155, 255 }, { 91, 110, 225 } },
    tags = { { name = "idle", from = 1, to = 2 }, { name = "walk", from = 3, to = 6 } },
    frames = {
      { ms = 500, cels = { part(LEGS[1], 0, 12), part(BODY, 1, 1) } },
      { ms = 500, cels = { { layer = 0, link = 1, x = 1, y = 12 }, part(BODY, 1, 2) } },
    },
  }
  for i = 1, 4 do
    hero.frames[i + 2] = { ms = 120, cels = { part(LEGS[i], 0, 12), part(BODY, 1, i % 2 == 0 and 2 or 1) } }
  end
  local file = assert(loadfile("samples/animation/drawing.lua"))()(hero, function(pixels)
    return love.data.compress("string", "zlib", pixels)
  end)
  write("samples/animation/images/hero.aseprite", file)
  write("samples/gallery/images/hero.aseprite", file)

  -- A tileset of two tiles, 16 pixels square: red, then blue.
  local tiles = love.image.newImageData(32, 16)
  tiles:mapPixel(function(x)
    if x < 16 then
      return 1, 0, 0, 1
    end
    return 0, 0, 1, 1
  end)
  write("samples/tilemap/images/tiles.png", tiles:encode("png"):getString())

  -- The pathfinding tilesets: ground, a wall, a swamp, a road and thorns, in a row of tiles of a size, each inset by a pixel
  -- of dark ground, as the paths sample's and the gallery's Paths room's tilesets take them (DESIGN 11.18).
  local TERRAIN = { { 0.2, 0.24, 0.2 }, { 0.45, 0.45, 0.5 }, { 0.25, 0.4, 0.3 }, { 0.55, 0.45, 0.3 }, { 0.5, 0.2, 0.3 } }
  local function terrain(path, size, count)
    local data = love.image.newImageData(size * count, size)
    data:mapPixel(function(x, y)
      local kind, inner = math.floor(x / size), x % size
      if inner == 0 or inner == size - 1 or y == 0 or y == size - 1 then
        return 0.12, 0.14, 0.12, 1
      end
      local color = TERRAIN[kind + 1]
      return color[1], color[2], color[3], 1
    end)
    write(path, data:encode("png"):getString())
  end
  terrain("samples/paths/images/terrain.png", 10, 5)
  terrain("samples/gallery/images/terrain.png", 24, 4)

  -- The pictures of the gallery's menu, which stretch while their corners keep their size (DESIGN 10.1): a box with round corners and a border,
  -- lighter at its top.
  local function box(path, size, radius, border, top, bottom)
    local function inside(x, y, by)
      local cx, cy = math.max(radius, math.min(size - radius, x)), math.max(radius, math.min(size - radius, y))
      return (x - cx) ^ 2 + (y - cy) ^ 2 <= (radius - by) ^ 2
    end
    local data = love.image.newImageData(size, size)
    data:mapPixel(function(px, py)
      local x, y = px + 0.5, py + 0.5
      if not inside(x, y, 0) then
        return 0, 0, 0, 0
      elseif not inside(x, y, 2) then
        return border[1], border[2], border[3], 1
      end
      local color = y < size / 2 and top or bottom
      return color[1], color[2], color[3], 1
    end)
    write(path, data:encode("png"):getString())
  end
  box("samples/gallery/images/panel.png", 24, 8, { 0.45, 0.4, 0.6 }, { 0.17, 0.16, 0.24 }, { 0.17, 0.16, 0.24 })
  box("samples/gallery/images/button.png", 16, 5, { 0.55, 0.4, 0.2 }, { 0.5, 0.33, 0.16 }, { 0.42, 0.27, 0.13 })
  box("samples/gallery/images/button_over.png", 16, 5, { 1, 0.85, 0.4 }, { 0.68, 0.46, 0.2 }, { 0.6, 0.39, 0.17 })

  -- The picture that stands for the author's own on suit's part Picture button (DESIGN 11.13): a sun over two hills, each pixel the middle of
  -- 16 looks, so the edges are soft.
  local SKY, SUN, FAR, NEAR = { 0.3, 0.33, 0.4 }, { 0.95, 0.85, 0.55 }, { 0.42, 0.47, 0.56 }, { 0.58, 0.64, 0.74 }
  local SIZE, ROUND = 64, 8
  local function look(x, y)
    local cx, cy = math.max(ROUND, math.min(SIZE - ROUND, x)), math.max(ROUND, math.min(SIZE - ROUND, y))
    if (x - cx) ^ 2 + (y - cy) ^ 2 > ROUND ^ 2 then
      return nil
    elseif y > 30 + math.abs(x - 24) * 0.9 then
      return NEAR
    elseif y > 24 + math.abs(x - 46) * 0.9 then
      return FAR
    end
    return (x - 18) ^ 2 + (y - 17) ^ 2 <= 36 and SUN or SKY
  end
  local picture = love.image.newImageData(SIZE, SIZE)
  picture:mapPixel(function(px, py)
    local r, g, b, a = 0, 0, 0, 0
    for i = 0, 15 do
      local color = look(px + (i % 4 + 0.5) / 4, py + (math.floor(i / 4) + 0.5) / 4)
      if color then
        r, g, b, a = r + color[1], g + color[2], b + color[3], a + 1
      end
    end
    if a == 0 then
      return 0, 0, 0, 0
    end
    return r / a, g / a, b / a, a / 16
  end)
  write("packages/suit/images/picture.png", picture:encode("png"):getString())

  love.event.quit(0)
end
