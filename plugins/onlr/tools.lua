-- The tools' panels (DESIGN 13.1 and 13.3), each a bar of ui: Transform, the tool that every node view follows, its pivot and snapping;
-- Game, the functions of the game and how it plays; and Action, undo, redo and Save, with the count of the project's history, which
-- OpenECS-std's history keeps (DESIGN 13.6).

local ecs = require("ecs")
local ui = require("ui")
local project = require("project")
local nodeview = require("nodeview")
local runners = require("runners")

local STYLES = ui.styles()
local TOOLS = { "move", "turn", "scale", "shape" }
-- The pivots, as the project keeps them (DESIGN 13.3).
local PIVOTS = { "own", "bounds", "selection" }
local PIVOT_INDEX = { own = 1, bounds = 2, selection = 3 }
-- A bar is one row that wraps, so a narrow panel takes the rest to the next line and every control stays visible. The tools and the
-- game's functions are icons, so Transform and Game each fit one line in OpenECS's default window (DESIGN 13.1).
local BAR = { style = STYLES.bar, gap = 8, align = "center", wrap = true, grow = 1 }

-- Each tool's step beside Snap: the setting of the project that holds it (DESIGN 13.3).
local GRID_STEP = { setting = "grid", default = 32, min = 1,
  tooltip = "The grid's size in pixels, which Move and Shape snap to; the Project panel has its X and Y multipliers" }
local STEPS = {
  move = GRID_STEP,
  shape = GRID_STEP,
  turn = { setting = "turnStep", default = 15, min = 1, increment = 1, tooltip = "The angle in degrees that Turn snaps to" },
  scale = { setting = "scaleStep", default = 0.1, min = 0.01, increment = 0.01, tooltip = "The step that Scale snaps a scale to, such as 0.1" },
}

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
  return ui.row(BAR, {
    -- each tool is its icon, and its tooltip names it, what it does and its key (DESIGN 13.1)
    ui.selector(selected, { { ui.icon("move") }, { ui.icon("turn") }, { ui.icon("scale") }, { ui.icon("shape") } }, {
      id = "tool", keys = { "W", "E", "R", "T" },
      tooltips = {
        "Move: a drag moves the chosen nodes",
        "Turn: a drag turns the chosen nodes around the pivot",
        "Scale: a drag scales the chosen nodes from the pivot",
        "Shape: a drag on a corner or an edge sizes a node, its shape or its bounds, and a drag on a point moves it",
      },
      onSelect = function(choice)
        project.setTool(TOOLS[choice])
      end,
    }),
    ui.dropdown(PIVOT_INDEX[project.setting("pivot")] or 1, { "Own place", "Own middle", "Selection" }, {
      id = "pivot", width = 120, tooltip = "What the chosen nodes turn and scale around, where the gizmo is: each node's own place, the middle of each node's bounds, or the middle of all of them",
      onSelect = function(choice)
        project.setSetting("pivot", PIVOTS[choice])
      end,
    }),
    ui.toggle(project.setting("snap") == true, { id = "snap", label = "Snap",
      tooltip = "Whether a drag keeps to the chosen tool's step: the grid, an angle or a scale's step; Ctrl held in a drag flips it",
      onChange = function(on)
        project.setSetting("snap", on)
      end }),
    -- the chosen tool's step, which Snap keeps to (DESIGN 13.3)
    ui.number(project.setting(step.setting) or step.default, { id = "step", width = 56, min = step.min, step = step.increment, tooltip = step.tooltip,
      onSubmit = function(value)
        project.setSetting(step.setting, value)
      end }),
  })
end

function Transform:saveState()
  -- not read back; a test checks that the step's field, the bar's last control, fits its line
  return { step = ui.rect(self.panel, "step") }
end

-- The game's count: frames a second, and the time of update and draw, which a game with its own love.run does not send.
local function stats(s)
  local text = ("%d frames a second"):format(s.fps or 0)
  if s.update and s.draw then
    text = text .. ("   update %.2f ms   draw %.2f ms"):format(s.update, s.draw)
  end
  return text
end

local sizes = {}
for i, size in ipairs(runners.SIZES) do
  sizes[i] = size.label
end

-- the place of the project's Play size in runners.SIZES; a size that the list lacks shows as the manifest's
local function sizeIndex()
  local chosen = project.setting("playSize")
  for i, size in ipairs(runners.SIZES) do
    if size.size == chosen then
      return i
    end
  end
  return 1
