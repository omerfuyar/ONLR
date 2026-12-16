-- A Windows executable's icon and details (DESIGN 14.2): rewrites the resources of LÖVE's love.exe, its icons and its
-- version information, into a new section at the end of the image, so that nothing else in the file moves.

local exe = {}

local RT_ICON, RT_GROUP_ICON, RT_VERSION = 3, 14, 16
local ENGLISH = 0x409 -- the version information's language, United States English, with its code page, Unicode
local UNICODE = 0x04B0

-- What a read past the file's end, or before its start, gives: the executable is refused with this, not a Lua error (DESIGN 14.2).
local BROKEN = "its headers point outside the file"

local function u16(data, at)
  if at < 0 or at + 2 > #data then
    error(BROKEN, 0)
  end
  local a, b = data:byte(at + 1, at + 2)
  return a + b * 256
end

local function u32(data, at)
  if at < 0 or at + 4 > #data then
    error(BROKEN, 0)
  end
  local a, b, c, d = data:byte(at + 1, at + 4)
  return a + b * 256 + c * 65536 + d * 16777216
end

-- The bytes of a range of the file, which must be inside it.
local function bytes(data, at, length)
  if at < 0 or length < 0 or at + length > #data then
    error(BROKEN, 0)
  end
  return data:sub(at + 1, at + length)
end

local function w16(n)
  return string.char(n % 256, math.floor(n / 256) % 256)
end

local function w32(n)
  return string.char(n % 256, math.floor(n / 256) % 256, math.floor(n / 65536) % 256, math.floor(n / 16777216) % 256)
end

-- Puts four bytes in place of those at an offset of a text.
local function put32(data, at, n)
  return data:sub(1, at) .. w32(n) .. data:sub(at + 5)
end

local function align(n, to)
  return math.ceil(n / to) * to
end

