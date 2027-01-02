-- Reads an Aseprite file, .aseprite or .ase (DESIGN 6.9): its frames as one sheet, the seconds that each shows, and its tags as animations.
-- It is written after the format's description, docs/ase-file-specs.md of Aseprite, and is given the function that unpacks zlib's data, so
-- the engine, its thread and the editor read a file with this one.

local ffi = require("ffi")

local aseprite = {}

-- The empty pixels between two frames of the sheet, so a frame that is drawn larger takes no colour of its neighbour.
local GAP = 1
-- A sheet's frames stand in rows of about this many pixels, but of so many frames at least. How many stand in a row follows from a frame's width
-- alone, so a frame stays at its place in the sheet, which a sprite's quad may name, when the file gets more frames.
local ROW, LEAST = 512, 4
-- The widest and the highest image that graphics cards take.
local LARGEST = 16384
---The name of the one animation of a file without tags.
aseprite.ALL = "all"

---What a file holds beside its pixels. A frame stands in the sheet as onlr.animation's grid cuts it.
---@class onlr.Drawing
---@field width integer a frame's, in pixels
---@field height integer
---@field count integer how many frames it has
---@field columns integer how many frames stand beside each other in the sheet
---@field spacing integer the pixels between two frames
---@field times number[] the seconds that each frame shows
---@field tags { name: string, frames: integer[] }[] its tags, each with its frames' numbers as they play; one named all without any

---@class onlr.aseprite.Layer
---@field index integer from 0, as cels name it
---@field level integer how deep it is in groups
---@field shows boolean
---@field background boolean
---@field group boolean
---@field mode integer
---@field opacity number 0 to 1
---@field tileset integer?
---@field children onlr.aseprite.Layer[]

---@class onlr.aseprite.Cel
---@field x integer
---@field y integer
---@field opacity number 0 to 1
---@field z integer
---@field kind integer
---@field width integer in pixels, or in tiles
---@field height integer
---@field data string its pixels, or its tiles
---@field masks integer[]? of a tile's number, and of its flips across, down and over the diagonal

---Whether a path names an Aseprite file.
---@param path string
---@return boolean
function aseprite.is(path)
  path = path:lower()
  return path:match("%.aseprite$") ~= nil or path:match("%.ase$") ~= nil
end

-- Numbers, from a place counted from 0. One past the end raises an error, which read tells as a file that is cut short.

local function u8(data, at)
  return (data:byte(at + 1)) + 0
end

local function u16(data, at)
  local a, b = data:byte(at + 1, at + 2)
  return a + b * 256
end

local function i16(data, at)
  local n = u16(data, at)
  return n >= 32768 and n - 65536 or n
end

local function u32(data, at)
  local a, b, c, d = data:byte(at + 1, at + 4)
  return a + b * 256 + c * 65536 + d * 16777216
end

local function text(data, at)
  return data:sub(at + 3, at + 2 + u16(data, at))
end

-- Chunks

-- The data of pixels or tiles, unpacked, and as long as it says it is, as it is read without looking at its end.
local function unpacked(file, packed, length)
  local data = file.inflate(packed)
  if type(data) ~= "string" or #data < length then
    error("its pixels are cut short", 0)
  end
  return data
end

local chunks = {}

-- A colour of the palette, in the order of its bytes in memory.
local function color(r, g, b, a)
  return r + g * 256 + b * 65536 + a * 16777216
end

-- The palette from the chunks of old files, which newer files hold too, beside the new one.
local function oldPalette(scale)
  return function(file, data, at)
    if file.newPalette then
      return
    end
    local index, place = 0, at + 2
    for _ = 1, u16(data, at) do
      index = index + u8(data, place)
      local count = u8(data, place + 1)
      place = place + 2
      for _ = 1, count == 0 and 256 or count do
        file.palette[index] = color(u8(data, place) * scale, u8(data, place + 1) * scale, u8(data, place + 2) * scale, 255)
        index, place = index + 1, place + 3
      end
    end
  end
end
chunks[0x0004], chunks[0x0011] = oldPalette(1), oldPalette(4)

chunks[0x2019] = function(file, data, at)
  file.newPalette = true
  -- the frames before keep the colours that they had
  local palette = {}
  for i, c in pairs(file.palette) do
    palette[i] = c
  end
  local place = at + 20
  for i = u32(data, at + 4), math.min(u32(data, at + 8), 65535) do
    palette[i] = color(u8(data, place + 2), u8(data, place + 3), u8(data, place + 4), u8(data, place + 5))
    place = place + 6 + (u16(data, place) % 2 == 1 and 2 + u16(data, place + 6) or 0)
  end
  file.palette = palette
