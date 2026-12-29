-- Pure-Lua SquashFS 4.0 writer for Linux AppImage exports (DESIGN 14.2).
-- Streams file data blocks directly to disk without external tools, working on both Linux and Windows.
-- Runs inside export_worker.lua: uses only LuaJIT stdlib and bit.

local bit = require("bit")

local squashfs = {}

local MAGIC = "hsqs" -- 0x73717368 little-endian
local BLOCK_SIZE = 131072 -- 128 KiB
local BLOCK_LOG = 17
local META_BLOCK_SIZE = 8192 -- 8 KiB
local SUPERBLOCK_SIZE = 96
local PAD_ALIGN = 4096

-- Superblock flags: uncompressed inodes, data, fragments, xattrs, and IDs; no fragments; no xattrs.
local SUPER_FLAGS = bit.bor(0x0001, 0x0002, 0x0008, 0x0010, 0x0100, 0x0200, 0x0800)
local COMP_GZIP = 1 -- gzip id in superblock; per-block uncompressed bits skip decompression cleanly in squashfuse and unsquashfs
local DATA_UNCOMPRESSED = 0x01000000 -- bit 24
local META_UNCOMPRESSED = 0x8000 -- bit 15

local TYPE_DIR = 1
local TYPE_FILE = 2
local TYPE_SYMLINK = 3
local TYPE_EXT_DIR = 8
local TYPE_EXT_FILE = 9

local U32_MAX = 0xFFFFFFFF
local U64_NONE = "\255\255\255\255\255\255\255\255"

local function u16(n)
  return string.char(n % 256, math.floor(n / 256) % 256)
end

local function s16(n)
  if n < 0 then
    n = n + 65536
  end
  return u16(n)
end

local function u32(n)
  return string.char(
    n % 256,
    math.floor(n / 256) % 256,
    math.floor(n / 65536) % 256,
    math.floor(n / 16777216) % 256
  )
end

local function u64(n)
  local lo = n % 4294967296
  local hi = math.floor(n / 4294967296)
  return u32(lo) .. u32(hi)
end

local function inodeRef(blockOffset, offsetInBlock)
  local lo = (blockOffset % 65536) * 65536 + offsetInBlock
  local hi = math.floor(blockOffset / 65536)
  return u32(lo) .. u32(hi)
end

