-- The runners (DESIGN 12.1): LÖVE started on the project's folder, as programs of their own, and the link with each.
-- The preview runs while a project is open, and the game while the user plays it.

local ecs = require("ecs")
local ffi = require("ffi")
local project = require("project")
local console = require("console")
local link = require("link")
local runtimes = require("runtimes")
local runnerlink = require("runnerlink")
local screens = require("screens")
local format = require("format")

local start, send, cleanup, stop = runnerlink.start, runnerlink.send, runnerlink.cleanup, runnerlink.stop
local sayError, sayWarning, pixelsOf, read = runnerlink.sayError, runnerlink.sayWarning, runnerlink.pixelsOf, runnerlink.read
local readPrinted, printedLast = runnerlink.readPrinted, runnerlink.printedLast

local runners = {}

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

-- Seconds in steps of a tenth, for the time that the preview has to answer (DESIGN 12.1): os.time counts whole seconds, so two of them were
-- two to three, and os.clock counts the editor's own work, not the time that passes.
local clock = 0
ecs.timer.start(0.1, true, function()
  clock = clock + 0.1
end)

---The running game: whether it is paused, or halted at an error, and what the game sent of it; and what the user changed in its nodes, by
---their numbers as text, and the drag that goes on in one, which are runningchanges.lua's.
---@class onlr.editor.Running
---@field playing boolean
---@field panel boolean? whether it plays in the Game panel, and not in a window of its own (DESIGN 12.10)
---@field paused boolean
---@field halted boolean?
---@field tree table?
---@field values table? of the nodes that the editor watches
---@field stats table?
---@field machine onlr.editor.RunningMachine? the state machine that the States workspace shows
---@field sounds onlr.editor.RunningSounds? what sounds in the game, while the Sound workspace asks for it
---@field changed table<string, onlr.editor.RunningChange>?
---@field drag onlr.editor.RunningDrag?
runners.running = { playing = false, paused = false }

---What the last game sent of its frames, which the Frame times panel shows, also once the game stopped, until the next Play: the time of
---update and of draw in each of its last frames, in milliseconds, the oldest first, and the bytes that its Lua and its images hold.
---@class onlr.editor.FrameTimes
---@field list number[][] each { update, draw }
---@field memory integer?
---@field images integer?
runners.frameTimes = { list = {} }

-- How many frames are kept, 4 seconds of them at 60 frames a second, as many as the game keeps for a link that waits.
runners.FRAMES = 240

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
ecs.event.declare("runningFrames", "The game sent the times of its last frames, or a new game has none yet")
ecs.event.declare("runningValues", "The game sent the watched nodes' values")
ecs.event.declare("runningMachine", "The game sent the state of the machine that the States workspace shows")
ecs.event.declare("runningSounds", "The game sent what sounds in it, and its mixer's volumes")
ecs.event.declare("graphError", "An error named a graph and maybe its block: the graph panel marks it, and with open, shows the graph at it (DESIGN 13.9)")

ecs.setting.declare({
  name = "playTint",
  type = "color",
  description = "Editor tint color applied while playing to distinguish live state from saved files",
  default = "#9C6B3C",
})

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
  min = 0.5,
  step = 0.5,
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

-- Tells the game whether its window shows the times of its frames (DESIGN 12.6).
local function sendFrameTimes()
  if game and game.ready then
    send(game, { type = "frameTimes", shown = ecs.setting.get("onlr.frameTimesInGame") == true })
  end
end

ecs.setting.declare({
  name = "frameTimesInGame",
  type = "bool",
  description = "Show the frame times over the game's window while it plays from the editor; an exported game never shows them",
  default = false,
  -- the game that plays shows them, or no more, at once
  changed = sendFrameTimes,
})

ecs.setting.declare({
  name = "love",
  type = "path",
  description = "Path to the LÖVE executable used for previews and playing",
  default = runtimes.defaultLove(),
})

-- The preview

-- The seconds that LÖVE has to start and to run main.lua, which a slow computer needs more of than any answer.
local START_TIME = 30

-- An answer that the runner owes from now, unless it owed it already: the time is the first ask's, so asking again, such as at
-- each step of a pan, does not put it off.
local function owe(runner, key)
  runner.owed[key] = runner.owed[key] or clock
