-- Low-level process launch, link transport, shared memory and console error reporting for runners.lua (DESIGN 12.1, 12.2, 12.4).

local ecs = require("ecs")
local ffi = require("ffi")
local fs = require("fs")
local net = require("net")
local process = require("process")
local project = require("project")
local console = require("console")
local link = require("link")
local stringBuffer = require("string.buffer")
local hints = require("hints")
local links = require("links")
local runtimes = require("runtimes")
local screens = require("screens")

local runnerlink = {}

---A runner: LÖVE as the editor started it, and its link.
---@class onlr.editor.Runner
---@field mode "preview"|"game"
---@field process any
---@field server any? the link's listening end, until the runner has connected
---@field token string the runner's token, which its link's first message gives (DESIGN 12.2)
---@field pid integer? the runner's process, which its link's first message gives: the names of its memory hold it (DESIGN 12.4)
---@field size any the window's size that it started with, such as "360x800", or nil for the manifest's own
---@field pending onlr.editor.Connection[] the connections that have not given the token yet
---@field link onlr.editor.Connection? the runner's link, once it gave the token
---@field connection any? the link's connection, once the runner gave the token
---@field ready boolean it sent hello
---@field since number? when the preview was started, by the clock below
---@field output string[] the preview's last lines, which it shows when it ends; the game's go to the console at once
---@field told boolean? the link told the error that ends the preview, so what it printed is no error (DESIGN 12.1)
---@field partial string the start of a line that it has not ended yet
---@field muted boolean? what it prints now is LÖVE's own copy of an error that the link told, which the console leaves out (DESIGN 12.1)
---@field sent table<string, string> the node files' texts that it was sent
---@field live table<string, true> the node files of which a drag sent it values since, which their texts do not have (DESIGN 13.4)
---@field owed table<any, number> the answers that it owes, such as a type's name or a view's number, each with when it was first
---owed, by the clock below
---@field regions table<string, onlr.memory.region> the memory that it shares, where its views' frames lie, by name (DESIGN 12.4)
---@field stopping boolean? the editor asked it to end

---A connection to the link's port, and what arrived on it and was not read yet.
---@class onlr.editor.Connection
---@field connection any net's
---@field buffer string.buffer
---@field closed boolean?

-- The lines of the preview that the editor keeps, which it shows when the preview ends: the error that ended it is among the
-- last, and a preview that prints at each frame does not grow the editor's memory.
local KEEP = 100
local isWindows = package.config:sub(1, 1) == "\\"
local saidMissing = false -- whether the console said that LÖVE is missing

