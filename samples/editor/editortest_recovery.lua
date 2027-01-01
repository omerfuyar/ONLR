-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
local help = dofile("editorhelp.lua")
local read, check = help.read, help.check

local TWICE = "It stopped twice in a row"
local HUNG = "The preview did not answer in 2 seconds"

local function write(path, text)
  local file = assert(io.open(path, "wb"))
  file:write(text)
  file:close()
end

-- The preview stops, and the editor goes on (DESIGN 12.1): after one stop it starts again at the next change, and after two in a row
-- only when the user asks, with Restart LÖVE link.
local function recoveryTest(test)
  local function waitUntil(condition, seconds)
    return help.waitUntil(test, condition, seconds)
  end
  local function lines()
    return help.said(test, "")
  end
  -- how many of the console's entries say a text; the console joins an entry that repeats the one before it
  local function said(text)
    return #help.said(test, text)
  end
  local function ready()
    return test.call("onlr.previewReady")
  end

  -- one stop: the game's code fails before the engine loads, and the change that mends it starts the preview again
  local main = read("main.lua")
  write("main.lua", 'print("before it ends")\nerror("the preview ends here")\n')
  check(waitUntil(function()
    return said("The preview ended.") > 0 and not ready()
  end, 20), "the console says that the preview ended:\n" .. table.concat(lines(), "\n"))
  -- the error is one entry, with its stack, and what main.lua printed before it is no error (DESIGN 12.1)
  local told = {}
  for _, entry in ipairs(test.call("console.entries")) do
    if entry.source == "preview" and (entry.text:find("ends here", 1, true) or entry.text:find("before it ends", 1, true)) then
      told[#told + 1] = entry.level .. (entry.text:find("stack traceback", 1, true) and " with its stack" or "")
    end
  end
  check(table.concat(told, ", ") == "error with its stack, info", "the console tells the error once: " .. table.concat(told, ", "))
  write("main.lua", main)
  help.ready(test)
  check(said(TWICE) == 0, "one stop does not hold the preview back:\n" .. table.concat(lines(), "\n"))

  -- two stops in a row: a drawEditor that never returns while stuck.txt is there, so the editor ends the preview, and the one that
  -- the next change starts
  local marker, start = read("components/marker.lua"), read("nodes/start.lua")
  local stuck, count = marker:gsub("\nreturn (%w+)%s*$",
    '\nfunction %1:drawEditor()\n  while love.filesystem.getInfo("stuck.txt") do\n  end\nend\n\nreturn %1\n')
  check(count == 1, "the marker component has a drawEditor that may never return")
  local function stopTwice()
    check(waitUntil(function()
      return said(HUNG) > 0 and not ready()
    end, 30), "the editor ends a preview that does not answer:\n" .. table.concat(lines(), "\n"))
    check(said(TWICE) == 0, "the first stop does not hold the preview back:\n" .. table.concat(lines(), "\n"))
    write("nodes/start.lua", start .. "\n")
    check(waitUntil(function()
      return said(TWICE) > 0
    end, 30), "the console says that the preview stopped twice:\n" .. table.concat(lines(), "\n"))
    check(said("It starts again at the next change") == 1, "only the first stop promises the next change:\n" .. table.concat(lines(), "\n"))
  end
  test.call("console.clear")
  write("stuck.txt", "")
  write("components/marker.lua", stuck)
  stopTwice()
  test.screenshot("stopped-twice.png")

  -- held back: a node file's change starts none, though nothing is stuck any more
  os.remove("stuck.txt")
  write("nodes/start.lua", start)
  test.wait(2)
  check(not ready(), "after two stops, a node file's change does not start the preview")

  -- Restart LÖVE link, in the Game menu, starts it, and the node view shows its nodes again
  for _, part in ipairs(test.titleBar()) do
    if part.kind == "menu" and part.label == "Game" then
      test.click(part.rect.x + part.rect.width / 2, part.rect.y + part.rect.height / 2)
    end
  end
  test.choose("Restart LÖVE link")
  help.ready(test)

  -- a new time for the preview tries it again too, as a computer that draws slowly needs (DESIGN 12.1)
  test.call("console.clear")
  write("stuck.txt", "")
  write("components/marker.lua", stuck .. "\n\n")
  stopTwice()
  os.remove("stuck.txt")
  test.setSetting("onlr.previewTimeout", 3)
  help.ready(test)
  test.setSetting("onlr.previewTimeout", 2)
  write("nodes/start.lua", start)

  -- the two stops are forgotten, so the preview stops twice again before it is held back; then the script that is mended starts it
  test.call("console.clear")
  write("stuck.txt", "")
  write("components/marker.lua", stuck .. "\n")
  stopTwice()
  write("components/marker.lua", marker)
  help.ready(test)
  os.remove("stuck.txt")
  write("nodes/start.lua", start)

  -- without main.lua, LÖVE has nothing to run and never connects: the node view and the console say so once, Play does not start LÖVE's own
  -- screen of no game, and the console's link makes the file
  local NO_MAIN = "The project has no main.lua, which starts the game."
  test.call("console.clear")
  os.remove("main.lua")
  check(waitUntil(function()
    return said(NO_MAIN) == 1 and not ready()
  end, 20), "the console says that main.lua is missing:\n" .. table.concat(lines(), "\n"))
  test.wait(0.5)
  check(said(NO_MAIN) == 1, "and says it once:\n" .. table.concat(lines(), "\n"))
  test.screenshot("no-main.png")
  check(test.call("onlr.play") ~= true and test.call("onlr.running").playing == false, "no game plays without main.lua")
  -- a double click on the newest line does what its first link does
  local box = help.showTab(test, "console.log", "files.tree", 120)
  test.wait(0.3)
  local clear = test.panel(help.panelOf(test, "console.log")).test.rects.clear
  local x, y = box.x + 300, box.y + clear.y + clear.height + 60
  test.click(x, y)
  test.click(x, y)
  help.ready(test)
  check(read("main.lua"):find('require("packages.onlr").start()', 1, true) ~= nil, "the link makes main.lua:\n" .. read("main.lua"))
  write("main.lua", main)
end

-- Many files that change at once, as after git's pull, make each view again once or a few times, and not once for each file, which kept the node
-- view still for as long as all of them took (DESIGN 12.3).
local function manyTest(test)
  local marker, image = read("components/marker.lua"), read("images/coin.png")
  -- each time that the view is made again takes a while, and leaves a line
  write("components/marker.lua", (marker:gsub("\nreturn (%w+)%s*$", [[

function %1:loadEditor()
  local file = io.open(love.filesystem.getSource() .. "/.onlr/made.txt", "a")
  file:write("made\n")
  file:close()
  love.timer.sleep(0.1)
end

return %1
]])))
  help.ready(test)
  check(help.waitUntil(test, function()
    return read(".onlr/made.txt") ~= ""
  end, 20), "the marker component tells when it is made")
  test.wait(1)
  os.remove(".onlr/made.txt")
  for i = 1, 60 do
    write(("images/many%d.png"):format(i), image)
  end
  check(help.waitUntil(test, function()
    return read(".onlr/made.txt") ~= ""
  end, 20), "a new image makes the view again")
  test.wait(2)
  local _, markers = read("nodes/start.lua"):gsub("marker", "")
  local _, made = read(".onlr/made.txt"):gsub("made", "")
  check(made <= 15 * math.max(markers, 1), ("60 images make the view again %d times"):format(made))
  write("components/marker.lua", marker)
  for i = 1, 60 do
    os.remove(("images/many%d.png"):format(i))
  end
  os.remove(".onlr/made.txt")
  help.ready(test)
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    recoveryTest(test)
    manyTest(test)
    help.noFault(test)
  end,
}