end

-- The seconds that the preview has for each answer, the setting onlr.previewTimeout's (DESIGN 12.1).
local function timeout()
  return ecs.setting.get("onlr.previewTimeout")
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
      camera = view.camera or false, fresh = view.fresh,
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

-- Tells the preview which window the game gets, the one that the user chose, so each node view draws for it (DESIGN 12.1, 12.3).
local function sendScreen()
  if preview and preview.ready then
    local screen = screens.chosen()
    send(preview, { type = "screen", width = screen.width, height = screen.height, phone = screen.phone })
  end
end

ecs.event.subscribe("onlr.settings", function(_, setting)
  if setting == "playSize" or setting == "playTurned" then
    sendScreen()
    oweFrames()
  end
end)

-- The game of a node file on several screens, which the Screens panels show, by their numbers, which no view has.
---@type table<integer, { path: string, width: integer, height: integer, screens: table[], listen: fun(message: table, block: ffi.cdata*?, size: integer?) }>
local pictures = {}

local function sendPictures(id)
  local view = pictures[id]
  if preview and preview.ready and view then
    send(preview, { type = "view", id = id, path = view.path, width = view.width, height = view.height, screens = view.screens })
  end
end

---Sets the pictures of a node file that a Screens panel shows, each the game's window of another size, and asks the preview to draw them, now
---and after each change (DESIGN 12.3, 13.16); nil closes them. The preview owes none in a time, as it draws them when it has nothing else to do.
---@param id integer the panel's number, as newViewId gives one
---@param view { path: string, width: integer, height: integer, screens: { key: string, x: integer, y: integer, width: integer, height: integer, window: { width: number, height: number, phone: boolean? } }[], listen: fun(message: table, block: ffi.cdata*?, size: integer?) }?
---the node file, the size of the frame that holds them all and each one's place in it, in pixels; listen gets each frame, and its pixels when
---the node file loads
function runners.setPictures(id, view)
  if view then
    pictures[id] = view
    sendPictures(id)
  elseif pictures[id] then
    pictures[id] = nil
    send(preview, { type = "view", id = id, closed = true })
  end
end