-- A token that no other program can guess, from the system's own random numbers: /dev/urandom, or Windows's RtlGenRandom. It goes
-- to the runner in its environment, which other programs of the user do not see as they see its arguments (DESIGN 12.2).
local function newToken()
  local bytes
  local file = io.open("/dev/urandom", "rb")
  if file then
    bytes = file:read(16)
    file:close()
  elseif ffi.os == "Windows" then
    pcall(ffi.cdef, "int __stdcall SystemFunction036(void *buffer, unsigned long length);")
    local ok, advapi = pcall(ffi.load, "advapi32")
    local buffer = ffi.new("uint8_t[16]")
    if ok and advapi.SystemFunction036(buffer, 16) ~= 0 then
      bytes = ffi.string(buffer, 16)
    end
  end
  assert(bytes and #bytes == 16, "the system gave no random numbers for the link's token")
  return (bytes:gsub(".", function(c)
    return ("%02x"):format(c:byte())
  end))
end

-- Takes away the names of memory that runners that ended left in /dev/shm, as when one ended before the editor read its first frame
-- (DESIGN 12.4): those of the process pid, or of every process that is gone when pid is nil. Only Linux lists them there.
local function sweepMemory(pid)
  if ffi.os ~= "Linux" then
    return
  end
  for _, entry in ipairs(fs.info("/dev/shm/") and fs.list("/dev/shm/", "onlr-*") or {}) do
    local owner = tonumber(entry.name:match("^onlr%-(%d+)%-%d+$"))
    if owner and (owner == pid or (pid == nil and not fs.info("/proc/" .. owner))) then
      link.dropMemory({}, owner, "/" .. entry.name)
    end
  end
end
sweepMemory()

---The size of the preview's window, as its argument gives it: the manifest's as the editor holds it, saved or not. LÖVE takes it only when it
---starts, so the preview starts again for another (DESIGN 12.1).
---@return string
function runnerlink.previewSize()
  local size = project.windowSize()
  return ("%dx%d"):format(math.floor(size.width), math.floor(size.height))
end

---Starts a runner: the preview, or the game.
---@param mode "preview"|"game"
---@param startPath string?
---@param held { size: string?, turned: boolean?, touch: boolean? }? for a game that nobody sees and that runs only when it is told to (DESIGN
---12.8): the size of its window, "360x800", and the Game bar's Turn and Touch, in place of those that the user chose there
---@param panel string? the size of the Game panel that shows the game, "1043x612"; nil for a window of its own (DESIGN 12.10)
---@return onlr.editor.Runner?
---@return string? why what the project lacks, for the node views
function runnerlink.start(mode, startPath, held, panel)
  local folder = project.folder()
  if folder == "" then
    return nil
  end
  -- Without them LÖVE shows its own screen of no game, or a window that knows nothing of the engine, and never connects.
  local missing = project.starts.missing()
  if #missing > 0 then
    return nil, ("The project has no %s, which %s the game."):format(table.concat(missing, " and no "), #missing == 1 and "starts" or "start")
  end
  -- With no LÖVE, nothing plays and the node views show nothing until the Game bar's button downloads it (DESIGN 15.2); the
  -- console says so once, not at each view's ask.
  if not runtimes.love() then
    if not saidMissing or mode == "game" then
      saidMissing = true
      console.add(("LÖVE %s not found. Click Download LÖVE in the Game toolbar or set onlr.love in Settings."):format(runtimes.VERSION), "warn", nil, mode)
    end
    return nil
  end
  -- The link listens on this computer's own address only, so no other computer reaches it, on a free port that net picks (DESIGN 12.2).
  local server, err = net.listen("127.0.0.1", 0)
  if not server then
    console.add(("The link could not listen on this computer: %s"):format(tostring(err)), "error", nil, mode)
    return nil
  end
  local port = server:port()
  local token = newToken()
  local command, environment = {}, { "ONLR_LINK_TOKEN=" .. token }
  local love = runtimes.love()
  -- The preview opens no window: on Linux, SDL's offscreen driver draws with the graphics card all the same.
  if (mode == "preview" or held or panel) and not isWindows then
    environment[#environment + 1] = "SDL_VIDEODRIVER=offscreen"
  end
  if held then
    -- nobody plays it, so nobody hears it
    environment[#environment + 1] = "ALSOFT_DRIVERS=null"
  end
  if panel then
    -- SDL gives a gamepad's presses only to a program whose window has the keyboard, which the editor's has
    environment[#environment + 1] = "SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS=1"
  end
  command[#command + 1] = love
  command[#command + 1] = folder:gsub("/$", "")
  command[#command + 1] = "--onlr-runner=" .. project.home() .. "plugins/onlr/runner"
  command[#command + 1] = "--onlr-mode=" .. mode
  command[#command + 1] = "--onlr-port=" .. port
  if startPath then
    command[#command + 1] = "--onlr-start=" .. startPath
  end
  -- the size of the window that the user chose, for this run only: the manifest keeps its own; the preview's is the manifest's
  local size ---@type string?
  if mode == "preview" then
    size = runnerlink.previewSize()
  elseif held then
    size = held.size
  else
    local chosen = screens.chosen().key
    size = chosen ~= "manifest" and chosen or nil
  end
  if size then
    command[#command + 1] = "--onlr-size=" .. size
  end
  -- the Game bar's Turn and Touch, for this run only (DESIGN 14.3)
  if held and held.turned or not held and mode == "game" and screens.turned() then
    command[#command + 1] = "--onlr-turn=1"
  end
  if held and held.touch or not held and mode == "game" and project.setting("playTouch") == true then
    command[#command + 1] = "--onlr-touch=1"
  end
  if held then
    command[#command + 1] = "--onlr-held=1"
  elseif panel then
    command[#command + 1] = "--onlr-panel=" .. panel
  end
  local started
  started, err = process.start(command, folder, environment)
  if not started then
    console.add(("LÖVE did not start: %s. The setting onlr.love names its executable."):format(tostring(err)), "error", nil, mode)
    return nil
  end
  ---@type onlr.editor.Runner
  return {
    mode = mode, process = started, server = server, token = token, size = size, pending = {}, ready = false, output = {}, partial = "",
    sent = {}, live = {}, owed = {}, regions = {},
  }
end

-- Adds to a line's links the node whose component said it, or the text that names it when code made the node.
local function sourceLinks(text, source, list, what)
  if type(source) == "table" then
    local name = ("%s on %s"):format(tostring(source.type), source.name ~= "" and tostring(source.name) or "a node")
    if source.file and source.id then
      list = list or {}
      list[#list + 1] = { node = source, text = name, tooltip = ("Select the node that %s"):format(what) }
    else
      text = text .. "\nIn " .. name .. ", which code made."
    end
  end
  return text, list
end

-- Whether a stack names a line of the project's own, not the engine's, LÖVE's or main.lua's, which start the game.
local function ofProject(stack)
  for line in stack:gmatch("[^\n]+") do
    local file = line:match("^%s*([%w_%-./]+%.%a+):%d+:")
    if file and not file:match("^packages/onlr/") and file ~= "main.lua" then
      return true
    end
  end
  return false
end

---Adds an error of the game or the preview, its source in the console, with its stack and a hint when the error is one that the hints know
---(DESIGN 13.1). An error that a component raised names it and its node; when a node file wrote the node, the name is a link, and a click
---opens the file and chooses the node. An error of a node file names the node whose entry is wrong the same way, without its stack when that
---names only the engine's lines, which say nothing to the game's author.
---An error that names a block of a graph, as an ira-script's does, marks the block red, and its link opens the graph with the block
---chosen (DESIGN 6.8, 13.9).
---@param from "game"|"preview"
---@param text string
---@param message table what the runner sent of it: stack, source, broken, graph, file and block, each when the error has one
function runnerlink.sayError(from, text, message)
  local list
  local graphFile, broken, stack = message.graph or message.file, message.broken, message.stack
  if type(graphFile) == "string" and project.graphKind(graphFile) then
    local named = { file = graphFile, block = type(message.block) == "string" and message.block or nil, text = text }
    ecs.event.emit("onlr.graphError", named)
    list = { { graph = named } }
  end
  if type(broken) == "table" and broken.file and broken.id then
    list = list or {}
    list[#list + 1] = { node = broken, tooltip = "Select the node with the error" }
    stack = stack and ofProject(stack) and stack or nil
  end
  text, list = sourceLinks(text, message.source, list, "raised the error")
  links.say(stack and (text .. "\n" .. stack) or text, "error", list, from)
  local hint = hints.of(text)
  if hint then
    console.add("Hint: " .. hint, "info", nil, from)
  end
end

-- A warning of the game's, onlr.warn's: the console shows it as a warning, with a link to the node whose component said it (DESIGN 12.2).
function runnerlink.sayWarning(from, message)
  local text, list = sourceLinks(tostring(message.message), message.source, nil, "gave the warning")
  links.say(text, "warn", list, from)
end

function runnerlink.send(runner, message, block)
  if runner and runner.connection then
    runner.connection:send(link.pack(message, block))
  end
end

-- Closes a connection to the link's port, and forgets what arrived on it.
local function closeConnection(c)
  if not c.closed then
    c.closed = true
    c.connection:close()
    c.buffer:reset()
  end
end

-- Closes what the editor holds of a runner that ended, or is asked to end: its link and the connections that did not give its token,
-- the port that it listened on, and the runner's memory, with the names that it left (DESIGN 12.2, 12.4).
function runnerlink.cleanup(runner)
  for _, c in ipairs(runner.pending) do
    closeConnection(c)
  end
  if runner.link then
    closeConnection(runner.link)
  end
  runner.pending, runner.link, runner.connection, runner.server = {}, nil, nil, nil
  link.closeMemory(runner.regions)
  if runner.pid then
    sweepMemory(runner.pid)
  end
end

function runnerlink.stop(runner)
  if not runner then
    return
  end
  runner.stopping = true
  runnerlink.send(runner, { type = "stop" })
  local started = runner.process
  -- A runner that does not end when asked is ended.
  ecs.timer.start(1, false, function()
    if not started:exited() then
      started:kill(true)
    end
    runnerlink.cleanup(runner)
  end)
end

-- A frame's pixels, from the memory that the runner shares when the frame names it, else its block (DESIGN 12.4). Memory that
-- does not open turns it off: the runner sends the next frames through the link.
function runnerlink.pixelsOf(runner, message, block, size)
  if message.memory == nil then
    return block, size
  end
  block, size = nil, 0
  if runner.pid then
    block, size = link.frameBlock(runner.regions, runner.pid, message)
  end
  if not block then
    runnerlink.send(runner, { type = "memory", ok = false })
  end
  return block, size
end

-- Takes what arrived on a connection to a runner's link, and gives each whole message to its handler. What arrives is added to the
-- connection's buffer, and the messages are read where they lie in it, so a frame is copied once (DESIGN 12.2). A message that has not
-- all arrived waits in the buffer for the rest, which the watch tells of.
-- A connection is the runner's only once its first message is the token that the editor gave the runner: any other is closed, and so
-- is one that sends what is not a message of wire's. Until it gave the token, a connection is read PENDING bytes at most, and a
-- message larger than that closes it, so a program that is not the runner cannot make the editor hold a large message (DESIGN 12.2).
local PENDING = 4 * 1024

local function readLink(runner, c, handlers)
  local connection, buf = c.connection, c.buffer
  local pending = runner.link ~= c
  local got = false
  while not c.closed do
    local room = pending and PENDING - #buf or 4 * 1024 * 1024
    if room <= 0 then
      break
    end
    local bytes = connection:receive(room)
    if not bytes or bytes == "" then
      break
    end
    buf:put(bytes)
    got = true
  end
  if not got then
    return
  end
  local ok = link.unpack(buf, function(message, block, size)
    if runner.link ~= c then
      local pid = message.pid
      if message.type ~= "token" or message.token ~= runner.token or runner.link or type(pid) ~= "number" or pid < 1
        or pid ~= math.floor(pid) then
        return false
      end
      -- the runner's link: no other connection is taken any more
      runner.link, runner.connection, runner.pid, runner.server = c, connection, message.pid, nil
      for _, other in ipairs(runner.pending) do
        if other ~= c then
          closeConnection(other)
        end
      end
      runner.pending = {}
      return true
    end
    -- a runner that was asked to end is no longer the editor's preview or game, so what it still sends is not read
    local handler = handlers[message.type]
    if handler and not runner.stopping then
      handler(message, block, size)
    end
    return not c.closed
  end, function()
    return runner.link ~= c and PENDING or nil
  end)
  if not ok or (runner.link ~= c and #buf >= PENDING) then
    closeConnection(c)
  elseif pending and runner.link == c then
    -- the token came: what the runner sent after it, which a pending connection did not read, is read now
    readLink(runner, c, handlers)
  end
end

-- A line that a runner printed: the game's goes to the console, and the preview's is kept until it ends (DESIGN 12.1).
local function printed(runner, line)
  -- OpenAL Soft says on every start that it found no sound device, which says nothing of the game.
  if line:match("^%[ALSOFT%]") then
    return
  end
  if runner.mode == "game" then
    -- a mark of the runner's may follow what the game printed with no line's end
    local said = line:gsub("\27onlr %a+$", "")
    if not runner.muted and (said ~= "" or said == line) then
      console.add(said, "info", nil, "game")
    end
    if line:find(link.MUTE, 1, true) then
      runner.muted = true
    elseif line:find(link.UNMUTE, 1, true) then
      runner.muted = nil
    end
  else
    runner.output[#runner.output + 1] = line
    if #runner.output > KEEP then
      table.remove(runner.output, 1)
    end
  end
end

-- Reads what a runner printed since the last time.
function runnerlink.readPrinted(runner)
  local text = runner.process:read() .. runner.process:readErrors()
  if text ~= "" then
    text = runner.partial .. text
    local last = 1
    for line, after in text:gmatch("(.-)\r?\n()") do
      last = after
      printed(runner, line)
    end
    runner.partial = text:sub(last)
  end
end

-- What a runner that ended printed last with no line's end, which is a line as any other.
function runnerlink.printedLast(runner)
  if runner.partial ~= "" then
    printed(runner, runner.partial)
    runner.partial = ""
  end
end

function runnerlink.read(runner, handlers)
  runnerlink.readPrinted(runner)
  -- every connection is taken until one gives the runner's token, so another program that connects first does not keep the runner out
  while runner.server do
    local connection = runner.server:accept()
    if not connection then
      break
    end
    ---@type onlr.editor.Connection
    local c = { connection = connection, buffer = stringBuffer.new() }
    runner.pending[#runner.pending + 1] = c
    -- net calls this as soon as something arrives, so a frame is read when it comes, not at the timer's next call (DESIGN 12.2)
    connection:watch(function()
      if not c.closed then
        readLink(runner, c, handlers)
      end
    end)
    readLink(runner, c, handlers)
  end
  for i = #runner.pending, 1, -1 do
    if runner.pending[i].closed then
      table.remove(runner.pending, i)
    end
  end
  if runner.link then
    readLink(runner, runner.link, handlers)
  end
end

return runnerlink
