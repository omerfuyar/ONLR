-- The runner's files (DESIGN 12): the Lua code that serves the editor. They are in ONLR's own folder, and no project holds them.
-- The engine loads this file with Lua's loadfile when the editor started LÖVE, and gets what it returns:
-- conf, which the engine calls from onlr.conf, and start, which it calls from onlr.start.
-- The editor's arguments, after the project's folder:
--   --onlr-runner=FOLDER   this folder
--   --onlr-mode=preview|game  the mode
--   --onlr-port=PORT       where the editor listens, on 127.0.0.1
--   --onlr-start=PATH      in the game, the node file to run as the first root in place of the manifest's start node
--   --onlr-size=WxH       the window's size in place of the manifest's: in the game the one that Play chose, such as a phone's, and in the
--                         preview the manifest's as the editor holds it, saved or not
--   --onlr-turn=1         in the game, the window turned on its side: its width and height swapped (DESIGN 14.3)
--   --onlr-touch=1        in the game, the mouse as one finger (DESIGN 14.3, runner/touch.lua)
--   --onlr-panel=WxH      in the game, the size of the Game panel that shows it, in place of a window of its own (DESIGN 12.10, runner/panel.lua)
--   --onlr-held=1         in the game, a window that nobody sees, and a game that runs only when the editor says (DESIGN 12.8, runner/held.lua)

local folder = ...

-- Loads another of the runner's files, once.
local loaded = {}
local function part(name)
  if loaded[name] == nil then
    loaded[name] = assert(loadfile(folder .. "/" .. name .. ".lua"))(part)
  end
  return loaded[name]
end

local options = {}
for _, a in ipairs(arg or {}) do
  local key, value = tostring(a):match("^%-%-onlr%-(%a+)=(.+)$")
  if key then
    options[key] = value
  end
end

-- Each line that the game prints shows in the editor's console when it is printed.
io.stdout:setvbuf("no")
io.stderr:setvbuf("no")

local link = part("link")
if options.port then
  -- the editor gives each runner a token of its own in its environment, not in its arguments, which other programs see (DESIGN 12.2)
  link.connect(tonumber(options.port), os.getenv("ONLR_LINK_TOKEN") or "")
end

-- A node, which the editor names and chooses.
local function placed(node)
  return node and { name = node.name, file = node._file, id = node._id } or nil
end

-- A component and its node.
local function named(r)
  local at = r and placed(r.node)
  if at then
    at.type = r.type.name
  end
  return at
end

-- Splits an error's message into its file, its line and the rest.
-- An error in an ira-script names its graph and its block, which the engine knows of each line of the code that it built, so the
-- editor marks the block red and its link opens the graph with the block chosen (DESIGN 6.8, 12.2).
local function report(message, traceback)
  message = tostring(message)
  local file, line, rest = message:match("^([^:\n]+):(%d+): (.*)$")
  local graph = package.loaded["onlr.library.graph"]
  local errors = package.loaded["onlr.library.errors"]
  local graphFile, block
  if graph then
    graphFile, block = graph.errorBlock(message .. "\n" .. tostring(traceback or ""))
  end
  link.send({
    type = "error",
    message = rest or message,
    file = file,
    line = tonumber(line),
    stack = traceback,
    source = named(errors and errors.source(message)),
    broken = placed(errors and errors.broken(message)),
    graph = graphFile,
    block = block,
  })
end

-- What the runner keeps of LÖVE's, whatever main.lua sets after onlr.start: LÖVE finds the runner's, and what the game sets goes to take,
-- which gives what LÖVE and the game find from then on.
local kept, takes = {}, {}
setmetatable(love, {
  __index = kept,
  __newindex = function(t, key, value)
    if takes[key] then
      kept[key] = takes[key](value)
    else
      rawset(t, key, value)
    end
  end,
})

---@param name string such as "run", for love.run
---@param value function
---@param take fun(value: any): function gets what the game sets in its place, and gives what is found there after
local function keep(name, value, take)
  rawset(love, name, nil)
  kept[name], takes[name] = value, take
end

-- LÖVE 11.5's error screen is love.errhand, which it calls when the game sets no love.errorhandler. It prints the error too, with a print
-- of its own, so the editor is told to leave that out once the link carried the error (DESIGN 12.1).
local sent = false
---@diagnostic disable-next-line: undefined-field
local screenOf = love.errhand
function love.errhand(message)
  local wire = part("wire")
  if sent then
    print(wire.MUTE)
  end
  local ok, result = pcall(screenOf, message)
  if sent then
    print(wire.UNMUTE)
  end
  if not ok then
    error(result, 0)
  end
  return result
end