-- Sends the node files, the graphs, the tilesets and the manifest that the editor holds otherwise than the preview does (DESIGN 12.2): those of
-- paths, which changed in the editor or on disk, or each with changes, when the preview starts. A file's text is the one that its last change wrote,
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
    all = { "manifest.lua" }
    for _, list in ipairs({ project.nodeFiles(), project.heldFiles("graph"), project.heldFiles("tileset") }) do
      for _, path in ipairs(list) do
        all[#all + 1] = path
      end
    end
  end
  for _, path in ipairs(all) do
    local file = project.file(path)
    -- a graph's text goes too, so the node views, the Preview panel and the blocks' pictures show it before it is saved (DESIGN 13.9)
    -- and a tileset's, so the grids draw the change of its inspector before it is saved (DESIGN 13.10); and the manifest's, so a node may be
    -- on a layer that was added just before (DESIGN 13.2)
    local held = file and (file.kind == "node" or file.kind == "graph" or file.kind == "tileset"
      or file.kind == "manifest" and not file.missing)
    local text = held and (file.text or file.disk)
    if paths and held and file.missing then
      -- a file that went, such as a base that was deleted, whose instances show so (DESIGN 13.6)
      preview.sent[path], preview.live[path] = nil, nil
      send(preview, { type = "file", path = path, gone = true })
    elseif text and preview.sent[path] ~= text and (paths or file.dirty) then
      preview.sent[path], preview.live[path] = text, nil
      -- the text goes as the message's block, which is sent as it is, not written as a Lua text with its lines escaped
      send(preview, { type = "file", path = path }, text)
      if file.kind == "node" then
        owe[#owe + 1] = path
      elseif project.graphKind(path) == "shader" or file.kind == "tileset" or file.kind == "manifest" then
        -- every view draws again for an ira-shader and for the manifest, and for a tileset, which the preview does not know who reads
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
  runners.wantPreview()
  if not preview then
    done({ ok = false, checked = files, errors = { { message = runners.down or "The node preview is not running: Restart LÖVE link, in the Game menu." } } })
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
  runners.wantPreview()
  if not preview then
    done({ error = { message = runners.down or "The node preview is not running: Restart LÖVE link, in the Game menu." } })
    return
  end
  builds[path] = done
  if preview.ready then
    send(preview, { type = "question", build = path, whole = true })
  end
end

-- What the Sound workspace asks of the preview (DESIGN 12.9): the files whose waves it has not answered yet, which each preview is asked for
-- as it starts, the sounds to play once it has started, and the mixer's node file that they play through.
local waves, hearing = {}, {} ---@type table<string, true>, table<string, { text: string, at: number? }>
local hearMixer ---@type string?

---Called with what the preview says of sounds: "wave", with the message and its bars in the block, "heard", what sounds, "heardError", and
---"gone", once the preview ended, and with it what sounded. soundstate.lua sets it.
---@type fun(type: string, message: table?, block: ffi.cdata*?, size: integer?)
runners.onSound = function() end

---Asks the preview for the wave of a sound file.
---@param path string
function runners.askWave(path)
  runners.wantPreview()
  if not waves[path] then
    waves[path] = true
    if preview and preview.ready then
      send(preview, { type = "question", wave = path })
    end
  end
end

---Plays a sound in the preview, from its start, or ends it without a text.
---@param key string the editor's name for it
---@param text string? a node file whose first node has the sound's component
---@param at number? where in the file it starts, in seconds
function runners.hear(key, text, at)
  runners.wantPreview()
  if preview and preview.ready then
    send(preview, { type = "hear", key = key, text = text, at = at })
  else
    hearing[key] = text and { text = text, at = at }
  end
end

---The mixer that the preview plays sounds through: a node file whose first node has it, or none.
---@param text string?
function runners.setHearMixer(text)
  if hearMixer ~= text then
    hearMixer = text
    if preview and preview.ready then
      send(preview, { type = "hearMixer", text = text })
    end
  end
end

---Changes values of a sound that the preview plays, or of its mixer without a key, such as while a drag changes them.
---@param key string?
---@param values table<string, any> whole properties
function runners.hearChange(key, values)
  if preview and preview.ready then
    send(preview, { type = "hearChange", key = key, values = values })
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

local MAKE_IT = " Click Make it in the Console."

-- The console says what the project lacks to start, with a link that makes it, as a new project has it.
---@param why string
---@param mode "preview"|"game"
local function sayUnstarted(why, mode)
  console.add(why, "error", { { text = "Make it", tooltip = "Write " .. table.concat(project.starts.missing(), " and ") .. ", as a new project has it" } }, mode,
    function()
      project.starts.make()
      runners.restartPreview()
    end)
end

-- A run without windows shows no node view, so it starts the preview only for a call that asks it something (DESIGN 13.15).
local wanted = not ecs.app.isHeadless()

---Starts the preview, when a project is open and none runs, and gives whether one runs then, or starts.
---@return boolean
function runners.ensurePreview()
  if preview or blocked or not wanted or project.folder() == "" then
    return preview ~= nil
  end
  local why
  preview, why = start("preview")
  if preview then
    runners.down = nil
    preview.since = clock
    ecs.event.emit("onlr.state")
  elseif why and why .. MAKE_IT ~= runners.down then
    -- once, not at each view's ask
    sayUnstarted(why, "preview")
    runners.down = why .. MAKE_IT
    failChecks(why)
    runners.onView("down", { message = runners.down })
    ecs.event.emit("onlr.state")
  end
  return preview ~= nil
end

---Starts the preview for a call from outside that asks it something, also when it stopped before.
function runners.wantPreview()
  wanted = true
  if runners.down then
    runners.restartPreview()
  else
    runners.ensurePreview()
  end
end

---Starts the preview again, also after a view stopped it twice (DESIGN 12.1).
function runners.restartPreview()
  blocked, strikes = false, 0
  if preview then
    stop(preview)
    preview = nil
    runners.onSound("gone")
  end
  runners.ensurePreview()
end

---Ends the preview, such as when the project closes.
function runners.stopPreview()
  stop(preview)
  preview = nil
  runners.onSound("gone")
  failChecks("The preview stopped.")
end

---Sets what a node view shows, and asks the preview to draw it.
---@param id integer the view's number
---@param view table? its node file, its place, zoom and size, the chosen nodes, and as camera the most pixels, { width, height }, that
---the picture of the game's screen may take while a camera is chosen, or none (DESIGN 13.3); nil closes it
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
    preview.live[path] = true
    send(preview, { type = "change", path = path, node = node, fields = fields, values = values })
    oweFrames(path)
  end
end

---Takes back what runners.change sent of a node file since the preview last got it, as when Escape ends a drag without a change (DESIGN 13.4).
---@param path string
function runners.dropChanges(path)
  if preview and preview.live[path] then
    preview.sent[path] = nil
    sendFiles({ path })
  end
end

---Files of the project changed in the editor: the preview gets those that are node files. It starts again when the manifest gives the
---game's window another size, which LÖVE takes only when it starts (DESIGN 12.1).
---@param paths string[]
function runners.filesChanged(paths)
  if preview and preview.size ~= runnerlink.previewSize() then
    runners.restartPreview()
    return
  end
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
  runners.onSound("gone")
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
  sendScreen()
  for id in pairs(runners.views) do
    sendView(id)
  end
  for id in pairs(pictures) do
    sendPictures(id)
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
  send(runner, { type = "hearMixer", text = hearMixer })
  for path in pairs(waves) do
    send(runner, { type = "question", wave = path })
  end
  for key, one in pairs(hearing) do
    send(runner, { type = "hear", key = key, text = one.text, at = one.at })
  end
  hearing = {}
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

function fromPreview.frame(message, block, size)
  local runner = assert(preview)
  runner.owed[message.view] = nil
  strikes = 0
  local shown = pictures[message.view]
  if message.width then
    block, size = pixelsOf(runner, message, block, size)
  end
  if not shown then
    runners.onView("frame", message, block, size)
  elseif shown.path == message.path then
    shown.listen(message, block, size)
  end
  if message.width then
    -- after the frame went to the graphics card, as its memory may be written again then; the runner draws the next while the
    -- editor shows this one (DESIGN 12.4)
    send(runner, { type = "shown", id = message.view })
  end
end

-- The picture of the game's screen of a view whose chosen nodes have a camera, or a message without a size when none has one now (DESIGN
-- 12.3, 13.3).
function fromPreview.camera(message, block, size)
  local runner = assert(preview)
  if not message.width then
    runners.onView("camera", message)
    return
  end
  runners.onView("camera", message, pixelsOf(runner, message, block, size))
  send(runner, { type = "shown", id = message.view, camera = true })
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
  -- a package's component whose needed package the project lacks is no error of the project's: Add component shows why it cannot be added (DESIGN 13.4)
  if message.error and not (message.lacks and project.typeFile(message.name):find("^packages/")) then
    sayError("preview", tostring(message.error), { graph = message.graph, block = message.block })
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

function fromPreview.wave(message, block, size)
  waves[message.path] = nil
  runners.onSound("wave", message, block, size)
end

function fromPreview.heard(message)
  runners.onSound("heard", message)
end

function fromPreview.heardError(message)
  runners.onSound("heardError", message)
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

-- The ids that the game's translator knows, each with its text (DESIGN 7.4, 12.5).
function fromPreview.texts(message)
  project.setTexts(message.texts)
end

function fromPreview.warning(message)
  sayWarning("preview", message)
end

function fromPreview.error(message)
  local view = message.view and runners.views[message.view]
  if message.view and (not view or view.path ~= message.path) then
    -- of a file that the view shows no more, such as one that went a moment ago (DESIGN 12.3)
    return
  end
  local where = message.file and (message.file .. (message.line and (":" .. message.line) or "") .. ": ") or ""
  sayError("preview", where .. tostring(message.message), message)
  -- only the error that ends the preview has a stack
  if message.stack then
    assert(preview).told = true
  end
  if message.view then
    assert(preview).owed[message.view] = nil
    runners.onView("error", message)
  end
end

-- The game

local fromGame = {}

-- What the States workspace asked of the game, which each game gets as it starts (DESIGN 13.13).
local askedMachine ---@type table?
-- Whether the Sound workspace watches what sounds in the game (DESIGN 13.17).
local watchedSounds = false

function fromGame.hello()
  local runner = assert(game)
  runner.ready = true
  if runners.running.panel then
    runners.onGameReady()
  end
  sendFrameTimes()
  if runners.watching then
    send(runner, runners.watching)
  end
  if askedMachine then
    send(runner, askedMachine)
  end
  if watchedSounds then
    send(runner, { type = "sounds", on = true })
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

-- A frame of the game that plays in the Game panel, and the pointer that it wants there (DESIGN 12.10); gamepanel.lua sets what takes them.
runners.onGameReady = function() end
---@type fun(message: table, block: ffi.cdata*?, size: integer?)
runners.onWindow = function() end
---@type fun(message: table)
runners.onPointer = function() end

function fromGame.window(message, block, size)
  runners.onWindow(message, pixelsOf(assert(game), message, block, size))
  send(game, { type = "panel", what = "shown" })
end

function fromGame.pointer(message)
  runners.onPointer(message)
end

---Tells the game what its panel has for it: its size, its keys and its pointer.
---@param message table
function runners.tellGame(message)
  if game and game.ready and runners.running.panel then
    send(game, message)
  end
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

---A running state machine, as the game sent it (DESIGN 13.13); without a node, the game has none that was asked for.
---@class onlr.editor.RunningMachine
---@field node integer? its node's number
---@field name string? its node's name
---@field component string? its component's type
---@field file string? the node file that its node is made of, and the node's path in it; none for one that a script made
---@field path string?
---@field same boolean? whether it is made of the node that was asked for
---@field state string? the state that it is in
---@field event string? the event that changed it last, and the states that it left and entered
---@field from string?
---@field to string?

function fromGame.machine(message)
  runners.running.machine = message
  ecs.event.emit("onlr.runningMachine")
end

-- The frames a second and the time of update and draw, and what the game's memory holds, twice a second.
function fromGame.stats(message)
  runners.running.stats = { fps = message.fps, update = message.update, draw = message.draw }
  runners.frameTimes.memory, runners.frameTimes.images = message.memory, message.images
  ecs.event.emit("onlr.runningStats")
end

-- The times of update and draw by turns, in microseconds, of the frames since the last message.
function fromGame.frames(message)
  local list, times = runners.frameTimes.list, message.times
  for i = 1, #times, 2 do
    list[#list + 1] = { times[i] / 1000, times[i + 1] / 1000 }
  end
  for _ = runners.FRAMES + 1, #list do
    table.remove(list, 1)
  end
  ecs.event.emit("onlr.runningFrames")
end

-- The changes of running nodes that the game has not made yet, as far as it said, in the order sent, and the number of the last one.
local unmade, lastChange = {}, 0

-- Lays a change over what the game sent of its nodes.
local function lay(nodes, change)
  for _, node in ipairs(nodes or {}) do
    if node.n == change.node and change.field then
      node[change.field] = change.value
    elseif node.n == change.node then
      local held, last = node.components[change.component], #change.path
      for i = 1, last - 1 do
        held = type(held) == "table" and held[change.path[i]] or nil
      end
      if type(held) == "table" and change.edit == "add" then
        table.insert(held, math.min(change.path[last], #held + 1), format.copy(change.value))
      elseif type(held) == "table" and change.edit == "remove" then
        table.remove(held, change.path[last])
      elseif type(held) == "table" then
        held[change.path[last]] = format.copy(change.value)
      end
    end
  end
end

-- What the game sent before it made the last changes lacks them, so a control would show its old value again for a moment.
local function layUnmade(nodes, lastMade)
  while unmade[1] and unmade[1].number <= lastMade do
    table.remove(unmade, 1)
  end
  for _, change in ipairs(unmade) do
    lay(nodes, change)
  end
end

---What sounds in the game, and its mixer (DESIGN 12.9).
---@class onlr.editor.RunningSounds
---@field playing { kind: string, file: string?, at: number, volume: number }[]
---@field master number the volume of every sound
---@field node table? the running node with the mixer, as running.values holds one

function fromGame.sounds(message)
  layUnmade({ message.node }, message.made)
  runners.running.sounds = { playing = message.playing, master = message.master, node = message.node }
  ecs.event.emit("onlr.runningSounds")
end

function fromGame.values(message)
  layUnmade(message.nodes, message.made)
  runners.running.values = message.nodes
  ecs.event.emit("onlr.runningValues")
end

-- The game stopped at an error, and LÖVE shows it; its running tree and values still answer, until Stop (DESIGN 12.6).
function fromGame.halted()
  runners.running.halted = true
  ecs.event.emit("onlr.state")
end

-- What the game printed before a warning or an error comes before it in the console, though the link is read sooner (DESIGN 12.1).
function fromGame.warning(message)
  readPrinted(assert(game))
  sayWarning("game", message)
end

-- The changed files as the console names them: a few, and how many more there are, as after git changed many at once.
local function filesText(files)
  local shown = table.concat(files, ", ", 1, math.min(#files, 3))
  return #files > 3 and ("%s and %d more files"):format(shown, #files - 3) or shown
end

-- The game has the files that changed, or says which it takes only when it starts (DESIGN 12.7).
function fromGame.swap(message)
  local swapped, later = message.swapped, message.later
  if swapped[1] then
    console.add(("%s %s in the game now."):format(filesText(swapped), #swapped == 1 and "is" or "are"), "info", nil, "onlr")
  end
  if later[1] then
    console.add(("The game takes %s at the next Play."):format(filesText(later)), "info", nil, "onlr")
  end
end

function fromGame.error(message)
  readPrinted(assert(game))
  local where = message.file and (message.file .. (message.line and (":" .. message.line) or "") .. ": ") or ""
  sayError("game", where .. tostring(message.message), message)
end

-- What a game that the editor holds answers (DESIGN 12.8): the end of a run, a picture, its nodes.
function fromGame.ran(message)
  readPrinted(assert(game))
  runners.answered(message)
end

function fromGame.picture(_, block, size)
  runners.answered({ type = "picture", png = block and ffi.string(block, size) or "" })
end

fromGame.nodes = function(message)
  runners.answered(message)
end
fromGame.fired = fromGame.nodes

---Plays the game: saves the project, then starts the game (DESIGN 13.6).
---@param startPath string? for Play this node, the node file to run as the first root
---@param held { size: string?, turned: boolean?, touch: boolean? }? for a game that nobody sees and that runs only when it is told to (DESIGN 12.8)
---@param panel string? the size of the Game panel that shows it, "1043x612"; nil for a window of its own (DESIGN 12.10)
---@return boolean started
function runners.play(startPath, held, panel)
  if project.folder() == "" then
    return false
  elseif not project.saveAll() then
    -- as the project says its own lines, so the one that says which file is not saved comes first
    ecs.event.emit("onlr.said", { text = "The project is not saved, so the game does not play.", targets = { { save = true } }, level = "warn" })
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
  local why
  game, why = start("game", startPath, held, panel)
  if why then
    sayUnstarted(why, "game")
  end
  runners.running = { playing = game ~= nil, paused = false, panel = game ~= nil and panel ~= nil or nil }
  runners.frameTimes = { list = {} }
  unmade, lastChange = {}, 0
  ecs.event.emit("onlr.state")
  ecs.event.emit("onlr.runningFrames")
  return game ~= nil
end

function runners.stop()
  stop(game)
end

---Called with each answer of a game that the editor holds; who holds it sets this (offeredgame.lua).
---@param message table
function runners.answered(message) end

---Asks a game that the editor holds for something (DESIGN 12.8): run, picture or nodes, which it answers in that order.
---@param message table
function runners.askHeld(message)
  send(game, message)
end

---Whether the game runs and has connected.
---@return boolean
function runners.gameReady()
  return game ~= nil and game.ready
end

---Ends a game that does not answer.
function runners.endGame()
  if game then
    game.process:kill(true)
  end
end

---Lets the game and the preview go with their project: the panels stop showing the game at once, not when its process has ended, as the
---files that its nodes come from are gone (DESIGN 12.1).
function runners.close()
  stop(game)
  game = nil
  runners.running = { playing = false, paused = false }
  runners.frameTimes = { list = {} }
  ecs.event.emit("onlr.state")
  ecs.event.emit("onlr.runningTree")
  ecs.event.emit("onlr.runningFrames")
  runners.stopPreview()
end

---Whether one of the game's functions can run now: true, or why not, which the Game bar's tooltips and the menu Game say.
---@param what "play"|"pause"|"step"|"stop"
---@return true|string
function runners.can(what)
  local running = runners.running
  if what == "play" then
    return project.folder() ~= "" or "no project is open"
  elseif not running.playing then
    return "no game is playing"
  end
  return what == "stop" or not running.halted or "the game stopped at an error"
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

---Tells the running game which files changed on disk, so it runs the new code of its scripts, and shows its images anew (DESIGN 12.7).
---@param paths string[]
function runners.swapFiles(paths)
  if game and paths[1] and not runners.running.halted then
    send(game, { type = "swap", files = paths })
  end
end

---Asks the game for the running tree, and for the values of running nodes (DESIGN 12.6).
---@param tree boolean
---@param nodes integer[] the nodes' numbers
function runners.watch(tree, nodes)
  local asked = { type = "watch", tree = tree, nodes = nodes }
  if not format.same(asked, runners.watching) then
    runners.watching = asked
    send(game, asked)
  end
end

---Asks the game for the state of a machine as it changes: of a running node by its number, or else of the first that is made of a node
---of a node file (DESIGN 13.13); nil asks for none.
---@param asked { node: integer?, file: string?, path: string? }?
function runners.askMachine(asked)
  local message = { type = "machine" }
  for name, value in pairs(asked or {}) do
    message[name] = value
  end
  if not format.same(message, askedMachine or { type = "machine" }) then
    askedMachine = asked and message or nil
    runners.running.machine = nil
    send(game, message)
  end
end

---Asks the game for what sounds in it, and its mixer's volumes, as long as the Sound workspace shows them (DESIGN 13.17).
---@param on boolean
function runners.watchSounds(on)
  if watchedSounds ~= on then
    watchedSounds = on
    runners.running.sounds = nil
    send(game, { type = "sounds", on = on })
  end
end

---Fires an event of a running node's state machine (DESIGN 13.13).
---@param node integer
---@param event string
function runners.fire(node, event)
  send(game, { type = "fire", node = node, event = event })
end

---A value of a running node: a field, or one of a component's by the path of names and items' numbers to it.
---@class onlr.editor.RunningTarget
---@field field string?
---@field component string?
---@field path (string|integer)[]?

---Sets a value of a running node (DESIGN 12.6). What the user changes goes through runningchanges.lua, which notes it for Keep.
---@param node integer its number
---@param target onlr.editor.RunningTarget
---@param value any
---@param edit ("add"|"remove")? puts the value into a list as the item that the path leads to, or takes that item out
function runners.set(node, target, value, edit)
  lastChange = lastChange + 1
  local change = { type = "set", number = lastChange, node = node, field = target.field, component = target.component, path = target.path,
    value = value, edit = edit }
  send(game, change)
  unmade[#unmade + 1] = change
  lay(runners.running.values, change)
  lay({ (runners.running.sounds or {}).node }, change)
  ecs.event.emit("onlr.runningValues")
end

-- Reading both runners

local function poll()
  if preview then
    local runner = preview
    read(runner, fromPreview)
    if preview == runner then
      local exited = runner.process:exited()
      if exited and not runner.stopping then
        printedLast(runner)
        -- What it printed tells why, such as an error in conf.lua before the runner loaded, unless the link told the error that ended it.
        for _, line in ipairs(runner.output) do
          console.add(line, runner.told and "info" or "error", nil, "preview")
        end
        previewEnded("The preview ended.")
      elseif not runner.ready and clock - runner.since > START_TIME then
        runner.process:kill(true)
        printedLast(runner)
        for _, line in ipairs(runner.output) do
          console.add(line, "error", nil, "preview")
        end
        previewEnded(("The preview did not start in %d seconds. main.lua starts the game with require(\"packages.onlr\").start(), and conf.lua calls its conf."):format(START_TIME))
      elseif overdue(runner) then
        -- a component that never returns, or a computer that draws too slowly: only the user can tell, so the message names the setting
        -- that gives it longer (DESIGN 12.1)
        runner.process:kill(true)
        printedLast(runner)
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
      printedLast(runner)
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
