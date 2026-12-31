-- The editor's test of the game's frame times (DESIGN 12.6, 16): the Frame times panel, which the Game bar's "60 fps" opens, a bar for
-- each frame, read by pointing at it; what a pause, a step, a stop and the next Play do to them; and the same graph over the game's window.
-- Runs beside editortest.lua on a copy of the sample of its own.
local help = dofile("editorhelp.lua")
local check, panelOf, waitUntil = help.check, help.panelOf, help.waitUntil

-- a component that takes its time in some frames: 60 ms in update in each fortieth, and 45 ms in draw in another; it says how many frames the
-- game ran, and now and then what colour the game's window has where the graph over it has its edge, on a white background
help.write("components/slow.lua", [[
local Slow = {}

function Slow:load()
  self.frames = 0
  love.graphics.setBackgroundColor(1, 1, 1)
end

local function write(path, text)
  local file = io.open(path, "wb")
  if file then
    file:write(text)
    file:close()
  end
end

function Slow:update()
  self.frames = self.frames + 1
  write("ran.txt", tostring(self.frames))
  love.timer.sleep(self.frames % 40 == 0 and 0.06 or 0.004)
end

function Slow:draw()
  if self.frames % 40 == 20 then
    love.timer.sleep(0.045)
  end
  if self.frames % 10 == 5 then
    love.graphics.captureScreenshot(function(picture)
      local r, g, b = picture:getPixel(picture:getWidth() - 11, 30)
      write("window.txt", ("%.2f %.2f %.2f %d"):format(r, g, b, self.frames))
    end)
  end
end

return Slow
]])
help.write("nodes/start.lua", (help.read("nodes/start.lua"):gsub("    marker = {},\n", "    slow = {},\n", 1)))

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    local game = panelOf(test, "onlr.game")
    check(waitUntil(test, function() return test.call("onlr.previewReady") end, 60), "the preview runs")
    os.remove("ran.txt")
    os.remove("window.txt")

    -- before a game played there is nothing to show, and the Game bar has no number to click
    test.match(test.panel(game).test.stats, nil, "no number before Play")
    test.key("F5")
    check(waitUntil(test, function() return test.panel(game).test.note:find("^%d+ fps$") end, 20), "the Game bar says the frames a second")
    local bar, stats = test.rect(game), test.panel(game).test.stats
    test.click(bar.x + stats.x + stats.width / 2, bar.y + stats.y + stats.height / 2)
    test.wait(0.2)
    local id = panelOf(test, "onlr.frameTimes")
    local function panel()
      return test.panel(id).test
    end
    -- the panel has the frames from before it opened too, and keeps the last 240
    check(waitUntil(test, function() return panel().count == 240 end, 30), "a click on it shows the frames: " .. tostring(panel().count))
    test.match(panel().frame, nil, "no frame is pointed at")

    -- Pause: the frames stand still, as a paused game runs none
    test.key("F7")
    test.wait(0.4)
    local place, graph = test.rect(id), panel().rects.frames
    local ran = help.read("ran.txt")
    -- the frame of a bar, by pointing at it
    local function frameAt(number)
      test.move(place.x + graph.x + graph.width * (number - 0.5) / 240, place.y + graph.y + graph.height / 2)
      return panel().frame
    end
    local first, last = frameAt(1), frameAt(240)
    check(first and last and first[1] > 2 and last[1] > 2, "a bar's frame has its update and its draw")
    -- among 240 frames there are six that are slow in update, and six in draw, and each says which it was
    local slowUpdate, slowDraw = 0, 0
    for number = 1, 240 do
      local frame = frameAt(number)
      slowUpdate = slowUpdate + (frame[1] >= 50 and 1 or 0)
      slowDraw = slowDraw + (frame[2] >= 35 and 1 or 0)
    end
    check(slowUpdate >= 5 and slowDraw >= 5, ("the slow frames show, %d in update and %d in draw"):format(slowUpdate, slowDraw))
    test.wait(0.5)
    test.match({ help.read("ran.txt"), frameAt(240) }, { ran, last }, "nothing runs while the game is paused")
    test.move(place.x + graph.x + 20, place.y - 40)
    test.match({ panel().frame == nil, panel().held }, { true, false }, "no frame once the pointer is elsewhere")

    -- Step runs one frame, which is one more bar
    test.key("F8")
    check(waitUntil(test, function() return help.read("ran.txt") == tostring(ran + 1) end, 5), "Step ran a frame")
    test.wait(0.4)
    test.match(frameAt(239), last, "which moved the bars by one")

    -- while the game runs, the graph stands still for the one who reads it, and goes on after
    test.move(place.x + graph.x + 20, place.y - 40)
    test.key("F7")
    test.wait(0.3)
    local read = frameAt(120)
    test.wait(0.5)
    test.match({ panel().frame, panel().held }, { read, true }, "the frame stays under the pointer")
    test.move(place.x + graph.x + 20, place.y - 40)
    test.match(panel().held, false, "and goes on once the pointer left")

    -- the switch shows the graph in the game's window too, at once, and the setting keeps it
    local function window(shown, what)
      local at = tonumber(help.read("ran.txt")) or 0
      local seen = ""
      check(waitUntil(test, function()
        seen = help.read("window.txt")
        local r, frame = seen:match("^(%S+) %S+ %S+ (%d+)$")
        return r and tonumber(frame) > at + 2 and (tonumber(r) < 0.5) == shown
      end, 20), what .. ": " .. seen)
    end
    window(false, "nothing over the game's window at first")
    local switch = panel().rects.inGame
    test.click(place.x + switch.x + 8, place.y + switch.y + switch.height / 2)
    test.match(test.setting("onlr.frameTimesInGame"), true, "Show in the game turns the setting on")
    window(true, "the graph is over the game's window")
    test.setSetting("onlr.frameTimesInGame", false)
    window(false, "the setting takes it away")
    test.setSetting("onlr.frameTimesInGame", true)

    -- after Stop, the last game's frames stay to be read, and the next Play starts anew, with the graph in its window
    test.key("Shift+F5")
    check(waitUntil(test, function() return test.panel(game).test.note == "" end, 10), "the game stopped")
    check(panel().count == 240 and frameAt(200) ~= nil, "its frames can still be read")
    -- with the pointer still over one of them, which holds the graph
    test.key("F5")
    -- a quick start may have sent its first frames already
    local count, note = panel().count, panel().note
    check(count < 60 and not panel().held, "a new game does not keep the last one's frames: " .. count)
    check(count > 0 or note:find("in a moment"), "and the panel says when it has none yet: " .. tostring(note))
    check(waitUntil(test, function() return panel().count > 20 end, 20), "then its own")
    window(true, "the next game shows the graph too")

    -- a game with a love.run of its own is not timed, as the engine's loop does not run, and the panel says so
    test.key("Shift+F5")
    check(waitUntil(test, function() return test.panel(game).test.note == "" end, 10), "the second game stopped")
    help.write("main.lua", [[
local onlr = require("packages.onlr")
onlr.start()
function love.run()
  onlr.loop.load()
  love.timer.step()
  return function()
    love.event.pump()
    for name, a in love.event.poll() do
      if name == "quit" then
        return a or 0
      end
    end
    onlr.loop.update(love.timer.step())
    love.graphics.origin()
    love.graphics.clear(1, 1, 1)
    onlr.loop.draw()
    love.graphics.present()
    onlr.loop.endFrame()
    love.timer.sleep(0.001)
  end
end
]])
    test.key("F5")
    check(waitUntil(test, function() return (panel().note or ""):find("love.run", 1, true) end, 20), "a game with its own love.run: " .. tostring(panel().note))
    test.match(panel().count, 0, "has no frames")
    test.key("Shift+F5")
    check(waitUntil(test, function() return test.panel(game).test.note == "" end, 10), "the third game stopped")
    test.match(test.errors(), {}, "no plugin failed")
  end,
}