end

---Game: Play, Play This Node, Pause, Step and Stop, the window to play in, and while a game plays its state and its frames a second.
---@class onlr.editor.Game
---@field panel ecs.Panel
local Game = {}
Game.__index = Game

function Game.create(panel)
  return setmetatable({ panel = panel }, Game)
end

function Game:view()
  local running = nodeview.running()
  local note = running.playing and (running.halted and "Stopped at an error: its nodes show as it left them" or running.paused and "Paused" or "Playing") or ""
  return ui.row(BAR, {
    ui.button({ ui.icon("play") }, { id = "play", tooltip = "Play the game from its start node", keys = "F5", onClick = nodeview.play }),
    ui.button({ ui.icon("playNode") }, { id = "playFile", tooltip = "Play this node: the node file of the focused node view as the start node", keys = "F6", onClick = nodeview.playFile }),
    ui.button({ ui.icon(running.paused and "play" or "pause") }, { id = "pause", tooltip = running.paused and "Resume the game" or "Pause the game", keys = "F7", onClick = nodeview.pause }),
    ui.button({ ui.icon("step") }, { id = "step", tooltip = "Run one frame of the paused game", keys = "F8", onClick = nodeview.step }),
    ui.button({ ui.icon("stop") }, { id = "stop", tooltip = "Stop the game", keys = "Shift+F5", onClick = nodeview.stop }),
    ui.dropdown(sizeIndex(), sizes, { id = "playSize", width = 136, tooltip = "Window: the size of the game's window when it plays, such as a phone's, for the run only: the manifest keeps its own", onSelect = function(choice)
      project.setSetting("playSize", runners.SIZES[choice].size)
    end }),
    ui.text(note, { style = STYLES.note, color = running.halted and "error" or nil }),
    running.playing and running.stats and ui.text(stats(running.stats), {
      id = "stats", style = STYLES.note, tooltip = "The game's frames a second, and the time that a frame spends in update and in draw",
    }) or false,
  })
end

function Game:saveState()
  -- not read back; a test finds the Window's dropdown here
  return { playSize = ui.rect(self.panel, "playSize") }
end

---Action: Undo, Redo and Save, with the history's count.
---@class onlr.editor.Action
---@field panel ecs.Panel
local Action = {}
Action.__index = Action

function Action.create(panel)
  return setmetatable({ panel = panel }, Action)
end

function Action:view()
  local history = project.historyState()
  local count = ("%d of %d changes%s"):format(history.position, history.count, project.isDirty() and ", not saved" or "")
  return ui.row(BAR, {
    ui.button("Undo", { id = "undo", tooltip = "Take back the last change or choice", keys = "Ctrl+Z", onClick = project.undo }),
    ui.button("Redo", { id = "redo", tooltip = "Do again what Undo took back", keys = "Ctrl+Y", onClick = project.redo }),
    ui.button("Save", { id = "save", tooltip = "Save every changed file", keys = "Ctrl+S", onClick = project.save }),
    -- the count takes the room left on the bar's first line, and a narrow bar cuts it with an ellipsis; its tooltip shows it whole
    -- (DESIGN 13.1)
    ui.text(count, { id = "count", style = STYLES.note, width = 0, grow = 1, tooltip = count }),
  })
end

function Action:saveState()
  -- not read back; a test reads the history's place and finds the buttons here
  local history = project.historyState()
  return {
    position = history.position,
    count = history.count,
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
  redrawOn = { "onlr.opened", "onlr.closed", "onlr.tool", "onlr.settings" },
  create = Transform.create, view = Transform.view, saveState = Transform.saveState,
}))
ecs.panel.registerType(ui.panelType({
  name = "game",
  title = "Game",
  redrawOn = { "onlr.opened", "onlr.closed", "onlr.state", "onlr.runningStats", "onlr.settings" },
  create = Game.create, view = Game.view, saveState = Game.saveState,
}))
ecs.panel.registerType(ui.panelType({
  name = "action",
  title = "Action",
  redrawOn = { "onlr.opened", "onlr.closed", "onlr.changed", "onlr.saved", "history.changed" },
  create = Action.create, view = Action.view, saveState = Action.saveState,
}))