-- Accumulates uncompressed metadata bytes into 8 KiB SquashFS metadata blocks (each prefixed with uint16 0x8000 | len).
local function newMetaWriter()
  local blocks = {}
  local bufParts = {}
  local bufLen = 0
  local diskOffset = 0

  local function flush()
    if bufLen == 0 then
      return
    end
    local raw = #bufParts == 1 and bufParts[1] or table.concat(bufParts)
    local block = u16(META_UNCOMPRESSED + #raw) .. raw
    blocks[#blocks + 1] = block
    diskOffset = diskOffset + #block
    bufParts = {}
    bufLen = 0
  end

  local writer = {}

  function writer.pos()
    if bufLen == META_BLOCK_SIZE then
      flush()
    end
    return diskOffset, bufLen
  end

  function writer.write(data)
    local pos = 1
    local len = #data
    while pos <= len do
      if bufLen == META_BLOCK_SIZE then
        flush()
      end
      local take = math.min(META_BLOCK_SIZE - bufLen, len - pos + 1)
      bufParts[#bufParts + 1] = data:sub(pos, pos + take - 1)
      bufLen = bufLen + take
      pos = pos + take
    end
  end

  function writer.finish()
    flush()
    return blocks
  end

  return writer
end

-- Builds a sorted directory tree from flat relative entry descriptors.
local function buildTree(entries)
  local root = { kind = "dir", name = "", mode = tonumber("0755", 8), children = {}, byName = {} }
  for _, entry in ipairs(entries) do
    local rel = entry.name
    if type(rel) ~= "string" or rel == "" or rel:sub(1, 1) == "/" then
      error("squashfs: invalid entry name: " .. tostring(rel), 0)
    end
    local parts = {}
    for part in rel:gmatch("[^/]+") do
      if part == "." or part == ".." then
        error("squashfs: invalid path segment in " .. rel, 0)
      end
      parts[#parts + 1] = part
    end
    local dir = root
    for i = 1, #parts - 1 do
      local seg = parts[i]
      local child = dir.byName[seg]
      if not child then
        child = { kind = "dir", name = seg, mode = tonumber("0755", 8), children = {}, byName = {} }
        dir.byName[seg] = child
        dir.children[#dir.children + 1] = child
      elseif child.kind ~= "dir" then
        error("squashfs: file collides with directory " .. seg, 0)
      end
      dir = child
    end
    local leaf = parts[#parts]
    if entry.isDir then
      if not dir.byName[leaf] then
        local child = { kind = "dir", name = leaf, mode = tonumber("0755", 8), children = {}, byName = {} }
        dir.byName[leaf] = child
        dir.children[#dir.children + 1] = child
      end
    elseif entry.symlink then
      local node = {
        kind = "symlink",
        name = leaf,
        mode = tonumber("0777", 8),
        target = entry.symlink,
      }
      if dir.byName[leaf] then
        error("squashfs: duplicate entry " .. rel, 0)
      end
      dir.byName[leaf] = node
      dir.children[#dir.children + 1] = node
    else
      local node = {
        kind = "file",
        name = leaf,
        rel = rel,
        mode = entry.executable and tonumber("0755", 8) or tonumber("0644", 8),
        sources = entry.sources,
      }
      if dir.byName[leaf] then
        error("squashfs: duplicate entry " .. rel, 0)
      end
      dir.byName[leaf] = node
      dir.children[#dir.children + 1] = node
    end
  end

  local function sortTree(dir)
    table.sort(dir.children, function(a, b)
      return a.name < b.name
    end)
    for _, child in ipairs(dir.children) do
      if child.kind == "dir" then
        sortTree(child)
      end
    end
  end
  sortTree(root)
  return root
end

local function inodeHeader(inodeType, mode, mtime, inodeNumber)
  return u16(inodeType) .. u16(mode) .. u16(0) .. u16(0) .. u32(mtime) .. u32(inodeNumber)
end

---@class onlr.export.StreamFile
---@field write fun(self: any, data: string): any
---@field seek fun(self: any, whence: string, offset?: integer): integer?

---Writes a SquashFS 4.0 filesystem image starting at baseOffset in the open writable binary file `out`.
---@param out file*|onlr.export.StreamFile
---@param baseOffset integer byte offset in `out` where the SquashFS image begins (e.g. AppImage ELF runtime size)
---@param entries { name: string, sources?: { data?: string, path?: string }[], executable?: boolean, isDir?: boolean, symlink?: string }[]
---@param mtime integer Unix timestamp
---@param streamSources fun(sources: table[], stepNum: integer, label: string, onChunk: fun(chunk: string))
---@param report fun(stepNum: integer, line: string, force: boolean)
---@param stepNum integer
function squashfs.write(out, baseOffset, entries, mtime, streamSources, report, stepNum)
  local sqfsPos = 0

  local function mustWrite(data)
    if #data == 0 then
      return
    end
    if not out:write(data) then
      error("squashfs: write failed", 0)
    end
    sqfsPos = sqfsPos + #data
  end

  local root = buildTree(entries)

  -- Assign deterministic 1-based inode numbers in post-order (children before parent; root is last).
  local totalInodes = 0
  local function assignNumbers(node, parent)
    node.parent = parent
    if node.kind == "dir" then
      for _, child in ipairs(node.children) do
        assignNumbers(child, node)
      end
    end
    totalInodes = totalInodes + 1
    node.inodeNumber = totalInodes
  end
  assignNumbers(root, nil)

  -- Reserve space for the 96-byte superblock (patched at the end).
  mustWrite(string.rep("\0", SUPERBLOCK_SIZE))

  -- Stream regular file data blocks directly to disk in post-order.
  local function writeDataBlocks(node)
    if node.kind == "dir" then
      for _, child in ipairs(node.children) do
        writeDataBlocks(child)
      end
      return
    end
    if node.kind ~= "file" then
      return
    end
    report(stepNum, node.rel, false)
    node.blocksStart = sqfsPos
    node.fileSize = 0
    local blockSizes = {}
    local pendingParts = {}
    local pendingLen = 0

    local function flushDataBlock()
      if pendingLen == 0 then
        return
      end
      local raw = #pendingParts == 1 and pendingParts[1] or table.concat(pendingParts)
      mustWrite(raw)
      blockSizes[#blockSizes + 1] = DATA_UNCOMPRESSED + #raw
      pendingParts = {}
      pendingLen = 0
    end

    streamSources(node.sources, stepNum, node.rel, function(chunk)
      local pos = 1
      local len = #chunk
      node.fileSize = node.fileSize + len
      while pos <= len do
        local take = math.min(BLOCK_SIZE - pendingLen, len - pos + 1)
        pendingParts[#pendingParts + 1] = chunk:sub(pos, pos + take - 1)
        pendingLen = pendingLen + take
        pos = pos + take
        if pendingLen == BLOCK_SIZE then
          flushDataBlock()
        end
      end
    end)
    flushDataBlock()
    node.blockSizes = blockSizes
  end
  writeDataBlocks(root)

  -- Build inode and directory metadata tables in post-order (children are encoded before their parent directory).
  local inodeMeta = newMetaWriter()
  local dirMeta = newMetaWriter()

  local function emitNode(node)
    if node.kind == "dir" then
      local subdirs = 0
      for _, child in ipairs(node.children) do
        emitNode(child)
        if child.kind == "dir" then
          subdirs = subdirs + 1
        end
      end

      local dirBlock, dirOffset = dirMeta.pos()
      local dirBytes = 0
      local children = node.children
      local i = 1
      while i <= #children do
        local first = children[i]
        local runBlock = first.inodeBlock
        local runBase = first.inodeNumber
        local runEnd = i
        while runEnd < #children and (runEnd - i + 1) < 256 do
          local nxt = children[runEnd + 1]
          local diff = nxt.inodeNumber - runBase
          if nxt.inodeBlock ~= runBlock or diff < -32768 or diff > 32767 then
            break
          end
          runEnd = runEnd + 1
        end
        local count = runEnd - i + 1
        dirMeta.write(u32(count - 1) .. u32(runBlock) .. u32(runBase))
        dirBytes = dirBytes + 12
        for j = i, runEnd do
          local child = children[j]
          local name = child.name
          dirMeta.write(u16(child.inodeOffset) .. s16(child.inodeNumber - runBase) .. u16(child.dirType) .. u16(#name - 1) .. name)
          dirBytes = dirBytes + 8 + #name
        end
        i = runEnd + 1
      end

      local dirSize = dirBytes + 3
      local parentInode = node.parent and node.parent.inodeNumber or (totalInodes + 1)
      local linkCount = 2 + subdirs
      node.inodeBlock, node.inodeOffset = inodeMeta.pos()
      node.dirType = TYPE_DIR
      if dirSize <= 65535 then
        inodeMeta.write(
          inodeHeader(TYPE_DIR, node.mode, mtime, node.inodeNumber)
            .. u32(dirBlock) .. u32(linkCount) .. u16(dirSize) .. u16(dirOffset) .. u32(parentInode)
        )
      else
        inodeMeta.write(
          inodeHeader(TYPE_EXT_DIR, node.mode, mtime, node.inodeNumber)
            .. u32(linkCount) .. u32(dirSize) .. u32(dirBlock) .. u32(parentInode)
            .. u16(0) .. u16(dirOffset) .. u32(U32_MAX)
        )
      end
      return
    end

    if node.kind == "symlink" then
      node.inodeBlock, node.inodeOffset = inodeMeta.pos()
      node.dirType = TYPE_SYMLINK
      inodeMeta.write(
        inodeHeader(TYPE_SYMLINK, node.mode, mtime, node.inodeNumber)
          .. u32(1) .. u32(#node.target) .. node.target
      )
      return
    end

    -- Regular file
    node.inodeBlock, node.inodeOffset = inodeMeta.pos()
    node.dirType = TYPE_FILE
    local sizeParts = {}
    for idx, sz in ipairs(node.blockSizes) do
      sizeParts[idx] = u32(sz)
    end
    local blockList = table.concat(sizeParts)
    if node.blocksStart <= U32_MAX and node.fileSize <= U32_MAX then
      inodeMeta.write(
        inodeHeader(TYPE_FILE, node.mode, mtime, node.inodeNumber)
          .. u32(node.blocksStart) .. u32(U32_MAX) .. u32(0) .. u32(node.fileSize) .. blockList
      )
    else
      inodeMeta.write(
        inodeHeader(TYPE_EXT_FILE, node.mode, mtime, node.inodeNumber)
          .. u64(node.blocksStart) .. u64(node.fileSize) .. u64(0)
          .. u32(1) .. u32(U32_MAX) .. u32(0) .. u32(U32_MAX) .. blockList
      )
    end
  end
  emitNode(root)

  -- Write Inode Table, Directory Table, and ID Table.
  local inodeTableStart = sqfsPos
  for _, blk in ipairs(inodeMeta.finish()) do
    mustWrite(blk)
  end

  local dirTableStart = sqfsPos
  for _, blk in ipairs(dirMeta.finish()) do
    mustWrite(blk)
  end

  local idBlockStart = sqfsPos
  mustWrite(u16(META_UNCOMPRESSED + 4) .. u32(0)) -- single UID/GID entry: 0

  local idTableStart = sqfsPos
  mustWrite(u64(idBlockStart))

  local bytesUsed = sqfsPos
  local pad = (PAD_ALIGN - (bytesUsed % PAD_ALIGN)) % PAD_ALIGN
  if pad > 0 then
    mustWrite(string.rep("\0", pad))
  end

  -- Patch the 96-byte superblock at baseOffset.
  local superblock = MAGIC
    .. u32(totalInodes)
    .. u32(mtime)
    .. u32(BLOCK_SIZE)
    .. u32(0) -- fragments
    .. u16(COMP_GZIP)
    .. u16(BLOCK_LOG)
    .. u16(SUPER_FLAGS)
    .. u16(1) -- no_ids
    .. u16(4) -- s_major
    .. u16(0) -- s_minor
    .. inodeRef(root.inodeBlock, root.inodeOffset)
    .. u64(bytesUsed)
    .. u64(idTableStart)
    .. U64_NONE -- xattr_id_table_start
    .. u64(inodeTableStart)
    .. u64(dirTableStart)
    .. U64_NONE -- fragment_table_start
    .. U64_NONE -- lookup_table_start

  assert(#superblock == SUPERBLOCK_SIZE, "superblock must be 96 bytes")
  if not out:seek("set", baseOffset) or not out:write(superblock) then
    error("squashfs: could not write superblock", 0)
  end
  out:seek("end", 0)
end

return squashfs
