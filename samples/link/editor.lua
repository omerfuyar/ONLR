-- The editor's side of the link, for the test: it listens on a free port of 127.0.0.1, starts a runner,
-- and sends and reads messages as DESIGN 12.2 says.
local socket = require("socket")
local ffi = require("ffi")

local editor = {}

-- The repository's folder, and LÖVE's executable, which test.sh names in LOVE.
local root = love.filesystem.getSource() .. "/../.."
-- the repository, whose runner the test also loads in part (touch.lua)
editor.root = root
local love2d = os.getenv("LOVE") or "love"
-- the memory that the runner shares, where its frames' pixels lie (DESIGN 12.4)
local memory = assert(loadfile(root .. "/plugins/onlr/runner/memory.lua"))()
-- how a message's text is read (DESIGN 12.2)
local wire = assert(loadfile(root .. "/plugins/onlr/runner/wire.lua"))()
editor.wire = wire
-- the bounds of a view of the running game as numbers (DESIGN 12.6)
local records = assert(loadfile(root .. "/plugins/onlr/runner/records.lua"))()

-- A view of the running game's bounds, read from their block into nodes, or changed and order, as the editor reads them.
local function readBounds(message, block)
  if message.type ~= "bounds" or message.records == nil then
    return
  end
  local data = records.doubles(ffi.cast("const char *", block))
  local list = {}
  for i = 0, message.records - 1 do
    list[i + 1] = records.read(data, i, tostring, message.errors)
  end
  local order = message.order
  message.nodes, message.changed, message.order = nil, nil, nil
  if message.full then
    message.nodes = list
  else
    message.changed = list
    if order then
      message.order = {}
      for i = 0, order - 1 do
        message.order[i + 1] = tostring(data[message.records * records.RECORD + i])
      end
    end
  end
end

local function escape(c)
  return ("\\%03d"):format(c:byte())
end

local function write(value)
  local kind = type(value)
  if kind == "string" then
    return '"' .. value:gsub('[%c"\\]', escape) .. '"'
  elseif kind == "table" then
    local parts = {}
    for key, item in pairs(value) do
      parts[#parts + 1] = "[" .. write(key) .. "]=" .. write(item)
    end
    return "{" .. table.concat(parts, ",") .. "}"
  end
  return tostring(value)
end

---Starts a runner on a sample, and waits for it to connect.
---@param sample string such as "coinrun"
---@param mode "preview"|"game"
---@param more string? more arguments
---@return table runner with send, receive, expect and stopped
function editor.start(sample, mode, more)
  local server = assert(socket.bind("127.0.0.1", 0))
  local _, port = server:getsockname()
  local log = os.tmpname()
  if log:find("^\\") then
    -- Windows' C runtime names a file at the drive's root, where a program may not write: the user's temporary folder holds it
    log = (os.getenv("TEMP") or ".") .. log
  end
  -- the runner's token, which the editor gives it in its environment, and the link's first message gives back (DESIGN 12.2)
  local token = ("test%d%d"):format(os.time(), math.random(1e9))
  if package.config:sub(1, 1) == "\\" then
    -- Windows' cmd: start runs it beside the test, and shuild's job for the test ends a runner that the test leaves behind
    os.execute(('start "" /b cmd /c "set ONLR_LINK_TOKEN=%s&& "%s" "%s" --onlr-runner="%s" --onlr-mode=%s --onlr-port=%d %s > "%s" 2>&1"'):format(
      token, love2d, root .. "/samples/" .. sample, root .. "/plugins/onlr/runner", mode, port, more or "", log))
  else
    -- timeout ends a runner that the test leaves behind, such as one that shows an error.
    os.execute(("ONLR_LINK_TOKEN=%s timeout 60 %q %q --onlr-runner=%q --onlr-mode=%s --onlr-port=%d %s > %q 2>&1 &"):format(
      token, love2d, root .. "/samples/" .. sample, root .. "/plugins/onlr/runner", mode, port, more or "", log))
  end
  server:settimeout(10)
  local connection = assert(server:accept(), "the runner did not connect")
  server:close()
  connection:settimeout(0)

  local runner = { log = log, token = token }
  local buffer = ""
  local regions = {}

  -- A frame's pixels, from the memory that it names, as the editor reads them (DESIGN 12.4); the block of a frame that came through
  -- the link. runner.memoryFrames counts the frames that came through memory.
  local function pixelsOf(message, block)
    if message.type == "memoryGone" and regions[message.name] then
      memory.close(regions[message.name])
      regions[message.name] = nil
    end
    if (message.type ~= "frame" and message.type ~= "camera") or not message.memory or runner.stopping then
      return block
    end
    local region = regions[message.memory] or assert(memory.open(message.memory, message.memorySize), "the frame's memory does not open")
    regions[message.memory] = region
    runner.memoryFrames = (runner.memoryFrames or 0) + 1
    local size = message.width * message.height * 4
    return ffi.string(region.ptr + memory.slotStart(region.size, message.slot), size)
  end

  function runner.send(message, block)
    local text = write(message)
    block = block or ""
    connection:settimeout(5)
    connection:send(("%d %d\n"):format(#text, #block) .. text .. block)
    connection:settimeout(0)
  end

  -- Reads one message, waiting at most some seconds. Gives the message and its block of bytes, or nil.
  function runner.receive(seconds)
    local deadline = socket.gettime() + (seconds or 5)
    while true do
      local textSize, blockSize, headerEnd = buffer:match("^(%d+) (%d+)\n()")
      if textSize and #buffer >= headerEnd - 1 + textSize + blockSize then
        local text = buffer:sub(headerEnd, headerEnd + textSize - 1)
        local block = buffer:sub(headerEnd + textSize, headerEnd + textSize + blockSize - 1)
        buffer = buffer:sub(headerEnd + textSize + blockSize)
        local message = assert(wire.read(text), "a message that is not wire's")
        readBounds(message, block)
        return message, pixelsOf(message, block)
      end
      local left = deadline - socket.gettime()
      if left <= 0 then
        return nil
      end
      socket.select({ connection }, nil, left)
      local bytes, err, partial = connection:receive(1048576)
      bytes = bytes or partial
      if bytes and #bytes > 0 then
        buffer = buffer .. bytes
      elseif err == "closed" then
        runner.closed = true
        return nil
      end
    end
  end

  -- Reads messages until one of a type arrives, and gives it. The others are dropped.
  function runner.expect(kind, seconds)
    local deadline = socket.gettime() + (seconds or 5)
    while socket.gettime() < deadline do
      local message, block = runner.receive(deadline - socket.gettime())
      if not message then
        return nil
      end
      if message.type == kind then
        return message, block
      end
    end
  end

  -- Whether the runner closed the link, which it does when it ends. A frame that it sent before is not read: on Windows, its memory goes
  -- with the runner, and the editor reads nothing more of a runner that it stops either (DESIGN 12.4).
  function runner.stopped(seconds)
    runner.stopping = true
    local deadline = socket.gettime() + (seconds or 5)
    while not runner.closed and socket.gettime() < deadline do
      runner.receive(0.1)
    end
    return runner.closed == true
  end

  -- What the runner printed.
  function runner.printed()
    local file = io.open(log)
    local text = file and file:read("*a") or ""
    if file then
      file:close()
    end
    return text
  end

  return runner
end

return editor
