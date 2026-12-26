-- The editor's end of the link (DESIGN 12.2): it reads the messages that arrived without copying their blocks. How a message is
-- written and read is runner/wire.lua's, which the runner's end loads too.

local ffi = require("ffi")

local link = {}

-- how a message is written and read, which the runner's end shares
local wire = assert(loadfile(require("ecs").plugin.folder .. "runner/wire.lua"))()
link.write, link.pack = wire.write, wire.pack
link.MUTE, link.UNMUTE = wire.MUTE, wire.UNMUTE
local HEADER = wire.HEADER
-- the memory that a runner shares, where its views' frames lie (DESIGN 12.4)
local memory = assert(loadfile(require("ecs").plugin.folder .. "runner/memory.lua"))()
-- the bounds of a view of the running game as numbers, which the game writes (DESIGN 12.6)
local records = assert(loadfile(require("ecs").plugin.folder .. "runner/records.lua"))()

-- A running node's number as the text that the node view knows it by, made once for each number: a game that makes nodes all the
-- time starts the list again past many.
local names, nameCount = {}, 0
local function nameOf(n)
  local name = names[n]
  if not name then
    if nameCount > 100000 then
      names, nameCount = {}, 0
    end
    name = tostring(n)
    names[n], nameCount = name, nameCount + 1
  end
  return name
end

---Reads the bounds of a frame of a view of the running game from its block (DESIGN 12.6) into what a node view reads, as the preview's
---text gives it: every node as nodes, for full; else the changed records as changed, and the order of all the nodes' names as order,
---when it came. A block that does not hold what the message counts gives nothing.
---@param message table records, order, full and errors
---@param block ffi.cdata*?
---@param size integer
---@return boolean ok
function link.readBounds(message, block, size)
  local count, order = tonumber(message.records) or 0, tonumber(message.order) or 0
  if size ~= (count * records.RECORD + order) * 8 or (size > 0 and not block) then
    return false
  end
  local data = size > 0 and records.doubles(block) or nil
  local errors = type(message.errors) == "table" and message.errors or nil
  local list = {}
  for i = 0, count - 1 do
    list[i + 1] = records.read(data, i, nameOf, errors)
  end
  local ordered = message.order ~= nil
  message.nodes, message.changed, message.order = nil, nil, nil
  if message.full then
    message.nodes = list
  else
    message.changed = list
    -- an order of none is the order of a view that no node is in any more
    if ordered then
      local at, names = count * records.RECORD, {}
      for i = 0, order - 1 do
        names[i + 1] = nameOf(assert(data)[at + i])
      end
      message.order = names
    end
  end
  return true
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

-- Whether a value is a whole number from low to high.
local function whole(value, low, high)
  return type(value) == "number" and value == math.floor(value) and value >= low and value <= high
end

---The pixels of a frame that lie in the memory that its runner shares (DESIGN 12.4), as a block that the link would give, read during
---the frame's handling only; nil when the memory is not the runner's, does not open, or its slot does not hold the frame.
---@param regions table<string, onlr.memory.region> the runner's open memory, by name
---@param pid integer the runner's process, whose names of memory alone are opened
---@param message table the frame: its memory's name and size, its slot, and its width and height
---@return ffi.cdata*? block
---@return integer size
function link.frameBlock(regions, pid, message)
  local name, total, slot = message.memory, message.memorySize, message.slot
  local size = whole(message.width, 1, 65536) and whole(message.height, 1, 65536) and message.width * message.height * 4 or 0
  if not memory.owns(name, pid) or not whole(total, 1, 2 ^ 40) or not whole(slot, 0, memory.SLOTS - 1) or size <= 0 then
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
  local start = memory.slotStart(region.size, slot)
  if start + size > memory.slotStart(region.size, slot + 1) then
    return nil, 0
  end
  return arrayAt(region.ptr + start, size), size
end

---Closes a runner's memory that it took away, as when a view closed or changed size. A name that is not the runner's is passed by.
---@param regions table<string, onlr.memory.region>
---@param pid integer the runner's process
---@param name string
function link.dropMemory(regions, pid, name)
  local region = regions[name]
  if region then
    regions[name] = nil
    memory.close(region)
  elseif memory.owns(name, pid) then
    -- a frame of it never came, so its name is still there
    memory.remove(name)
  end
end

---Closes all of a runner's memory, as when it ended.
---@param regions table<string, onlr.memory.region>
function link.closeMemory(regions)
  for name, region in pairs(regions) do
    regions[name] = nil
    memory.close(region)
  end
end

---Takes the whole messages out of what arrived, and gives each to handle. A message's block is given where it lies in buf,
---without a copy, as an array of bytes, so it is read during handle only, which must not change buf.
---@param buf string.buffer what arrived and was not read yet; what is left is the start of a message
---@param handle fun(message: table, block: ffi.cdata*?, size: integer): boolean? false stops the reading, as when the link must end
---@param largest (fun(): integer?)? the most bytes that the next message may take, or nil for wire's own limit; asked before each
---message, as a connection's limit changes once it gave the runner's token (DESIGN 12.2)
---@return boolean ok false when what arrived is not a message of wire's, or handle stopped it, and the link must end (DESIGN 12.2)
function link.unpack(buf, handle, largest)
  while true do
    local ptr, len = buf:ref()
    local textSize, blockSize, headerEnd = wire.header(ffi.string(ptr, math.min(len, HEADER)))
    if textSize == false then
      return false
    elseif not textSize or not blockSize or not headerEnd then
      return true
    end
    local total = headerEnd - 1 + textSize + blockSize
    local most = largest and largest()
    if most and total > most then
      return false
    elseif len < total then
      return true
    end
    local text = ffi.string(ptr + headerEnd - 1, textSize)
    local message = wire.read(text)
    if not message then
      return false
    end
    local block
    if blockSize > 0 then
      block = arrayAt(ptr + headerEnd - 1 + textSize, blockSize)
    end
    if handle(message, block, blockSize) == false then
      return false
    end
    buf:skip(total)
  end
end

return link
