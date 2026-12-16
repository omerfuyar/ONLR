-- Memory that the runner and the editor share, where a view's frames lie in place of the link (DESIGN 12.4). The runner makes a
-- region for each view, named for its process, and writes the frames' pixels into it; the editor opens it by the name that a frame
-- gives, and hands the pixels to the graphics card from where they lie. Both ends load this file, as wire.lua, with LuaJIT's FFI and
-- nothing of LÖVE or OpenECS: POSIX's shm_open and mmap on Linux and macOS, a file mapping of the system's paging file on Windows.

local ffi = require("ffi")

local memory = {}

---How many frames of a view may be on their way to the editor at once: the runner draws the next while the editor shows the last
---(DESIGN 12.4). Each has a slot of its own in the view's region.
memory.SLOTS = 2

---Where a slot of a region of size bytes starts: each slot is a fixed part of the region, whatever the size of the frame in it, so
---a frame of a new size never writes over one of an older size that is still on its way (DESIGN 12.4).
---@param size integer the region's size
---@param slot integer from 0
---@return integer
function memory.slotStart(size, slot)
  return slot * math.floor(size / memory.SLOTS)
end

local windows = ffi.os == "Windows"

-- Each declaration on its own, as another part of the same process may have declared it already, and declaring one twice fails.
local function declare(...)
  for i = 1, select("#", ...) do
    pcall(ffi.cdef, (select(i, ...)))
  end
end

local C = ffi.C
local rt -- where POSIX's shm_open lies: the C library, or librt before glibc 2.34
local O_RDWR, O_CREAT, O_EXCL = 2, 0x40, 0x80
if ffi.os == "OSX" or ffi.os == "BSD" then
  O_CREAT, O_EXCL = 0x200, 0x800
end

if windows then
  declare(
    "void *__stdcall CreateFileMappingA(void *file, void *attributes, uint32_t protect, uint32_t sizeHigh, uint32_t sizeLow, const char *name);",
    "void *__stdcall OpenFileMappingA(uint32_t access, int inherit, const char *name);",
    "void *__stdcall MapViewOfFile(void *mapping, uint32_t access, uint32_t offsetHigh, uint32_t offsetLow, size_t size);",
    "int __stdcall UnmapViewOfFile(const void *address);",
    "int __stdcall CloseHandle(void *handle);",
    "uint32_t __stdcall GetCurrentProcessId(void);"
  )
else
  declare(
    -- macOS declares shm_open with a variable count of arguments, which its ARM processors pass apart from the others
    (ffi.os == "OSX" and "int shm_open(const char *name, int flags, ...);" or "int shm_open(const char *name, int flags, uint32_t mode);"),
    "int shm_unlink(const char *name);",
    "int ftruncate(int fd, int64_t size);",
    "void *mmap(void *address, size_t size, int protect, int flags, int fd, int64_t offset);",
    "int munmap(void *address, size_t size);",
    "int close(int fd);",
    "int getpid(void);"
  )
  if pcall(function()
    return C.shm_open
  end) then
    rt = C
  else
    local ok, lib = pcall(ffi.load, "rt")
    rt = ok and lib or nil
  end
end

local PAGE_READWRITE, FILE_MAP_ALL_ACCESS = 0x04, 0x000F001F
local MAP_FAILED = ffi.cast("void *", -1)

---@class onlr.memory.region
---@field name string
---@field size integer bytes
---@field ptr ffi.cdata* the region's first byte, a uint8_t*
---@field handle ffi.cdata*? Windows's mapping

-- A name of this process's, which no other process makes: Windows's names of a session, and POSIX's, which macOS keeps under 32
-- letters.
local count = 0
local function newName()
  count = count + 1
  local pid = windows and C.GetCurrentProcessId() or C.getpid()
  return windows and ("Local\\onlr-%d-%d"):format(pid, count) or ("/onlr-%d-%d"):format(pid, count)
