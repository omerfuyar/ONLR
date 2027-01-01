-- The tools' panels (DESIGN 13.1 and 13.3), each a bar of ui: Transform, the tool that every node view follows, its pivot and snapping;
-- Game, the functions of the game and how it plays; Overlays, what the node view that had the focus last shows; and Action, undo, redo
-- and Save, with the count of the project's history, which OpenECS-std's history keeps (DESIGN 13.6).

local ecs = require("ecs")
local ui = require("ui")
local project = require("project")
local fields = require("fields")
local nodeview = require("nodeview")
local runners = require("runners")
local runtimes = require("runtimes")
local screens = require("screens")
local shared = require("shared")

local STYLES = ui.styles()
local TOOLS = { "move", "turn", "scale", "shape" }
-- The pivots, as the project keeps them (DESIGN 13.3).
local PIVOTS = { "own", "bounds", "selection" }
local PIVOT_INDEX = { own = 1, bounds = 2, selection = 3 }
-- A bar is fields.bar, a row that wraps (DESIGN 13.1). The tools and the game's functions are icons, so Transform and Game each fit one
-- line in OpenECS's default window.
local bar = fields.bar

-- Each tool's step beside Snap: the setting of the project that holds it (DESIGN 13.3).
local GRID_STEP = { setting = "grid", default = 32, min = 1, unit = "px", tooltip = "Grid snap size" }
local STEPS = {
  move = GRID_STEP,
  shape = GRID_STEP,
  turn = { setting = "turnStep", default = 15, min = 1, increment = 1, unit = "°", tooltip = "Rotation snap step" },
  scale = { setting = "scaleStep", default = 0.1, min = 0.01, increment = 0.01, unit = "×", tooltip = "Scale snap step" },
}

-- A setting that is on or off, as a button of its icon: in the accent while on and dimmed while off, as the Overlays bar's are, with its
-- state in its tooltip; a click turns it over (DESIGN 13.3).
local function onOff(id, icon, label, on, tooltip, change)
  return ui.button({ ui.icon(icon, { color = on and "accent" or "textDim" }) }, {
    id = id, tooltip = label .. (on and ": on. " or ": off. ") .. tooltip, onClick = function()
      change(not on)
    end,
  })
end

---Transform: the tool, the pivot, and Snap with the chosen tool's step.
---@class onlr.editor.Transform
---@field panel ecs.Panel
local Transform = {}
Transform.__index = Transform

function Transform.create(panel)
  return setmetatable({ panel = panel }, Transform)
end

function Transform:view()
  local step = STEPS[project.tool()] or STEPS.move
  local selected = 1
  for i, tool in ipairs(TOOLS) do
    if tool == project.tool() then
      selected = i
    end
  end
  return bar({
    -- each tool is its icon, and its tooltip names it, what it does and its key (DESIGN 13.1)
    ui.selector(selected, { { ui.icon("move") }, { ui.icon("turn") }, { ui.icon("scale") }, { ui.icon("shape") } }, {
      id = "tool", keys = { "{onlr.toolMove}", "{onlr.toolTurn}", "{onlr.toolScale}", "{onlr.toolShape}" },
      tooltips = {
        "Move",
        "Rotate",
        "Scale",
        "Change the size of a shape, a text box or a camera's limits",
      },
      onChange = function(choice)
        project.setTool(TOOLS[choice])
      end,
    }),
    ui.dropdown(PIVOT_INDEX[project.setting("pivot")] or 2, { "Own place", "Own middle", "Selection" }, {
      id = "pivot", width = 120, tooltip = "Pivot point for rotation and scaling",
      onChange = function(choice)
        project.setSetting("pivot", PIVOTS[choice])
      end,
    }),
    -- Snap, an icon lit while it is on, as the Overlays bar's are, as the owner chose on 2026-12-05 (DESIGN 13.3)
    onOff("snap", "onlr.snap", "Snap", project.setting("snap") == true, "Snap transforms to grid/angle/scale steps (hold Ctrl to toggle while dragging)", function(on)
      project.setSetting("snap", on)
    end),
    -- the chosen tool's step, which Snap keeps to, dimmed and closed while Snap is off, as the owner chose on 2026-12-04 (DESIGN 13.3)
    -- its unit, px, ° or ×, dimmed inside the field, as ui's numbers show one (DESIGN 13.3)
    ui.number(project.setting(step.setting) or step.default, { id = "step", width = 64, min = step.min, step = step.increment, unit = step.unit,
      disabled = project.setting("snap") ~= true, tooltip = step.tooltip .. (project.setting("snap") == true and "" or ": turn on Snap to use it"),
      onSubmit = function(value)
        project.setSetting(step.setting, value)
      end }),
  })
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1)
function Transform:testState()
  -- not read back; a test checks that the step's field, the bar's last control, fits its line
  return { step = ui.rect(self.panel, "step") }
end

