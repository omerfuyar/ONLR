-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
local help = dofile("editorhelp.lua")
local read, check, panelOf = help.read, help.check, help.panelOf

-- After Play and Stop, the node view shows its file again, and a click chooses a node there: the view dropped the running game's
-- nodes, so it asks the preview for all of its file's bounds, which the preview sends only as they change (DESIGN 12.3, 12.6).
-- A function of its own, as the test's run holds as many locals as Lua allows.
local function playStopTest(test, waitUntil)
  -- The view has not moved since the part began, so A is where help.ready saw its red pixel. It is not fitted to A: a frame before
  -- the preview sent A's bounds centres A's place, its corner (DESIGN 13.3), as a busy computer may have it.
  local function chooseA()
    test.call("onlr.showNodeView")
    test.call("onlr.choose", "nodes/start.lua", {})
    test.wait(0.3)
    local view = test.rect(panelOf(test, "onlr.view"))
    local x, y = view.x + 56 + 40, view.y + 56 + 40
    -- clicks that a busy computer misses are kept apart past a double click's time, so the next is a click of its own
    return waitUntil(function()
      test.click(x, y)
      test.wait(0.6)
      return (test.call("onlr.chosen").paths or {})[1] == "aaaaaa"
    end, 15)
  end
  check(chooseA(), "a click chooses A before Play")
  test.call("onlr.play")
  check(waitUntil(function()
    for _, panel in ipairs(test.panels()) do
      if panel.title == "Running game" then
        return true
      end
    end
    return false
  end, 10), "the node view shows the running game")
  test.call("onlr.stop")
  check(waitUntil(function()
    for _, panel in ipairs(test.panels()) do
      if panel.title == "Running game" then
        return false
      end
    end
    return true
  end, 10), "after Stop, the node view shows its file again")
  check(chooseA(), "after Stop, a click in the node view chooses A again")
end

