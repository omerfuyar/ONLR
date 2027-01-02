-- Writes an Aseprite file, for the tests of what reads one (DESIGN 6.9), as no other program is there to draw it: after the format's
-- description, docs/ase-file-specs.md of Aseprite. It needs neither LÖVE nor the editor, so the game's test and the editor's share it, and so
-- does the script of the samples' assets.

local function u8(n)
  return string.char(n % 256)
end

local function u16(n)
  return u8(n) .. u8(math.floor(n / 256))
end

local function u32(n)
  return u16(n % 65536) .. u16(math.floor(n / 65536) % 65536)
end

local function text(s)
  return u16(#s) .. s
end

local function chunk(kind, body)
  return u32(#body + 6) .. u16(kind) .. body
end

---@class Drawing.Cel
---@field layer integer? from 0; 0 without one
---@field x integer?
---@field y integer?
---@field width integer in pixels, or in tiles
---@field height integer
---@field pixels string its bytes, as the depth has them; or its tiles, 4 bytes each, with tiles = true
---@field link integer? the frame, from 1, whose cel of the layer it shows again
---@field opacity integer? 0 to 255
---@field z integer?
---@field tiles boolean?

---@param file { width: integer, height: integer, depth: integer?, clear: integer?, flags: integer?, palette: integer[][]?, layers: table[]?, tilesets: table[]?, tags: table[]?, frames: { ms: integer, cels: Drawing.Cel[], palette: integer[][]? }[] }
---@param deflate (fun(data: string): string)? packs pixels with zlib; without it they are written as they are, as very old files have them
---@return string
return function(file, deflate)
  local function palette(colors)
    local entries = {}
    for i, c in ipairs(colors) do
      entries[i] = u16(0) .. u8(c[1]) .. u8(c[2]) .. u8(c[3]) .. u8(c[4] or 255)
    end
    return chunk(0x2019, u32(#colors) .. u32(0) .. u32(#colors - 1) .. ("\0"):rep(8) .. table.concat(entries))
  end
  local function cel(c)
    local head = u16(c.layer or 0) .. u16((c.x or 0) % 65536) .. u16((c.y or 0) % 65536) .. u8(c.opacity or 255)
    local function rest(kind)
      return u16(kind) .. u16((c.z or 0) % 65536) .. ("\0"):rep(5)
    end
    if c.link then
      return chunk(0x2005, head .. rest(1) .. u16(c.link - 1))
    elseif c.tiles then
      return chunk(0x2005, head .. rest(3) .. u16(c.width) .. u16(c.height) .. u16(32) .. u32(0x1fffffff) .. u32(0x80000000) .. u32(0x40000000)
        .. u32(0x20000000) .. ("\0"):rep(10) .. assert(deflate)(c.pixels))
    end
    return chunk(0x2005, head .. rest(deflate and 2 or 0) .. u16(c.width) .. u16(c.height) .. (deflate and deflate(c.pixels) or c.pixels))
  end
  local frames = {}
  for i, frame in ipairs(file.frames) do
    local chunks = {}
    if i == 1 then
      for _, layer in ipairs(file.layers or { {} }) do
        -- flags: 1 it shows, 2 it may be edited, 8 the background, 64 a reference
        chunks[#chunks + 1] = chunk(0x2004, u16((layer.hidden and 2 or 3) + (layer.background and 8 or 0) + (layer.reference and 64 or 0))
          .. u16(layer.group and 1 or layer.tileset and 2 or 0) .. u16(layer.level or 0) .. u32(0) .. u16(layer.mode or 0) .. u8(layer.opacity or 255)
          .. ("\0"):rep(3) .. text(layer.name or "Layer") .. (layer.tileset and u32(layer.tileset) or ""))
      end
      for id, set in ipairs(file.tilesets or {}) do
        local packed = assert(deflate)(set.pixels)
        chunks[#chunks + 1] = chunk(0x2023, u32(id - 1) .. u32(6) .. u32(set.count) .. u16(set.width) .. u16(set.height) .. u16(1) .. ("\0"):rep(14)
          .. text("Tiles") .. u32(#packed) .. packed)
      end
      if file.tags then
        local tags = {}
        for n, tag in ipairs(file.tags) do
          tags[n] = u16(tag.from - 1) .. u16(tag.to - 1) .. u8(tag.direction or 0) .. u16(0) .. ("\0"):rep(10) .. text(tag.name)
        end
        chunks[#chunks + 1] = chunk(0x2018, u16(#tags) .. ("\0"):rep(8) .. table.concat(tags))
      end
    end
    local colors = frame.palette or i == 1 and file.palette
    chunks[#chunks + 1] = colors and palette(colors) or nil
    for _, c in ipairs(frame.cels) do
      chunks[#chunks + 1] = cel(c)
    end
    local body = table.concat(chunks)
    frames[i] = u32(#body + 16) .. u16(0xF1FA) .. u16(#chunks) .. u16(frame.ms) .. u16(0) .. u32(#chunks) .. body
  end
  local body = table.concat(frames)
  return u32(#body + 128) .. u16(0xA5E0) .. u16(#file.frames) .. u16(file.width) .. u16(file.height) .. u16(file.depth or 32) .. u32(file.flags or 1)
    .. u16(100) .. u32(0) .. u32(0) .. u8(file.clear or 0) .. ("\0"):rep(3) .. u16(0) .. ("\1"):rep(2) .. ("\0"):rep(92) .. body
end
