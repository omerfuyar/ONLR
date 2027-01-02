-- The editor's test of this sample (DESIGN 16): the Animation workspace (13.14), where the roller's animations are changed on the sheet and in
-- the strip of their frames, and the node file holds what the inspector would write.

local function check(condition, message)
  if not condition then
    error(message, 2)
  end
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    -- the roller's animations as the editor holds them, each as "name loop: columns/rows/duration mark, ..."
    local function animations()
      local file = assert(load(test.call("onlr.text", "nodes/start.lua"), "start", "t", {}))()
      local held = file.children[1].components.onlr.animation
      local list = {}
      for i, animation in ipairs(held.animations) do
        local runs = {}
        for j, run in ipairs(animation.frames) do
          runs[j] = ("%s/%s/%g"):format(run.columns, run.rows, run.duration)
        end
        for _, mark in ipairs(animation.marks or {}) do
          runs[#runs + 1] = mark.frame .. " " .. mark.name
        end
        list[i] = animation.name .. (animation.loop and " loop: " or ": ") .. table.concat(runs, ", ")
      end
      return list, held
    end
    local function first()
      return (animations())[1]
    end

    test.waitUntil(function()
      return test.call("onlr.previewReady")
    end, 60, "the preview is ready")
    test.call("onlr.openFile", "nodes/start.lua")
    test.waitUntil(function()
      return test.call("onlr.typeInfo", "onlr.animation") ~= nil
    end, 30, "the preview tells the type")
    test.call("onlr.choose", "nodes/start.lua", { "r0ller" }, false, false)
    test.call("ecs.workspace.switch6")
    test.wait(0.3)
    local ids = {}
    for _, panel in ipairs(test.panels()) do
      if panel.workspace == 6 then
        ids[panel.type] = panel.id
      end
    end
    local function sheet()
      return test.panel(ids["onlr.sheet"]).test
    end
    local function frames()
      return test.panel(ids["onlr.frames"]).test
    end
    -- the middle of a frame of the sheet, or of the strip, or of an element of Frames, in the window
    local function onSheet(cell)
      local r, at = test.rect(ids["onlr.sheet"]), sheet().cells[cell]
      check(at, "the sheet shows " .. cell)
      return r.x + at.x, r.y + at.y
    end
    local function onStrip(i, across)
      local r, place = test.rect(ids["onlr.frames"]), frames().frames[i]
      check(place, "the strip shows frame " .. i)
      return r.x + place.x + place.width * (across or 0.5), r.y + place.y
    end
    local function on(id)
      local r, at = test.rect(ids["onlr.frames"]), frames().rects[id]
      check(at, "Frames shows " .. id)
      return r.x + at.x + at.width / 2, r.y + at.y + at.height / 2
    end
    local function typed(id, text)
      test.click(on(id))
      test.key("Ctrl+A")
      test.text(text)
      test.key("Return")
      test.wait()
    end
    -- presses at the same place soon after each other count as a double click
    local function apart()
      test.wait(0.7)
    end
    test.waitUntil(function()
      return frames().frames[4] ~= nil and sheet().cells["4,2"] ~= nil
    end, 10, "the workspace shows the roller's sheet and frames")

    -- the picture plays by itself, and Space holds it
    local shown = frames().shown
    test.waitUntil(function()
      return frames().shown ~= shown
    end, 5, "the picture plays")
    test.click(on("play"))
    test.match(frames().playing, false, "the button pauses it")

    -- the sheet: a click adds a frame at the end, and a drag adds those that it goes over, after the frames added last, as runs again
    local before = first()
    test.match(before, "roll loop: 1-4/1/0.1", "the roller rolls over the first row")
    test.click(onSheet("1,2"))
    test.match({ first(), frames().chosen }, { "roll loop: 1-4/1/0.1, 1/2/0.1", { 5 } }, "a click on the sheet adds a frame, which is chosen")
    local x1, y1 = onSheet("2,2")
    local x2, y2 = onSheet("3,2")
    test.drag(x1, y1, x2, y2)
    test.match({ first(), frames().chosen }, { "roll loop: 1-4/1/0.1, 1-3/2/0.1", { 6, 7 } }, "a drag adds the frames that it goes over, as one run")
    test.key("Ctrl+Z")
    test.match(first(), "roll loop: 1-4/1/0.1, 1/2/0.1", "each is one step of Undo")
    test.key("Ctrl+Z")
    test.match(first(), before, "and so was the click")

    -- the strip: a frame's time, typed and by its edge; its width follows
    test.click(onStrip(2))
    test.match(frames().chosen, { 2 }, "a click chooses a frame")
    typed("time", "0.3")
    test.match(first(), "roll loop: 1/1/0.1, 2/1/0.3, 3-4/1/0.1", "a typed time is the frame's alone")
    local places = frames().frames
    check(math.abs(places[2].width / places[1].width - 3) < 0.05, "a frame is as wide as its time")
    local x, y = onStrip(2, 1)
    test.drag(x, y, x - places[2].width / 3, y)
    test.match(first(), "roll loop: 1/1/0.1, 2/1/0.2, 3-4/1/0.1", "a drag of a frame's edge changes its time")
    -- Shift chooses a range, whose frames change alike
    apart()
    test.click(onStrip(1))
    local ex, ey = onStrip(4)
    test.click(ex, ey, 1, "Shift")
    test.match(frames().chosen, { 1, 2, 3, 4 }, "Shift and a click choose a range")
    typed("time", "0.1")
    test.match(first(), before, "the chosen frames take one time, and are one run again")

    -- the wheel zooms the sheet around the pointer, also far in, and F shows all of it
    do
      local r, whole = test.rect(ids["onlr.sheet"]), sheet()
      local cell = whole.cells["2,1"]
      test.wheel(r.x + cell.x, r.y + cell.y, 2)
      local now = sheet()
      check(now.zoom > whole.zoom and math.abs(now.cells["2,1"].x - cell.x) <= 1, ("the wheel zooms the sheet: %g to %g"):format(whole.zoom, now.zoom))
      -- a press of the middle button gives it the keys, and adds no frame
      test.click(r.x + cell.x, r.y + cell.y, 2)
      test.key("f")
      test.match(sheet().cells, whole.cells, "F shows the whole sheet")
    end

    -- marks: typed in the field, and by the menu of a right click, which offers the marks that are there
    apart()
    test.click(onStrip(3))
    typed("mark", "hit")
    test.match(first(), "roll loop: 1-4/1/0.1, 3 hit", "a mark is its frame's")
    -- its flag under the ruler drags it to another frame, and Escape leaves it
    local function flag(i)
      local r, at = test.rect(ids["onlr.frames"]), frames().frames[i].flag
      return r.x + at.x + at.width / 2, r.y + at.y + at.height / 2
    end
    local fx, fy = flag(3)
    local wide = frames().frames[1].width
    test.drag(fx, fy, fx - 1.8 * wide, fy)
    test.match({ first(), frames().chosen }, { "roll loop: 1-4/1/0.1, 1 hit", { 1 } }, "a mark's flag dragged to the first frame")
    test.key("Ctrl+Z")
    fx, fy = flag(3)
    test.press(fx, fy)
    test.move(fx - wide, fy)
    test.move(fx - 2 * wide, fy)
    test.key("Escape")
    test.release(fx - 2 * wide, fy)
    test.match(first(), "roll loop: 1-4/1/0.1, 3 hit", "Escape leaves the mark")
    -- the ruler shows the frame at a time, and the wheel moves along with Ctrl zoomed in
    local second = frames().frames[2]
    local sr = test.rect(ids["onlr.frames"])
    test.click(sr.x + second.x + second.width / 2, sr.y + second.ruler)
    test.match(frames().shown, 2, "a press on the ruler shows the frame there")
    test.wheel(sr.x + second.x, sr.y + second.y, 3, "Ctrl")
    check(frames().frames[1].width > 1.6 * wide, "Ctrl and the wheel zoom the frames")
    test.key("f")
    check(math.abs(frames().frames[1].width - wide) < 0.1, "F shows all of them")
    test.click(onStrip(3))
    local mx, my = onStrip(1)
    test.click(mx, my, 3)
    test.choose("hit")
    test.wait()
    test.match(first(), "roll loop: 1-4/1/0.1, 1 hit, 3 hit", "a right click marks a frame with a name that is there")

    -- order: a dragged frame goes where it is dropped, with its mark
    local dx, dy = onStrip(1)
    local tx = onStrip(4, 0.9)
    test.drag(dx, dy, tx, dy)
    test.match({ first(), frames().chosen }, { "roll loop: 2-4/1/0.1, 1/1/0.1, 2 hit, 4 hit", { 4 } }, "a drag moves a frame, and its mark with it")
    test.press(dx, dy)
    test.move(tx, dy)
    test.key("Escape")
    test.release(tx, dy)
    test.match(first(), "roll loop: 2-4/1/0.1, 1/1/0.1, 2 hit, 4 hit", "Escape ends a drag, which changes nothing")
    test.key("Ctrl+A")
    test.key("Ctrl+D")
    test.key("Ctrl+Z")
    apart()
    test.click(onStrip(4))
    test.key("Delete")
    test.match(first(), "roll loop: 2-4/1/0.1, 2 hit", "Delete takes the chosen frame away")
    test.key("Ctrl+A")
    test.key("Ctrl+C")
    test.key("Ctrl+V")
    test.match(first(), "roll loop: 2-4/1/0.1, 2-4/1/0.1, 2 hit, 5 hit", "Copy and Paste repeat the frames")
    for _ = 1, 5 do
      test.key("Ctrl+Z")
    end
    test.match(first(), before, "Undo takes all of it back")

    -- the keys step through the frames
    apart()
    test.click(onStrip(4))
    test.key("Right")
    test.match({ frames().chosen, frames().shown }, { { 1 }, 1 }, "Right goes on to the first after the last, and the picture shows it")
    test.key("Space")
    test.match(frames().playing, true, "Space plays")

    -- a new animation: its name is typed at once, and its frames come from the sheet
    test.click(on("new"))
    test.wait()
    test.match(frames().renaming, 3, "a new animation asks for its name")
    test.text("spin")
    test.key("Return")
    test.wait()
    test.match({ frames().animation, (animations())[3] }, { 3, "spin loop: " }, "and is chosen")
    apart()
    test.click(onSheet("4,2"))
    apart()
    test.click(onSheet("3,2"))
    test.match((animations())[3], "spin loop: 4-3/2/0.1", "its frames may go backwards")
    test.click(on("loop"))
    test.match((animations())[3], "spin: 4-3/2/0.1", "Loop is a tick over the strip")
    -- it plays first, by its name, which follows a new name
    local lx, ly = on("animation3")
    test.click(lx, ly, 3)
    test.choose("Play first")
    local _, held = animations()
    test.match(held.first, "spin", "Play first names it")
    test.key("F2")
    test.wait()
    test.key("Ctrl+A")
    test.text("roll")
    test.key("Return")
    test.wait()
    test.match(frames().renaming, 3, "a name that another has keeps typing")
    test.key("Ctrl+A")
    test.text("turn")
    test.key("Return")
    test.wait()
    _, held = animations()
    test.match({ held.first, held.animations[3].name }, { "turn", "turn" }, "a new name also holds where it plays first")
    test.key("Delete")
    test.wait()
    _, held = animations()
    check(held.first == nil and #held.animations == 2, "Delete on the list takes the animation away, and the first plays first again")

    -- the preview cut and played all of it without an error
    test.wait(0.5)
    test.match(test.errors(), {}, "no plugin failed")
    for _, entry in ipairs(test.call("console.entries")) do
      check(entry.level ~= "error" and not entry.text:find("onlr.animation", 1, true), "the console says something is wrong: " .. entry.text)
    end
  end,
}