-- With two node files open, Play turns the view that had the focus last to the game, and the other keeps its file; the node hierarchy shows
-- what the focused view shows (DESIGN 12.6).
local function viewsAtPlayTest(test, waitUntil)
  local function titles()
    local found = {}
    for _, panel in ipairs(test.panels()) do
      if panel.type == "onlr.view" and panel.workspace == 1 then
        found[#found + 1] = panel.title
      end
    end
    table.sort(found)
    return table.concat(found, ", ")
  end
  local function becomes(expected, what)
    check(waitUntil(function()
      return titles() == expected
    end, 10), what .. ": " .. titles())
  end
  -- whether the node hierarchy shows the running tree: its two choices are Node file and Running game
  local function hierarchyRuns()
    return (test.panel(panelOf(test, "onlr.hierarchy")).test or {}).running == true
  end
  test.call("onlr.openFile", "nodes/part.lua")
  becomes("part.lua, start.lua", "two node files are open")
  -- every node of the part is chosen, which Delete must leave alone while the panels show the game
  local function chooseAll()
    test.call("onlr.selectAll")
    test.wait(0.2)
    return #test.panel(panelOf(test, "onlr.hierarchy")).test.chosen
  end
  local count = chooseAll()
  check(count > 0, "the part has nodes")
  test.call("onlr.play")
  becomes("Running game, start.lua", "Play turns the view that had the focus")
  check(waitUntil(hierarchyRuns, 5), "the hierarchy shows the running tree")
  test.key("Delete")
  test.wait(0.2)
  test.call("onlr.openFile", "nodes/start.lua")
  check(waitUntil(function()
    return not hierarchyRuns()
  end, 5), "the hierarchy shows the file of the view that gets the focus")
  becomes("Running game, start.lua", "the game's view goes on showing it")
  test.call("onlr.openFile", "nodes/part.lua")
  becomes("part.lua, start.lua", "the file of the game's view turns it back")
  check(chooseAll() == count, "Delete in the game's view leaves the file's nodes")
  test.call("onlr.stop")
  test.wait(0.5)
  -- the part's view closes, as the other tests have one
  test.call("ecs.layout.close")
  becomes("start.lua", "one view is left")
end

-- A game's error is one entry of the console, with its stack, after what the game printed before it, though the link tells it and LÖVE's
-- own handler prints it too (DESIGN 12.1, 13.1).
local function errorOnceTest(test, waitUntil)
  local before = read("components/thing.lua")
  help.write("components/thing.lua", (before:gsub("return Thing", 'function Thing:start()\n  print("before the error")\n  local x\n  print(x.y)\nend\n\nreturn Thing', 1)))
  test.wait(0.5)
  test.call("onlr.play")
  local function entries(text)
    local found = {}
    for i, entry in ipairs(test.call("console.entries")) do
      if entry.source == "game" and entry.text:find(text, 1, true) then
        found[#found + 1] = i
      end
    end
    return found
  end
  check(waitUntil(function()
    return #entries("attempt to index local 'x'") > 0 and test.call("onlr.running").halted == true
  end, 15), "the console tells the game's error")
  test.wait(0.5)
  local errors, stacks, said = entries("attempt to index local 'x'"), entries("in function"), entries("before the error")
  check(#errors == 1 and #stacks == 1 and errors[1] == stacks[1],
    ("the error is one entry, with its stack: %d entries tell it, %d hold a stack"):format(#errors, #stacks))
  check(test.call("console.entries")[errors[1]].level == "error", "it shows as an error")
  check(#said == 1 and said[1] < errors[1], "what the game printed before its error comes before it")
  test.call("onlr.stop")
  help.write("components/thing.lua", before)
end

-- The console's lines lead to what they name: a node whose id was there twice, and one whose reference finds no component (DESIGN 13.1).
local function linksTest(test, waitUntil)
  local before = read("nodes/start.lua")
  local function line(text)
    for _, entry in ipairs(test.call("console.entries")) do
      if entry.text:find(text, 1, true) then
        return entry
      end
    end
  end
  local function chosen()
    return (test.call("onlr.chosen").paths or {})[1]
  end
  -- goes where the console's newest line leads, as a double click on it does
  local function follow()
    local box = help.showTab(test, "console.log", "files.tree", 120)
    test.wait(0.3)
    local clear = test.panel(panelOf(test, "console.log")).test.rects.clear
    local x, y = box.x + 300, box.y + clear.y + clear.height + 60
    test.click(x, y)
    test.click(x, y)
  end
  help.write("nodes/start.lua", (before:gsub("bbbbbb", "aaaaaa")))
  check(waitUntil(function()
    return line("the id aaaaaa was there twice") ~= nil
  end), "the console says that an id was there twice")
  local twice = assert(line("the id aaaaaa was there twice"))
  check(twice.level == "warn" and twice.count == 1 and twice.links and twice.links[1].text == "Node B", "its link names the node with the new id")
  test.call("onlr.save")
  test.wait(0.3)
  -- A's friend is B's thing, which B no longer has
  help.write("nodes/start.lua", (before:gsub("thing = {},", "")))
  test.wait(0.8)
  test.call("onlr.play")
  check(waitUntil(function()
    return line("the node B has no component thing") ~= nil
  end, 15), "the console says that a reference finds no component")
  local lacking = assert(line("the node B has no component thing"))
  check(lacking.links and lacking.links[1].text == "Node A", "its link names the node of the reference")
  check(not lacking.text:find("stack traceback", 1, true), "it has no stack, which holds the engine's lines alone")
  test.call("onlr.choose", "nodes/start.lua", {})
  follow()
  check(waitUntil(function()
    return chosen() == "aaaaaa"
  end), "the link chooses the node")
  local view
  for _, panel in ipairs(test.panels()) do
    if panel.type == "onlr.view" and panel.workspace == 1 then
      view = panel.id
    end
  end
  check(waitUntil(function()
    return test.panel(view).title == "start.lua"
  end), "the node view shows the node file, not the game that the error ended: " .. test.panel(view).title)
  test.call("onlr.stop")
  help.write("nodes/start.lua", before)
  test.wait(0.8)
end

-- The window's frame holds the project's background, black until main.lua sets another, and the theme's colour lies around it in every
-- theme (DESIGN 13.3).
local function frameColorTest(test, waitUntil)
  test.call("onlr.openFile", "nodes/start.lua")
  test.call("onlr.showNodes", "nodes/start.lua", {})
  local view
  for _, panel in ipairs(test.panels()) do
    if panel.type == "onlr.view" and panel.workspace == 1 then
      view = panel.id
    end
  end
  local function pixelAt(wx, wy)
    local rect, state = test.rect(view), test.panel(view).test
    return test.pixel(rect.x + (wx - state.x) * state.zoom, rect.y + (wy - state.y) * state.zoom)
  end
  -- between the grid's lines, which are 32 apart, near the frame's top left corner where no node is
  local function becomes(inside, what)
    check(waitUntil(function()
      return pixelAt(10, 10) == inside
    end, 15), what .. ": " .. pixelAt(10, 10))
    check(pixelAt(-10, 10) == test.setting("ecs.colorBackground"), "the theme's colour is around it: " .. pixelAt(-10, 10))
  end
  test.setSetting("ecs.theme", "loveLight")
  test.wait(0.3)
  becomes("#000000", "the frame is black in a light theme")
  test.setSetting("ecs.theme", "love")
  test.wait(0.3)
  local before = help.read("main.lua")
  help.write("main.lua", before .. "love.graphics.setBackgroundColor(0.2, 0.4, 0.6)\n")
  becomes("#336699", "the frame has the colour that main.lua sets")
  help.write("main.lua", before)
  becomes("#000000", "and is black again without it")
end

-- Every text of the theme can be read on what panels and menus draw behind it: a contrast of at least 4.5 to 1, which WCAG gives for small
-- text (OpenECS DESIGN 12.4).
local function readable(test, theme)
  local function luminance(name)
    local red, green, blue = test.setting("ecs.color" .. name):match("^#(%x%x)(%x%x)(%x%x)")
    local function linear(hex)
      local value = tonumber(hex, 16) / 255
      return value <= 0.03928 and value / 12.92 or ((value + 0.055) / 1.055) ^ 2.4
    end
    return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
  end
  local function reads(text, background, least)
    local a, b = luminance(text), luminance(background)
    local contrast = (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
    check(contrast >= least, ("%s: %s on %s has a contrast of %.2f, less than %.1f"):format(theme, text, background, contrast, least))
  end
  for _, background in ipairs({ "Panel", "Card", "Field", "Overlay", "Hover", "Selected" }) do
    for _, text in ipairs({ "Text", "TextDim", "Accent", "Error", "Warning", "Info" }) do
      reads(text, background, 4.5)
    end
  end
  for _, background in ipairs({ "Background", "TabShown", "Button", "ButtonHover" }) do
    reads("Text", background, 4.5)
  end
  reads("TextDim", "Background", 4.5)
  reads("Text", "Panel", 7)
end

local function panelsAlikeTest(test, save, waitUntil)
  check(test.setting("ecs.theme") == "love" and test.setting("ecs.colorAccent") == "#EE6BAD",
    "ONLR starts on the dark love theme: " .. tostring(test.setting("ecs.theme")) .. " " .. tostring(test.setting("ecs.colorAccent")))
  readable(test, "love")
  test.setSetting("ecs.theme", "loveLight")
  check(waitUntil(function()
    return test.setting("ecs.colorAccent") == "#A81A61"
  end), "loveLight updates the accent colour")
  readable(test, "loveLight")
  test.setSetting("ecs.theme", "love")
  check(waitUntil(function()
    return test.setting("ecs.colorAccent") == "#EE6BAD"
  end), "switching back restores the dark love theme")
  test.call("onlr.showProjectSettings")
  check(waitUntil(function()
    local ok, p = pcall(panelOf, test, "onlr.settings")
    local panel = ok and p and test.panel(p)
    local r = panel and panel.test and panel.test.rects
    return r and r["window.size:link"] ~= nil and r.scaleToWindow ~= nil and r["window.icon:path"] ~= nil
  end), "Project settings shows Window scaling notice and size link")
  local sid = panelOf(test, "onlr.settings")
  local sr = test.panel(sid).test.rects
  local sbox = test.rect(sid)
  check(sr.scaleToWindow.y < sr["window.icon:path"].y, "Window scaling notice sits before Icon")
  local slink = sr["window.size:link"]
  test.click(sbox.x + slink.x + slink.width / 2, sbox.y + slink.y + slink.height / 2)
  test.wait(0.1)
  local wbox = assert(test.panel(sid).test.rects["window.width"])
  test.click(sbox.x + wbox.x + wbox.width * 0.3, sbox.y + wbox.y + wbox.height / 2)
  test.key("Ctrl+A")
  test.text("640")
  test.key("Return")
  test.wait(0.2)
  save()
  check(read("manifest.lua"):find("width = 640") and read("manifest.lua"):find("height = 480"),
    "linked Project settings Window Size scales both dimensions:\n" .. read("manifest.lua"))
  test.key("Ctrl+Z")
  save()
  test.call("ecs.layout.close")
  test.wait(0.2)
end

-- File's New project closes the project and shows the Start panel (DESIGN 13.2): its form names the game and the folder that holds
-- it, whose folder takes the game's name in small letters; the window is 1280 by 720 at first, and every package of
-- ONLR's is ticked, so None and one click give one. Then the Packages panel (DESIGN 11.2, 13.11): ticks wait for Apply, which adds two
-- packages at once, a used package keeps its tick, an older copy offers Update, Show uses lists the files, and None and Apply move
-- the unused ones to the trash. The sample opens again.
-- A function of its own, as the test's run holds as many locals as Lua allows.
local function newProjectTest(test, save, waitUntil)
  save()
  local here = help.here(test)
  local beside = here:match("^(.*/)[^/]+/?$")
  local made = beside .. "new-game-2/"
  help.remove(test, made)
  local function shown(type)
    for _, panel in ipairs(test.panels()) do
      if panel.type == type and pcall(test.rect, panel.id) then
        return panel.id
      end
    end
  end
  test.call("onlr.newProject")
  check(waitUntil(function()
    local s = shown("onlr.start")
    local p = s and test.panel(s)
    return test.call("onlr.folder") == "" and p and p.test and p.test.rects
      and p.test.rects.open ~= nil and p.test.rects.create ~= nil and p.test.rects.packages ~= nil
  end), "New project closes the project and shows the Start panel")
  -- no file opens without a project, such as from a script that calls the editor
  local errors, panels = #test.errors(), #test.panels()
  test.call("onlr.openFile", "nodes/start.lua")
  test.call("onlr.showNodes", "nodes/start.lua", {})
  test.call("onlr.openGraph", "ira-scripts/door.lua")
  test.wait(0.2)
  check(#test.errors() == errors and #test.panels() == panels, "no file opens without a project")
  local id = shown("onlr.start")
  local panel = test.rect(id)
  local function at(name)
    local r = assert(test.panel(id).test.rects[name], "the Start panel shows " .. name)
    return panel.x + r.x + r.width / 2, panel.y + r.y + r.height / 2
  end
  do
    local st = test.panel(id).test
    check(st.rects.openSection.y < st.rects.new.y, "Start puts Open above New project")
    check(st.rects["packages:builtin"] == nil, "Start folds Packages by default")
    check(st.rects.create.y + st.rects.create.height <= panel.height, "Start shows Create without scrolling when Packages is folded")
    -- expand Packages section by clicking its heading row
    local pkgRect = assert(st.rects.packages, "Start shows Packages section")
    test.click(panel.x + pkgRect.x + pkgRect.width / 2, panel.y + pkgRect.y + 12)
    check(waitUntil(function()
      local r = test.panel(id).test.rects
      return r and r["package:audio"] ~= nil and r["packages:builtin"] ~= nil
    end), "clicking Packages expands its sections")
    st = test.panel(id).test
    check(st.rects["packages:builtin"] and st.rects["packages:firstParty"], "Start groups packages into sections")
    check(st.rects["package:audio"].y == st.rects["package:particles"].y, "Start wraps package cards into rows")
    check(st.packages.audio == true and st.packages.particles == true and st.packages.physics == true
      and not st.packages.bump, "Start ticks built-in LÖVE packages by default")
    test.click(at("windowLink"))
    test.click(at("width"))
    test.key("Ctrl+A")
    test.text("640")
    test.key("Return")
    test.wait(0.1)
    check(test.panel(id).test.width == 640 and test.panel(id).test.height == 360, "Start windowLink scales height proportionally")
    test.click(at("width"))
    test.key("Ctrl+A")
    test.text("1280")
    test.key("Return")
    test.click(at("windowLink"))
    test.wait(0.1)
  end
  test.click(at("name"))
  test.key("Ctrl+A")
  test.text("New Game 2")
  test.click(at("location"))
  test.key("Ctrl+A")
  -- the project's path shows with / between its folders, whichever way the location was typed, and Create and Open project fill the
  -- panel's width, as every panel's main action does (DESIGN 13.1, 13.2)
  test.text(beside:gsub("/", "\\") .. "\\")
  test.wait(0.1)
  do
    local st = test.panel(id).test
    check(st.target == made, "the project's path has / between its folders: " .. tostring(st.target))
    check(st.rects["location:browse"] ~= nil, "Location is a path, with the folder dialog behind its button")
    check(st.rects.create.width == st.rects.open.width and st.rects.create.width > panel.width / 2, "Create and Open project fill the width")
  end
  test.click(at("location"))
  test.key("Ctrl+A")
  test.text(beside)
  local function scrollTo(name)
    for _ = 1, 20 do
      local r = test.panel(id).test.rects[name]
      if r and r.y >= 0 and r.y + r.height <= panel.height then
        return
      end
      test.wheel(panel.x + panel.width / 2, panel.y + panel.height / 2, (r and r.y < 0) and 5 or -5)
      test.wait(0.05)
    end
  end
  scrollTo("none")
  test.click(at("none"))
  test.wait(0.1)
  scrollTo("package:flux")
  test.click(at("package:flux"))
  test.wait(0.1)
  scrollTo("create")
  test.click(at("create"))
  check(waitUntil(function()
    return test.call("onlr.folder") == made
  end), "Create makes the project and opens it: " .. tostring(test.call("onlr.folder")))
  local manifest = read(made .. "manifest.lua")
  for _, line in ipairs({ 'name = "New Game 2"', 'id = "newgame2"', 'startNode = "nodes/start.lua"', 'defaultFilter = "nearest"', "width = 1280",
    "height = 720", "packages = {", "flux = {", 'source = "onlr",' }) do
    check(manifest:find(line, 1, true), "the new project's manifest holds " .. line .. ":\n" .. manifest)
  end
  check(not manifest:find("onlr = {", 1, true), "manifest packages excludes onlr engine")
  local gitignore = read(made .. ".gitignore")
  for _, line in ipairs({ ".onlr/", "out/", "packages/" }) do
    check(gitignore:find(line, 1, true), ".gitignore ignores " .. line .. ":\n" .. gitignore)
  end
  check(read(made .. "nodes/start.lua"):find('name = "Start"', 1, true), "the start node is an empty node named Start")
  check(read(made .. "packages/onlr/manifest.lua"):find('name = "onlr"', 1, true), "the new project holds the engine")
  check(read(made .. "packages/flux/manifest.lua") ~= "" and read(made .. "packages/bump/manifest.lua") == "", "the new project holds the ticked package only")
  for _, dir in ipairs({ "components", "shared", "ira-scripts", "ira-shaders" }) do
    test.match(test.call("fs.info", made .. dir), { type = "folder" }, "the new project has the folder " .. dir)
  end
  check(not shown("onlr.start"), "the Start panel goes when a project opens")
  -- the menu Panel's Start shows it with a project open too, with its form and the projects opened last, to make or open another
  test.call("onlr.showStart")
  check(waitUntil(function()
    local s = shown("onlr.start")
    local p = s and test.panel(s)
    return p and p.test and p.test.rects and p.test.rects.create ~= nil and p.test.rects.open ~= nil
  end), "Start opens from the menu Panel while a project is open")
  check(test.call("onlr.folder") == made, "showing Start keeps the project open")
  test.call("ecs.layout.close")
  check(waitUntil(function()
    return not shown("onlr.start")
  end), "the Start panel closes")

  -- the Packages panel: a tick for each package, which says whether the project holds it (DESIGN 13.11)
  test.call("onlr.showPackages")
  check(waitUntil(function()
    local p = shown("onlr.packages")
    return p and test.panel(p).test.rects["tick:bump"] ~= nil
  end), "the Packages panel shows a tick for bump")
  local packagesId = shown("onlr.packages")
  local function panelState()
    return test.panel(packagesId).test
  end
  do
    local pr = panelState().rects
    check(pr["section:builtin"] and pr["section:firstParty"] and pr["packages:builtin"] and pr["packages:firstParty"],
      "Packages panel groups packages into Built-in (LÖVE) and First-party sections")
    check(pr["tick:push"] == nil, "push is the engine's, not a package")
  end
  -- binser holds no components/: choosing it and hovering the rows, which draws the panel again on each frame, lists no folder that
  -- is not there, which fs would warn of in the console (DESIGN 13.11)
  do
    check(test.call("onlr.addPackage", "binser"), "addPackage copies binser into the project")
    test.call("fs.openFile", "packages/binser/manifest.lua")
    test.wait(0.2)
    test.match(panelState().chosen, "binser", "a package's manifest opens in the Packages panel")
    local function fsWarnings()
      return (test.panel(panelOf(test, "console.log")).test.sources or {}).fs or 0
    end
    local before = fsWarnings()
    local p, list = test.rect(packagesId), panelState().rects["packages:firstParty"]
    for y = list.y + 4, list.y + list.height - 4, 6 do
      test.move(p.x + list.x + list.width / 2, p.y + y)
      test.wait(0.02)
    end
    test.match(fsWarnings(), before, "hovering the Packages panel's rows lists no folder that is not there")
    check(test.call("onlr.removePackage", "binser"), "binser is removed again")
  end
  local function click(name)
    local r = assert(panelState().rects[name], "the Packages panel shows " .. name)
    local p = test.rect(packagesId)
    test.click(p.x + r.x + r.width / 2, p.y + r.y + r.height / 2)
  end
  -- ticks change nothing until Apply, which adds both at once; Cancel puts the ticks back
  click("tick:bump")
  test.wait(0.1)
  test.match(panelState().want, { bump = true }, "ticking bump waits for Apply")
  click("cancel")
  test.wait(0.1)
  test.match(panelState().want, {}, "Cancel puts the ticks back")
  click("tick:bump")
  click("tick:binser")
  test.wait(0.1)
  test.match(panelState().want, { binser = true, bump = true }, "two ticks wait for Apply")
  check(read(made .. "packages/bump/manifest.lua") == "", "a tick copies nothing")
  click("apply")
  check(waitUntil(function()
    local m = read(made .. "manifest.lua")
    return read(made .. "packages/bump/manifest.lua") ~= "" and read(made .. "packages/binser/manifest.lua") ~= ""
      and m:find("bump = {", 1, true) ~= nil and m:find("binser = {", 1, true) ~= nil
  end), "Apply copies bump and binser into the project, and manifest.packages lists them")
  test.match(panelState().want, {}, "Apply leaves no tick waiting")
  -- a node with bump.body uses bump, so its tick cannot be unticked, and Remove is refused
  local start = read(made .. "nodes/start.lua")
  local file = assert(io.open(made .. "nodes/start.lua", "w"))
  file:write((start:gsub('name = "Start",', 'name = "Start",\n  components = {\n    bump = {\n      body = {},\n    },\n  },', 1)))
  file:close()
  check(waitUntil(function()
    local uses = test.call("onlr.packageUses", "bump")
    return #uses == 1 and uses[1].file == "nodes/start.lua"
  end), "the start node uses bump: " .. #test.call("onlr.packageUses", "bump") .. "\n" .. read(made .. "nodes/start.lua"))
  check(not test.call("onlr.removePackage", "bump"), "Remove is refused while a node uses the package")
  local uses = test.call("onlr.usesOfPackages")
  check(#uses.bump == 1 and #uses.binser == 0 and #uses.flux == 0, "one pass finds what uses each package")
  -- an older copy of flux offers Update, which puts ONLR's back
  local fluxManifest = read(made .. "packages/flux/manifest.lua")
  file = assert(io.open(made .. "packages/flux/manifest.lua", "w"))
  file:write((fluxManifest:gsub('version = "[%d.]+"', 'version = "0.0.1"', 1)))
  file:close()
  local function entry(name)
    for _, e in ipairs(test.call("onlr.packages")) do
      if e.name == name then
        return e
      end
    end
  end
  -- what the panels show of the packages is found again once the disk's watch tells of the change (DESIGN 13.11)
  check(waitUntil(function()
    return entry("flux").older and panelState().rects.Updateflux ~= nil
  end), "an older copy is told, with Update on its row")
  check(test.call("onlr.updatePackage", "flux") and read(made .. "packages/flux/manifest.lua") == fluxManifest, "Update puts ONLR's copy back")
  -- a same-version file change inside flux is detected by folder comparison and offers Update
  local fluxInit = read(made .. "packages/flux/init.lua")
  file = assert(io.open(made .. "packages/flux/init.lua", "w"))
  file:write(fluxInit .. "\n-- local edit\n")
  file:close()
  check(waitUntil(function()
    return entry("flux").changed and not entry("flux").older and panelState().rects.Updateflux ~= nil
  end), "a same-version changed copy marks changed with Update on its row")
  check(test.call("onlr.updatePackage", "flux") and read(made .. "packages/flux/init.lua") == fluxInit, "Update restores same-version changed package")
  check(waitUntil(function()
    return not entry("flux").changed
  end), "changed clears after Update")
  -- the chosen package's Show uses lists the places that use it in a menu, under their files, as a file's does (DESIGN 13.7)
  do
    local r, p = panelState().rects["tick:bump"], test.rect(packagesId)
    test.click(p.x + r.x + r.width + 60, p.y + r.y + r.height / 2)
  end
  check(waitUntil(function()
    return panelState().chosen == "bump" and panelState().rects.showUses ~= nil
  end), "choosing bump shows Show uses")
  click("showUses")
  check(waitUntil(function()
    return test.menu() ~= nil
  end, 4), "Show uses opens a menu")
  local labels = {}
  for _, e in ipairs(test.menu()) do
    labels[#labels + 1] = e.label
  end
  test.match(labels, { "nodes/start.lua", "Start" }, "the menu lists the node that uses bump, under its file")
  test.key("Escape")
  -- None unticks every package that nothing uses, but bump, which the start node uses; Apply asks, then moves them to the trash
  click("none")
  test.wait(0.1)
  test.match(panelState().want, { binser = false, flux = false }, "None unticks the unused packages only")
  click("apply")
  check(waitUntil(function()
    return test.dialog() ~= nil
  end, 4), "Apply asks before packages go")
  check(test.dialog().message:find("binser, flux", 1, true) and not test.dialog().message:find("bump", 1, true), "naming them: " .. test.dialog().message)
  test.key("Return")
  check(waitUntil(function()
    local m = read(made .. "manifest.lua")
    return read(made .. "packages/flux/manifest.lua") == "" and read(made .. "packages/binser/manifest.lua") == ""
      and read(made .. "packages/bump/manifest.lua") ~= "" and m:find("bump = {", 1, true) ~= nil and not m:find("flux = {", 1, true)
  end), "Apply takes binser and flux, keeps bump, and syncs manifest.packages")

  -- a package comes and goes outside the history, so an undo and a redo of a change of the manifest from before it keep the list of packages
  -- (DESIGN 13.11)
  do
    test.call("onlr.scaleToWindow")
    check(test.call("onlr.addPackage", "physics"), "addPackage copies physics into the project")
    for _, step in ipairs({ { nil, true, "as it comes" }, { "onlr.undo", false, "after an undo" }, { "onlr.redo", true, "after a redo" }, { "onlr.undo", false, "after another undo" } }) do
      if step[1] then
        test.call(step[1])
      end
      local text = test.call("onlr.text", "manifest.lua")
      check((text:find('topNode = "nodes/top.lua"', 1, true) ~= nil) == step[2], "Scale to window sets the top node, " .. step[3] .. ":\n" .. text)
      check(text:find("physics = {", 1, true), "the manifest lists physics " .. step[3] .. ":\n" .. text)
    end
    save()
  end
  -- Physics + collider ergonomics and component conflicts in Inspector (DESIGN 11.4, 13.4)
  check(waitUntil(function()
    return test.call("onlr.previewReady")
      and table.concat(test.call("onlr.typeNames") or {}, ","):find("physics.collider", 1, true) ~= nil
  end), "preview loads physics package types")
  local rootId = assert(read(made .. "nodes/start.lua"):match('id = "([^"]+)"'), "root node has an id")
  test.call("onlr.showInspector")
  test.call("onlr.choose", "nodes/start.lua", { rootId })
  local addRes = help.act(test, "addComponent", "nodes/start.lua", { rootId }, "physics.body")
  check(addRes and addRes.ok, "addComponent adds physics.body")
  save()
  do
    local savedStart = read(made .. "nodes/start.lua")
    check(savedStart:find("body = {", 1, true) and not savedStart:find("collider = {", 1, true),
      "adding physics.body does not auto-add physics.collider:\n" .. savedStart)
  end
  local inspId = assert(shown("onlr.inspector"), "Inspector is shown")
  check(waitUntil(function()
    local r = test.panel(inspId).test.rects
    return r and r[rootId .. ":bump.body:conflicts"] ~= nil and r[rootId .. ":physics.body:conflicts"] ~= nil
      and r[rootId .. ":physics.body:addCollider"] == nil
  end), "Inspector shows conflicts notices on bump.body and physics.body without missing-collider warning")
  save()

  -- Closing and reopening after deleting packages/bump prompts to restore missing declared packages.
  test.call("onlr.newProject")
  check(waitUntil(function()
    local s = shown("onlr.start")
    local p = s and test.panel(s)
    return test.call("onlr.folder") == "" and p and p.test and p.test.rects and p.test.rects.recent1 ~= nil
  end), "Start panel offers recent project")
  help.remove(test, made .. "packages/bump")
  do
    local m = read(made .. "manifest.lua")
    m = m:gsub('(bump = {.-version = )"[^"]+"', '%1"0.0.1"', 1)
    m = m:gsub("(bump = {)", 'missingpkg = {\n      source = "user",\n      version = "1.2.3",\n    },\n    %1', 1)
    local mf = assert(io.open(made .. "manifest.lua", "w"))
    mf:write(m)
    mf:close()
  end
  do
    local sid = shown("onlr.start")
    local sp = test.rect(sid)
    local r1 = test.panel(sid).test.rects.recent1
    for _ = 1, 15 do
      if r1 and r1.y + r1.height <= sp.height then
        break
      end
      test.wheel(sp.x + sp.width / 2, sp.y + sp.height / 2, -5)
      test.wait(0.05)
      r1 = test.panel(sid).test.rects.recent1
    end
    test.click(sp.x + r1.x + r1.width / 2, sp.y + r1.y + r1.height / 2)
  end
  check(waitUntil(function()
    return test.dialog() ~= nil
  end, 6), "opening a project with missing declared packages asks to restore them")
  check(test.dialog().title == "Restore packages"
    and test.dialog().message:find("bump", 1, true)
    and test.dialog().message:find("0.0.1", 1, true)
    and test.dialog().message:find("missingpkg", 1, true),
    "Restore packages dialog names bump version mismatch and missingpkg: " .. tostring(test.dialog().message))
  test.key("Return")
  check(waitUntil(function()
    local m = read(made .. "manifest.lua")
    return test.call("onlr.folder") == made and read(made .. "packages/bump/manifest.lua") ~= ""
      and not m:find('bump = {%s*source = "onlr",%s*version = "0.0.1"', 1)
  end, 8), "Restore copies missing bump package back and updates its manifest version")

  -- Same-version modified packages/onlr/ prompts Update the engine on reopen
  test.call("onlr.newProject")
  check(waitUntil(function()
    local s = shown("onlr.start")
    local p = s and test.panel(s)
    return test.call("onlr.folder") == "" and p and p.test and p.test.rects and p.test.rects.recent1 ~= nil
  end), "project closes before modifying packages/onlr/")
  local onlrInitPath = made .. "packages/onlr/init.lua"
  local onlrInit = read(onlrInitPath)
  file = assert(io.open(onlrInitPath, "w"))
  file:write(onlrInit .. "\n-- local engine edit\n")
  file:close()
  do
    local sid = shown("onlr.start")
    local sp = test.rect(sid)
    local r1 = test.panel(sid).test.rects.recent1
    for _ = 1, 15 do
      if r1 and r1.y + r1.height <= sp.height then
        break
      end
      test.wheel(sp.x + sp.width / 2, sp.y + sp.height / 2, -5)
      test.wait(0.05)
      r1 = test.panel(sid).test.rects.recent1
    end
    test.click(sp.x + r1.x + r1.width / 2, sp.y + r1.y + r1.height / 2)
  end
  check(waitUntil(function()
    return test.dialog() ~= nil
  end, 6), "opening a project with same-version changed packages/onlr/ asks to update")
  check(test.dialog().title == "Update the engine" and test.dialog().message:find("differs", 1, true),
    "Update the engine dialog reports differing files: " .. tostring(test.dialog().message))
  test.key("Return")
  check(waitUntil(function()
    return test.dialog() ~= nil and test.dialog().title == "Missing packages"
  end, 6), "Missing packages dialog still warns about missingpkg")
  check(test.dialog().message:find("missingpkg", 1, true), "Missing packages dialog names missingpkg")
  test.key("Return")
  check(waitUntil(function()
    return test.call("onlr.folder") == made and read(onlrInitPath) == onlrInit
  end, 8), "Update restores packages/onlr/")

  -- Discarding recovered unsaved changes on external disk change removes the orphaned .onlr/recovery/ copy (DESIGN 13.6)
  do
    test.call("onlr.newProject")
    check(waitUntil(function()
      local s = shown("onlr.start")
      local p = s and test.panel(s)
      return test.call("onlr.folder") == "" and p and p.test and p.test.rects and p.test.rects.recent1 ~= nil
    end), "project closes before writing recovery copy")
    local madeStart = made .. "nodes/start.lua"
    local origStart = read(madeStart)
    local recPath = made .. ".onlr/recovery/nodes/start.lua"
    help.makeFolder(test, made .. ".onlr/recovery/nodes")
    help.write(recPath, (origStart:gsub('name = "Start"', 'name = "Recovered"', 1)))
    local sid = shown("onlr.start")
    local sp = test.rect(sid)
    local r1 = test.panel(sid).test.rects.recent1
    for _ = 1, 15 do
      if r1 and r1.y + r1.height <= sp.height then
        break
      end
      test.wheel(sp.x + sp.width / 2, sp.y + sp.height / 2, -5)
      test.wait(0.05)
      r1 = test.panel(sid).test.rects.recent1
    end
    test.click(sp.x + r1.x + r1.width / 2, sp.y + r1.y + r1.height / 2)
    check(waitUntil(function()
      return test.dialog() ~= nil and test.dialog().title == "Missing packages"
    end, 6), "Missing packages dialog appears first")
    test.key("Return")
    check(waitUntil(function()
      return test.dialog() ~= nil and test.dialog().title == "Restore changes that were not saved"
    end, 6), "opening a project with .onlr/recovery/ asks to restore")
    test.key("Return")
    check(waitUntil(function()
      return test.dialog() == nil
    end, 6), "Restore dialog closes")
    check(help.exists(recPath), "restored dirty file keeps its recovery copy until saved or discarded")
    help.write(madeStart, (origStart:gsub('name = "Start"', 'name = "External"', 1)))
    check(waitUntil(function()
      return test.dialog() ~= nil and test.dialog().title == "nodes/start.lua changed on disk"
    end, 6), "external edit on recovered dirty file prompts")
    test.key("Right")
    test.key("Return")
    check(waitUntil(function()
      return test.dialog() == nil and not help.exists(recPath)
    end, 6), "choosing Read the file deletes the orphaned .onlr/recovery/ copy")
  end

  test.call("onlr.open", here)
  test.wait(0.5)
  help.remove(test, made)
end

local function filesAndBackTest(test, waitUntil)
  local frect = help.showTab(test, "files.tree", "console.log", 24)
  local filesId = panelOf(test, "files.tree")
  local viewId = panelOf(test, "onlr.view")
  local vrect = test.rect(viewId)
  test.call("onlr.showInspector")
  test.wait(0.1)
  local inspId = panelOf(test, "onlr.inspector")
  local irect = test.rect(inspId)

  -- Ensure root shows in Files and click Back/Forward + MouseBack/MouseForward.
  test.click(frect.x + 210, frect.y + 50) -- crumb: top
  test.wait(0.1)
  local tile1x, tile1y = frect.x + 216, frect.y + 96
  test.click(tile1x, tile1y)
  test.click(tile1x, tile1y) -- enter first folder (components/)
  check(waitUntil(function()
    return test.panel(filesId).test.dir ~= ""
  end), "double-clicking folder in ONLR Files enters it and adds history")
  local subDir = test.panel(filesId).test.dir
  test.click(frect.x + 220, frect.y + frect.height - 24, 4) -- MouseBack button 4
  check(waitUntil(function()
    local st = test.panel(filesId).test
    return st.dir == "" and st.canForward == true
  end), "MouseBack navigates back in ONLR Files")
  test.click(frect.x + 220, frect.y + frect.height - 24, 5) -- MouseForward button 5
  check(waitUntil(function()
    return test.panel(filesId).test.dir == subDir
  end), "MouseForward navigates forward in ONLR Files")
  test.key("Alt+Left")
  check(waitUntil(function()
    return test.panel(filesId).test.dir == ""
  end), "Alt+Left navigates back to project root")

  -- Multi-selection in Files updates Viewer with primary and Inspector with N files selected.
  test.click(frect.x + 220, frect.y + frect.height - 24)
  test.key("Ctrl+A")
  check(waitUntil(function()
    local fst = test.panel(filesId).test
    local ist = test.panel(inspId).test
    return #fst.chosen > 1 and ist.files ~= nil and #ist.files > 1
  end), "multi-selection in ONLR Files shows multiple files in Inspector")

  -- External dragOver in Node view shows accent border + banner, cleared on dropLeave.
  test.call("onlr.showNodeView")
  test.call("onlr.choose", "nodes/start.lua", {})
  test.wait(0.2)
  test.dropOver(vrect.x + vrect.width / 2, vrect.y + vrect.height / 2)
  check(waitUntil(function()
    return test.panel(viewId).test.externalDrop == true
  end), "external dropOver activates Node view drop frame and banner")
  test.dropLeave()
  check(waitUntil(function()
    return test.panel(viewId).test.externalDrop == nil
  end), "dropLeave clears Node view externalDrop")

  -- External dropOver on an Inspector image reference row highlights that row cleanly.
  test.call("onlr.choose", "nodes/start.lua", { "aaaaaa" })
  check(waitUntil(function()
    local r = test.panel(inspId).test.rects
    return r and r["aaaaaa:thing:picture:path"] ~= nil
  end), "Inspector shows thing.picture reference row for dropOver check")
  local imgRow = test.panel(inspId).test.rects["aaaaaa:thing:picture:path"]
  for _ = 1, 10 do
    if imgRow.y + imgRow.height <= irect.height then
      break
    end
    test.wheel(irect.x + irect.width / 2, irect.y + irect.height / 2, -3)
    test.wait(0.05)
    imgRow = test.panel(inspId).test.rects["aaaaaa:thing:picture:path"]
  end
  test.dropOver(irect.x + imgRow.x + imgRow.width / 2, irect.y + imgRow.y + imgRow.height / 2)
  check(waitUntil(function()
    return test.panel(inspId).test.dropHover == "aaaaaa:thing:picture"
  end), "external dropOver highlights hovered Inspector image reference row")
  test.dropLeave()
  check(waitUntil(function()
    return test.panel(inspId).test.dropHover == nil
  end), "dropLeave clears Inspector dropHover")
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    local function waitUntil(condition, seconds)
      return help.waitUntil(test, condition, seconds)
    end
    playStopTest(test, waitUntil)
    viewsAtPlayTest(test, waitUntil)
    errorOnceTest(test, waitUntil)
    linksTest(test, waitUntil)
    frameColorTest(test, waitUntil)
    panelsAlikeTest(test, function()
      help.save(test)
    end, waitUntil)
    filesAndBackTest(test, waitUntil)
    newProjectTest(test, function()
      help.save(test)
    end, waitUntil)
    help.noFault(test)
  end,
}
