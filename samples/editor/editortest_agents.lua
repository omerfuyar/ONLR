-- A part of the editor's test (DESIGN 16): the project settings' button that makes a project ready for an AI agent, and what a script and an agent
-- then do from outside, each in an OpenECS of its own without a window (DESIGN 13.15).
local help = dofile("editorhelp.lua")
local read, check = help.read, help.check

local WINDOWS = package.config:sub(1, 1) == "\\"

-- a server of the user's, with a comment and an empty list, which a JSON text that is written again would lose
local THEIRS = [[
{
  // the team's own
  "mcpServers": {
    "tasks": { "command": "tasks", "args": [] }
  }
}
]]

local STEERED = [[
-- goes right while the key is held
local Steered = {}

function Steered:update(dt)
  if love.keyboard.isDown("right") then
    self.node.posX = self.node.posX + 60 * dt
  end
end

function Steered:keypressed(key)
  print("pressed " .. key)
end

return Steered
]]

local function buttonTest(test)
  local function settings()
    return test.panel(help.panelOf(test, "onlr.settings")).test.rects
  end
  local function press()
    test.click(help.placeIn(test, "onlr.settings", "agents.setUp"))
    test.wait(0.2)
  end
  check(not help.exists(".mcp.json") and not help.exists("AGENTS.md"), "a project has nothing for agents before the button is pressed")
  test.call("onlr.showProjectSettings")
  check(help.waitUntil(test, function()
    local ok, rects = pcall(settings)
    return ok and rects and rects["agents.setUp"] ~= nil
  end), "Project settings has the button for agents")

  press()
  local alone = read(".mcp.json")
  check(alone:find('"onlr": {', 1, true) and alone:find('"mcp.serve"', 1, true), "the button writes ONLR's server:\n" .. alone)
  check(read("AGENTS.md"):find("^<!%-%- onlr %-%->") and read("AGENTS.md"):find("onlr_check", 1, true), "and ONLR's part of AGENTS.md")
  press()
  check(read(".mcp.json") == alone, "a second click finds the button off")

  -- what the user has in both files stays, and pressed again it changes ONLR's part alone
  help.write(".mcp.json", THEIRS)
  help.write("AGENTS.md", "# Our game\n\nSpeak like a pirate.\n")
  test.wait(0.3)
  press()
  local both, notes = read(".mcp.json"), read("AGENTS.md")
  check(both:find("// the team's own", 1, true) and both:find('"tasks": { "command": "tasks", "args": [] }', 1, true) and both:find('"onlr": {', 1, true),
    "the user's server and comment stay as they were written:\n" .. both)
  check(notes:find("^# Our game\n\nSpeak like a pirate%.\n\n<!%-%- onlr %-%->"), "ONLR's part goes after the user's:\n" .. notes)
  help.write(".mcp.json", (both:gsub('"command": "[^"]*OpenECS[^"]*"', '"command": "/moved/OpenECS"')))
  help.write("AGENTS.md", (notes:gsub("## The game's project", "## An older text")) .. "\nAnd after it.\n")
  test.wait(0.3)
  press()
  check(read(".mcp.json") == both, "set up again, the server has ONLR's place as it is now:\n" .. read(".mcp.json"))
  check(read("AGENTS.md") == notes .. "\nAnd after it.\n", "and the text around ONLR's part stays:\n" .. read("AGENTS.md"))

  -- a file that cannot be read is left alone
  help.write(".mcp.json", "{ not JSON")
  test.wait(0.3)
  press()
  check(read(".mcp.json") == "{ not JSON", "a .mcp.json that cannot be read stays")
  help.write(".mcp.json", both)
  return both
end

