-- What a script or an AI agent does with the running game (DESIGN 13.15, 12.8): it plays it for some seconds at a time, with keys and the mouse,
-- reads what it says, its nodes and their values, and takes pictures of it, and of a node file. The game has no window and no sound, and stands
-- still between two calls. The functions of the project are offered.lua's.

local ecs = require("ecs")
local ffi = require("ffi")
local fs = require("fs")
local draw = require("draw")
local image = require("image")
local project = require("project")
local outside = require("outside")
local runners = require("runners")
local screens = require("screens")
local services = require("services")
local tools = require("nodeviewtools")

local checks = services.checks

-- How long a game may take to start, and to answer beyond the time that it plays, in seconds.
local PATIENCE = 30
-- The most seconds of the game that one step plays.
local LONGEST = 600

local NO_GAME = "No game is playing. Start one with onlr.playGame."
local HALTED = "The game stopped at an error. Start it again with onlr.playGame."

-- The game

local busy = false -- whether a call waits for the game, which does one thing at a time
local answer ---@type table? what the game answered last

function runners.answered(message)
  answer = message
end

-- Sends the game a message, and calls back with its answer; or false and why there is none: "error" when the game stopped at an error meanwhile,
-- "quit" when it ended, else a sentence.
---@param message table
---@param kind string the answer's type
---@param seconds number how long the game plays for it
---@param back fun(answer: table|false, why: string)
local function askGame(message, kind, seconds, back)
  answer = nil
  local wasHalted = runners.running.halted
  if wasHalted and kind == "ran" then
    return back(false, "error") -- as when a script of the start node does not load
  end
  runners.askHeld(message)
  outside.await(PATIENCE + seconds, function()
    if answer and answer.type == kind then
      return answer
    elseif not runners.running.playing then
      return false, "quit"
    elseif runners.running.halted and not wasHalted then
      return false, "error"
    end
  end, function(got, why)
    if not got and why ~= "quit" and why ~= "error" then
      runners.endGame()
    end
    back(got, why)
  end, ("The game did not answer in %d seconds, so it was ended."):format(PATIENCE + seconds))
end

-- What each part of a step takes, in words, and whether a value is that.
local function listOf(kind)
  return function(value)
    if type(value) ~= "table" then
      return false
    end
    for key, item in pairs(value) do
      if type(key) ~= "number" or type(item) ~= kind then
        return false
      end
    end
    return true
  end
end
local texts, numbers = listOf("string"), listOf("number")
-- Whether a value is a table of numbers of these names, and of the mouse's buttons.
local function place(value, buttons)
  if type(value) ~= "table" then
    return false
  end
  for key, item in pairs(value) do
    if not ((key == "x" or key == "y") and type(item) == "number" or buttons and key == "buttons" and numbers(item)) then
      return false
    end
  end
  return true
end

local STEP_NAMES = { "seconds", "keys", "mouse", "wheel", "text", "picture" }
local STEP_PARTS = {
  seconds = { ("a number from 0 to %d"):format(LONGEST), function(value) return type(value) == "number" and value >= 0 and value <= LONGEST end },
  keys = { 'a list of LÖVE\'s names of keys, such as { "right", "space" }', texts },
  mouse = { "a table such as { x = 100, y = 50, buttons = { 1 } }", function(value) return place(value, true) end },
  wheel = { "a table such as { x = 0, y = 1 }", place },
  text = { "a text", function(value) return type(value) == "string" end },
  picture = { "the path of a PNG file", function(value) return type(value) == "string" and value ~= "" end },
}

-- The steps of a run as the game takes them, or nil and what is wrong with them. A single step may stand for a list of one.
---@return table[]? steps
---@return string? why
local function stepsOf(steps)
  if steps == nil or type(steps) == "table" and next(steps) == nil then
    return { { seconds = 1 } }
  elseif type(steps) ~= "table" then
    return nil, 'The steps are a list, such as { { seconds = 1, keys = { "right" } } }.'
  end
  local list = {}
  for i, step in ipairs(steps[1] and steps or { steps }) do
    if type(step) ~= "table" then
      return nil, ('Step %d is a table, such as { seconds = 1, keys = { "right" } }.'):format(i)
    end
    for name, value in pairs(step) do
      local part = STEP_PARTS[name]
      if not part then
        return nil, ("Step %d has %s, which no step has%s"):format(i, tostring(name), services.ending(name, STEP_NAMES, "A step has"))
      elseif not part[2](value) then
        return nil, ("Step %d: %s is %s."):format(i, name, part[1])
      end
    end
    list[i] = step
  end
  return list
