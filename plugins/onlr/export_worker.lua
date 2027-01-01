-- Background export worker (DESIGN 14, OpenECS DESIGN 3.4): streams .love, Linux .tar.gz / .AppImage, and Windows .zip
-- archives directly from disk so the editor keeps answering and never holds the whole project in memory.
-- Runs in its own Lua state with no OpenECS-std plugins: uses only LuaJIT stdlib, bit, ffi, ecs, exe, and squashfs.

local ecs = require("ecs")
local bit = require("bit")
local ffi = require("ffi")
local exe = require("exe")
local squashfs = require("squashfs")

local job = ...

local CHUNK = 65536
local MAX_DEFLATE_BLOCK = 65535
local MAX_ZIP32 = 0xFFFFFFFF
local MAX_ZIP_ENTRIES = 0xFFFF
local ZIP_UTF8_FLAG = 0x0800
-- Windows VFAT (14) + ZIP 6.3, matching OpenECS-std's compress plugin so Info-ZIP unzip honors the UTF-8 flag.
local ZIP_MADE_BY = bit.bor(bit.lshift(14, 8), 63)

local isWindows = ffi.os == "Windows"

if isWindows then
  ffi.cdef[[
    typedef void FILE;
    int MultiByteToWideChar(unsigned int CodePage, unsigned long dwFlags, const char *lpMultiByteStr, int cbMultiByte, wchar_t *lpWideCharStr, int cchWideChar);
    FILE *_wfopen(const wchar_t *filename, const wchar_t *mode);
    size_t fread(void *ptr, size_t size, size_t count, FILE *stream);
    size_t fwrite(const void *ptr, size_t size, size_t count, FILE *stream);
    int _fseeki64(FILE *stream, int64_t offset, int origin);
    int64_t _ftelli64(FILE *stream);
    int fclose(FILE *stream);
    int _wremove(const wchar_t *path);
    int MoveFileExW(const wchar_t *lpExistingFileName, const wchar_t *lpNewFileName, unsigned long dwFlags);
    unsigned long GetFileAttributesW(const wchar_t *lpFileName);
    unsigned long GetLastError(void);
    void Sleep(unsigned long dwMilliseconds);
  ]]
end

-- Cross-platform UTF-8 file helpers.
local fsIO = {}