return {
  files = { "manifest.lua" },
  preset = "../../../../preset.lua",
  run = function(test)
    help.ready(test)
    local servers = buttonTest(test)

    -- starts what .mcp.json names in the project's folder, with a function and its arguments in place of mcp.serve
    local program = assert(servers:match('"onlr": {%s*"command": "([^"]+)"')):gsub("\\\\", "\\")
    local preset = assert(servers:match('"%-%-preset", "([^"]+)"')):gsub("\\\\", "\\")
    check(program:find(WINDOWS and "OpenECS.exe" or "OpenECS", 1, true), "the server is OpenECS: " .. program)
    local function start(...)
      return assert(test.call("process.start", { program, "--preset", preset, "--call", ... }, help.here(test), {}))
    end
    local function call(...)
      local started = start(...)
      local output, errors, status = "", "", nil
      test.waitUntil(function()
        local exited, code = test.call("process.exited", started)
        output = output .. test.call("process.read", started)
        errors = errors .. test.call("process.readErrors", started)
        status = code
        return exited
      end, 60, "the call " .. table.concat({ ... }, " "))
      return (output:gsub("%s+$", "")), errors, status
    end

    help.write("components/steered.lua", STEERED)
    -- a node by its name, in a node file by its name; what comes is written at once, and the window that has the project open shows it
    local first, wrong, status = call("onlr.addNode", "start", "", '{ name = "Outside", components = { steered = {} } }')
    check(status == 0 and #first == 6, "a call adds a node and prints its id: " .. first .. wrong)
    check(read("nodes/start.lua"):find('name = "Outside"', 1, true) and read("nodes/start.lua"):find("steered = {}", 1, true), "it is in the node file")
    check(help.waitText(test, 'name = "Outside"', 10, "nodes/start.lua"), "the open window has it too")
    local second = call("onlr.addNode", "start", "Outside", '{ name = "Below" }')
    check(#second == 6 and second:sub(1, 4) ~= first:sub(1, 4), "each start gives ids of its own: " .. first .. " and " .. second)
    local components = call("onlr.addComponent", "start", "Below", "onlr.sprite")
    check(components:find("onlr.sprite", 1, true), "a component is added by the names of its node and type: " .. components)

    -- a part brings its package, and one in a row is lined up by it
    local offered = call("onlr.listParts")
    check(offered:find('part = "suit.Button"', 1, true) and offered:find('addsPackage = "suit"', 1, true), "the parts that suit gives: " .. offered)
    local row = call("onlr.addPart", "start", "", "suit.Row")
    check(#row == 6 and help.exists("packages/suit/manifest.lua") and read("manifest.lua"):find("suit = {", 1, true), "a part comes with its package: " .. row)
    local button = call("onlr.addPart", "start", "Row", "button")
    local written = read("nodes/start.lua"):match('id = "' .. button .. '".-\n        }')
    check(written and written:find("button = {}", 1, true) and not written:find("anchor", 1, true), "a button in a row has no anchor: " .. tostring(written))

    -- a call that cannot be done changes nothing and says why
    local before = read("nodes/start.lua")
    local nothing, why, failed = call("onlr.setField", "start", "Outsid", "posX", "5")
    check(nothing == "" and failed == 1 and why:find("did you mean Outside?", 1, true), "a wrong name is told with a like one: " .. why)
    _, why, failed = call("onlr.setProperty", "start", "Below", "onlr.sprite", "image", "nothere.png")
    check(failed == 1 and why:find("there is no file nothere.png", 1, true), "an image that is not there is told: " .. why)
    _, why, failed = call("onlr.addPart", "start", "", "Buton")
    check(failed == 1 and why:find("There is no part Buton", 1, true) and why:find("suit.Button", 1, true), "a part that is none is told: " .. why)
    check(read("nodes/start.lua") == before, "a call that fails writes nothing")
    -- nor does it lose what a person wrote into a node file, as it cannot ask
    local noted = '-- mind the gap\nreturn { format = 1, id = "n0t3d0", name = "Noted" }\n'
    help.write("nodes/noted.lua", noted)
    _, why, failed = call("onlr.setField", "noted", "Noted", "posX", "5")
    check(failed == 1 and why:find("holds comments or code", 1, true) and read("nodes/noted.lua") == noted, "a node file with a comment is refused: " .. why)
    local checked = call("onlr.check", "")
    check(checked:find("ok = ", 1, true) and checked:find("nodes/noted.lua", 1, true), "the check gives what it finds: " .. checked)

    -- a new project, which a call from its folder finds by itself
    local made, unmade, state = call("onlr.create", "made", '{ name = "Made", width = 320, height = 200, packages = { "bump" } }')
    check(made == "true" and state == 0 and read("made/manifest.lua"):find('name = "Made"', 1, true) and help.exists("made/packages/bump/init.lua"),
      "a call makes a project: " .. made .. unmade)
    check(not help.exists("made/.mcp.json"), "which has nothing for agents until its button is pressed")

    -- an agent's session: one server, which holds the game between two calls
    local server = start("mcp.serve")
    local number, buffered = 0, ""
    local function ask(method, params)
      number = number + 1
      assert(test.call("process.write", server, ('{"jsonrpc":"2.0","id":%d,"method":"%s","params":%s}\n'):format(number, method, params)))
      local answer
      test.waitUntil(function()
        buffered = buffered .. test.call("process.read", server)
        answer = buffered:match('[^\n]*"id":%s*' .. number .. "%f[%D][^\n]*\n")
        return answer ~= nil
      end, 60, "the server's answer to " .. params)
      buffered = ""
      return answer
    end
    local function tool(name, arguments)
      return ask("tools/call", ('{"name":"%s","arguments":%s}'):format(name, arguments))
    end
    -- the text of an answer holds JSON of its own, with its quotes escaped
    local function has(answer, text, what)
      check(answer:gsub('\\"', '"'):find(text, 1, true), what .. ": " .. answer:sub(1, 1500))
    end
    has(ask("initialize", '{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"test","version":"1"}}'), "ONLR is an editor for games",
      "the server tells an agent what ONLR is")
    has(ask("tools/list", "{}"), '"onlr_playGame"', "it has ONLR's functions")
    has(tool("onlr_runGame", '{"steps":[]}'), "No game is playing", "no game goes on before one started")
    has(tool("onlr_playGame", '{"file":"start","steps":[{"second":1}]}'), "did you mean seconds?", "a step's wrong name is told")
    local played = tool("onlr_playGame", '{"file":"start","steps":[{"seconds":1,"keys":["right"],"picture":".onlr/shot.png"}],"options":{"width":320,"height":200}}')
    has(played, '"seconds":1', "the game plays for a second")
    has(played, "pressed right", "what it says comes with it")
    local png = read(".onlr/shot.png")
    check(png:sub(2, 4) == "PNG" and png:sub(17, 24) == "\0\0\1\64\0\0\0\200", "the picture has the size of the window that was asked for")
    local listed = tool("onlr_listGameNodes", "{}"):gsub('\\"', '"')
    local running = listed:match('"name":"Outside","number":(%d+)')
    check(running, "the running node is listed: " .. listed)
    has(tool("onlr_describeGameNode", ('{"number":%s}'):format(running)), '"posX":60', "a second of the key is sixty frames, on every computer")
    -- the game stood still meanwhile, and goes on with a script that changed
    help.write("components/steered.lua", (STEERED:gsub("60 %* dt", "600 * dt")))
    has(tool("onlr_runGame", '{"steps":[{"seconds":0.5,"keys":["right"]},{"seconds":0.5}]}'), "components/steered.lua is in the game now", "a changed script comes in")
    has(tool("onlr_describeGameNode", ('{"number":%s}'):format(running)), '"posX":360', "and moves it by its new speed")
    has(tool("onlr_setInGame", ('{"number":%s,"type":"","property":"posX","value":7}'):format(running)), '"posX":7', "a value is tried in the game")
    has(tool("onlr_setInGame", ('{"number":%s,"type":"","property":"posx","value":7}'):format(running)), "did you mean posX?", "a wrong name of a field is told")
    check(not read("nodes/start.lua"):find("posX = 7,", 1, true), "which the node file does not get")
    has(tool("onlr_takeGamePicture", "{}"), '"image/png"', "a picture of the game is one that the agent sees")
    has(tool("onlr_takePicture", '{"file":"start"}'), '"image/png"', "and so is one of a node file")
    has(tool("onlr_takePicture", '{"file":"start","options":{"screen":"390x844"}}'), '"image/png"', "also on a phone's screen")
    has(tool("onlr_takePicture", '{"file":"start","options":{"screen":"large"}}'), "a size such as 390x844", "a screen that is no size is told")
    help.write("components/steered.lua", 'local Steered = {}\nfunction Steered:update() error("out of fuel") end\nreturn Steered\n')
    local halted = tool("onlr_runGame", '{"steps":[{"seconds":1}]}')
    has(halted, '"stopped":"error"', "an error of the game ends the run")
    has(halted, "out of fuel", "and is told")
    has(tool("onlr_stopGame", "{}"), "true", "the game ends")
    test.call("process.closeInput", server)
    test.waitUntil(function() return (test.call("process.exited", server)) end, 20, "the server ends when the agent goes")
    help.noFault(test)
  end,
}