end

-- Writes a picture of the game where a step says, from the project's folder.
---@return string? why it is not written
local function writePicture(path, png)
  local whole = (path:match("^/") or path:match("^%a:[/\\]")) and path or project.folder() .. path
  local ok, why = fs.write(whole, png)
  return not ok and ("The picture is not written: %s"):format(tostring(why)) or nil
end

-- Plays the steps one after another, and ends the call with what the game did.
---@param steps table[]
---@param from integer the console's line before them
---@param done fun(result: table?, error: string?)
local function play(steps, from, done)
  local seconds = 0
  local function finish(why, stopped)
    busy = false
    if why then
      return done(nil, ecs.fail(why))
    end
    local lines = {}
    for i, line in ipairs(outside.lines(from)) do
      lines[i] = { level = line.level, text = line.text, count = line.count }
    end
    done({ seconds = math.floor(seconds * 1000 + 0.5) / 1000, console = lines, stopped = stopped })
  end
  local function go(i)
    local step = steps[i]
    if not step then
      return finish()
    end
    askGame({ type = "run", seconds = step.seconds or 0, keys = step.keys, mouse = step.mouse, wheel = step.wheel, text = step.text }, "ran", step.seconds or 0, function(ran, why)
      if not ran then
        local stopped = why == "error" or why == "quit"
        return finish(not stopped and why or nil, stopped and why or nil)
      elseif ran.problem then
        return finish(ran.problem)
      end
      seconds = seconds + ran.seconds
      if not step.picture then
        return go(i + 1)
      end
      askGame({ type = "picture" }, "picture", 0, function(taken, untaken)
        local problem = untaken ---@type string?
        if taken then
          problem = writePicture(step.picture, taken.png)
        end
        if problem then
          return finish(problem)
        end
        go(i + 1)
      end)
    end)
  end
  go(1)
end

-- Why the game cannot be asked now; nil when it can.
---@param alsoHalted boolean? a game that stopped at an error answers this too
local function refusal(alsoHalted)
  if not runners.running.playing or not runners.gameReady() then
    return NO_GAME
  elseif busy then
    return "The game still does what another call asked. Wait for that call to end."
  end
  return runners.running.halted and not alsoHalted and HALTED or nil
end

