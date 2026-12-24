-- The runners (DESIGN 12.1): LÖVE started on the project's folder, as programs of their own, and the link with each.
-- The preview runs while a project is open, and the game while the user plays it.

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
local runtimes = require("runtimes")

local runners = {}

---A runner: LÖVE as the editor started it, and its link.
---@class onlr.editor.Runner
---@field mode "preview"|"game"
---@field process any
---@field server any? the link's listening end, until the runner has connected
---@field token string the runner's token, which its link's first message gives (DESIGN 12.2)
---@field pid integer? the runner's process, which its link's first message gives: the names of its memory hold it (DESIGN 12.4)
---@field pending onlr.editor.Connection[] the connections that have not given the token yet
---@field link onlr.editor.Connection? the runner's link, once it gave the token
---@field connection any? the link's connection, once the runner gave the token
---@field ready boolean it sent hello
---@field output string[] the preview's last lines, which it shows when it ends; the game's go to the console at once
---@field partial string the start of a line that it has not ended yet
---@field sent table<string, string> the node files' texts that it was sent
---@field owed table<any, number> the answers that it owes, such as a type's name or a view's number, each with when it was first
---owed, by the clock below
---@field regions table<string, onlr.memory.region> the memory that it shares, where its views' frames lie, by name (DESIGN 12.4)
---@field stopping boolean? the editor asked it to end

---A connection to the link's port, and what arrived on it and was not read yet.
---@class onlr.editor.Connection
---@field connection any net's
---@field buffer string.buffer
---@field closed boolean?

---@type onlr.editor.Runner?
local preview
---@type onlr.editor.Runner?
local game

---The views that the node views show, by number: what the preview draws (DESIGN 12.3).
---@type table<integer, table>
runners.views = {}
---The node views that show the running game, as runners.setGameView set them.
runners.gameViews = {}

---Why the preview is down, when it is.
---@type string?
runners.down = nil
-- A view that stopped the preview twice in a row is not drawn again until the user asks.
local strikes, blocked = 0, false

-- The lines of the preview that the editor keeps, which it shows when the preview ends: the error that ended it is among the
-- last, and a preview that prints at each frame does not grow the editor's memory.
local KEEP = 100

-- Seconds in steps of a tenth, for the time that the preview has to answer (DESIGN 12.1): os.time counts whole seconds, so two of them were
-- two to three, and os.clock counts the editor's own work, not the time that passes.
local clock = 0
ecs.timer.start(0.1, true, function()
  clock = clock + 0.1
end)

---The running game: whether it is paused, or halted at an error, and what the game sent of it.
runners.running = { playing = false, paused = false, tree = nil, values = nil }

---Called with each message of the preview for a view: its type, the message, and its block with its size in bytes. The block
---lies in the runner's buffer, and is read during the call only.
---@type fun(type: string, message: table, block: ffi.cdata*?, size: integer?)
runners.onView = function(...)
  for _, listen in ipairs(runners.viewListeners) do
    listen(...)
  end
end

---The parts that show views, each called as onView is: the node views (DESIGN 13.3).
---@type fun(type: string, message: table, block: ffi.cdata*?, size: integer?)[]
runners.viewListeners = {}

local lastViewId = 0

---A number for a new view, which no other view of the link has.
---@return integer
function runners.newViewId()
  lastViewId = lastViewId + 1
  return lastViewId
end

---The pictures of ira-shaders that the editor asked of the preview, by their numbers (DESIGN 13.9): the Preview panel's and the graph
---panels' blocks'.
---@type table<integer, table>
runners.shaderViews = {}

---The time of each ira-shader's pictures, by its path, as the Preview panel set it (DESIGN 13.9): { paused, loop, time? }.
---@type table<string, table>
runners.shaderClocks = {}

local shaderNumber = 0

---A number for a new picture of an ira-shader.
---@return integer
function runners.newShaderView()
  shaderNumber = shaderNumber + 1
  return shaderNumber
end

ecs.event.declare("state", "A runner started, ended, paused or went on")
-- What the running game sent, an event for each, so a panel redraws only on what it shows: the node hierarchy on the tree, and not on
-- the watched values, which come ten times a second, or on the frames a second
ecs.event.declare("runningTree", "The game sent the running tree")
ecs.event.declare("runningStats", "The game sent its frames a second")
ecs.event.declare("runningValues", "The game sent the watched nodes' values")
ecs.event.declare("graphError", "An error named a graph and maybe its block: the graph panel marks it, and with open, shows the graph at it (DESIGN 13.9)")

ecs.setting.declare({
  name = "playTint",
  type = "color",
  description = "Editor tint color applied while playing to distinguish live state from saved files",
  default = "#9C6B3C",
})