-- What the Game bar says of the game while it plays: its state, or its frames a second once the game sent them; and its tooltip, with the
-- time of update and draw, which a game with its own love.run does not send (DESIGN 12.6). A click on it shows the Frame times panel.
local function gameNote(s)
  if not s.playing then
    return "", nil
  elseif s.halted then
    return "Stopped at an error", "The game stopped at an error: its nodes show as it left them.\nShow how long its frames took"
  elseif s.paused then
    return "Paused", "Show how long the frames before the pause took"
  elseif not s.stats or s.stats.fps == 0 then
    -- LÖVE counts the frames of its first second before it says any
    return "Playing", "Show how long each frame takes"
  end
  local tooltip = ("%d frames per second"):format(s.stats.fps or 0)
  if s.stats.update and s.stats.draw then
    tooltip = tooltip .. ("\nUpdate %.2f ms, draw %.2f ms"):format(s.stats.update, s.stats.draw)
  end
  return ("%d fps"):format(s.stats.fps or 0), tooltip .. "\nShow how long each frame takes"
end

-- a button of a function that cannot run now is dimmed, and its tooltip says why
local function dimmed(tooltip, can)
  return can ~= true, can == true and tooltip or ("%s: %s"):format(tooltip, can)
end

---Game: Play, Play this node, Pause, Step and Stop, the game's screen, and while a game plays its state and its frames a second.
---@class onlr.editor.Game
---@field panel ecs.Panel
local Game = {}
Game.__index = Game

function Game.create(panel)
  return setmetatable({ panel = panel }, Game)
end

function Game:view()
  local running = nodeview.running()
  local missing, downloading = runners.loveMissing()
  local known = runtimes.KNOWN[runtimes.OWN] or {}
  local size = known.size and ("%.1f MB"):format(known.size / 1000000) or "a few MB"
  local note, noteTooltip = gameNote(running)
  if missing then
    -- no LÖVE yet: nothing plays, so the bar holds only its download, which nothing starts by itself (DESIGN 15.2)
    return bar({
      ui.button(downloading and "Downloading LÖVE…" or ("Download LÖVE " .. runtimes.VERSION .. " (" .. size .. ")"), {
        id = "downloadLove", tooltip = "Download LÖVE to play the game and draw Node view previews",
        onClick = runners.downloadLove }),
      ui.text("to play and see the nodes", { style = STYLES.note }),
    })
  end
  local list, labels = screens.list(), {}
  for i, each in ipairs(list) do
    labels[i] = each.label
  end
  local function action(id, tooltip, keys, icon, run, needs)
    local off, said = dimmed(tooltip, runners.can(needs or id))
    return ui.button({ ui.icon(icon) }, { id = id, disabled = off, tooltip = said, keys = keys, onClick = run })
  end
  return bar({
    action("play", "Play", "{onlr.play}", "play", nodeview.play),
    action("playFile", "Play this node", "{onlr.playFile}", "playNode", nodeview.playFile, "play"),
    action("pause", running.paused and "Resume" or "Pause", "{onlr.pause}", running.paused and "play" or "pause", nodeview.pause),
    action("step", "Step one frame", "{onlr.step}", "step", nodeview.step),
    action("stop", "Stop", "{onlr.stop}", "stop", nodeview.stop),
    -- with the Overlays bar's small gaps, so the frames a second fit at the end.
    -- the game's screen, which the node views and Play share, as the owner chose on 2027-01-01: a dropdown of the sizes, then a phone's two
    -- ways of trying a game, Turn and Touch, as icons lit while on, on the same row, as the owner chose on 2026-12-04 and 2026-12-05. A game
    -- that plays keeps the screen that it started with (DESIGN 12.1, 14.3)
    ui.dropdown(screens.index(list), labels, { id = "playSize", width = 150, tooltip = "Screen for Play and the node views",
      onChange = function(choice)
        screens.choose(list[choice].key)
      end }),
    onOff("playTurned", "onlr.turnPhone", "Turn", screens.turned(), "Turn the screen on its side, as a phone", screens.setTurned),
    onOff("playTouch", "onlr.touch", "Touch", project.setting("playTouch") == true,
      "Simulate touch input with the mouse when playing", function(on)
        project.setSetting("playTouch", on or nil)
      end),
    -- where Play shows the game: in the Game panel, or in a window of its own, as the owner chose on 2027-01-01 (DESIGN 12.10)
    onOff("playWindow", "onlr.window", "Window", project.setting("playWindow") == true,
      "Play in a window of its own, in place of the Game panel", function(on)
        project.setSetting("playWindow", on or nil)
      end),
    -- on the room left of the bar's first line, as the Action bar's count is; a click shows the Frame times panel, as the owner chose on
    -- 2026-12-29 (DESIGN 12.6)
    ui.row({ width = 0, grow = 1 }, { note ~= "" and ui.button(note, { id = "stats", color = running.halted and "error" or nil, tooltip = noteTooltip,
      onClick = function()
        shared.show("onlr.frameTimes")
      end }) }),
  }, 4)
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1)
function Game:testState()
  -- not read back; a test finds the dropdown of screens, Turn and Touch here
  return { note = gameNote(nodeview.running()), stats = ui.rect(self.panel, "stats"), playSize = ui.rect(self.panel, "playSize"), playTurned = ui.rect(self.panel, "playTurned"),
    playTouch = ui.rect(self.panel, "playTouch"), playWindow = ui.rect(self.panel, "playWindow") }