if isWindows then
  local CP_UTF8 = 65001
  local MOVEFILE_REPLACE_EXISTING = 1
  -- what Windows says of a file that a program has open: access denied, a sharing violation or a lock violation
  local IN_USE = { [5] = true, [32] = true, [33] = true }
  -- the marks of a file that Windows denies the access to as well, however long the export waits
  local READ_ONLY, FOLDER, NOT_THERE = 0x1, 0x10, 0xFFFFFFFF
  local C = ffi.C

  local function toWide(text)
    local needed = C.MultiByteToWideChar(CP_UTF8, 0, text, -1, nil, 0)
    if needed <= 0 then
      return nil
    end
    local buf = ffi.new("wchar_t[?]", needed)
    if C.MultiByteToWideChar(CP_UTF8, 0, text, -1, buf, needed) <= 0 then
      return nil
    end
    return buf
  end

  local readBuf = ffi.new("uint8_t[?]", CHUNK)
  local WFILE = {}
  WFILE.__index = WFILE

  function WFILE:read(n)
    local want = math.min(n, CHUNK)
    local got = tonumber(C.fread(readBuf, 1, want, self.fp)) or 0
    if got <= 0 then
      return nil
    end
    return ffi.string(readBuf, got)
  end

  function WFILE:write(data)
    if #data == 0 then
      return true
    end
    local wrote = tonumber(C.fwrite(data, 1, #data, self.fp)) or 0
    return wrote == #data
  end

  function WFILE:seek(whence, offset)
    local origin = whence == "set" and 0 or whence == "end" and 2 or 1
    if offset ~= nil then
      if C._fseeki64(self.fp, offset, origin) ~= 0 then
        return nil
      end
    end
    return tonumber(C._ftelli64(self.fp))
  end

  function WFILE:close()
    if self.fp ~= nil then
      C.fclose(self.fp)
      self.fp = nil
    end
  end

  -- N keeps the file from a program that the editor starts meanwhile, such as the preview: one that got it would keep it open until it ends
  function fsIO.open(path, mode)
    local wp = toWide(path)
    local wm = toWide(mode .. "N")
    if not wp or not wm then
      return nil, "invalid path encoding"
    end
    local fp = C._wfopen(wp, wm)
    if fp == nil then
      return nil, "cannot open " .. path
    end
    return setmetatable({ fp = fp }, WFILE)
  end

  function fsIO.remove(path)
    local wp = toWide(path)
    if wp then
      C._wremove(wp)
    end
  end

  -- How long a rename waits, in milliseconds, for a program that has the new file open, and for one that has the last export open.
  local STEP, NEW_FILE, LAST_FILE = 100, 60000, 2000

  -- waiting runs once it waits for longer than a moment, with what it waits for.
  function fsIO.rename(oldPath, newPath, waiting)
    local wo = toWide(oldPath)
    local wn = toWide(newPath)
    if not wo or not wn then
      return false, "invalid path encoding"
    end
    local name = newPath:match("[^/\\]*$")
    -- a virus scanner may read the new file, and a program may have the last export open (DESIGN 14.1)
    local newFile, lastFile = 0, 0
    while true do
      if C.MoveFileExW(wo, wn, MOVEFILE_REPLACE_EXISTING) ~= 0 then
        return true
      end
      local why = tonumber(C.GetLastError())
      if not IN_USE[why] then
        return false, ("Windows cannot write %s (error %d)"):format(newPath, why)
      end
      local marks = tonumber(C.GetFileAttributesW(wn)) or NOT_THERE
      if marks ~= NOT_THERE and bit.band(marks, FOLDER) ~= 0 then
        return false, ("%s is a folder. Rename or delete it, and export again."):format(name)
      elseif marks ~= NOT_THERE and bit.band(marks, READ_ONLY) ~= 0 then
        return false, ("%s is marked as read-only. Take the mark off or delete the file, and export again."):format(name)
      end
      -- a file that no program has open takes its own name again
      if C.MoveFileExW(wo, wo, 0) == 0 then
        newFile = newFile + STEP
        if newFile == 1000 and waiting then
          waiting(("Another program reads %s, such as a virus scanner"):format(name))
        elseif newFile >= NEW_FILE then
          return false, ("Another program, such as a virus scanner, keeps the new %s open. Export again when it is done."):format(name)
        end
      else
        lastFile = lastFile + STEP
        if lastFile >= LAST_FILE then
          return false, ("%s is open in another program. Close it there, and export again."):format(name)
        end
      end
      C.Sleep(STEP)
    end
  end
else
  function fsIO.open(path, mode)
    return io.open(path, mode)
  end

  function fsIO.remove(path)
    os.remove(path)
  end

  function fsIO.rename(oldPath, newPath)
    local ok, err = os.rename(oldPath, newPath)
    return ok ~= nil, err
  end
end

local function fileSize(path)
  local f, err = fsIO.open(path, "rb")
  if not f then
    return nil, err or ("cannot open " .. path)
  end
  local size = f:seek("end", 0)
  f:close()
  if not size then
    return nil, "cannot determine size of " .. path
  end
  return size
end

local function readAll(path)
  local f, err = fsIO.open(path, "rb")
  if not f then
    return nil, err or ("cannot open " .. path)
  end
  local parts = {}
  while true do
    local chunk = f:read(CHUNK)
    if not chunk or #chunk == 0 then
      break
    end
    parts[#parts + 1] = chunk
  end
  f:close()
  return table.concat(parts)
end

-- IEEE 802.3 CRC-32 table.
local crcTable = {}
for i = 0, 255 do
  local c = i
  for _ = 1, 8 do
    if bit.band(c, 1) ~= 0 then
      c = bit.bxor(bit.rshift(c, 1), 0xEDB88320)
    else
      c = bit.rshift(c, 1)
    end
  end
  crcTable[i] = c
end

local function toU32(n)
  if n < 0 then
    return n + 4294967296
  end
  return n
end

local function crcUpdate(crc, data)
  local len = #data
  if len == 0 then
    return crc
  end
  local p = ffi.cast("const uint8_t*", data)
  local c = crc
  for i = 0, len - 1 do
    c = bit.bxor(crcTable[bit.band(bit.bxor(c, p[i]), 0xFF)], bit.rshift(c, 8))
  end
  return c
end

local function crcFinish(crc)
  return toU32(bit.bnot(crc))
end

local function u16(n)
  return string.char(n % 256, math.floor(n / 256) % 256)
end

local function u32(n)
  return string.char(
    n % 256,
    math.floor(n / 256) % 256,
    math.floor(n / 65536) % 256,
    math.floor(n / 16777216) % 256
  )
end

local function dosDateTime()
  local now = os.date("*t")
  local year = math.max(1980, now.year)
  local time = bit.bor(bit.lshift(now.hour, 11), bit.lshift(now.min, 5), math.floor(now.sec / 2))
  local date = bit.bor(bit.lshift(year - 1980, 9), bit.lshift(now.month, 5), now.day)
  return time, date
end

-- Throttled progress reporting back to the editor thread.
local lastSent = -1
local lastStep = 0

local function report(stepNum, line, force)
  local now = os.clock()
  if force or stepNum ~= lastStep or now - lastSent >= 0.05 then
    lastStep = stepNum
    lastSent = now
    ecs.worker.send({ step = stepNum, line = line })
  end
end

-- Streams each source ({ data = string } or { path = string }) into callback(chunk).
local function streamSources(sources, stepNum, label, onChunk)
  for _, src in ipairs(sources) do
    if src.data ~= nil then
      if #src.data > 0 then
        local pos = 1
        while pos <= #src.data do
          local stop = math.min(pos + CHUNK - 1, #src.data)
          onChunk(src.data:sub(pos, stop))
          pos = stop + 1
          report(stepNum, label, false)
        end
      end
    else
      local f, err = fsIO.open(src.path, "rb")
      if not f then
        error(err or ("cannot open " .. src.path), 0)
      end
      local ok, streamErr = pcall(function()
        while true do
          local chunk = f:read(CHUNK)
          if not chunk or #chunk == 0 then
            break
          end
          onChunk(chunk)
          report(stepNum, label, false)
        end
      end)
      f:close()
      if not ok then
        error(streamErr, 0)
      end
    end
  end
end

-- Gives a finished .part file its name, which waits on Windows while a program has it open, and says so in the panel.
local function finish(part, outPath, stepNum)
  local renamed, why = fsIO.rename(part, outPath, function(line)
    report(stepNum, line, true)
  end)
  if not renamed then
    fsIO.remove(part)
    error(why or ("cannot write " .. outPath), 0)
  end
end

-- Writes a level-0 (STORE) ZIP archive streaming from sources to outPath .. ".part", then renames to outPath.
local function writeZip(outPath, entries, stepNum)
  if #entries > MAX_ZIP_ENTRIES then
    error("too many files for a standard zip archive (" .. #entries .. ")", 0)
  end

  local part = outPath .. ".part"
  fsIO.remove(part)
  local out, openErr = fsIO.open(part, "wb")
  if not out then
    error(openErr or ("cannot write " .. outPath), 0)
  end

  local function mustWrite(data)
    if not out:write(data) then
      error("could not write to " .. outPath, 0)
    end
  end

  local modTime, modDate = dosDateTime()
  local central = {}

  local ok, err = pcall(function()
    for _, entry in ipairs(entries) do
      local name = entry.name
      local headerOffset = out:seek("cur")
      if not headerOffset or headerOffset > MAX_ZIP32 then
        error("archive exceeds the 4 GiB zip limit", 0)
      end

      report(stepNum, name, false)
      mustWrite(
        "PK\3\4"
          .. u16(20)
          .. u16(ZIP_UTF8_FLAG)
          .. u16(0)
          .. u16(modTime)
          .. u16(modDate)
          .. u32(0)
          .. u32(0)
          .. u32(0)
          .. u16(#name)
          .. u16(0)
          .. name
      )

      local crc = 0xFFFFFFFF
      local size = 0
      streamSources(entry.sources, stepNum, name, function(chunk)
        size = size + #chunk
        if size > MAX_ZIP32 then
          error(name .. " exceeds the 4 GiB zip limit", 0)
        end
        crc = crcUpdate(crc, chunk)
        mustWrite(chunk)
      end)
      crc = crcFinish(crc)

      local endOffset = out:seek("cur")
      if not endOffset or endOffset > MAX_ZIP32 then
        error("archive exceeds the 4 GiB zip limit", 0)
      end
      if not out:seek("set", headerOffset + 14) then
        error("cannot update zip header for " .. name, 0)
      end
      mustWrite(u32(crc) .. u32(size) .. u32(size))
      if not out:seek("set", endOffset) then
        error("cannot resume writing zip archive", 0)
      end

      central[#central + 1] = {
        name = name,
        crc = crc,
        size = size,
        offset = headerOffset,
      }
    end

    local cdOffset = out:seek("cur")
    if not cdOffset or cdOffset > MAX_ZIP32 then
      error("archive exceeds the 4 GiB zip limit", 0)
    end
    local cdSize = 0
    for _, item in ipairs(central) do
      local rec = "PK\1\2"
        .. u16(ZIP_MADE_BY)
        .. u16(20)
        .. u16(ZIP_UTF8_FLAG)
        .. u16(0)
        .. u16(modTime)
        .. u16(modDate)
        .. u32(item.crc)
        .. u32(item.size)
        .. u32(item.size)
        .. u16(#item.name)
        .. u16(0)
        .. u16(0)
        .. u16(0)
        .. u16(0)
        .. u32(0)
        .. u32(item.offset)
        .. item.name
      mustWrite(rec)
      cdSize = cdSize + #rec
    end
    if cdOffset + cdSize > MAX_ZIP32 then
      error("archive exceeds the 4 GiB zip limit", 0)
    end

    mustWrite(
      "PK\5\6"
        .. u16(0)
        .. u16(0)
        .. u16(#central)
        .. u16(#central)
        .. u32(cdSize)
        .. u32(cdOffset)
        .. u16(0)
    )
  end)

  out:close()
  if not ok then
    fsIO.remove(part)
    error(err, 0)
  end

  finish(part, outPath, stepNum)
end

-- Formats an octal TAR field with trailing NUL (and space for checksum).
local function tarOctal(value, width)
  return string.format("%0" .. (width - 1) .. "o\0", value)
end

local function tarHeader(name, prefix, mode, size, mtime, typeflag)
  local parts = {
    name .. string.rep("\0", 100 - #name),
    tarOctal(mode, 8),
    tarOctal(0, 8),
    tarOctal(0, 8),
    tarOctal(size, 12),
    tarOctal(mtime, 12),
    "        ",
    typeflag,
    string.rep("\0", 100),
    "ustar\0",
    "00",
    string.rep("\0", 32),
    string.rep("\0", 32),
    string.rep("\0", 8),
    string.rep("\0", 8),
    prefix .. string.rep("\0", 155 - #prefix),
    string.rep("\0", 12),
  }
  local raw = table.concat(parts)
  local sum = 0
  for i = 1, 512 do
    sum = sum + raw:byte(i)
  end
  return raw:sub(1, 148) .. string.format("%06o\0 ", sum) .. raw:sub(157)
end

-- Builds a PAX extended header record for a path longer than USTAR allows.
local function paxPathData(path)
  local body = " path=" .. path .. "\n"
  local len = #body + 1
  while true do
    local line = tostring(len) .. body
    if #line == len then
      return line
    end
    len = #line
  end
end

-- Splits a path into USTAR (name <= 100, prefix <= 155), or returns nil when PAX is needed.
local function splitUstar(path)
  if #path <= 100 then
    return path, ""
  end
  if #path > 256 then
    return nil
  end
  local at = math.min(#path - 1, 155)
  while at >= 1 do
    if path:byte(at) == 47 then
      local prefix = path:sub(1, at - 1)
      local name = path:sub(at + 1)
      if #name <= 100 and #prefix <= 155 then
        return name, prefix
      end
      break
    end
    at = at - 1
  end
  return nil
end

-- Writes a level-0 (DEFLATE stored blocks) gzipped TAR archive streaming from sources.
local function writeTarGz(outPath, entries, stepNum)
  local part = outPath .. ".part"
  fsIO.remove(part)
  local out, openErr = fsIO.open(part, "wb")
  if not out then
    error(openErr or ("cannot write " .. outPath), 0)
  end

  local function mustWrite(data)
    if not out:write(data) then
      error("could not write to " .. outPath, 0)
    end
  end

  local crc = 0xFFFFFFFF
  local totalSize = 0
  local bufParts = {}
  local bufLen = 0

  local function flushBlock(final)
    local block = #bufParts == 1 and bufParts[1] or table.concat(bufParts)
    bufParts = {}
    bufLen = 0
    local n = #block
    local header = string.char(final and 1 or 0) .. u16(n) .. u16(bit.bxor(n, 0xFFFF))
    mustWrite(header)
    if n > 0 then
      mustWrite(block)
    end
  end

  local function gzWrite(data)
    local pos = 1
    local len = #data
    if len == 0 then
      return
    end
    crc = crcUpdate(crc, data)
    totalSize = (totalSize + len) % 4294967296
    while pos <= len do
      local room = MAX_DEFLATE_BLOCK - bufLen
      local take = math.min(room, len - pos + 1)
      bufParts[#bufParts + 1] = data:sub(pos, pos + take - 1)
      bufLen = bufLen + take
      pos = pos + take
      if bufLen == MAX_DEFLATE_BLOCK then
        flushBlock(false)
      end
    end
  end

  local function emitHeader(path, mode, size, mtime, typeflag)
    local name, prefix = splitUstar(path)
    if not name then
      local pax = paxPathData(path)
      local paxName = path:sub(1, 100)
      gzWrite(tarHeader("PaxHeader", "", 0x1A4, #pax, mtime, "x"))
      gzWrite(pax)
      local paxPad = (512 - (#pax % 512)) % 512
      if paxPad > 0 then
        gzWrite(string.rep("\0", paxPad))
      end
      name, prefix = paxName, ""
    end
    gzWrite(tarHeader(name, prefix, mode, size, mtime, typeflag))
  end

  local mtime = os.time()
  local ok, err = pcall(function()
    -- GZIP header: magic, deflate, no flags, mtime 0, extra flags 0, OS Unix (3).
    mustWrite(string.char(0x1F, 0x8B, 0x08, 0x00, 0, 0, 0, 0, 0, 0x03))

    for _, entry in ipairs(entries) do
      local path = entry.name
      report(stepNum, path, false)
      if entry.isDir then
        emitHeader(path, tonumber("0755", 8), 0, mtime, "5")
      else
        local size = 0
        for _, src in ipairs(entry.sources) do
          if src.data ~= nil then
            size = size + #src.data
          else
            local len, sizeErr = fileSize(src.path)
            if not len then
              error(sizeErr, 0)
            end
            size = size + len
          end
        end
        local mode = entry.executable and tonumber("0755", 8) or tonumber("0644", 8)
        emitHeader(path, mode, size, mtime, "0")
        streamSources(entry.sources, stepNum, path, gzWrite)
        local pad = (512 - (size % 512)) % 512
        if pad > 0 then
          gzWrite(string.rep("\0", pad))
        end
      end
    end

    gzWrite(string.rep("\0", 1024))
    flushBlock(true)
    mustWrite(u32(crcFinish(crc)) .. u32(totalSize))
  end)

  out:close()
  if not ok then
    fsIO.remove(part)
    error(err, 0)
  end

  finish(part, outPath, stepNum)
end

local function projectEntries(files)
  local entries = {}
  for i, file in ipairs(files) do
    entries[i] = { name = file.name, sources = { { path = file.path } } }
  end
  return entries
end

-- Escapes an executable name for a freedesktop .desktop Exec= value.
local function desktopExec(name)
  if name:find('[ \t\n"\'\\><~|&;$*?#()`]') then
    return '"' .. name:gsub('[\\"`$]', "\\%0") .. '"'
  end
  return name
end

-- Builds a freedesktop .desktop entry for Linux .AppImage and .tar.gz exports (DESIGN 14.2).
local function desktopEntry(displayName, execName, iconName)
  local cleanName = tostring(displayName or execName):gsub("%c", "")
  if cleanName == "" then
    cleanName = execName
  end
  local lines = {
    "[Desktop Entry]",
    "Type=Application",
    "Name=" .. cleanName,
    "Exec=" .. desktopExec(execName),
  }
  if iconName and iconName ~= "" then
    lines[#lines + 1] = "Icon=" .. iconName
  end
  lines[#lines + 1] = "Categories=Game;"
  lines[#lines + 1] = "Terminal=false"
  return table.concat(lines, "\n") .. "\n"
end

-- Explains how to run a Linux .tar.gz export directly or install its .desktop launcher (DESIGN 14.2).
local function linuxTarReadme(displayName, execName, iconFile)
  local title = tostring(displayName or execName):gsub("%c", "")
  if title == "" then
    title = execName
  end
  local runCmd = execName:find('[ \t"\'\\]') and ('"./' .. execName:gsub('["\\]', "\\%0") .. '"') or ("./" .. execName)
  local lines = {
    title,
    "",
    "Run the game from this folder:",
    "  " .. runCmd,
    "",
    "To add it to your application menu, copy " .. execName .. ".desktop to",
    "~/.local/share/applications/ and set Exec= (and Icon=) to the full paths",
    "of ./" .. execName .. (iconFile and (" and ./" .. iconFile) or "") .. " where you unpacked this folder.",
  }
  return table.concat(lines, "\n") .. "\n"
end

-- Stock LÖVE desktop/icon files replaced by the game's own desktop entry and icon.
local function isLoveBranding(path, hasCustomIcon)
  if path == "love.desktop" or path == "share/applications/love.desktop"
    or path == "share/pixmaps/love.svg" or path:match("^share/icons/") then
    return true
  end
  return hasCustomIcon and path == "love.svg"
end

-- Collects the Linux file entries for either .tar.gz (nested under name/) or .AppImage (at AppDir root).
local function buildLinuxEntries(isAppImage)
  local name = job.name
  local hasCustomIcon = type(job.iconPng) == "string" and #job.iconPng > 0
  local hasLoveSvg = false
  local prefix = isAppImage and "" or (name .. "/")
  local entries = isAppImage and {} or { { name = prefix, isDir = true } }
  local folders = {}

  local function ensureDirs(target)
    if isAppImage then
      return
    end
    local dir = target:match("^(.*/)")
    if dir and not folders[dir] then
      local at = ""
      for part in dir:gmatch("[^/]+/") do
        at = at .. part
        if not folders[at] then
          folders[at] = true
          entries[#entries + 1] = { name = prefix .. at, isDir = true }
        end
      end
    end
  end

  for _, file in ipairs(job.runtimeFiles) do
    local path = file.name
    if not isLoveBranding(path, hasCustomIcon) then
      if path == "love.svg" then
        hasLoveSvg = true
      end
      local target = path
      local executable = path:match("^bin/") ~= nil or path:match("%.so") ~= nil
      local sources = { { path = file.path } }
      if path == "bin/love" then
        -- LÖVE runs a .love file joined to the end of its executable.
        sources[2] = { path = job.tempLove }
      elseif path == "AppRun" then
        target = isAppImage and "AppRun" or name
        executable = true
      end
      ensureDirs(target)
      entries[#entries + 1] = { name = prefix .. target, sources = sources, executable = executable }
    end
  end

  local iconName, iconFile = nil, nil
  if hasCustomIcon then
    iconName = name
    iconFile = name .. ".png"
    entries[#entries + 1] = { name = prefix .. iconFile, sources = { { data = job.iconPng } } }
  elseif hasLoveSvg then
    iconName = "love"
    iconFile = "love.svg"
  end

  entries[#entries + 1] = {
    name = prefix .. name .. ".desktop",
    sources = { { data = desktopEntry(job.displayName, name, iconName) } },
  }
  if isAppImage and iconFile then
    entries[#entries + 1] = { name = ".DirIcon", symlink = iconFile }
  elseif not isAppImage then
    entries[#entries + 1] = {
      name = prefix .. "README.txt",
      sources = { { data = linuxTarReadme(job.displayName, name, iconFile) } },
    }
  end
  return entries
end

-- Writes a Type-2 Linux AppImage: static ELF runtime stub followed immediately by a SquashFS 4.0 filesystem image.
local function writeAppImage(outPath, runtimePath, entries, stepNum)
  local part = outPath .. ".part"
  fsIO.remove(part)
  local out, openErr = fsIO.open(part, "wb")
  if not out then
    error(openErr or ("cannot write " .. outPath), 0)
  end

  local ok, err = pcall(function()
    local runtimeSize = 0
    local magic = ""
    streamSources({ { path = runtimePath } }, stepNum, "AppImage runtime", function(chunk)
      if #magic < 4 then
        magic = magic .. chunk:sub(1, 4 - #magic)
      end
      if not out:write(chunk) then
        error("could not write to " .. outPath, 0)
      end
      runtimeSize = runtimeSize + #chunk
    end)
    if runtimeSize < 64 or magic ~= "\127ELF" then
      error("The AppImage runtime is not a valid Linux ELF executable.", 0)
    end
    squashfs.write(out, runtimeSize, entries, os.time(), streamSources, report, stepNum)
  end)

  out:close()
  if not ok then
    fsIO.remove(part)
    error(err, 0)
  end

  finish(part, outPath, stepNum)
end

local function run()
  if job.kind == "love" or job.kind == "androidLove" then
    report(1, "Packing the .love file", true)
    writeZip(job.outPath, projectEntries(job.projectFiles), 1)
    return
  end

  if job.kind == "linux" then
    report(1, "Packing the .love file", true)
    writeZip(job.tempLove, projectEntries(job.projectFiles), 1)

    report(2, "Packing the Linux build", true)
    writeTarGz(job.outPath, buildLinuxEntries(false), 2)
    return
  end

  if job.kind == "linuxAppImage" then
    report(1, "Packing the .love file", true)
    writeZip(job.tempLove, projectEntries(job.projectFiles), 1)

    report(2, "Packing the Linux AppImage", true)
    writeAppImage(job.outPath, job.appimageRuntime, buildLinuxEntries(true), 2)
    return
  end

  if job.kind == "windows" then
    report(1, "Packing the .love file", true)
    writeZip(job.tempLove, projectEntries(job.projectFiles), 1)

    report(2, "Packing the Windows build", true)
    local name = job.name
    local entries = {}
    for _, file in ipairs(job.runtimeFiles) do
      local lower = file.name:lower()
      if lower == "love.exe" then
        local loveExe, readErr = readAll(file.path)
        if not loveExe then
          error(readErr, 0)
        end
        local rewritten, exeErr = exe.rewrite(loveExe, job.icons, job.exeInfo)
        if not rewritten then
          error("LÖVE's love.exe cannot take the game's icon and details: " .. tostring(exeErr), 0)
        end
        entries[#entries + 1] = {
          name = name .. "/" .. name .. ".exe",
          sources = { { data = rewritten }, { path = job.tempLove } },
        }
      elseif lower:match("%.dll$") or lower == "license.txt" then
        entries[#entries + 1] = {
          name = name .. "/" .. file.name,
          sources = { { path = file.path } },
        }
      end
    end
    writeZip(job.outPath, entries, 2)
    return
  end

  error("unknown export kind: " .. tostring(job.kind), 0)
end

local ok, err = pcall(run)
if job.tempLove then
  fsIO.remove(job.tempLove)
end
if not ok then
  return { ok = false, error = tostring(err) }
end
return { ok = true, path = job.outPath }