-- The sizes of the game's window that Play offers (DESIGN 12.1): the manifest's own, then others, as a phone's, each led by its
-- size, which the Game bar's narrow dropdown shows first (DESIGN 13.1). The project's
-- setting playSize keeps the chosen size as "WIDTHxHEIGHT".
runners.SIZES = {
  { label = "Manifest" },
  { label = "1920×1080", size = "1920x1080" },
  { label = "1280×720", size = "1280x720" },
  { label = "360×800 phone", size = "360x800" },
  { label = "390×844 phone", size = "390x844" },
  { label = "800×360 phone", size = "800x360" },
  { label = "768×1024 tablet", size = "768x1024" },
}

-- While a game plays, the frames around the panels take the tint, for this run only, through OpenECS's run layer of settings: the
-- user's colour comes back at its end.
local tinted = false
-- What takes the tint, and how much of it, over the theme's own colour (OpenECS DESIGN 12.4): the space around the panels, the
-- title bar, the rows of tabs, the tabs, the panels and their buttons, and the lines around them, each a part, so the whole editor
-- looks other while the game plays (similar to Unity). Fields and text keep their colours, so what is typed stays readable.
local TINTED = {
  ["ecs.colorBackground"] = 0.35,
  ["ecs.colorTabRow"] = 0.35,
  ["ecs.colorTab"] = 0.3,
  ["ecs.colorTabShown"] = 0.25,
  ["ecs.colorPanel"] = 0.25,
  ["ecs.colorButton"] = 0.2,
  ["ecs.colorButtonHover"] = 0.2,
  ["ecs.colorFrame"] = 0.4,
}

-- A colour "#RRGGBB" or "#RRGGBBAA" mixed with another by an amount from 0 to 1; a colour of another form is taken whole.
local function mix(base, tint, amount)
  local function parts(color)
    local r, g, b = tostring(color):match("^#(%x%x)(%x%x)(%x%x)")
    return r and { tonumber(r, 16), tonumber(g, 16), tonumber(b, 16) }
  end
  local a, b = parts(base), parts(tint)
  if not a or not b then
    return tint
  end
  local out = {}
  for i = 1, 3 do
    out[i] = math.floor(a[i] + (b[i] - a[i]) * amount + 0.5)
  end
  return ("#%02X%02X%02X"):format(out[1], out[2], out[3])
end

-- Whether a game plays, and whether it is paused: settings that the editor sets for the run only, so the Game menu shows its Play
-- and Pause entries on while they are true (DESIGN 13.2, OpenECS DESIGN 6.11). Their values in the user's files mean nothing.
ecs.setting.declare({ name = "playing", type = "bool", default = false, hidden = true, description = "Internal play state flag" })
ecs.setting.declare({ name = "paused", type = "bool", default = false, hidden = true, description = "Internal pause state flag" })

ecs.event.subscribe("onlr.restartPreview", function()
  runners.restartPreview()
end)

ecs.event.subscribe("onlr.state", function()
  local playing = runners.running.playing == true
  ecs.setting.setForRun("onlr.playing", playing or nil)
  ecs.setting.setForRun("onlr.paused", (playing and runners.running.paused == true) or nil)
  if playing ~= tinted then
    tinted = playing
    local tint = ecs.setting.get("onlr.playTint")
    for name, amount in pairs(TINTED) do
      -- the theme's colour is read with the run's value taken away first, so a second game does not mix twice
      ecs.setting.setForRun(name, nil)
      ecs.setting.setForRun(name, playing and mix(ecs.setting.get(name), tint, amount) or nil)
    end
  end
end)

ecs.setting.declare({
  name = "previewTimeout",
  type = "number",
  description = "Seconds the preview may take to draw before it is ended; raise it on a slow computer",
  default = 2,
  -- a preview that was ended for its time tries again at once with the new one
  changed = function()
    if runners.down then
      runners.restartPreview()
    end
  end,
})

ecs.setting.declare({
  name = "clearOnPlay",
  type = "bool",
  description = "Clear Console output before starting Play",
  default = true,
})

ecs.setting.declare({
  name = "love",
  type = "path",
  description = "Path to the LÖVE executable used for previews and playing",
  default = runtimes.defaultLove(),
})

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