-- An error goes to the editor, with its file, line and stack (DESIGN 12.2). In the game LÖVE's own handler then shows it, or the game's
-- love.errorhandler; the preview ends, and the editor starts it again at the next change.
-- The game stops at its error, and keeps answering the link while the handler shows it, so the editor reads the running tree and
-- its values as the error left them, until Stop (DESIGN 12.6).
-- LÖVE and the game read the same love.errorhandler, so each handler is held by a function of the runner's: LÖVE's call tells the editor and
-- runs it, and a call while an error is handled is a handler's of the game, which calls the one that it replaced, as an exported game's does.
local handling = false
local holds = setmetatable({}, { __mode = "k" }) ---@type table<function, function> the handler that each of the runner's functions holds

-- LÖVE's screen says what an exported game's does: the node, and an ira-script's block (DESIGN 8.1).
local function screenHandler(message)
  local errors = package.loaded["onlr.library.errors"]
  return love.errhand(errors and errors.explain(message) or message)
end

local function handled(handler, message)
  if handling then
    return handler(message)
  end
  handling = true
  local traceback = debug.traceback("", 2):gsub("^\n", "")
  report(message, traceback)
  -- the preview ends now, and LÖVE's screen may read no link: the error goes before, waiting at most two seconds
  sent = link.flush(2) and not link.closed
  -- the console shows an error once: it is printed only when the link did not carry it (DESIGN 12.1)
  if not sent then
    print("Error: " .. tostring(message) .. "\n" .. traceback)
  end
  if options.mode == "game" then
    link.send({ type = "halted" })
    local engine = package.loaded["onlr"]
    local runnerState = engine and engine.loop and engine.loop._runner
    local ok, result = pcall(handler, message)
    local screen = ok and type(result) == "function" and result or nil ---@type function?
    if not ok then
      print("Error: the error handler failed: " .. tostring(result))
    end
    if not runnerState or not runnerState.frame then
      return screen
    end
    -- without LÖVE's screen, such as with no window, the link still answers until Stop
    return function()
      pcall(runnerState.frame)
      if screen then
        return screen()
      end
      love.event.pump()
      for name, a in love.event.poll() do
        if name == "quit" then
          return a or 1
        end
      end
      love.timer.sleep(0.05)
    end
  end
  return function()
    return 1
  end
end

---@param handler function? the game's, or nil for LÖVE's screen
local function holding(handler)
  -- a handler that the game read before and puts back is the one that it holds
  handler = handler and holds[handler] or handler or screenHandler
  local function hold(message)
    return handled(handler, message)
  end
  holds[hold] = handler
  return hold
end
keep("errorhandler", holding(nil), holding)

local runner = { options = options, report = report }

-- A warning of the game's, onlr.warn's, which goes to the editor with what said it, as an error does (DESIGN 12.2): true when it went.
function runner.warn(text)
  if link.closed then
    return false
  end
  local life = package.loaded["onlr.library.life"]
  link.send({ type = "warning", message = text, source = named(life and life.current) })
  return true
end

---Called from onlr.conf, after the manifest's settings.
---@param t table what love.conf gets
function runner.conf(t)
  if options.mode == "game" then
    -- before the game loads a file, so each is noted as it loads (DESIGN 12.7)
    part("swap").start()
  end
  if options.panel then
    -- before what follows changes the manifest's settings, which the game finds as they are
    part("panel").conf(t, options.panel, options.size ~= nil or options.turn ~= nil)
  end
  if options.mode == "preview" or options.held or options.panel then
    -- The preview draws into canvases and shows nothing, so it waits for no screen; nor does a game whose window nobody sees.
    t.window.vsync = 0
    t.window.fullscreen = false
    t.console = false
    -- On Windows LÖVE opens its window, which the preview hides at once (DESIGN 12.1): it opens far outside the screen and with no
    -- border, so nothing shows for the moment before. Its size stays the manifest's, which a game may read.
    if jit and jit.os == "Windows" then
      t.window.x, t.window.y = -20000, -20000
      t.window.borderless = true
    end
  end
  local width, height = (options.size or ""):match("^(%d+)x(%d+)$")
  if width then
    t.window.width, t.window.height = tonumber(width), tonumber(height)
    t.window.fullscreen = false
  end
  -- the Game bar's Turn: the window on its side, so a game whose manifest's orientation is "any" shows both ways (DESIGN 14.3)
  if options.mode == "game" and options.turn then
    t.window.width, t.window.height = t.window.height, t.window.width
    t.window.fullscreen = false
  end
end

---Called from onlr.start.
---@param onlr onlr
function runner.start(onlr)
  link.send({ type = "hello", mode = options.mode, engine = require("onlr.library.data").read("packages/onlr/manifest.lua").version })
  if options.mode == "preview" then
    part("preview").start(keep)
  else
    if options.touch then
      part("touch")()
    end
    part("game").start(onlr, options, report)
  end
end

return runner