end

chunks[0x2004] = function(file, data, at)
  local flags, kind = u16(data, at), u16(data, at + 2)
  local group = kind == 1
  local knows = bit.band(file.flags, group and 2 or 1) ~= 0
  ---@type onlr.aseprite.Layer
  local layer = {
    index = #file.layers, level = u16(data, at + 4), group = group, children = {},
    -- a reference layer is there to draw over, and is in no picture
    shows = bit.band(flags, 1) ~= 0 and bit.band(flags, 64) == 0, background = bit.band(flags, 8) ~= 0,
    mode = (knows or not group) and u16(data, at + 10) or 0, opacity = knows and u8(data, at + 12) / 255 or 1,
    tileset = kind == 2 and u32(data, at + 18 + u16(data, at + 16)) or nil,
  }
  file.layers[#file.layers + 1] = layer
  -- it is in the last group of the level above
  file.groups[layer.level + 1] = layer
  local parent = layer.level > 0 and file.groups[layer.level] or file.root
  parent.children[#parent.children + 1] = layer
end

chunks[0x2005] = function(file, data, at, ending)
  local layer, kind = u16(data, at), u16(data, at + 7)
  ---@type onlr.aseprite.Cel
  local cel = { x = i16(data, at + 2), y = i16(data, at + 4), opacity = u8(data, at + 6) / 255, z = i16(data, at + 9), kind = kind, width = 0, height = 0, data = "" }
  local cels = file.frames[#file.frames].cels
  if kind == 1 then
    local linked = file.frames[u16(data, at + 16) + 1]
    local from = linked and linked.cels[layer]
    if not from then
      return
    end
    cel.kind, cel.width, cel.height, cel.data, cel.masks = from.kind, from.width, from.height, from.data, from.masks
  else
    cel.width, cel.height = u16(data, at + 16), u16(data, at + 18)
    local count = cel.width * cel.height
    if kind == 0 then
      cel.data = data:sub(at + 21, at + 20 + count * file.bytes)
      assert(#cel.data == count * file.bytes)
    elseif kind == 2 then
      cel.data = unpacked(file, data:sub(at + 21, ending), count * file.bytes)
    elseif kind == 3 then
      cel.masks = { u32(data, at + 22), u32(data, at + 26), u32(data, at + 30), u32(data, at + 34) }
      cel.data = unpacked(file, data:sub(at + 49, ending), count * 4)
    else
      return
    end
  end
  cels[layer] = cel
end

chunks[0x2018] = function(file, data, at)
  local place = at + 10
  for _ = 1, u16(data, at) do
    local from, to, direction = u16(data, place) + 1, math.min(u16(data, place + 2) + 1, file.count), u8(data, place + 4)
    local tag = { name = text(data, place + 17), frames = {} }
    local back = direction == 1 or direction == 3
    for n = back and to or from, back and from or to, back and -1 or 1 do
      tag.frames[#tag.frames + 1] = n
    end
    -- there and back: neither the last frame nor the first shows twice as it comes round
    for i = direction >= 2 and #tag.frames - 1 or 1, 2, -1 do
      tag.frames[#tag.frames + 1] = tag.frames[i]
    end
    file.tags[#file.tags + 1] = tag.frames[1] and tag or nil
    place = place + 19 + #tag.name
  end
end

chunks[0x2023] = function(file, data, at)
  local flags, count, width, height = u32(data, at + 4), u32(data, at + 8), u16(data, at + 12), u16(data, at + 14)
  local place = at + 34 + u16(data, at + 32) + (bit.band(flags, 1) ~= 0 and 8 or 0)
  -- the tiles of another file are not looked for
  if bit.band(flags, 2) ~= 0 then
    file.tilesets[u32(data, at)] = { count = count, width = width, height = height,
      data = unpacked(file, data:sub(place + 5, place + 4 + u32(data, place)), count * width * height * file.bytes) }
  end
end

-- Blending, of colours from 0 to 1 that are not multiplied by their alpha, as W3C's Compositing and Blending describes it, by the
-- format's numbers: b is what is below, s the layer's.

local function hard(b, s)
  return s <= 0.5 and 2 * b * s or b + (2 * s - 1) - b * (2 * s - 1)
end

local CHANNEL = {
  [1] = function(b, s) return b * s end,
  [2] = function(b, s) return b + s - b * s end,
  [3] = function(b, s) return hard(s, b) end,
  [4] = math.min,
  [5] = math.max,
  [6] = function(b, s) return b == 0 and 0 or s >= 1 and 1 or math.min(1, b / (1 - s)) end,
  [7] = function(b, s) return b >= 1 and 1 or s <= 0 and 0 or 1 - math.min(1, (1 - b) / s) end,
  [8] = hard,
  [9] = function(b, s)
    if s <= 0.5 then
      return b - (1 - 2 * s) * b * (1 - b)
    end
    local d = b <= 0.25 and ((16 * b - 12) * b + 4) * b or math.sqrt(b)
    return b + (2 * s - 1) * (d - b)
  end,
  [10] = function(b, s) return math.abs(b - s) end,
  [11] = function(b, s) return b + s - 2 * b * s end,
  [16] = function(b, s) return math.min(1, b + s) end,
  [17] = function(b, s) return math.max(0, b - s) end,
  [18] = function(b, s) return b == 0 and 0 or b >= s and 1 or b / s end,
}

local function lightness(r, g, b)
  return 0.3 * r + 0.59 * g + 0.11 * b
end

local function saturation(r, g, b)
  return math.max(r, g, b) - math.min(r, g, b)
end

-- A colour with another's lightness, its parts brought back into 0 to 1.
local function lit(r, g, b, l)
  local d = l - lightness(r, g, b)
  r, g, b = r + d, g + d, b + d
  local least, most = math.min(r, g, b), math.max(r, g, b)
  if least < 0 then
    local k = l / (l - least)
    r, g, b = l + (r - l) * k, l + (g - l) * k, l + (b - l) * k
  end
  if most > 1 then
    local k = (1 - l) / (most - l)
    r, g, b = l + (r - l) * k, l + (g - l) * k, l + (b - l) * k
  end
  return r, g, b
end

-- A colour with another's saturation.
local function saturated(r, g, b, s)
  local least, most = math.min(r, g, b), math.max(r, g, b)
  if most <= least then
    return 0, 0, 0
  end
  local k = s / (most - least)
  return (r - least) * k, (g - least) * k, (b - least) * k
end

local WHOLE = {
  [12] = function(br, bg, bb, sr, sg, sb)
    local r, g, b = saturated(sr, sg, sb, saturation(br, bg, bb))
    return lit(r, g, b, lightness(br, bg, bb))
  end,
  [13] = function(br, bg, bb, sr, sg, sb)
    local r, g, b = saturated(br, bg, bb, saturation(sr, sg, sb))
    return lit(r, g, b, lightness(br, bg, bb))
  end,
  [14] = function(br, bg, bb, sr, sg, sb) return lit(sr, sg, sb, lightness(br, bg, bb)) end,
  [15] = function(br, bg, bb, sr, sg, sb) return lit(br, bg, bb, lightness(sr, sg, sb)) end,
}

-- Draws a pixel over one of a canvas.
---@param canvas any bytes, red, green, blue and alpha of each pixel
---@param at integer the pixel's first byte
---@param mode integer
local function blend(canvas, at, r, g, b, a, mode)
  if a <= 0 then
    return
  end
  local below = canvas[at + 3] / 255
  if below == 0 or a >= 1 and mode == 0 then
    canvas[at], canvas[at + 1], canvas[at + 2], canvas[at + 3] = r, g, b, math.floor(a * 255 + 0.5)
    return
  end
  local br, bg, bb = canvas[at], canvas[at + 1], canvas[at + 2]
  if mode ~= 0 then
    local mr, mg, mb
    local each, whole = CHANNEL[mode], WHOLE[mode]
    if each then
      mr, mg, mb = each(br / 255, r / 255), each(bg / 255, g / 255), each(bb / 255, b / 255)
    elseif whole then
      mr, mg, mb = whole(br / 255, bg / 255, bb / 255, r / 255, g / 255, b / 255)
    else
      mr, mg, mb = r / 255, g / 255, b / 255
    end
    r, g, b = r + (mr * 255 - r) * below, g + (mg * 255 - g) * below, b + (mb * 255 - b) * below
  end
  local over = a + below * (1 - a)
  local k = a / over
  canvas[at] = math.floor(br + (r - br) * k + 0.5)
  canvas[at + 1] = math.floor(bg + (g - bg) * k + 0.5)
  canvas[at + 2] = math.floor(bb + (b - bb) * k + 0.5)
  canvas[at + 3] = math.floor(over * 255 + 0.5)
end

-- Frames

-- A function that gives the pixel at a place of a cel's or a tileset's data, red, green, blue and alpha. The cel or the tileset keeps the data.
local function pixels(file, data, palette, background)
  local bytes = ffi.cast("const uint8_t *", data)
  if file.bytes == 4 then
    return function(i)
      return bytes[i * 4], bytes[i * 4 + 1], bytes[i * 4 + 2], bytes[i * 4 + 3]
    end
  elseif file.bytes == 2 then
    return function(i)
      local v = bytes[i * 2]
      return v, v, v, bytes[i * 2 + 1]
    end
  end
  local clear = not background and file.clear or -1
  return function(i)
    local index = bytes[i]
    local c = index ~= clear and palette[index]
    if not c then
      return 0, 0, 0, 0
    end
    return c % 256, math.floor(c / 256) % 256, math.floor(c / 65536) % 256, math.floor(c / 16777216)
  end
end

-- Draws a cel's tiles: each is a tile's number and its flips, the one over the diagonal made first.
local function drawTiles(file, canvas, cel, layer, palette, opacity)
  local set = file.tilesets[layer.tileset]
  if not set then
    return
  end
  local of = pixels(file, set.data, palette, layer.background)
  local masks, mode = assert(cel.masks), layer.mode
  for i = 0, cel.width * cel.height - 1 do
    local tile = u32(cel.data, i * 4)
    local id = bit.band(tile, masks[1])
    local across, down, turned = bit.band(tile, masks[2]) ~= 0, bit.band(tile, masks[3]) ~= 0, bit.band(tile, masks[4]) ~= 0
    local left, top = cel.x + i % cel.width * set.width, cel.y + math.floor(i / cel.width) * set.height
    -- the number 0 is the empty tile
    for p = 0, id > 0 and id < set.count and set.width * set.height - 1 or -1 do
      local px, py = p % set.width, math.floor(p / set.width)
      local x, y = left + px, top + py
      if x >= 0 and y >= 0 and x < file.width and y < file.height then
        px, py = across and set.width - 1 - px or px, down and set.height - 1 - py or py
        if turned and px < set.height and py < set.width then
          px, py = py, px
        end
        local r, g, b, a = of((id * set.height + py) * set.width + px)
        blend(canvas, (y * file.width + x) * 4, r, g, b, a / 255 * opacity, mode)
      end
    end
  end
end

local function drawCel(file, canvas, cel, layer, palette)
  local opacity = cel.opacity * layer.opacity
  if cel.kind == 3 then
    return drawTiles(file, canvas, cel, layer, palette, opacity)
  end
  local of, mode = pixels(file, cel.data, palette, layer.background), layer.mode
  for y = math.max(0, -cel.y), math.min(cel.height, file.height - cel.y) - 1 do
    local row, into = y * cel.width, ((y + cel.y) * file.width + cel.x) * 4
    for x = math.max(0, -cel.x), math.min(cel.width, file.width - cel.x) - 1 do
      local r, g, b, a = of(row + x)
      blend(canvas, into + x * 4, r, g, b, a / 255 * opacity, mode)
    end
  end
end

-- What a group draws, in a list: its layers, and those of the groups in it, except that a group with an opacity or a mode of its own is
-- drawn alone first, then as one.
---@param frame { cels: table<integer, onlr.aseprite.Cel>, palette: table }
local function plan(frame, group, list)
  for _, layer in ipairs(group.children) do
    if not layer.shows then
      -- neither it nor what it holds
    elseif layer.group and layer.opacity == 1 and layer.mode == 0 then
      plan(frame, layer, list)
    else
      local cel = frame.cels[layer.index]
      if layer.group or cel then
        -- a cel's z moves it over as many layers, or under them
        local z = cel and cel.z or 0
        list[#list + 1] = { layer = layer, cel = cel, order = layer.index + z, z = z }
      end
    end
  end
  return list
end

local function drawGroup(file, canvas, frame, group)
  local list = plan(frame, group, {})
  table.sort(list, function(a, b)
    if a.order ~= b.order then
      return a.order < b.order
    end
    return a.z < b.z
  end)
  for _, item in ipairs(list) do
    local layer = item.layer
    if layer.group then
      local own = ffi.new("uint8_t[?]", file.width * file.height * 4)
      drawGroup(file, own, frame, layer)
      for i = 0, file.width * file.height * 4 - 4, 4 do
        blend(canvas, i, own[i], own[i + 1], own[i + 2], own[i + 3] / 255 * layer.opacity, layer.mode)
      end
    else
      drawCel(file, canvas, item.cel, layer, frame.palette)
    end
  end
end

-- The file

local function parse(data, inflate)
  if #data < 128 or u16(data, 4) ~= 0xA5E0 then
    error("it is not an Aseprite file", 0)
  end
  local depth = u16(data, 12)
  local file = {
    inflate = inflate, count = u16(data, 6), width = u16(data, 8), height = u16(data, 10), bytes = depth / 8, flags = u32(data, 14), clear = u8(data, 28),
    palette = {}, newPalette = false, layers = {}, groups = {}, root = { children = {} }, tilesets = {}, tags = {}, frames = {},
  }
  if depth ~= 32 and depth ~= 16 and depth ~= 8 or file.width < 1 or file.height < 1 then
    error("its size or its colors cannot be read", 0)
  end
  local at = 128
  for _ = 1, file.count do
    local size, old, count = u32(data, at), u16(data, at + 6), u32(data, at + 12)
    assert(u16(data, at + 4) == 0xF1FA and #data >= at + size)
    local frame = { cels = {}, seconds = math.max(1, u16(data, at + 8)) / 1000, palette = nil }
    file.frames[#file.frames + 1] = frame
    local place = at + 16
    for _ = 1, count > 0 and count or old do
      local length = u32(data, place)
      assert(length >= 6 and place + length <= at + size)
      local read = chunks[u16(data, place + 4)]
      if read then
        read(file, data, place + 6, place + length)
      end
      place = place + length
    end
    frame.palette = file.palette
    at = at + size
  end
  assert(file.frames[1])
  return file
end

---Reads a file: what it holds, and its frames in one sheet, the first at the top left, each row after the one above it.
---@param data string the file
---@param inflate fun(packed: string): string? unpacks zlib's data
---@return onlr.Drawing? drawing nil when it cannot be read
---@return any pixels the sheet's, a uint8_t array of red, green, blue and alpha, not multiplied; or why it cannot be read
---@return integer width the sheet's
---@return integer height
function aseprite.read(data, inflate)
  local ok, file = pcall(parse, data, inflate)
  if not ok then
    -- the errors of this file have no place in it, and another is a number that is not there
    local why = tostring(file)
    return nil, why:match("^it") and why or "it is damaged, or not written to its end", 0, 0
  end
  local count, w, h = #file.frames, file.width, file.height
  local most = math.max(1, math.floor((LARGEST + GAP) / (w + GAP)))
  local columns = math.min(count, most, math.max(LEAST, math.floor((ROW + GAP) / (w + GAP))))
  local rows = math.ceil(count / columns)
  local width, height = columns * (w + GAP) - GAP, rows * (h + GAP) - GAP
  if width > LARGEST or height > LARGEST then
    return nil, ("its frames make an image of %d x %d pixels, which is too large"):format(width, height), 0, 0
  end
  local sheet, canvas = ffi.new("uint8_t[?]", width * height * 4), ffi.new("uint8_t[?]", w * h * 4)
  local times = {}
  for i, frame in ipairs(file.frames) do
    ffi.fill(canvas, w * h * 4)
    drawGroup(file, canvas, frame, file.root)
    local left, top = (i - 1) % columns * (w + GAP), math.floor((i - 1) / columns) * (h + GAP)
    for y = 0, h - 1 do
      ffi.copy(sheet + ((top + y) * width + left) * 4, canvas + y * w * 4, w * 4)
    end
    times[i] = frame.seconds
  end
  local tags = file.tags
  if not tags[1] then
    tags[1] = { name = aseprite.ALL, frames = {} }
    for i = 1, count do
      tags[1].frames[i] = i
    end
  end
  return { width = w, height = h, count = count, columns = columns, spacing = GAP, times = times, tags = tags }, sheet, width, height
end

---The column and the row, from 1, where a frame stands in the sheet.
---@param drawing onlr.Drawing
---@param frame integer from 1
---@return integer column
---@return integer row
function aseprite.cell(drawing, frame)
  return (frame - 1) % drawing.columns + 1, math.floor((frame - 1) / drawing.columns) + 1
end

return aseprite
