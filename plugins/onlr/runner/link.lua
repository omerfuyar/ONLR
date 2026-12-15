-- The link (DESIGN 12.2): a TCP connection on this computer between the editor, which listens, and a runner.
-- A message is a Lua table written as text, and may carry a block of bytes after it, such as a frame's pixels.
-- Each message starts with a line of two numbers: the size of the text and the size of the block.

local part = ...
local socket = require("socket")
local wire = part("wire")
local memory = part("memory")
local ffi = require("ffi")

local link = {}

---@type table? the connection, LuaSocket's
local connection
local buffer = ""

-- What waits to be sent, the first in front, each as { bytes = text, type = the message's type }, and how many bytes of the first
-- went already. A message's block waits as an item of its own after its start, so a frame's pixels are sent as they are, not
-- copied into one text with its start, which costs a 1200 by 650 frame more than a millisecond (DESIGN 12.4). A send never waits: what the system does not take now goes at the next flush, so an editor that stops reading
-- stops neither the game nor the link (DESIGN 12.2).
local queue = {}
local sentOfFirst = 0
local waiting = 0

-- Messages that only their newest matters of: one that waits unsent is replaced by the next of its type.
local NEWEST = { values = true, tree = true, stats = true }

-- Past this many bytes waiting, the editor reads nothing, and the link is closed.
link.LIMIT = 64 * 1024 * 1024

---Whether the editor closed the link, or it never opened.
link.closed = true

-- how a message is written and read, which the editor's end shares
link.write, link.read = wire.write, wire.read

---Connects to the editor, which listens on a port of this computer, and sends first the token that the editor gave the runner, so
---the editor knows that the link is its runner's (DESIGN 12.2).
---@param port integer
---@param token string
---@return boolean ok
function link.connect(port, token)
  local c = socket.tcp()
  c:settimeout(5)
  if not c:connect("127.0.0.1", port) then
    return false
  end
  c:setoption("tcp-nodelay", true)
  c:settimeout(0)
  connection = c
  link.closed = false
  link.send({ type = "token", token = token, pid = memory.pid() })
  return true
end

-- Ends the link from this side.
local function close()
  if connection then
    connection:close()
  end
  connection, queue, sentOfFirst, waiting = nil, {}, 0, 0
  link.closed = true
end

---Sends what waits, as much as the system takes now, or waiting at most some seconds for all of it.
---@param seconds number? how long to wait; 0 or nil waits not at all
---@return boolean all whether nothing waits now
function link.flush(seconds)
  local deadline = socket.gettime() + (seconds or 0)
  while connection and #queue > 0 do
    local first = queue[1]
    local last, err, partial = connection:send(first.bytes, sentOfFirst + 1)
    last = last or partial or sentOfFirst
    waiting = waiting - (last - sentOfFirst)
    sentOfFirst = last
    if sentOfFirst >= #first.bytes then
      table.remove(queue, 1)
      sentOfFirst = 0
    elseif err == "closed" then
      close()
    elseif socket.gettime() < deadline then
      socket.select(nil, { connection }, deadline - socket.gettime())
    else
      break
    end
  end
  return #queue == 0
end

---Sends a message, and a block of bytes after it when one is given, without waiting: what the system does not take now is sent
---at the next flush, which each frame calls through poll.
---@param message table
---@param block string?
function link.send(message, block)
  if not connection then
    return
  end
  local bytes = wire.head(message, block)
  local item = { bytes = bytes, type = message.type }
  local replaced = false
  if NEWEST[message.type] then
    -- the first may have started to go, so only the others are replaced
    for i = 2, #queue do
      if queue[i].type == message.type and not queue[i].block then
        waiting = waiting - #queue[i].bytes
        queue[i], replaced = item, true
        break
      end
    end
  end
  if not replaced then
    queue[#queue + 1] = item
  end
  waiting = waiting + #bytes
  if block and #block > 0 then
    queue[#queue + 1] = { bytes = block, type = message.type, block = true }
    waiting = waiting + #block
  end
  if waiting > link.LIMIT then
    close()
    return
  end
  link.flush()
end

-- How many frames of a view may be on their way to the editor at once: the runner draws the next while the editor shows the last
-- (DESIGN 12.4). Each has a slot of its own in the view's memory.
link.IN_FLIGHT = memory.SLOTS

---How much larger than its frames a view's memory is made, so it keeps it while the view grows a little (DESIGN 12.4).
link.ROOM = 1.5

---Whether frames go through memory that the editor shares, until it says that it cannot open it (DESIGN 12.4).
link.memory = true

---Takes away a view's memory, as when it closes or changes size, and tells the editor, which closes its end.
---@param view table
function link.dropMemory(view)
  local region = view.memory
  if region then
    view.memory = nil
    memory.close(region)
    link.send({ type = "memoryGone", name = region.name })
  end
end

---Sends a view's frame (DESIGN 12.4): its pixels, which data holds, in the view's slot of memory after the last, which the frame
---names, at the slot's fixed start, or after the message on the link when there is no memory. The editor answers each frame with shown, and a slot is written
---again only after that, as at most IN_FLIGHT frames are on their way.
---@param view table the view, which keeps its memory and its last slot
---@param message table the frame's message, its place and size
---@param data love.ImageData its pixels, released here
function link.sendFrame(view, message, data)
  local size = data:getSize()
  local needed = size * link.IN_FLIGHT
  -- the memory is kept while the frames fit in it, and made with room to grow, so a view that a divider's drag resizes at each step
  -- does not make and unmap memory at each step, at both ends; a frame of less than a quarter of it gives its memory back
  if view.memory and (not link.memory or view.memory.size < needed or view.memory.size > needed * 4) then
    link.dropMemory(view)
  end
  if link.memory and not view.memory then
    view.memory = memory.create(math.ceil(needed * link.ROOM / 65536) * 65536)
    link.memory = view.memory ~= nil
  end
  local region = view.memory
  if not region then
    local pixels = data:getString()
    data:release()
    link.send(message, pixels)
    return
  end
  view.slot = ((view.slot or -1) + 1) % link.IN_FLIGHT
  ffi.copy(region.ptr + memory.slotStart(region.size, view.slot), data:getFFIPointer(), size)
  data:release()
  message.memory, message.memorySize, message.slot = region.name, region.size, view.slot
  link.send(message)
end

---Gives the messages that arrived, each as { message, block }, without waiting.
---@return {[1]: table, [2]: string}[]
function link.poll()
  local messages = {}
  if not connection then
    return messages
  end
  link.flush()
  if not connection then
    return messages
  end
  while true do
    local bytes, err, partial = connection:receive(65536)
    bytes = bytes or partial
    if bytes and #bytes > 0 then
      buffer = buffer .. bytes
    end
    if err == "closed" then
      link.closed = true
    end
    if err or not bytes or #bytes == 0 then
      break
    end
  end
  while true do
    local textSize, blockSize, headerEnd = wire.header(buffer:sub(1, wire.HEADER))
    if textSize == false then
      -- a first line that is not one of wire's is never read on, so the link ends
      buffer = ""
      close()
      break
    elseif not textSize then
      break
    end
    if #buffer < headerEnd - 1 + textSize + blockSize then
      break
    end
    local text = buffer:sub(headerEnd, headerEnd + textSize - 1)
    local block = buffer:sub(headerEnd + textSize, headerEnd + textSize + blockSize - 1)
    buffer = buffer:sub(headerEnd + textSize + blockSize)
    local message = link.read(text)
    if message then
      messages[#messages + 1] = { message, block }
    end
  end
  return messages
end

---Waits until a message may have arrived, at most some seconds.
---@param seconds number
function link.wait(seconds)
  if connection and not link.closed then
    -- what waits to be sent wakes it too, when the system can take more
    socket.select({ connection }, #queue > 0 and { connection } or nil, seconds)
  else
    socket.sleep(seconds)
  end
end

return link