local function pad(parts, length, to)
  local extra = align(length, to) - length
  if extra > 0 then
    parts[#parts + 1] = string.rep("\0", extra)
  end
  return length + extra
end

-- A UTF-8 text as UTF-16, little endian, which Windows' resources hold.
local function utf16(text)
  local out = {}
  local i, n = 1, #text
  while i <= n do
    local c = text:byte(i)
    local code, extra
    if c < 0x80 then
      code, extra = c, 0
    elseif c >= 0xF0 then
      code, extra = c % 8, 3
    elseif c >= 0xE0 then
      code, extra = c % 16, 2
    elseif c >= 0xC0 then
      code, extra = c % 32, 1
    else
      code, extra = 0xFFFD, 0
    end
    for k = 1, extra do
      code = code * 64 + (text:byte(i + k) or 0x80) % 64
    end
    out[#out + 1] = code
    i = i + 1 + extra
  end
  local parts = {}
  for _, code in ipairs(out) do
    if code >= 0x10000 then
      code = code - 0x10000
      parts[#parts + 1] = w16(0xD800 + math.floor(code / 1024)) .. w16(0xDC00 + code % 1024)
    else
      parts[#parts + 1] = w16(code)
    end
  end
  return table.concat(parts)
end

---The parts of a PE file that the resources need, each offset checked against the file's size before it is read.
local function headers(data)
  if #data < 0x40 or data:sub(1, 2) ~= "MZ" then
    return nil, "it is not a Windows executable"
  end
  local pe = u32(data, 0x3C)
  if pe + 24 > #data or data:sub(pe + 1, pe + 4) ~= "PE\0\0" then
    return nil, "it is not a Windows executable"
  end
  local h = { pe = pe, count = u16(data, pe + 6), optional = pe + 24 }
  h.optionalSize = u16(data, pe + 20)
  if h.optional + h.optionalSize > #data then
    return nil, BROKEN
  end
  local magic = u16(data, h.optional)
  if magic ~= 0x20B and magic ~= 0x10B then
    return nil, "its kind of executable is unknown"
  end
  h.sectionAlignment = u32(data, h.optional + 32)
  h.fileAlignment = u32(data, h.optional + 36)
  h.sizeOfHeaders = u32(data, h.optional + 60)
  -- the alignments are powers of two, a file's at most 64 KiB, as Windows loads them, and a section's no smaller: a broken
  -- one would pad the new section with gigabytes of zeros
  local function power(n)
    return n > 0 and n % 1 == 0 and math.frexp(n) == 0.5
  end
  if not power(h.fileAlignment) or h.fileAlignment > 0x10000 or not power(h.sectionAlignment)
    or h.sectionAlignment < h.fileAlignment then
    return nil, "its alignment is not one that Windows loads"
  end
  h.directories = h.optional + (magic == 0x20B and 112 or 96)
  h.directoryCount = u32(data, h.directories - 4)
  -- the table of resources is the third directory, and the signature's, which a rewrite clears, the fifth
  if h.directoryCount < 5 or h.directories + 5 * 8 > h.optional + h.optionalSize then
    return nil, "it has no table of resources"
  end
  h.sections = {}
  h.table = h.optional + h.optionalSize
  -- Windows loads at most 96 sections
  if h.count > 96 or h.table + h.count * 40 > #data then
    return nil, BROKEN
  end
  for i = 0, h.count - 1 do
    local at = h.table + i * 40
    local s = {
      header = at,
      virtualSize = u32(data, at + 8),
      address = u32(data, at + 12),
      rawSize = u32(data, at + 16),
      raw = u32(data, at + 20),
    }
    if s.rawSize > 0 and s.raw + s.rawSize > #data then
      return nil, "a section lies outside the file"
    end
    h.sections[#h.sections + 1] = s
  end
  return h
end

-- The offset in the file of an address in the image, when its bytes are in the file: the part of a section past its raw
-- size is zeros in memory, with no bytes in the file.
local function offsetOf(h, rva)
  for _, s in ipairs(h.sections) do
    if rva >= s.address and rva < s.address + math.max(s.virtualSize, s.rawSize) then
      return rva - s.address < s.rawSize and s.raw + rva - s.address or nil
    end
  end
  return nil
end

-- Reads the tree of resources: each directory a list of entries, by id or by name, each a directory or a resource.
local function readTree(data, h, base)
  local function directory(at, depth)
    if depth > 3 then
      return { entries = {} }
    end
    local dir = { entries = {} }
    local count = u16(data, base + at + 12) + u16(data, base + at + 14)
    for i = 0, count - 1 do
      local e = base + at + 16 + i * 8
      local name, target = u32(data, e), u32(data, e + 4)
      local entry = {}
      if name >= 0x80000000 then
        local s = base + name - 0x80000000
        entry.name = bytes(data, s + 2, u16(data, s) * 2)
      else
        entry.id = name
      end
      if target >= 0x80000000 then
        entry.dir = directory(target - 0x80000000, depth + 1)
      else
        local d = base + target
        local at2 = offsetOf(h, u32(data, d))
        entry.data = at2 and bytes(data, at2, u32(data, d + 4)) or ""
        entry.codePage = u32(data, d + 8)
      end
      dir.entries[#dir.entries + 1] = entry
    end
    return dir
  end
  return directory(0, 1)
end

-- Writes a tree of resources, as it is read at an address of the image.
local function writeTree(root, address)
  local dirs, datas, names = {}, {}, {}
  -- the directories first, breadth first, then the resources' entries, the names and the resources' bytes
  local queue, size = { root }, 0
  local q = 1
  while queue[q] do
    local dir = queue[q]
    q = q + 1
    table.sort(dir.entries, function(a, b)
      if (a.name ~= nil) ~= (b.name ~= nil) then
        return a.name ~= nil
      end
      if a.name then
        return a.name < b.name
      end
      return a.id < b.id
    end)
    dir.at = size
    dirs[#dirs + 1] = dir
    size = size + 16 + 8 * #dir.entries
    for _, entry in ipairs(dir.entries) do
      if entry.dir then
        queue[#queue + 1] = entry.dir
      else
        datas[#datas + 1] = entry
      end
      if entry.name then
        names[#names + 1] = entry
      end
    end
  end
  for _, entry in ipairs(datas) do
    entry.at = size
    size = size + 16
  end
  for _, entry in ipairs(names) do
    entry.nameAt = size
    size = size + 2 + #entry.name
  end
  size = align(size, 8)
  for _, entry in ipairs(datas) do
    entry.dataAt = size
    size = align(size + #entry.data, 8)
  end
  local parts = {}
  for _, dir in ipairs(dirs) do
    local named = 0
    for _, entry in ipairs(dir.entries) do
      named = named + (entry.name and 1 or 0)
    end
    parts[#parts + 1] = w32(0) .. w32(0) .. w16(0) .. w16(0) .. w16(named) .. w16(#dir.entries - named)
    for _, entry in ipairs(dir.entries) do
      local name = entry.name and 0x80000000 + entry.nameAt or entry.id
      local target = entry.dir and 0x80000000 + entry.dir.at or entry.at
      parts[#parts + 1] = w32(name) .. w32(target)
    end
  end
  for _, entry in ipairs(datas) do
    parts[#parts + 1] = w32(address + entry.dataAt) .. w32(#entry.data) .. w32(entry.codePage or 0) .. w32(0)
  end
  for _, entry in ipairs(names) do
    parts[#parts + 1] = w16(#entry.name / 2) .. entry.name
  end
  local out = table.concat(parts)
  out = out .. string.rep("\0", align(#out, 8) - #out)
  for _, entry in ipairs(datas) do
    out = out .. string.rep("\0", entry.dataAt - #out) .. entry.data
  end
  return out .. string.rep("\0", size - #out)
end

-- An icon's image as Windows holds it: a header, the pixels from the bottom row up, and a mask of the clear pixels.
local function iconImage(size, pixels)
  local rows, mask = {}, {}
  local maskRow = align(size, 32) / 8
  for y = size - 1, 0, -1 do
    local row = pixels:sub(y * size * 4 + 1, (y + 1) * size * 4)
    rows[#rows + 1] = row
    local bits = {}
    for byte = 0, maskRow - 1 do
      local b = 0
      for bit = 0, 7 do
        local x = byte * 8 + bit
        if x >= size or row:byte(x * 4 + 4) == 0 then
          b = b + 2 ^ (7 - bit)
        end
      end
      bits[#bits + 1] = string.char(b)
    end
    mask[#mask + 1] = table.concat(bits)
  end
  local image = table.concat(rows) .. table.concat(mask)
  return w32(40) .. w32(size) .. w32(size * 2) .. w16(1) .. w16(32) .. w32(0) .. w32(#image) .. string.rep("\0", 16) .. image
end

-- One block of version information: its length, its value's length, its kind, its key, its value and the blocks in it.
local function block(key, value, valueLength, text, children)
  local parts = { "", w16(valueLength) .. w16(text and 1 or 0) .. utf16(key) .. "\0\0" }
  local length = 2 + #parts[2]
  length = pad(parts, length, 4)
  if value then
    parts[#parts + 1] = value
    length = length + #value
  end
  for _, child in ipairs(children or {}) do
    length = pad(parts, length, 4)
    parts[#parts + 1] = child
    length = length + #child
  end
  parts[1] = w16(length)
  return table.concat(parts)
end

-- The version information: the game's name and version.
local function versionInfo(details)
  local numbers = {}
  for n in tostring(details.version or ""):gmatch("%d+") do
    if #numbers < 4 then
      numbers[#numbers + 1] = math.min(tonumber(n) or 0, 65535)
    end
  end
  for i = #numbers + 1, 4 do
    numbers[i] = 0
  end
  local ms, ls = numbers[1] * 65536 + numbers[2], numbers[3] * 65536 + numbers[4]
  local fixed = w32(0xFEEF04BD) .. w32(0x00010000) .. w32(ms) .. w32(ls) .. w32(ms) .. w32(ls)
    .. w32(0x3F) .. w32(0) .. w32(0x40004) .. w32(1) .. w32(0) .. w32(0) .. w32(0)
  local strings = {}
  local version = tostring(details.version or "")
  for _, pair in ipairs({
    { "FileDescription", details.name },
    { "FileVersion", version },
    { "InternalName", details.name },
    { "OriginalFilename", details.fileName },
    { "ProductName", details.name },
    { "ProductVersion", version },
  }) do
    local value = utf16(tostring(pair[2] or "")) .. "\0\0"
    strings[#strings + 1] = block(pair[1], value, #value / 2, true)
  end
  local table_ = block(string.format("%04X%04X", ENGLISH, UNICODE), nil, 0, true, strings)
  local stringInfo = block("StringFileInfo", nil, 0, true, { table_ })
  local translation = block("Translation", w16(ENGLISH) .. w16(UNICODE), 4, false)
  local varInfo = block("VarFileInfo", nil, 0, true, { translation })
  return block("VS_VERSION_INFO", fixed, #fixed, false, { stringInfo, varInfo })
end

-- The entry of a directory with an id.
local function child(dir, id)
  for i, entry in ipairs(dir.entries) do
    if entry.id == id then
      return entry, i
    end
  end
end

---Rewrites love.exe's resources (exe.rewrite).
local function rewrite(data, icons, details)
  local h, err = headers(data)
  if not h then
    return nil, err
  end
  local resources = h.directories + 2 * 8
  local rsrcAddress = u32(data, resources)
  local root = { entries = {} }
  if rsrcAddress ~= 0 then
    local base = offsetOf(h, rsrcAddress)
    if not base then
      return nil, "its resources are outside its sections"
    end
    root = readTree(data, h, base)
  end

  -- the language of LÖVE's icon, which the game's keeps, and the id or name of its group
  local language, groupKey = 0, { id = 1 }
  local group = child(root, RT_GROUP_ICON)
  if group and group.dir and group.dir.entries[1] then
    local first = group.dir.entries[1]
    groupKey = { id = first.id, name = first.name }
    if first.dir and first.dir.entries[1] then
      language = first.dir.entries[1].id or 0
    end
  end

  local kept = {}
  for _, entry in ipairs(root.entries) do
    local replaced = entry.id == RT_VERSION or (#icons > 0 and (entry.id == RT_ICON or entry.id == RT_GROUP_ICON))
    if not replaced then
      kept[#kept + 1] = entry
    end
  end
  root.entries = kept

  if #icons > 0 then
    local iconDir, directory = { entries = {} }, { w16(0) .. w16(1) .. w16(#icons) }
    for i, icon in ipairs(icons) do
      local image = iconImage(icon.size, icon.pixels)
      iconDir.entries[i] = { id = i, dir = { entries = { { id = language, data = image } } } }
      local side = icon.size >= 256 and 0 or icon.size
      directory[#directory + 1] = string.char(side, side, 0, 0) .. w16(1) .. w16(32) .. w32(#image) .. w16(i)
    end
    root.entries[#root.entries + 1] = { id = RT_ICON, dir = iconDir }
    local groupEntry = { id = groupKey.id, name = groupKey.name, dir = { entries = { { id = language, data = table.concat(directory) } } } }
    root.entries[#root.entries + 1] = { id = RT_GROUP_ICON, dir = { entries = { groupEntry } } }
  end
  root.entries[#root.entries + 1] = {
    id = RT_VERSION,
    dir = { entries = { { id = 1, dir = { entries = { { id = ENGLISH, data = versionInfo(details) } } } } } },
  }

  -- the new section, after the last
  local tableEnd = h.table + h.count * 40
  local firstRaw = math.huge
  local imageEnd, fileEnd = 0, 0
  for _, s in ipairs(h.sections) do
    if s.rawSize > 0 then
      firstRaw = math.min(firstRaw, s.raw)
    end
    imageEnd = math.max(imageEnd, align(s.address + math.max(s.virtualSize, s.rawSize), h.sectionAlignment))
    fileEnd = math.max(fileEnd, s.raw + s.rawSize)
  end
  if tableEnd + 40 > math.min(h.sizeOfHeaders, firstRaw) or data:sub(tableEnd + 1, tableEnd + 40) ~= string.rep("\0", 40) then
    return nil, "it has no room for another section"
  end
  local address = imageEnd
  local raw = align(fileEnd, h.fileAlignment)
  local tree = writeTree(root, address)
  local rawSize = align(#tree, h.fileAlignment)
  local header = ".rsrc\0\0\0" .. w32(#tree) .. w32(address) .. w32(rawSize) .. w32(raw)
    .. w32(0) .. w32(0) .. w16(0) .. w16(0) .. w32(0x40000040)

  -- the bytes after the sections, such as a signature, are left out: they would not match the new file
  local out = data:sub(1, fileEnd) .. string.rep("\0", raw - fileEnd) .. tree .. string.rep("\0", rawSize - #tree)
  out = out:sub(1, tableEnd) .. header .. out:sub(tableEnd + 41)
  -- the old section of resources is renamed, so that tools find the new one by its name
  for _, s in ipairs(h.sections) do
    if rsrcAddress ~= 0 and rsrcAddress >= s.address and rsrcAddress < s.address + math.max(s.virtualSize, s.rawSize) then
      out = out:sub(1, s.header) .. ".old\0\0\0\0" .. out:sub(s.header + 9)
      break
    end
  end
  out = out:sub(1, h.pe + 6) .. w16(h.count + 1) .. out:sub(h.pe + 9)
  out = put32(out, h.optional + 56, address + align(#tree, h.sectionAlignment)) -- the size of the image
  out = put32(out, h.optional + 64, 0) -- the checksum, which only drivers need
  out = put32(out, resources, address)
  out = put32(out, resources + 4, #tree)
  out = put32(out, h.directories + 4 * 8, 0) -- the signature's place and size
  out = put32(out, h.directories + 4 * 8 + 4, 0)
  return out
end

---Gives love.exe's bytes with the game's icon and details in place of LÖVE's (DESIGN 14.2).
---@param data string The executable's bytes
---@param icons {size: integer, pixels: string}[] The icon at each size, square, its pixels from the top row down, B, G, R, A
---in each, as Windows holds them and as OpenECS-std's draw.imagePixels gives them, ARGB in the byte order of a little-endian
---computer, or none to keep LÖVE's
---@param details {name: string, version: string, fileName: string} The game's name and version, and the executable's file name
---@return string? data The new executable's bytes; nothing if it cannot be changed
---@return string? error Why it cannot be changed; nothing if it can
function exe.rewrite(data, icons, details)
  -- a header or a resource that points outside the file refuses the executable, as any other fault of its own does
  local ok, out, err = pcall(rewrite, data, icons, details)
  if ok then
    return out, err
  elseif out == BROKEN then
    return nil, BROKEN
  end
  error(out, 0)
end

return exe