---Starts a runner: the preview, or the game.
---@param mode "preview"|"game"
---@param startPath string?
---@return onlr.editor.Runner?
local function start(mode, startPath)
  local folder = project.folder()
  if folder == "" then
    return nil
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
  if mode == "preview" and not isWindows then
    environment[#environment + 1] = "SDL_VIDEODRIVER=offscreen"
  end
  command[#command + 1] = love
  command[#command + 1] = folder:gsub("/$", "")
  command[#command + 1] = "--onlr-runner=" .. project.home() .. "plugins/onlr/runner"
  command[#command + 1] = "--onlr-mode=" .. mode
  command[#command + 1] = "--onlr-port=" .. port
  if startPath then
    command[#command + 1] = "--onlr-start=" .. startPath
  end
  -- the size of the window that Play chose, for this run only: the manifest keeps its own
  local size = project.setting("playSize")
  if mode == "game" and type(size) == "string" then
    command[#command + 1] = "--onlr-size=" .. size
  end
  -- the Game bar's Turn and Touch, for this run only (DESIGN 14.3)
  if mode == "game" and project.setting("playTurned") == true then
    command[#command + 1] = "--onlr-turn=1"
  end
  if mode == "game" and project.setting("playTouch") == true then
    command[#command + 1] = "--onlr-touch=1"
  end
  local started
  started, err = process.start(command, folder, environment)
  if not started then
    console.add(("LÖVE did not start: %s. The setting onlr.love names its executable."):format(tostring(err)), "error", nil, mode)
    return nil
  end
  ---@type onlr.editor.Runner
  return {
    mode = mode, process = started, server = server, token = token, pending = {}, ready = false, output = {}, partial = "",
    sent = {}, owed = {}, regions = {},
  }
end

-- Goes where a link of the console's entries below leads: to a block of a graph, or to a node, which its file's opener, which ONLR's panels
-- give fs, opens in a node view (DESIGN 13.7).
local function followLink(link)
  if link.graph then
    ecs.event.emit("onlr.graphError", { file = link.graph, block = link.block, text = link.text, open = true })
  else
    fs.openFile(link.file)
    project.choose(link.file, { link.node })
  end
end

-- Adds an error of the game or the preview, its source in the console, with its stack and a hint when the error is one that the hints know (DESIGN 13.1).
-- An error that a component raised names it and its node; when a node file wrote the node, the name is a link, and a click
-- opens the file and chooses the node.
-- An error that names a block of a graph, as an ira-script's does, marks the block red, and its link opens the graph with the block
-- chosen (DESIGN 6.8, 13.9).
local function sourceLinks(text, source, links, what)
  if type(source) == "table" then
    local name = ("%s on %s"):format(tostring(source.type), source.name ~= "" and tostring(source.name) or "a node")
    if source.file and source.id then
      links = links or {}
      links[#links + 1] = { text = name, tooltip = ("Select the node that %s"):format(what), link = { file = source.file, node = source.id } }
    else
      text = text .. "\nIn " .. name .. ", which code made."
    end
  end
  return text, links
end

local function sayError(from, text, stack, source, graphFile, block)
  local links
  if type(graphFile) == "string" and project.graphKind(graphFile) then
    local named = { file = graphFile, block = type(block) == "string" and block or nil, text = text }
    ecs.event.emit("onlr.graphError", named)
    links = { { text = named.block and ("Block " .. named.block .. " of " .. graphFile) or graphFile,
      tooltip = "Open graph at the error block", link = { graph = named.file, block = named.block, text = text } } }
  end
  text, links = sourceLinks(text, source, links, "raised the error")
  console.add(stack and (text .. "\n" .. stack) or text, "error", links, from, followLink)
  local hint = hints.of(text)
  if hint then
    console.add("Hint: " .. hint, "info", nil, from)
  end
end

local function send(runner, message, block)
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
local function cleanup(runner)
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

local function stop(runner)
  if not runner then
    return
  end
  runner.stopping = true
  send(runner, { type = "stop" })
  local started = runner.process
  -- A runner that does not end when asked is ended.
  ecs.timer.start(1, false, function()
    if not started:exited() then
      started:kill(true)
    end
    cleanup(runner)
  end)
end

-- The preview

-- An answer that the runner owes from now, unless it owed it already: the time is the first ask's, so asking again, such as at
-- each step of a pan, does not put it off.
local function owe(runner, key)
  runner.owed[key] = runner.owed[key] or clock
end

-- The seconds that the preview has for each answer, the setting onlr.previewTimeout's, half a second at least (DESIGN 12.1).
local function timeout()
  return math.max(0.5, ecs.setting.get("onlr.previewTimeout") or 2)
end

-- Whether an answer is owed for longer than that. Each answer is timed on its own, so a view that the preview
-- draws at every frame, such as one of a shader that moves, does not hide another answer that never comes.
local function overdue(runner)
  local most = timeout()
  for _, since in pairs(runner.owed) do
    if clock - since > most then
      return true
    end
  end
  return false
end

local function sendView(id)
  local view = runners.views[id]
  if preview and preview.ready and view then
    send(preview, {
      type = "view", id = id, path = view.path, text = view.text, x = view.x, y = view.y, zoom = view.zoom,
      width = view.width, height = view.height, chosen = view.chosen, hidden = view.hidden, overlays = view.overlays, ghost = view.ghost,
      fresh = view.fresh,
    })
    -- a view that dropped its nodes asks all their bounds once (DESIGN 12.3)
    view.fresh = nil
    -- the preview draws no view of no size, so such a view owes no frame, also one that it owed before it shrank
    if view.width >= 1 and view.height >= 1 then
      owe(preview, id)
    else
      preview.owed[id] = nil
    end
  end
end

local function oweFrames(path)
  if not preview then
    return
  end
  for id, view in pairs(runners.views) do
    if (not path or view.path == path) and view.width >= 1 and view.height >= 1 then
      owe(preview, id)
    end
  end
end

-- Sends the node files and the graphs that the editor holds otherwise than the preview does (DESIGN 12.2): those of paths, which changed in the
-- editor or on disk, or every node file with changes, when the preview starts. A file's text is the one that its last change wrote,
-- or the one on disk when it does not load, so the preview fails on it too and empties its views (DESIGN 4.2).
local function sendFiles(paths)
  if not (preview and preview.ready) then
    return
  end
  -- the views that the preview draws again owe a frame: those of a node file that went, and every view for an ira-shader, whose
  -- nodes may draw with it; an ira-script draws none again. A view owed a frame that the preview does not draw would end the
  -- preview after its time, and one that the preview draws unowed, such as one whose instance's file changed, costs nothing.
  local owe = {}
  local all = paths
  if not all then
    all = {}
    for _, list in ipairs({ project.nodeFiles(), project.heldFiles("graph"), project.heldFiles("tileset") }) do
      for _, path in ipairs(list) do
        all[#all + 1] = path
      end
    end
  end
  for _, path in ipairs(all) do
    local file = project.file(path)
    -- a graph's text goes too, so the node views, the Preview panel and the blocks' pictures show it before it is saved (DESIGN 13.9)
    -- and a tileset's, so the grids draw the change of its inspector before it is saved (DESIGN 13.10)
    local text = file and (file.kind == "node" or file.kind == "graph" or file.kind == "tileset") and (file.text or file.disk)
    if text and preview.sent[path] ~= text and (paths or file.dirty) then
      preview.sent[path] = text
      -- the text goes as the message's block, which is sent as it is, not written as a Lua text with its lines escaped
      send(preview, { type = "file", path = path }, text)
      if file.kind == "node" then
        owe[#owe + 1] = path
      elseif project.graphKind(path) == "shader" or file.kind == "tileset" then
        -- every view draws again for an ira-shader, and for a tileset, which the preview does not know who reads
        owe.all = true
      end
    end
  end
  if owe.all then
    oweFrames()
  else
    for _, path in ipairs(owe) do
      oweFrames(path)
    end
  end
end

local function ask(name)
  if preview and preview.ready then
    send(preview, { type = "question", name = name })
    owe(preview, name)
  end
end

---Asks the preview for a shader's values and its check as GLSL ES (DESIGN 12.5), once until it answers; project.shaderInfo then
---holds the answer.
---@param path string
function runners.askShader(path)
  local key = "shader:" .. path
  if preview and preview.ready and not preview.owed[key] then
    send(preview, { type = "question", shader = path })
    owe(preview, key)
  end
end

local builds = {} ---@type table<string, fun(answer: table)>
local checks = {} ---@type table<integer, { files: string[], done: fun(answer: table) }>
local nextCheckId = 0

local function failChecks(reason)
  local pending = checks
  checks = {}
  for _, item in pairs(pending) do
    item.done({ ok = false, checked = item.files, errors = { { message = reason } } })
  end
end

---Asks the preview to load node files and call loadEditor on their components, returning errors as plain values (DESIGN 12.5).
---@param files string[]
---@param done fun(answer: table)
function runners.askCheck(files, done)
  runners.ensurePreview()
  if not preview then
    done({ ok = false, checked = files, errors = { { message = "The node preview is not running: Restart LÖVE link, in the Game menu." } } })
    return
  end
  nextCheckId = nextCheckId + 1
  local id = nextCheckId
  checks[id] = { files = files, done = done }
  if preview.ready then
    sendFiles(files)
    send(preview, { type = "question", check = files, id = id })
    owe(preview, "check:" .. id)
  end
end

---Asks the preview for a graph's built code (DESIGN 12.5): for Copy as GLSL and Copy as Lua script, the whole of it (DESIGN 13.9).
---done gets the answer: its code and lines, or its error. A preview that is starting, as after a script's change, is asked once it
---has started, and one that is asked and then starts again is asked again; a preview that cannot start gives an error at once.
---@param path string
---@param done fun(answer: table)
function runners.askBuild(path, done)
  runners.ensurePreview()
  if not preview then
    done({ error = { message = "The node preview is not running: Restart LÖVE link, in the Game menu." } })
    return
  end
  builds[path] = done
  if preview.ready then
    send(preview, { type = "question", build = path, whole = true })
  end
end

local downloading = false

---Downloads LÖVE for the editor's own system, from the Game bar's button (DESIGN 15.2), then starts the preview with it.
function runners.downloadLove()
  if downloading or runtimes.love() then
    return
  end
  downloading = true
  ecs.event.emit("onlr.state")
  runtimes.download(runtimes.OWN, function(folder, message)
    downloading = false
    if folder then
      console.add(("LÖVE %s is in %s"):format(runtimes.VERSION, folder), "info", nil, "onlr")
      runners.restartPreview()
    else
      console.add(message or ("LÖVE " .. runtimes.VERSION .. " was not downloaded."), "error", nil, "onlr")
    end
    ecs.event.emit("onlr.state")
  end)
end

---Whether LÖVE for the editor's own system is missing, and whether it is downloading.
---@return boolean missing
---@return boolean downloading
function runners.loveMissing()
  return runtimes.love() == nil, downloading
end

---Starts the preview, when a project is open and none runs.
function runners.ensurePreview()
  if preview or blocked or project.folder() == "" then
    return
  end
  preview = start("preview")
  if preview then
    runners.down = nil
    ecs.event.emit("onlr.state")
  end
end

---Starts the preview again, also after a view stopped it twice (DESIGN 12.1).
function runners.restartPreview()
  blocked, strikes = false, 0
  if preview then
    stop(preview)
    preview = nil
  end
  runners.ensurePreview()
end

---Ends the preview, such as when the project closes.
function runners.stopPreview()
  stop(preview)
  preview = nil
  failChecks("The preview stopped.")
end

---Sets what a node view shows, and asks the preview to draw it.
---@param id integer the view's number
---@param view table? its node file, its place, zoom and size, and the chosen nodes; nil closes it
function runners.setView(id, view)
  if view then
    runners.views[id] = view
    sendView(id)
  elseif runners.views[id] then
    runners.views[id] = nil
    send(preview, { type = "view", id = id, closed = true })
    -- the preview forgets a closed view and draws it no more, so a frame that it owed is owed no more: else the preview would be
    -- ended for an answer that never comes (DESIGN 12.1)
    if preview then
      preview.owed[id] = nil
    end
  end
end

---Sets the ghost of a node view: the node file that files dragged over it would add under its first node, which the preview draws half
---seen, or false for none (DESIGN 13.3). The view is drawn again.
---@param id integer the view's number
---@param text string|false
function runners.setGhost(id, text)
  local view = runners.views[id]
  if view and view.ghost ~= text then
    view.ghost = text
    sendView(id)
  end
end

---Sets a picture of an ira-shader that the preview draws (DESIGN 13.9), and asks for it; nil closes it.
---@param id integer the picture's number
---@param view table? its kind, "shader" or "blocks", its graph's path, its picture's path, its size,
---and the blocks to draw; and listen, which gets each of its messages: "frame", with its block and size as onView's, or "error"
---@param listen fun(type: string, message: table, block: ffi.cdata*?, size: integer?)?
function runners.setShaderView(id, view, listen)
  if view then
    view.listen = listen or view.listen
    runners.shaderViews[id] = view
    if preview and preview.ready then
      send(preview, {
        type = "shaderView", id = id, kind = view.kind, path = view.path, image = view.image, width = view.width,
        height = view.height, blocks = view.blocks,
      })
    end
  elseif runners.shaderViews[id] then
    runners.shaderViews[id] = nil
    if preview and preview.ready then
      send(preview, { type = "shaderView", id = id, closed = true })
    end
  end
end

---Sets a graph's time in the preview: whether it stands still, its loop in seconds, 0 for none, and its seconds when the user set them.
---@param path string the ira-shader
---@param clock { paused: boolean, loop: number, time: number? }
function runners.setShaderClock(path, clock)
  runners.shaderClocks[path] = { paused = clock.paused, loop = clock.loop }
  if preview and preview.ready then
    send(preview, { type = "shaderClock", path = path, paused = clock.paused, loop = clock.loop, time = clock.time })
  end
end

---Sets what a node view that shows the running game shows, and asks the game to draw it (DESIGN 12.6); nil closes it.
---@param id integer the view's number
---@param view table? its place, zoom and size, the chosen running nodes, by their numbers as text, and fresh, to get all its nodes' bounds again
function runners.setGameView(id, view)
  if view then
    runners.gameViews[id] = view
    if game and game.ready then
      send(game, { type = "view", id = id, x = view.x, y = view.y, zoom = view.zoom, width = view.width, height = view.height, chosen = view.chosen,
        overlays = view.overlays, fresh = view.fresh })
    end
  elseif runners.gameViews[id] then
    runners.gameViews[id] = nil
    send(game, { type = "view", id = id, closed = true })
  end
end

---Sends one edit of a node's own fields, such as while a drag moves it, or of its components' values (values[type][name]).
---@param path string the node file
---@param node string the node's path of ids
---@param fields table<string, any>?
---@param values table<string, table<string, any>>?
function runners.change(path, node, fields, values)
  if preview and preview.ready then
    send(preview, { type = "change", path = path, node = node, fields = fields, values = values })
    oweFrames(path)
  end
end

---Files of the project changed in the editor: the preview gets those that are node files.
---@param paths string[]
function runners.filesChanged(paths)
  runners.ensurePreview()
  sendFiles(paths)
end

---A file that is not Lua changed on disk, such as an image.
---@param path string
function runners.reload(path)
  -- a shader's values and its check are asked again, when the inspector shows it
  if path:match("%.glsl$") and project.shaderInfo(path) then
    project.setShaderInfo(path, nil)
  end
  if preview and preview.ready then
    send(preview, { type = "reload", path = path })
    oweFrames()
  end
end

-- The preview stopped by itself: the console and the node views say why, and what starts it again (DESIGN 12.1).
---@param what string how it stopped
local function previewEnded(what)
  local runner = preview
  if not runner then
    return
  end
  preview = nil
  cleanup(runner)
  strikes = strikes + 1
  blocked = strikes >= 2
  local why, links = what .. " See the Console for details. It starts again at the next change.", nil
  if blocked then
    why = what .. " See the Console for details. It stopped twice in a row, so it starts again when a script is saved, or with Restart LÖVE link, in the Game menu."
    links = { { text = "Restart LÖVE link", tooltip = "Restart the background LÖVE preview process" } }
  end
  runners.down = why
  failChecks(why)
  console.add(why, "error", links, "preview", runners.restartPreview)
  runners.onView("down", { message = why })
  ecs.event.emit("onlr.state")
end

local fromPreview = {}

function fromPreview.hello(message)
  local runner = assert(preview)
  runner.ready = true
  if message.engine then
    ecs.log.info("the preview runs the engine " .. tostring(message.engine))
  end
  sendFiles()
  for id in pairs(runners.views) do
    sendView(id)
  end
  for path, clock in pairs(runners.shaderClocks) do
    runners.setShaderClock(path, clock)
  end
  for id, view in pairs(runners.shaderViews) do
    runners.setShaderView(id, view)
  end
  -- the builds asked of a preview that was starting, or of the one before it
  for path in pairs(builds) do
    send(runner, { type = "question", build = path, whole = true })
  end
  for _, name in ipairs(project.typeNames()) do
    ask(name)
  end
  -- queued checks run after file sync and type answers, so the preview checks what the editor holds
  for id, item in pairs(checks) do
    send(runner, { type = "question", check = item.files, id = id })
    owe(runner, "check:" .. id)
  end
  -- the types of blocks, which the project's engine gives, so they are asked again with each start, as its engine may have changed
  -- (DESIGN 12.5)
  send(runner, { type = "question", blocks = true })
  owe(runner, "blocks")
  -- what an earlier preview answered of the shaders is asked again, when the inspector shows them
  project.forgetShaders()
  ecs.event.emit("onlr.state")
end

-- A frame's pixels, from the memory that the runner shares when the frame names it, else its block (DESIGN 12.4). Memory that
-- does not open turns it off: the runner sends the next frames through the link.
local function pixelsOf(runner, message, block, size)
  if message.memory == nil then
    return block, size
  end
  block, size = nil, 0
  if runner.pid then
    block, size = link.frameBlock(runner.regions, runner.pid, message)
  end
  if not block then
    send(runner, { type = "memory", ok = false })
  end
  return block, size
end

function fromPreview.frame(message, block, size)
  local runner = assert(preview)
  runner.owed[message.view] = nil
  strikes = 0
  runners.onView("frame", message, pixelsOf(runner, message, block, size))
  -- after the frame went to the graphics card, as its memory may be written again then; the runner draws the next while the
  -- editor shows this one (DESIGN 12.4)
  send(runner, { type = "shown", id = message.view })
end

function fromPreview.memoryGone(message)
  local runner = assert(preview)
  link.dropMemory(runner.regions, runner.pid, message.name)
end

-- A picture of an ira-shader (DESIGN 13.9), which the preview may draw again as soon as the editor took it.
function fromPreview.shaderFrame(message, block, size)
  strikes = 0
  send(assert(preview), { type = "shaderShown", id = message.id })
  local view = runners.shaderViews[message.id]
  if view and view.listen then
    view.listen("frame", message, block, size)
  end
end

-- An ira-shader that does not build or compile, with the block that its error names; or none, when it builds again.
function fromPreview.shaderError(message)
  local view = runners.shaderViews[message.id]
  if view and view.listen then
    view.listen("error", message)
  end
end

function fromPreview.bounds(message)
  runners.onView("bounds", message)
end

function fromPreview.answer(message)
  assert(preview).owed[message.name] = nil
  project.setTypeInfo(message.name, message)
  if message.error then
    sayError("preview", tostring(message.error))
  end
end

-- A shader's values, and its error, or its warning when it fails as GLSL ES, which a phone runs (DESIGN 6.7).
function fromPreview.shaderAnswer(message)
  assert(preview).owed["shader:" .. message.path] = nil
  if message.warning then
    console.add(message.warning, "warn", nil, "preview")
  end
  project.setShaderInfo(message.path, { values = message.values or {}, error = message.error, warning = message.warning })
end

-- A graph's built code, which the editor asked for (DESIGN 12.5).
function fromPreview.buildAnswer(message)
  local done = builds[message.path]
  builds[message.path] = nil
  if done then
    done(message)
  end
end

-- A check's errors, which the editor asked for (DESIGN 12.5).
function fromPreview.checkAnswer(message)
  if preview then
    preview.owed["check:" .. tostring(message.id)] = nil
  end
  local item = checks[message.id]
  checks[message.id] = nil
  if item then
    item.done(message)
  end
end

-- The types of blocks that the graph panel offers (DESIGN 6.8, 12.5), kept by their names, such as math.add.
function fromPreview.blocksAnswer(message)
  assert(preview).owed.blocks = nil
  local types = {}
  for key, t in pairs(message.types or {}) do
    types[type(key) == "string" and key or t.name] = t
  end
  project.setBlockTypes(types)
end

-- A warning of the game's, onlr.warn's: the console shows it as a warning, with a link to the node whose component said it (DESIGN 12.2).
local function sayWarning(from, message)
  local text, links = sourceLinks(tostring(message.message), message.source, nil, "gave the warning")
  console.add(text, "warn", links, from, followLink)
end

function fromPreview.warning(message)
  sayWarning("preview", message)
end

function fromPreview.error(message)
  local where = message.file and (message.file .. (message.line and (":" .. message.line) or "") .. ": ") or ""
  sayError("preview", where .. tostring(message.message), nil, message.source, message.graph or message.file, message.block)
  if message.view then
    assert(preview).owed[message.view] = nil
    runners.onView("error", message)
  end
end

-- The game

local fromGame = {}

function fromGame.hello()
  local runner = assert(game)
  runner.ready = true
  if runners.watching then
    send(runner, runners.watching)
  end
  for id, view in pairs(runners.gameViews) do
    runners.setGameView(id, view)
  end
end

-- A frame of a node view that shows the running game, and its nodes' bounds, as the preview's are (DESIGN 12.6).
function fromGame.frame(message, block, size)
  message.live = true
  runners.onView("frame", message, pixelsOf(assert(game), message, block, size))
  send(game, { type = "shown", id = message.view })
end

function fromGame.memoryGone(message)
  local runner = assert(game)
  link.dropMemory(runner.regions, runner.pid, message.name)
end

-- The bounds of a frame of a view of the running game, as numbers in the message's block (DESIGN 12.6).
function fromGame.bounds(message, block, size)
  if not link.readBounds(message, block, size) then
    return
  end
  message.live = true
  runners.onView("bounds", message)
end

function fromGame.tree(message)
  runners.running.tree = message.nodes
  ecs.event.emit("onlr.runningTree")
end

-- The frames a second and the time of update and draw, twice a second.
function fromGame.stats(message)
  runners.running.stats = { fps = message.fps, update = message.update, draw = message.draw }
  ecs.event.emit("onlr.runningStats")
end

function fromGame.values(message)
  runners.running.values = message.nodes
  ecs.event.emit("onlr.runningValues")
end

-- The game stopped at an error, and LÖVE shows it; its running tree and values still answer, until Stop (DESIGN 12.6).
function fromGame.halted()
  runners.running.halted = true
  ecs.event.emit("onlr.state")
end

function fromGame.warning(message)
  sayWarning("game", message)
end

function fromGame.error(message)
  local where = message.file and (message.file .. (message.line and (":" .. message.line) or "") .. ": ") or ""
  sayError("game", where .. tostring(message.message), message.stack, message.source, message.graph or message.file, message.block)
end

---Plays the game: saves the project, then starts the game (DESIGN 13.6).
---@param startPath string? for Play this node, the node file to run as the first root
---@return boolean started
function runners.play(startPath)
  if project.folder() == "" or not project.saveAll() then
    return false
  end
  if game then
    stop(game)
    game = nil
  end
  -- The console clears for the new game, unless the setting onlr.clearOnPlay is off (DESIGN 12.1).
  if ecs.setting.get("onlr.clearOnPlay") == true then
    console.clear()
  end
  local top = project.manifest() and project.manifest().topNode
  if startPath == top then
    -- The top node's own file plays as Play does (DESIGN 12.1).
    startPath = nil
  end
  game = start("game", startPath)
  runners.running = { playing = game ~= nil, paused = false }
  ecs.event.emit("onlr.state")
  return game ~= nil
end

function runners.stop()
  stop(game)
end

---@param paused boolean
function runners.pause(paused)
  if game then
    runners.running.paused = paused
    send(game, { type = paused and "pause" or "resume" })
    ecs.event.emit("onlr.state")
  end
end

function runners.step()
  if game then
    runners.running.paused = true
    send(game, { type = "step" })
    ecs.event.emit("onlr.state")
  end
end

---Asks the game for the running tree, and for the values of running nodes (DESIGN 12.6).
---@param tree boolean
---@param nodes integer[] the nodes' numbers
function runners.watch(tree, nodes)
  runners.watching = { type = "watch", tree = tree, nodes = nodes }
  send(game, runners.watching)
end

---Sets a value of a running node.
---@param message table the node's number, and a field, or a component and a property, with the value
function runners.set(message)
  message.type = "set"
  send(game, message)
end

-- Reading both runners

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

local function read(runner, handlers)
  local text = runner.process:read() .. runner.process:readErrors()
  if text ~= "" then
    text = runner.partial .. text
    local last = 1
    for line, after in text:gmatch("(.-)\r?\n()") do
      last = after
      -- OpenAL Soft says on every start that it found no sound device, which says nothing of the game.
      if not line:match("^%[ALSOFT%]") then
        if runner.mode == "game" then
          console.add(line, "info", nil, "game")
        else
          runner.output[#runner.output + 1] = line
          if #runner.output > KEEP then
            table.remove(runner.output, 1)
          end
        end
      end
    end
    runner.partial = text:sub(last)
  end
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

local function poll()
  if preview then
    local runner = preview
    read(runner, fromPreview)
    if preview == runner then
      local exited = runner.process:exited()
      if exited and not runner.stopping then
        -- What it printed tells why, such as an error in main.lua before the engine loaded.
        for _, line in ipairs(runner.output) do
          console.add(line, "error", nil, "preview")
        end
        previewEnded("The preview ended.")
      elseif overdue(runner) then
        -- a component that never returns, or a computer that draws too slowly: only the user can tell, so the message names the setting
        -- that gives it longer (DESIGN 12.1)
        runner.process:kill(true)
        for _, line in ipairs(runner.output) do
          console.add(line, "error", nil, "preview")
        end
        previewEnded(("The preview did not answer in %g seconds, so it was ended. If it only needs longer, raise the setting onlr.previewTimeout."):format(timeout()))
      end
    end
  end
  if game then
    local runner = game
    read(runner, fromGame)
    if runner.process:exited() then
      if runner.partial ~= "" then
        console.add(runner.partial, "info", nil, "game")
      end
      game = nil
      cleanup(runner)
      runners.running = { playing = false, paused = false }
      ecs.event.emit("onlr.state")
      ecs.event.emit("onlr.runningTree")
    end
  end
end

-- What the runners print, their ends and their links' first connections; the links' messages are read as they arrive, by their watches.
ecs.timer.start(0.02, true, poll)

---Whether the preview runs and has connected.
---@return boolean
function runners.previewReady()
  return preview ~= nil and preview.ready
end

-- A runner ends by itself when the editor is gone: its link closes.

-- The editor marks what the preview answered of the types as old when their list may have changed, such as after a rename or a
-- package copied in; each type without a new answer is asked again, so the inspector does not wait for the preview's next start.
ecs.event.subscribe("onlr.types", function()
  if not (preview and preview.ready) then
    return
  end
  for _, name in ipairs(project.typeNames()) do
    if not project.typeAnswered(name) and not preview.owed[name] then
      ask(name)
    end
  end
end)

return runners