end

---This process's number, which the names of its regions hold.
---@return integer
function memory.pid()
  return tonumber(windows and C.GetCurrentProcessId() or C.getpid()) --[[@as integer]]
end

---Whether a name is one that the process of number pid makes, so the editor opens and takes away no other memory of the system
---when a runner names it (DESIGN 12.4).
---@param name any
---@param pid integer
---@return boolean
function memory.owns(name, pid)
  local prefix = (windows and "Local\\onlr-%d-" or "/onlr-%d-"):format(pid)
  return type(name) == "string" and name:sub(1, #prefix) == prefix and name:sub(#prefix + 1):match("^%d+$") ~= nil
end

local function map(name, size, handle, fd)
  local address
  if windows then
    address = C.MapViewOfFile(handle, FILE_MAP_ALL_ACCESS, 0, 0, size)
    if address == nil then
      C.CloseHandle(handle)
      return nil
    end
  else
    address = C.mmap(nil, size, 3, 1, fd, 0) -- PROT_READ | PROT_WRITE, MAP_SHARED
    C.close(fd)
    if address == MAP_FAILED then
      return nil
    end
  end
  -- closed when nothing holds it any more, as an editor's runner that ended, and else by memory.close
  local ptr = ffi.gc(ffi.cast("uint8_t *", address), windows and function(p)
    C.UnmapViewOfFile(p)
    C.CloseHandle(handle)
  end or function(p)
    C.munmap(p, size)
  end)
  return { name = name, size = size, ptr = ptr, handle = handle }
end

---Makes a region of size bytes under a new name, which the editor opens; nil when the system has none to give.
---@param size integer
---@return onlr.memory.region?
function memory.create(size)
  if windows then
    local name = newName()
    local handle = C.CreateFileMappingA(ffi.cast("void *", -1), nil, PAGE_READWRITE, math.floor(size / 2 ^ 32), size % 2 ^ 32, name)
    return handle ~= nil and map(name, size, handle) or nil
  end
  if not rt then
    return nil
  end
  for _ = 1, 8 do
    local name = newName()
    local fd = rt.shm_open(name, O_RDWR + O_CREAT + O_EXCL, ffi.cast("uint32_t", 384)) -- read and written by its owner only
    if fd >= 0 then
      if C.ftruncate(fd, size) ~= 0 then
        C.close(fd)
        rt.shm_unlink(name)
        return nil
      end
      local region = map(name, size, nil, fd)
      if not region then
        rt.shm_unlink(name)
      end
      return region
    end
  end
  return nil
end

---Opens a region that the other end made, of size bytes; nil when it is gone or smaller. On POSIX its name goes at once, so a
---region whose two ends closed leaves nothing behind.
---@param name string
---@param size integer
---@return onlr.memory.region?
function memory.open(name, size)
  if windows then
    local handle = C.OpenFileMappingA(FILE_MAP_ALL_ACCESS, 0, name)
    return handle ~= nil and map(name, size, handle) or nil
  end
  if not rt then
    return nil
  end
  local fd = rt.shm_open(name, O_RDWR, ffi.cast("uint32_t", 0))
  rt.shm_unlink(name)
  if fd < 0 then
    return nil
  end
  return map(name, size, nil, fd)
end

---Closes this end of a region. Its memory goes when both ends closed it.
---@param region onlr.memory.region
function memory.close(region)
  if not region.ptr then
    return
  end
  ffi.gc(region.ptr, nil)
  if windows then
    C.UnmapViewOfFile(region.ptr)
    C.CloseHandle(region.handle)
  else
    C.munmap(region.ptr, region.size)
  end
  region.ptr = nil
end

---Takes away a region's name, which the editor has not opened, as when the runner ends before it. Windows takes the name away
---itself, with the last handle.
---@param name string
function memory.remove(name)
  if rt then
    rt.shm_unlink(name)
  end
end

return memory