end

---Overlays: an icon for each of what the node view that had the focus last shows (similar to Blender's overlays), lit while it shows; a click
---shows it or leaves it out, in that view alone (DESIGN 13.3).
---@class onlr.editor.Overlays
---@field panel ecs.Panel
local Overlays = {}
Overlays.__index = Overlays

function Overlays.create(panel)
  return setmetatable({ panel = panel }, Overlays)
end

function Overlays:view()
  local buttons = {}
  for i, overlay in ipairs(nodeview.overlays() or {}) do
    buttons[i] = ui.button({ ui.icon(overlay.icon, { color = overlay.on and "accent" or "textDim" }) }, {
      id = "overlay:" .. overlay.id, tooltip = overlay.label .. (overlay.on and ": shown" or ": hidden"), onClick = function()
        nodeview.setOverlay(overlay.id, not overlay.on)
      end })
  end
  if #buttons == 0 then
    buttons[1] = ui.text("No node view is open.", { style = STYLES.note })
  end
  return bar(buttons, 4)
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1)
function Overlays:testState()
  -- not read back; a test reads what the bar shows and finds its buttons here
  local state = {}
  for _, overlay in ipairs(nodeview.overlays() or {}) do
    state[overlay.id] = { on = overlay.on, rect = ui.rect(self.panel, "overlay:" .. overlay.id) }
  end
  return state
end

---Action: Undo, Redo and Save, with the history's count.
---@class onlr.editor.Action
---@field panel ecs.Panel
local Action = {}
Action.__index = Action

function Action.create(panel)
  return setmetatable({ panel = panel }, Action)
end

local function actionCount(history)
  return ("%d of %d steps%s"):format(history.position, history.count, project.isDirty() and ", not saved" or "")
end

function Action:view()
  local history = project.historyState()
  local count = actionCount(history)
  local function action(id, label, tooltip, keys, can, run)
    local off, said = dimmed(tooltip, can)
    return ui.button(label, { id = id, disabled = off, tooltip = said, keys = keys, onClick = run })
  end
  return bar({
    action("undo", "Undo", "Undo", "{history.undo}", history.position > 0 or "nothing to undo", project.undo),
    action("redo", "Redo", "Redo", "{history.redo}", history.position < history.count or "nothing to redo", project.redo),
    action("save", "Save", "Save all", "{onlr.save}", project.folder() ~= "" or "no project is open", project.save),
    -- the count takes the room left on the bar's first line, and a narrow bar cuts it with an ellipsis; its tooltip shows it whole
    -- (DESIGN 13.1)
    ui.text(count, { id = "count", style = STYLES.note, width = 0, grow = 1, tooltip = count }),
  })
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1)
function Action:testState()
  -- not read back; a test reads the history's place and finds the buttons here
  local history = project.historyState()
  return {
    position = history.position,
    count = history.count,
    text = actionCount(history),
    undo = ui.rect(self.panel, "undo"),
    redo = ui.rect(self.panel, "redo"),
    countRect = ui.rect(self.panel, "count"),
  }
end

-- Each bar redraws at the events that change what it shows (DESIGN 13.1); the history says history.changed after each push, undo,
-- redo and drop.
ecs.panel.registerType(ui.panelType({
  name = "transform",
  title = "Transform",
  category = "Toolbars",
  open = "onlr.showTransform",
  redrawOn = { "onlr.opened", "onlr.closed", "onlr.tool", "onlr.settings" },
  create = Transform.create, view = Transform.view, testState = Transform.testState,
}))
ecs.panel.registerType(ui.panelType({
  name = "game",
  title = "Game bar",
  category = "Toolbars",
  open = "onlr.showGame",
  redrawOn = { "onlr.opened", "onlr.closed", "onlr.state", "onlr.runningStats", "onlr.settings", "onlr.changed" },
  create = Game.create, view = Game.view, testState = Game.testState,
}))
ecs.panel.registerType(ui.panelType({
  name = "overlays",
  title = "Overlays",
  category = "Toolbars",
  open = "onlr.showOverlays",
  redrawOn = { "onlr.opened", "onlr.closed", "onlr.overlays" },
  create = Overlays.create, view = Overlays.view, testState = Overlays.testState,
}))
ecs.panel.registerType(ui.panelType({
  name = "action",
  title = "Action",
  category = "Toolbars",
  open = "onlr.showAction",
  redrawOn = { "onlr.opened", "onlr.closed", "onlr.changed", "onlr.saved", "history.changed" },
  create = Action.create, view = Action.view, testState = Action.testState,
}))