local function playGame(file, steps, options, done)
  local open, why = outside.look()
  if not open then
    return done(nil, ecs.fail(why))
  elseif busy then
    return done(nil, ecs.fail("The game still does what another call asked. Wait for that call to end."))
  elseif runners.loveMissing() then
    return done(nil, ecs.fail("LÖVE is not on this computer. Download it with onlr.download and love."))
  end
  local list, wrong = stepsOf(steps)
  wrong = wrong or outside.optionProblem(options, { width = "integer", height = "integer", turned = "bool", touch = "bool" })
  options = options or {}
  local start
  if not wrong and file ~= nil and file ~= "" then
    local tree, where = outside.tree(file)
    start, wrong = tree and where, not tree and where or nil
  end
  local width, height = options.width, options.height
  if not wrong and (width or height) and not (width and height and width >= 1 and height >= 1) then
    wrong = "options has both width and height, in pixels."
  end
  if wrong then
    return done(nil, ecs.fail(wrong))
  end
  ---@cast list -?
  local from = outside.newestLine()
  local held = { size = width and ("%dx%d"):format(width, height), turned = options.turned == true, touch = options.touch == true }
  if not runners.play(start or nil, held) then
    return done(nil, ecs.fail("The game did not start."))
  end
  busy = true
  outside.await(PATIENCE, function()
    if not runners.running.playing then
      return false, "quit"
    end
    return runners.gameReady() or nil
  end, function(ready, problem)
    if ready then
      return play(list, from, done)
    end
    busy = false
    if problem ~= "quit" then
      runners.endGame()
      return done(nil, ecs.fail(problem))
    end
    local lines = outside.lines(from)
    done(nil, ecs.fail("The game ended before it started." .. (lines[#lines] and "\n" .. lines[#lines].text or "")))
  end, ("The game did not start in %d seconds."):format(PATIENCE))
end

local function runGame(steps, done)
  outside.look()
  local why = refusal()
  local list
  if not why then
    list, why = stepsOf(steps)
  end
  if why then
    return done(nil, ecs.fail(why))
  end
  ---@cast list -?
  busy = true
  local from = outside.newestLine()
  -- the game gets the files that changed on disk before it goes on
  outside.whenHeard(function()
    play(list, from, done)
  end)
end

-- Asks the game for something that takes it no time.
---@param message table
---@param kind string
---@param alsoHalted boolean?
---@param done fun(result: any, error: string?)
---@param give fun(answer: table): any, string?
local function askNow(message, kind, alsoHalted, done, give)
  local why = refusal(alsoHalted)
  if why then
    return done(nil, ecs.fail(why))
  end
  busy = true
  askGame(message, kind, 0, function(got, problem)
    busy = false
    if not got then
      return done(nil, ecs.fail(problem == "quit" and "The game ended." or problem == "error" and HALTED or problem))
    end
    outside.finish(done, give, got)
  end)
end

local function stopGame(done)
  local why = refusal(true)
  if why then
    return done(nil, ecs.fail(why))
  end
  runners.stop()
  outside.await(PATIENCE, function()
    return not runners.running.playing or nil
  end, function(ended)
    if not ended then
      runners.endGame()
    end
    done(true)
  end, "")
end

local function takeGamePicture(done)
  askNow({ type = "picture" }, "picture", false, done, function(got)
    return got.png
  end)
end

local function listGameNodes(done)
  askNow({ type = "nodes" }, "nodes", true, done, function(got)
    local list = {}
    for i, node in ipairs(got.nodes) do
      list[i] = { number = node.n, name = node.name, parent = node.parent, components = node.components, active = node.active }
    end
    return list
  end)
end

local function nodeOf(got, number)
  local node = got.nodes[1]
  if not node then
    return nil, ("The running game has no node %d. onlr.listGameNodes gives their numbers."):format(number)
  end
  node.number, node.n = node.n, nil
  return node
end

local function describeGameNode(number, done)
  askNow({ type = "nodes", node = number }, "nodes", true, done, function(got)
    return nodeOf(got, number)
  end)
end

-- What is wrong with a value for a running node.
local function setProblem(typeName, name, value)
  if typeName == "" then
    if name == "componentOrder" then
      return "The order of a running node's components stays as it is."
    end
    return services.fieldProblem(name, value)
  end
  local problem = services.propertyProblem(typeName, name, value)
  if problem or name == "enabled" then
    return problem
  end
  for _, decl in ipairs(project.typeInfo(typeName).properties) do
    if decl.name == name and (decl.kind == "node" or decl.kind == "component") then
      return ("Property %s names a node, which only a script changes in a running game."):format(name)
    end
  end
end

local function setInGame(number, typeName, name, value, done)
  outside.whenKnown(function(known, why)
    local problem = not known and why or setProblem(typeName, name, value) or refusal()
    if problem then
      return done(nil, ecs.fail(problem))
    end
    askNow({ type = "nodes", node = number }, "nodes", false, function(node, problem)
      if not node then
        return done(nil, problem)
      elseif typeName ~= "" and not node.components[typeName] then
        return done(nil, ecs.fail(("The running node %d has no %s."):format(number, typeName)))
      end
      runners.set(number, typeName == "" and { field = name } or { component = typeName, path = { name } }, value)
      describeGameNode(number, done)
    end, function(got)
      return nodeOf(got, number)
    end)
  end)
end

-- Fires an event, and gives the state that the machine is in then.
local function fireInGame(number, event, done)
  askNow({ type = "fire", node = number, event = event }, "fired", false, done, function(got)
    if not got.fired then
      return nil, got.state and ("The state machine cannot fire %s in its state %s."):format(event, got.state) or ("The running node %d has no state machine."):format(number)
    end
    return got.state
  end)
end

-- A picture of a node file

local viewId -- the number of the view that pictures are drawn in
local onFrame, onBounds, onError ---@type (fun(message: table, pixels: string))?, fun(nodes: table[])?, fun(why: string)?

runners.viewListeners[#runners.viewListeners + 1] = function(kind, message, block, size)
  if message.view ~= viewId and kind ~= "down" or not viewId then
    return
  elseif kind == "frame" and onFrame and block and size == message.width * message.height * 4 then
    onFrame(message, ffi.string(block, size))
  elseif kind == "bounds" and onBounds and message.nodes then
    onBounds(message.nodes)
  elseif (kind == "error" or kind == "down") and onError then
    onError(tostring(message.message))
  end
end

-- The place and zoom that show some nodes whole, in the middle of a picture, with a margin.
---@param nodes table[] with their bounds
---@param chosen table<string, boolean>? the nodes that show; all when left out
local function fit(nodes, chosen, width, height)
  local minX, minY, maxX, maxY
  local function add(x, y)
    minX, maxX = math.min(minX or x, x), math.max(maxX or x, x)
    minY, maxY = math.min(minY or y, y), math.max(maxY or y, y)
  end
  for _, node in ipairs(nodes) do
    local r = node.rect
    if (not chosen or chosen[node.path]) and r then
      for i = 0, 3 do
        add(tools.nodeToWorld(node, r[1] + (i % 2) * r[3], r[2] + math.floor(i / 2) * r[4]))
      end
    elseif chosen and chosen[node.path] then
      add(node.place[5], node.place[6])
    end
  end
  if not minX then
    return 0, 0, 1
  end
  local zoom = math.min(width / math.max(maxX - minX, 1), height / math.max(maxY - minY, 1)) * 0.9
  zoom = math.max(0.02, math.min(16, zoom))
  return (minX + maxX) / 2, (minY + maxY) / 2, zoom
end

-- A frame as a PNG file, over a colour, "#rrggbb": the game's background, as a node file's frame holds the nodes alone.
local function encode(message, pixels, background)
  local count = message.width * message.height
  local data = ffi.new("uint8_t[?]", count * 4)
  ffi.copy(data, pixels, count * 4)
  local red, green, blue = tostring(background):match("^#(%x%x)(%x%x)(%x%x)$")
  local back = { [0] = tonumber(blue or "0", 16), tonumber(green or "0", 16), tonumber(red or "0", 16) }
  for i = 0, count * 4 - 4, 4 do
    local rest = 255 - data[i + 3]
    if rest > 0 then
      for part = 0, 2 do
        data[i + part] = math.min(255, data[i + part] + math.floor(back[part] * rest / 255 + 0.5))
      end
      data[i + 3] = 255
    end
  end
  local picture = draw.newImage(message.width, message.height, ffi.string(data, count * 4))
  local png, why = image.encode(picture, "png")
  picture:free()
  return png, why
end

-- Takes the picture of a node file as the game shows it on a screen, as the Screens panel's are (DESIGN 13.16).
---@param where string the node file
---@param options table with screen, such as "390x844"
---@param done fun(png: string?, error: string?)
local function takeScreen(where, options, done)
  local wide, high = options.screen:match("^(%d+)x(%d+)$")
  local across, down = tonumber(wide), tonumber(high)
  if not across or not down or across < 1 or down < 1 then
    return done(nil, ecs.fail("The option screen is a size such as 390x844."))
  elseif options.nodes or options.x or options.y or options.zoom or options.marks then
    return done(nil, ecs.fail("The option screen shows the whole screen, so only width and height go with it."))
  end
  local width = options.width or options.height and options.height * across / down or across
  local height = options.height or width * down / across
  width, height = math.floor(width + 0.5), math.floor(height + 0.5)
  if width < 1 or height < 1 or width > 4096 or height > 4096 then
    return done(nil, ecs.fail("A picture is from 1 to 4096 pixels wide and high."))
  end
  viewId = viewId or runners.newViewId()
  local result, problem
  local window = { width = across, height = down, phone = screens.phones.of(across, down) ~= nil }
  runners.setPictures(viewId, { path = where, width = width, height = height,
    screens = { { key = "screen", x = 0, y = 0, width = width, height = height, window = window } },
    listen = function(message, pixels)
      if message.width then
        result, problem = encode(message, pixels, "#000000") -- which a phone's round corners leave free
      else
        problem = where .. " does not load. onlr.check says why."
      end
    end })
  outside.await(PATIENCE, function()
    if result then
      return result
    elseif problem then
      return false, tostring(problem)
    end
  end, function(png, message)
    runners.setPictures(viewId, nil)
    done(png or nil, not png and ecs.fail(message) or nil)
  end, ("LÖVE did not draw the node file in %d seconds."):format(PATIENCE))
end

local function takePicture(file, options, done)
  outside.whenKnown(function(known, closed)
    if not known then
      return done(nil, ecs.fail(closed))
    end
    local tree, where = outside.tree(file)
    local why = not tree and where or onFrame and "Another picture is being taken. Wait for that call to end." or nil ---@type string?
    why = why or outside.optionProblem(options, { width = "integer", height = "integer", nodes = "any", x = "number", y = "number", zoom = "number", marks = "bool",
      screen = "string" })
    options = options or {}
    if not why and options.screen then
      return takeScreen(where, options, done)
    end
    local chosen
    if tree and options.nodes and not why then
      local paths
      paths, why = outside.nodes(tree, options.nodes)
      chosen = {}
      for _, path in ipairs(paths or {}) do
        chosen[path] = true
      end
    end
    local width, height = options.width or 800, options.height or 600
    if not why and (width < 1 or height < 1 or width > 4096 or height > 4096) then
      why = "A picture is from 1 to 4096 pixels wide and high."
    elseif not why and options.zoom and (options.zoom < 0.01 or options.zoom > 64) then
      why = "The option zoom is from 0.01 to 64: 2 shows the nodes at twice their size."
    end
    if why then
      return done(nil, ecs.fail(why))
    end
    viewId = viewId or runners.newViewId()
    local placed, last ---@type { x: number, y: number, zoom: number }?, string?
    local result, problem

    local function show(x, y, zoom)
      placed = { x = x - width / 2 / zoom, y = y - height / 2 / zoom, zoom = zoom }
      runners.setView(viewId, { path = where, x = placed.x, y = placed.y, zoom = zoom, width = width, height = height, chosen = {}, hidden = {},
        overlays = { marks = options.marks == true, shaders = true, motion = false }, fresh = true })
    end
    onFrame = function(message, pixels)
      if placed and math.abs(message.x - placed.x) < 1e-6 and math.abs(message.y - placed.y) < 1e-6 and math.abs(message.zoom - placed.zoom) < 1e-9 then
        result, problem = encode(message, pixels, message.background)
        problem = not result and tostring(problem) or nil
      end
    end
    onBounds = function(nodes)
      if not placed then
        show(fit(nodes, chosen, width, height))
      end
    end
    onError = function(text)
      last = text
    end
    if options.zoom or options.x or options.y then
      show(options.x or 0, options.y or 0, options.zoom or 1)
    else
      runners.setView(viewId, { path = where, x = 0, y = 0, zoom = 1, width = width, height = height, chosen = {}, hidden = {},
        overlays = { marks = false, shaders = true, motion = false }, fresh = true })
    end
    outside.await(PATIENCE, function()
      if result then
        return result
      elseif problem or last then
        return false, problem or last
      end
    end, function(png, message)
      onFrame, onBounds, onError = nil, nil, nil
      runners.setView(viewId, nil)
      done(png or nil, not png and ecs.fail(message) or nil)
    end, ("LÖVE did not draw the node file in %d seconds."):format(PATIENCE))
  end)
end

local STEPS = "a list of steps, each { seconds = 1, keys = { \"right\" } } with what is held for its time: seconds of the game, keys by LÖVE's names, mouse as "
  .. "{ x = 100, y = 50, buttons = { 1 } }, wheel as { x = 0, y = 1 }, text that is typed, and picture, a PNG file to write at its end, such as .onlr/shot.png, from the project's folder. "
  .. "A key that the next step holds too is not let go between them"
local RESULT = "@param done Gets seconds, how long the game went on; console, what it said meanwhile; and stopped, error or quit, when it ended"

local functions = {
  playGame = { sig = "void(value<string?> file, value steps, value<table?> options, keep fn<void(value result, string error)> done)", outside = true, fn = playGame,
    doc = "Start the game, without a window or sound, and play it for some seconds; then it stands still until onlr.runGame. Its time does not go by a clock, so a "
      .. "long play is over soon\n@param file The node file to start with; the game's own start when it is left out\n@param steps What to play: " .. STEPS
      .. "; one second without a key when it is left out\n@param options width and height of the window, such as a phone's 390 and 844, whose notch and round corners show then, "
      .. "and turned and touch, as on a phone, where the mouse is a finger\n" .. RESULT },
  runGame = { sig = "void(value steps, keep fn<void(value result, string error)> done)", outside = true, fn = runGame,
    doc = "Go on with the game that onlr.playGame started, for some seconds; files that changed meanwhile are in it\n@param steps As onlr.playGame takes them: " .. STEPS .. "\n" .. RESULT },
  stopGame = { sig = "void(keep fn<void(bool ended, string error)> done)", outside = true, fn = stopGame, doc = "End the game that onlr.playGame started" },
  takeGamePicture = { sig = "void(keep fn<void(buffer png, string error)> done)", outside = true, fn = takeGamePicture,
    doc = "Take a picture of the running game's window, as a player would see it\n@param done Gets a PNG file" },
  listGameNodes = { sig = "void(keep fn<void(value nodes, string error)> done)", outside = true, fn = listGameNodes,
    doc = "The nodes of the running game, those that scripts made too\n@param done Gets a list, each with its number, its name, its parent's number, its components' types and whether it is active" },
  describeGameNode = { sig = "void(int number, keep fn<void(value node, string error)> done)", outside = true, fn = describeGameNode,
    doc = "The place of a node of the running game and its components' values now\n@param number As onlr.listGameNodes gives it\n"
      .. "@param done Gets the node, with the node file that made it, its path there, and the state of its state machine if it has one" },
  setInGame = { sig = "void(int number, string type, string property, value value, keep fn<void(value node, string error)> done)", outside = true, fn = setInGame,
    doc = "Set a value of a node of the running game, to try it; the node file stays as it is\n@param number As onlr.listGameNodes gives it\n"
      .. "@param type The component's type, such as onlr.sprite; an empty text for a field of the node\n@param property The property's name, or the field's, such as posX\n"
      .. "@param value Its new value\n@param done Gets the node as onlr.describeGameNode gives it" },
  fireInGame = { sig = "void(int number, string event, keep fn<void(string state, string error)> done)", outside = true, fn = fireInGame,
    doc = "Fire an event of a running node's state machine\n@param number As onlr.listGameNodes gives it\n@param event Such as jump\n@param done Gets the state that it is in then" },
  takePicture = { sig = "void(string file, value<table?> options, keep fn<void(buffer png, string error)> done)", outside = true, fn = takePicture,
    doc = "Take a picture of a node file as the node view draws it, with all of its nodes in it\n@param file Such as nodes/player.lua\n"
      .. "@param options width and height, 800 by 600 when left out; nodes, a list of the nodes to show large; or x, y and zoom, the place in its middle and its scale; "
      .. "and marks = true for what only the editor shows, such as the outlines of areas. Or screen, such as 390x844, for the whole of the game's screen in a window of that "
      .. "size, as a menu looks there, with what a phone's notch hides\n@param done Gets a PNG file" },
  readConsole = { sig = "value(value<integer?> count)", outside = true, doc = "What ONLR, the preview and the game said last\n@param count How many lines at most; all when it is left out",
    fn = function(count)
      return outside.lines(0, tonumber(count))
    end },
}

return { functions = functions }
