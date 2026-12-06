-- The editor's end of the link (DESIGN 12.2): it reads the messages that arrived without copying their blocks. How a message is
-- written and read is runner/wire.lua's, which the runner's end loads too.

local ffi = require("ffi")

local link = {}

-- how a message is written and read, which the runner's end shares
local wire = assert(loadfile(require("ecs").plugin.folder .. "runner/wire.lua"))()
link.write, link.pack = wire.write, wire.pack
local HEADER = wire.HEADER
-- the memory that a runner shares, where its views' frames lie (DESIGN 12.4)
local memory = assert(loadfile(require("ecs").plugin.folder .. "runner/memory.lua"))()

---The size of the first message of what arrived, when its first line has arrived.
---@param buf string.buffer what arrived and was not read yet
---@return integer?
function link.need(buf)
  local ptr, len = buf:ref()
  local textSize, blockSize, headerEnd = wire.header(ffi.string(ptr, math.min(len, HEADER)))
  return textSize and headerEnd - 1 + textSize + blockSize
end

-- The types of arrays of bytes, by their size, so a block's view, which OpenECS's functions take as bytes, is made without a
-- new type for each frame.
local arrays, arrayCount = {}, 0

-- An array of size bytes where ptr points.
local function arrayAt(ptr, size)
  local array = arrays[size]
  if not array then
    array = ffi.typeof("uint8_t(*)[$]", size)
    -- a view's size changes rarely, so few types are kept
    if arrayCount >= 8 then
      arrays, arrayCount = {}, 0
    end
    arrays[size], arrayCount = array, arrayCount + 1
  end
  return ffi.cast(array, ptr)[0]
end

---The pixels of a frame that lie in the memory that its runner shares (DESIGN 12.4), as a block that the link would give, read during
---the frame's handling only; nil when the memory does not open, or is smaller than the frame says.
---@param regions table<string, onlr.memory.region> the runner's open memory, by name
---@param message table the frame: its memory's name and size, its slot, and its width and height
---@return ffi.cdata*? block
---@return integer size
function link.frameBlock(regions, message)
  local name, total, slot = message.memory, message.memorySize, message.slot
  local size = type(message.width) == "number" and type(message.height) == "number" and message.width * message.height * 4 or 0
  if type(name) ~= "string" or type(total) ~= "number" or type(slot) ~= "number" or size <= 0 or (slot + 1) * size > total then
    return nil, 0
  end
  local region = regions[name]
  if not region then
    region = memory.open(name, total)
    if not region then
      return nil, 0
    end
    regions[name] = region
  end
  return arrayAt(region.ptr + slot * size, size), size
end

---Closes a runner's memory that it took away, as when a view closed or changed size.
---@param regions table<string, onlr.memory.region>
---@param name string
function link.dropMemory(regions, name)
  local region = regions[name]
  if region then
    regions[name] = nil
    memory.close(region)
  elseif type(name) == "string" then
    -- a frame of it never came, so its name is still there
    memory.remove(name)
  end
end

---Takes the whole messages out of what arrived, and gives each to handle. A message's block is given where it lies in buf,
---without a copy, as an array of bytes, so it is read during handle only, which must not change buf.
---@param buf string.buffer what arrived and was not read yet; what is left is the start of a message
---@param handle fun(message: table, block: ffi.cdata*?, size: integer)
function link.unpack(buf, handle)
  while true do
    local ptr, len = buf:ref()
    local textSize, blockSize, headerEnd = wire.header(ffi.string(ptr, math.min(len, HEADER)))
    if not textSize or not blockSize or not headerEnd then
      return
    end
    local total = headerEnd - 1 + textSize + blockSize
    if len < total then
      return
    end
    local text = ffi.string(ptr + headerEnd - 1, textSize)
    local message = wire.read(text)
    if message then
      local block
      if blockSize > 0 then
        block = arrayAt(ptr + headerEnd - 1 + textSize, blockSize)
      end
      handle(message, block, blockSize)
    end
    buf:skip(total)
  end
end

return link
