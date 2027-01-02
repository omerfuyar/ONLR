-- The editor's test of this sample (DESIGN 16): the Sound workspace (13.17). Sounds lists the sounds by their kinds, Wave plays one and changes
-- the part of it that plays and the files that it picks from, and the Mixer's faders change the node file, or the running game until Keep.

local function check(condition, message)
  if not condition then
    error(message, 2)
  end
end

local function near(value, wanted, within, message)
  check(value and math.abs(value - wanted) <= within, ("%s: %s, not about %s"):format(message, tostring(value), tostring(wanted)))
end

local START = "nodes/start.lua"

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    local function node(id)
      local file = assert(load(test.call("onlr.text", START), "start", "t", {}))()
      for _, child in ipairs(file.children) do
        if child.id == id then
          return child.components.onlr.audio
        end
      end
    end
    test.waitUntil(function()
      return test.call("onlr.previewReady")
    end, 60, "the preview is ready")
    test.waitUntil(function()
      return test.call("onlr.typeInfo", "onlr.audio.source") ~= nil
    end, 30, "the preview tells the type")
    test.call("ecs.workspace.switch8")
    test.wait(0.3)
    local ids = {}
    for _, panel in ipairs(test.panels()) do
      if panel.workspace == 8 then
        ids[panel.type] = panel.id
      end
    end
    local function panel(name)
      return test.panel(ids["onlr." .. name]).test
    end
    -- the middle of an element of a panel, in the window
    local function on(name, id)
      local r, at = test.rect(ids["onlr." .. name]), panel(name).rects[id]
      check(at, ("%s shows %s"):format(name, id))
      return r.x + at.x + at.width / 2, r.y + at.y + at.height / 2
    end
    -- presses at the same place soon after each other count as a double click
    local function apart()
      test.wait(0.7)
    end
    local function drag(x, y, toX, toY, hold)
      test.move(x, y)
      test.press(x, y)
      test.move((x + toX) / 2, (y + toY) / 2)
      test.move(toX, toY)
      test.wait(0.1)
      if hold then
        hold()
      end
      test.release(toX, toY)
      test.wait(0.1)
    end

    -- the sounds stand under the mixer's kinds, then those without one
    local function groups()
      local out = {}
      for i, group in ipairs(panel("sounds").groups) do
        out[i] = group.id .. "=" .. table.concat(group.sounds, ",")
      end
      return out
    end
    test.match(groups(), {
      "kind:music=nodes/start.lua|s0ng00", "kind:effects=nodes/start.lua|b33p00", "kind:=nodes/start.lua|hum000",
    }, "the sounds by their kinds")

    -- a chosen sound shows its wave, and plays as loud as the mixer and its own volume say
    local function choose(id)
      test.call("onlr.choose", START, { id }, false, false)
      test.waitUntil(function()
        return panel("wave").seconds ~= nil and panel("wave").marks ~= nil
      end, 10, "the wave is read")
      test.wait(0.1)
    end
    choose("s0ng00")
    near(panel("wave").seconds, 1, 0.01, "the song's length")
    test.click(on("wave", "play"))
    test.waitUntil(function()
      local heard = panel("wave").heard
      return heard and heard[1] and heard[1].at > 0.05
    end, 10, "the song plays")
    local heard = panel("wave").heard[1]
    test.match({ heard.file, heard.kind }, { "sounds/song.wav", "music" }, "what plays")
    test.waitUntil(function()
      return panel("mixer").levels.music and panel("mixer").levels.music > 0.01
    end, 5, "the mixer shows how loud music is")
    local before = panel("wave").heard[1].volume

    -- a fader is heard while it is dragged, and written at its end, as one change
    local function fader(id, volume)
      -- the knob is 14 across, as the setting ui.checkSize says
      local r, at, half = test.rect(ids["onlr.mixer"]), panel("mixer").rects["fader:" .. id], 7
      local top, bottom = r.y + at.y + half, r.y + at.y + at.height - half
      return r.x + at.x + half, bottom - (bottom - top) * volume, top, bottom
    end
    local x, knob, top, bottom = fader("1", 0.5)
    drag(x, knob, x, bottom - (bottom - top) * 0.25, function()
      test.waitUntil(function()
        local now = panel("wave").heard[1]
        return now and now.volume < before * 0.6
      end, 5, "the drag is heard")
      test.match(node("m1x000").mixer.kinds[1].volume, 0.5, "and not written yet")
    end)
    test.match(node("m1x000").mixer.kinds, { { name = "music", volume = 0.25 }, { name = "effects", volume = 1 } }, "the fader's volume")
    test.click(on("wave", "play"))
    test.waitUntil(function()
      return panel("wave").heard == nil
    end, 5, "the song stops")
    test.call("onlr.undo")
    test.wait(0.2)
    test.match(node("m1x000").mixer.kinds[1].volume, 0.5, "undo gives it back")
    -- Escape leaves it as it was
    x, knob, top = fader("master", 0.5)
    test.press(x, knob)
    test.move(x, top)
    test.key("Escape")
    test.release(x, top)
    test.wait(0.1)
    test.match(node("m1x000").mixer.master, 0.5, "Escape leaves the fader")

    -- the marks' flags under the ruler, at the part's ends and where its loop goes back to, choose the part that plays
    local function mark(name)
      local r, flag = test.rect(ids["onlr.wave"]), panel("wave").rects["wave:" .. name]
      return r.x + flag.x + flag.width / 2, r.y + flag.y + flag.height / 2
    end
    local zoom = panel("wave").zoom
    local mx, my = mark("from")
    drag(mx, my, mx + 0.25 * zoom, my)
    mx, my = mark("to")
    drag(mx, my, mx - 0.25 * zoom, my)
    mx, my = mark("loopFrom")
    drag(mx, my, mx + 0.25 * zoom, my)
    local part = node("s0ng00").source.part
    near(part.from, 0.25, 0.003, "the start")
    near(part.to, 0.75, 0.003, "the end")
    near(part.loopFrom, 0.5, 0.003, "the loop")
    -- Escape leaves a mark as it was
    mx, my = mark("from")
    test.press(mx, my)
    test.move(mx + 20, my)
    test.move(mx + 0.1 * zoom, my)
    test.key("Escape")
    test.release(mx + 0.1 * zoom, my)
    test.wait(0.1)
    near(node("s0ng00").source.part.from, 0.25, 0.003, "the start after Escape")
    -- the wheel moves along the wave, with Ctrl it zooms, and F shows the whole file
    local r, whole = test.rect(ids["onlr.wave"]), panel("wave").room
    my = r.y + whole.y + whole.height * 0.3
    test.wheel(r.x + whole.x + whole.width / 2, my, 4, "Ctrl")
    local zoomed = panel("wave").room
    test.wheel(r.x + whole.x + whole.width / 2, my, -1)
    check(zoomed.zoom > 1.9 * whole.zoom and panel("wave").room.left > zoomed.left, "the wheel zooms with Ctrl, and moves along without it")
    test.key("f")
    test.match(panel("wave").room, whole, "F shows the whole file")
    -- a click in the wave plays from there, and never leaves the part
    test.click(r.x + panel("wave").marks.from + 0.1 * zoom, my)
    local lowest, highest = 1, 0
    local looked = 0
    test.waitUntil(function()
      local now = panel("wave").heard
      if now and now[1] then
        lowest, highest, looked = math.min(lowest, now[1].at), math.max(highest, now[1].at), looked + 1
      end
      return looked > 30
    end, 15, "the part plays")
    check(lowest >= 0.34 and highest <= 0.76, ("the part plays from the click on: %g to %g"):format(lowest, highest))
    test.click(on("wave", "play"))
    test.click(on("wave", "whole"))
    test.wait(0.2)
    check(node("s0ng00").source.part == nil, "the whole file again")

    -- more files, and the border between their chances
    choose("b33p00")
    test.click(on("wave", "add"))
    test.wait(0.2)
    test.choose("sounds")
    test.wait(0.2)
    test.choose("hum.wav")
    test.wait(0.2)
    test.match(node("b33p00").source.variation, { more = { { sound = "sounds/hum.wav", chance = 0.5 } } }, "another file, as often")
    local shares = panel("wave").rects.shares
    local bx, by = r.x + panel("wave").borders[1], r.y + shares.y + shares.height / 2
    drag(bx, by, r.x + shares.x + shares.width * 0.8, by)
    near(node("b33p00").source.variation.more[1].chance, 0.2, 0.011, "the border gives the chance")
    near(panel("wave").shares[1], 0.8, 0.011, "and the main sound the rest")
    test.click(r.x + shares.x + shares.width * 0.9, by, 3)
    test.choose("Remove")
    test.wait(0.2)
    check(node("b33p00").source.variation == nil, "no more files")

    -- a sound dragged onto another kind in the list gets it
    local sx, sy = on("sounds", "sounds:nodes/start.lua|hum000")
    local tx, ty = on("sounds", "sounds:kind:music")
    test.drag(sx, sy, tx, ty)
    test.wait(0.2)
    test.match(node("hum000").source.kind, "music", "the dropped sound's kind")
    test.call("onlr.undo")

    -- a kind more, and one that plays one sound at a time
    test.click(on("mixer", "addKind"))
    test.wait(0.2)
    test.text("voices")
    test.choose("New kind")
    test.wait(0.2)
    test.match(node("m1x000").mixer.kinds[3], { name = "voices" }, "a new kind")
    test.call("onlr.undo")
    test.wait(0.2)

    -- a new file that nothing uses stands below them, shows its wave and plays
    -- the name is put together here, as a script that names the file uses it
    local spare = table.concat({ "sounds", "spare.wav" }, "/")
    local from, to = assert(io.open("sounds/hum.wav", "rb")), assert(io.open(spare, "wb"))
    to:write(from:read("*a"))
    from:close()
    to:close()
    test.waitUntil(function()
      return groups()[4] == "unused=|" .. spare
    end, 10, "a file that nothing uses is listed")
    test.wait(0.1)
    test.click(on("sounds", "sounds:|" .. spare))
    test.waitUntil(function()
      return panel("wave").seconds ~= nil and panel("wave").rects.add == nil
    end, 10, "the unused file's wave")
    test.click(on("wave", "play"))
    test.waitUntil(function()
      return panel("wave").heard ~= nil and panel("wave").heard[1] ~= nil or panel("wave").error ~= nil
    end, 10, "it plays")
    test.match(panel("wave").error, nil, "without an error")

    -- while the game plays, a fader changes the game, and Keep writes it
    test.call("onlr.play")
    test.waitUntil(function()
      return panel("mixer").running and (panel("mixer").levels.music or 0) > 0.005
    end, 30, "the mixer shows the running game")
    apart()
    x, knob, top, bottom = fader("1", 0.5)
    drag(x, knob, x, bottom - (bottom - top) * 0.75)
    test.waitUntil(function()
      return panel("mixer").rects.keep ~= nil
    end, 5, "Keep shows")
    test.match(node("m1x000").mixer.kinds[1].volume, 0.5, "the node file has the old volume")
    near(panel("mixer").channels[2].volume, 0.75, 0.011, "the game has the new one")
    test.click(on("mixer", "keep"))
    test.waitUntil(function()
      return node("m1x000").mixer.kinds[1].volume == 0.75
    end, 5, "Keep writes it")
    test.waitUntil(function()
      return panel("mixer").rects.keep == nil
    end, 5, "and Keep goes")
    test.call("onlr.stop")
    test.waitUntil(function()
      return not panel("mixer").running
    end, 20, "after Stop the node file's volumes show")
    near(panel("mixer").channels[2].volume, 0.75, 0.001, "with what was kept")

    -- a project without a mixer gets one on its top node, with the kinds that its sounds name
    local function write(path, change)
      local file = assert(io.open(path, "rb"))
      local text = file:read("*a")
      file:close()
      file = assert(io.open(path, "wb"))
      file:write((change(text)))
      file:close()
    end
    test.waitUntil(function()
      test.call("onlr.undo")
      return #test.call("onlr.unsavedFiles") == 0
    end, 5, "nothing is unsaved, so a file that changes on disk is taken")
    local top = assert(io.open("nodes/top.lua", "wb"))
    top:write('return { format = 1, id = "t0p000", name = "Top" }\n')
    top:close()
    write("manifest.lua", function(text)
      return text:gsub("  startNode", '  topNode = "nodes/top.lua",\n  startNode')
    end)
    write(START, function(text)
      return text:gsub('    {\n      id = "m1x000".-\n    },\n', "", 1)
    end)
    test.waitUntil(function()
      return panel("mixer").rects.addMixer ~= nil
    end, 15, "the button that adds a mixer")
    test.wait(0.2)
    test.click(on("mixer", "addMixer"))
    test.waitUntil(function()
      return panel("mixer").channels[3] ~= nil
    end, 10, "the mixer")
    test.match({ panel("mixer").channels[2].name, panel("mixer").channels[3].name }, { "effects", "music" }, "its kinds")
    check(test.call("onlr.text", "nodes/top.lua"):find("mixer", 1, true), "it is on the top node")

    test.match(test.errors(), {}, "no errors")
  end,
}
