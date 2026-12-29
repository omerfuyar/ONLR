-- The Frame times panel (DESIGN 12.6): a bar for each of the game's last frames, as high as its update and its draw took, which is read
-- by pointing at it, also while the game is paused and once it stopped. "60 fps" in the Game bar opens it. Its switch shows the same graph
-- over the game's own window, which runner/overlay.lua draws there.

local ecs = require("ecs")
local ui = require("ui")
local project = require("project")
local console = require("console")
local runners = require("runners")
local fields = require("fields")
local shared = require("shared")

local STYLES = ui.styles()

-- The colours of update and draw, which runner/overlay.lua draws in too.
local UPDATE, DRAW = "#27AAE1", "#EE6BAD"
-- The milliseconds that a frame has at 60 frames a second, which the line marks; and what the graph's top is at least and at most, so the
-- line always shows, and one very long frame, as when a level loads, leaves the others high enough to see.
local BUDGET, LEAST, MOST = 1000 / 60, 20, 50

---@class onlr.editor.FrameTimesPanel
---@field panel ecs.Panel
---@field bar integer? the bar that the pointer is over, from 1
---@field held number[][]? the frames as they were when the pointer came over a bar: the graph stands still while it is read
---@field heldOf onlr.editor.FrameTimes? the game that the held frames are of
---@field note string? what the panel says in place of the graph
local FrameTimes = {}
FrameTimes.__index = FrameTimes

function FrameTimes.create(panel)
  return setmetatable({ panel = panel }, FrameTimes)
end

-- The frame whose bar the pointer is over; the newest frame is the last bar, and the bars before the first frame are empty.
function FrameTimes:pointed(frames)
  return self.bar and frames[self.bar - (runners.FRAMES - #frames)]
end

-- The graph of the frames.
function FrameTimes:graph(frames)
  local values, empty, highest = {}, runners.FRAMES - #frames, 0
  for i = 1, empty do
    values[i] = 0
  end
  for i, frame in ipairs(frames) do
    values[empty + i] = frame
    highest = math.max(highest, frame[1] + frame[2])
  end
  return ui.graph(values, {
    id = "frames",
    grow = 1,
    colors = { UPDATE, DRAW },
    max = math.min(math.max(highest, LEAST), MOST),
    lines = { { value = BUDGET, label = ("%.1f ms"):format(BUDGET) } },
    onHover = function(bar)
      self.bar = bar
      self.held = bar and (self.held or { unpack(frames) }) or nil
      self.heldOf = runners.frameTimes
    end,
  }), highest
end

local function megabytes(bytes)
  return ("%.1f MB"):format((bytes or 0) / 1000000)
end

-- What the panel says while it has no frame to show.
local function nothing()
  local running = runners.running
  if not running.playing then
    return "Play the game to see how long each of its frames takes."
  elseif running.stats and running.stats.fps > 0 and not running.stats.update then
    return "This game runs a love.run of its own, so its frames cannot be timed."
  end
  return "The game's first frames show here in a moment."
end

function FrameTimes:view()
  local times = runners.frameTimes
  if self.heldOf ~= times then
    -- another game plays since, so the frames that were being read are gone
    self.bar, self.held = nil, nil
  end
  local frames = self.held or times.list
  local bar = ui.row({ style = STYLES.bar, gap = 8, align = "center", wrap = true }, {
    ui.toggle(ecs.setting.get("onlr.frameTimesInGame") == true, {
      id = "inGame",
      label = "Show in the game",
      tooltip = "Show the same graph over the game's own window, at its top right. A game that you export never shows it.",
      onChange = function(on)
        local ok, message = ecs.setting.set("onlr.frameTimesInGame", on)
        if not ok then
          console.add(message or "The setting onlr.frameTimesInGame cannot be saved.", "warn", nil, "onlr")
        end
      end,
    }),
  })
  local children
  self.note = nil
  if #frames > 0 then
    local graph, slowest = self:graph(frames)
    local frame = self:pointed(frames)
    local update, draw = 0, 0
    for _, each in ipairs(frames) do
      update, draw = update + each[1] / #frames, draw + each[2] / #frames
    end
    if frame then
      update, draw = frame[1], frame[2]
    end
    children = {
      graph,
      ui.text({
        { text = "■", color = UPDATE }, (" Update %.2f ms   "):format(update),
        { text = "■", color = DRAW }, (" Draw %.2f ms   "):format(draw),
        { text = frame and "this frame" or "on average", color = "textDim" },
      }, { id = "times", wrap = true, tooltip = "Update is what the game does in a frame outside its draw. Point at a bar to read one frame." }),
      -- spans keep the blanks between them, which a text alone that wraps does not
      ui.text({ ("Slowest %.1f ms   "):format(slowest), ("Memory %s   "):format(megabytes(times.memory)), "Images " .. megabytes(times.images) }, {
        id = "more", style = STYLES.note, wrap = true,
        tooltip = "The slowest of these frames, what the game's Lua holds, and what its images, canvases and fonts hold on the graphics card.",
      }),
    }
  elseif project.folder() == "" then
    children = { fields.noProject() }
  else
    self.note = nothing()
    children = { fields.empty(self.note) }
  end
  return ui.column({ grow = 1 }, { bar, ui.column({ style = STYLES.view, grow = 1 }, children) })
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1)
function FrameTimes:testState()
  local frames = self.held or runners.frameTimes.list
  return { count = #frames, frame = self:pointed(frames), held = self.held ~= nil, note = self.note, rects = fields.rects(self.panel, { "frames", "inGame", "times", "more" }) }
end

ecs.panel.registerType(ui.panelType({
  name = "frameTimes",
  title = "Frame times",
  category = "Node",
  open = "onlr.showFrameTimes",
  redrawOn = { "onlr.opened", "onlr.closed", "onlr.state", "onlr.runningFrames", "onlr.runningStats" },
  create = FrameTimes.create, view = FrameTimes.view, testState = FrameTimes.testState,
}))

return {
  functions = {
    showFrameTimes = { sig = "void()", doc = "Show the Frame times panel, how long each of the game's last frames took", fn = function()
      shared.show("onlr.frameTimes")
    end },
  },
}
