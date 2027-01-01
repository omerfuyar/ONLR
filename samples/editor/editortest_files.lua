-- The editor's test of files, disk watching and history (DESIGN 16): folder replacement, History panel, Action bar, Files icons and rename,
-- external changes and conflict prompts, broken node files and unused instance changes.
-- Runs beside editortest.lua on a copy of the sample of its own.

local help = dofile("editorhelp.lua")
local read, check, panelOf, showTab, waitUntil, save, settle = help.read, help.check, help.panelOf, help.showTab, help.waitUntil, help.save, help.settle

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    local start = read("nodes/start.lua")
    local view = test.rect(panelOf(test, "onlr.view"))
    local tree = test.rect(panelOf(test, "onlr.hierarchy"))
    local function at(x, y)
      return view.x + x + 40, view.y + y + 40
    end
    local function row(i)
      return tree.x + 60, tree.y + 71 + 21 * (i - 1)
    end
    local function chosen()
      return test.panel(panelOf(test, "onlr.hierarchy")).test.chosen
    end
    local function has(list, path)
      for _, p in ipairs(list) do
        if p == path then
          return true
        end
      end
    end
    local function waitText(needle, seconds)
      return help.waitText(test, needle, seconds)
    end

    help.ready(test)
    help.waitTypes(test, { "thing", "onlr.shape" })
    -- with Own place, the move gizmo sits at A's corner, leaving A's middle pixel red
    test.call("onlr.pivotOwn")
    help.closeViewer(test)
    local inspector = test.rect(panelOf(test, "onlr.inspector"))

    -- a folder that is moved away and made again with other files in it, before the editor reads the changes, as git can do when it
    -- changes branches: the editor reads the files that the new folder holds, so the node that part.lua gains shows in its instance, and
    -- the old folder brought back takes it away again (DESIGN 13.6). The editor runs only while the test waits, so it sees all at once.
    -- its clicks on A are apart, so no two make a double click, which would frame A (OpenECS-std DESIGN 5)
    local function instanceHasNew()
      test.wait(0.6)
      test.click(row(2))
      test.key("Ctrl+A")
      local all = chosen()
      test.wait(0.6)
      test.click(row(2))
      return has(all, "p4rt01/n3w000") == true
    end
    check(not instanceHasNew(), "Part's instance holds Tip only")
    assert(os.rename("nodes", "nodes.away"))
    help.makeFolder(test, "nodes")
    for _, name in ipairs({ "start.lua", "outer.lua", "part.lua" }) do
      local text = read("nodes.away/" .. name)
      if name == "part.lua" then
        text = text:gsub("\n  children = {\n", '\n  children = {\n    {\n      id = "n3w000",\n      name = "New",\n    },\n', 1)
      end
      local made = assert(io.open("nodes/" .. name, "wb"))
      made:write(text)
      made:close()
    end
    check(waitUntil(test, instanceHasNew, 10), "the files of a folder made again are read: Part's instance holds its new node")
    help.remove(test, "nodes")
    assert(os.rename("nodes.away", "nodes"))
    check(waitUntil(test, function()
      return not instanceHasNew()
    end, 10), "the folder brought back is read again")

    -- a deleted base breaks only its instance: the rest of the file still shows in the node hierarchy, and A is chosen there; the base back
    -- gives the instance back (DESIGN 9)
    local partText = read("nodes/part.lua")
    test.click(row(3))
    os.remove("nodes/part.lua")
    settle(test)
    test.click(row(2))
    test.match(chosen(), { "aaaaaa" }, "the node hierarchy works without the instance's base")
    test.wait(0.5)
    do
      local nodeView = test.panel(panelOf(test, "onlr.view", 1)).test
      check(nodeView.error == nil, "the node view draws the rest of the file without the instance's base: " .. tostring(nodeView.error))
    end
    local back = assert(io.open("nodes/part.lua", "wb"))
    back:write(partText)
    back:close()
    test.wait(0.5)

    -- build enough history records (10+) to exercise scrolling in History and the Action bar's step count
    local action = panelOf(test, "onlr.action")
    local function done()
      return test.panel(action).test.position
    end
    for _ = 1, 6 do
      test.click(row(3))
      test.click(row(2))
    end
    save(test)
    local before = read("nodes/start.lua")
    local held = done()
    check(held >= 10, "the history holds at least 10 records: " .. held)
    -- the Action bar's count of steps stays on its one line, cut with an ellipsis (DESIGN 13.1)
    do
      local actionState = test.panel(action).test
      check(actionState.count >= 10 and actionState.countRect.y + actionState.countRect.height <= test.rect(action).height
        and actionState.text:find(" of " .. actionState.count .. " steps", 1, true),
        "the Action bar's count fits its line: " .. actionState.count .. " steps")
    end

    -- OpenECS-std's History panel, the tab beside the inspector, lists every record, the newest first: a click on its last row, before
    -- every change, undoes them all, and Redo brings them back (DESIGN 13.6)
    local history = panelOf(test, "history.list")
    local list = showTab(test, "history.list", "onlr.inspector", 150)
    -- the History panel shows the project's history, the default, as no panel with one of its own has had the focus (DESIGN 13.6)
    test.match(test.panel(history).test.shown, "onlr", "the History panel shows the project's history")
    do
      local records = test.panel(history).test.records
      -- the last row may be below the list's end, so the wheel brings it into view
      for _ = 1, 40 do
        if test.panel(history).test.before then
          break
        end
        test.wheel(list.x + records.x + 60, list.y + records.y + records.height / 2, -3)
        test.wait(0.05)
      end
      local beforeAll = test.panel(history).test.before
      check(beforeAll ~= nil, "the History panel shows its last row, before every change")
      test.click(list.x + beforeAll.x + 60, list.y + beforeAll.y + beforeAll.height / 2)
      waitUntil(test, function() return done() == 0 end, 2)
      check(done() == 0, "a click on the last row undoes every record: " .. done())
    end
    check(read("nodes/start.lua") == before, "undoing gives no unsaved file a new text on disk")
    for _ = 1, held do
      test.key("Ctrl+Y")
    end
    waitUntil(test, function() return done() == held end, 2)
    check(done() == held, "Ctrl+Y in the History panel brings them back: " .. done())
    save(test)
    check(read("nodes/start.lua") == before, "as they were:\n" .. read("nodes/start.lua"))
    -- the Action bar's Undo and Redo act on the same history
    local function press(id)
      local bar, button = test.rect(action), test.panel(action).test[id]
      test.click(bar.x + button.x + button.width / 2, bar.y + button.y + button.height / 2)
    end
    press("undo")
    waitUntil(test, function() return done() == held - 1 end, 2)
    check(done() == held - 1, "the Action bar's Undo undoes one record: " .. done())
    press("redo")
    waitUntil(test, function() return done() == held end, 2)
    check(done() == held, "and its Redo redoes it: " .. done())
    -- the inspector shows again, for the rest of the test
    showTab(test, "onlr.inspector", "history.list", 40)

    -- a file that goes back to what is on disk takes out every record that changed it: after a change of start.lua is saved and the
    -- file is written outside the editor, undo does not change it (DESIGN 13.6)
    local x, y = at(56, 56)
    test.drag(x, y, x + 32, y)
    waitUntil(test, function() return test.call("onlr.text", "nodes/start.lua") ~= before end, 2)
    save(test)
    local outside = read("nodes/start.lua") .. "-- written outside the editor\n"
    local file = assert(io.open("nodes/start.lua", "wb"))
    file:write(outside)
    file:close()
    settle(test)
    for _ = 1, done() do
      test.key("Ctrl+Z")
    end
    waitUntil(test, function() return done() == 0 end, 2)
    check(done() == 0, "every record left is undone: " .. done())
    test.match(test.panel(panelOf(test, "onlr.view")), { unsaved = false }, "no undo changed start.lua")
    check(read("nodes/start.lua") == outside, "start.lua is as it was written")
    file = assert(io.open("nodes/start.lua", "wb"))
    file:write(before)
    file:close()
    settle(test)

    -- the files panel renames a file: every path that names it changes with it, and the files are saved (DESIGN 13.7)
    local files = showTab(test, "files.tree", "console.log", 30)
    -- the grid's tiles show pictures of their kinds, which fs keeps: ONLR's for a shader, a package, a script, a node file and the manifest,
    -- by its name, and syntax's Lua source for the rest (DESIGN 13.7)
    do
      local function icons(path)
        test.call("files.reveal", path)
        waitUntil(test, function()
          local ic = test.panel(panelOf(test, "files.tree")).test.icons
          return ic and ic[path] ~= nil
        end, 2)
        return test.panel(panelOf(test, "files.tree")).test.icons or {}
      end
      test.match(icons("manifest.lua"), { ["manifest.lua"] = "fileSettings", ["fade.glsl"] = "fileCode", ["main.lua"] = "fileCode", nodes = "folder" },
        "the top folder's pictures")
      test.match(icons("packages/check.lua"), { ["packages/onlr"] = "folderPackage", ["packages/check.lua"] = "fileCode" }, "a package's folder")
      test.match(icons("components/thing.lua"), { ["components/thing.lua"] = "fileCode" }, "a component's script")
      test.match(icons("nodes/part.lua"), { ["nodes/part.lua"] = "fileNode" }, "a node file")
    end
    -- the grid shows nodes/ when the panel followed the chosen nodes to their file; otherwise a click on nodes shows it (OpenECS-std DESIGN 29)
    if test.panel(panelOf(test, "files.tree")).test.dir ~= "nodes/" then
      test.click(files.x + 60, files.y + 49 + 22 * 3)
      waitUntil(test, function() return test.panel(panelOf(test, "files.tree")).test.dir == "nodes/" end, 2)
    end
    test.match(test.panel(panelOf(test, "files.tree")).test, { dir = "nodes/" }, "the files panel's grid shows nodes/")
    -- a change of start.lua, which names part.lua, before the rename
    check(help.act(test, "setField", "nodes/start.lua", "aaaaaa", "posX", 7).ok, "a node moves")
    local moved = test.call("onlr.text", "nodes/start.lua")
    -- part.lua is the second tile of the grid, which starts beside the tree, 160 wide, and its divider
    local partX, partY = files.x + 216 + 88, files.y + 96
    -- a click on a file shows it in the inspector, and a second click soon after opens it (DESIGN 13.7)
    test.click(partX, partY)
    test.match(test.panel(panelOf(test, "onlr.inspector")).test, { file = "nodes/part.lua" }, "the inspector shows the clicked file")
    test.click(partX, partY)
    -- F2, as the menu's Rename, shows a field with the chosen file's name, which the new name replaces (OpenECS-std DESIGN 29); the
    -- second click opened the file, which gave a node view the focus, so a click later gives it back to the files panel
    test.wait(0.6)
    test.click(partX, partY)
    test.key("F2")
    test.wait()
    test.key("Ctrl+A")
    test.text("piece.lua")
    test.key("Return")
    test.wait(0.5)
    check(read("nodes/piece.lua") ~= "" and read("nodes/part.lua") == "", "the file has its new name")
    check(read("nodes/start.lua") == moved:gsub("nodes/part.lua", "nodes/piece.lua"), "the instance names the file by its new name")
    -- the second click opened the file in a node view, which follows it to its new name
    local followed = false
    for _, panel in ipairs(test.panels()) do
      followed = followed or (panel.type == "onlr.view" and panel.title == "piece.lua")
    end
    check(followed, "the node view shows the file under its new name")
    -- the click owes a frame from the view, which closes at once, mostly before its frame comes; the preview draws no closed view,
    -- so the view owes it no more, and the preview, idle, is not ended after two seconds (DESIGN 12.1)
    test.click(at(300, 300))
    test.call("ecs.layout.close")
    test.wait(2.5)
    check(not help.said(test, "did not answer")[1], "a view closed while it waits for a frame does not end the preview")
    -- Ctrl+Z gives the file its name back, and the change before the rename is undone after it (DESIGN 13.6)
    local function undoUntil(what, done)
      for _ = 1, 10 do
        if done() then
          return
        end
        test.key("Ctrl+Z")
        test.wait(0.3)
      end
      check(done(), what)
    end
    undoUntil("an undo renames the file back", function() return read("nodes/piece.lua") == "" end)
    check(read("nodes/part.lua") ~= "" and read("nodes/start.lua") == moved, "and the instance names it as before")
    undoUntil("the move before the rename is undone", function() return test.call("onlr.text", "nodes/start.lua") == start end)
    save(test)
    settle(test)

    -- a file that changes on disk is read again
    local part = read("nodes/part.lua"):gsub('name = "Part"', 'name = "Piece"')
    file = assert(io.open("nodes/part.lua", "wb"))
    file:write(part)
    file:close()
    test.wait(0.5)
    -- the inspector's Name field, found by its id, as each row starts with its value's lock (DESIGN 13.4); left, its left part
    local function nameField(left)
      for id, rect in pairs(test.panel(panelOf(test, "onlr.inspector")).test.rects) do
        if id:match(":name$") and not id:find("%.") then
          return inspector.x + rect.x + (left and 20 or rect.width / 2), inspector.y + rect.y + rect.height / 2
        end
      end
      error("the inspector shows no Name field")
    end
    -- the instance's first node has the base's new name: renaming it writes a change over that name
    x, y = at(216, 56)
    test.click(x, y)
    waitUntil(test, function()
      for id in pairs(test.panel(panelOf(test, "onlr.inspector")).test.rects or {}) do
        if id:match(":name$") and not id:find("%.") then
          return true
        end
      end
      return false
    end, 2)
    test.click(nameField())
    test.key("Ctrl+A")
    test.text("Mine")
    test.key("Return")
    waitText('name = "Mine"')
    test.click(x, y)
    save(test)
    check(read("nodes/start.lua"):find('%["p4rt00"%] = {\n            name = "Mine",'), "the instance's change holds the name:\n" .. read("nodes/start.lua"))
    -- typing the base's name again takes the change out: a value that equals its default is left out
    test.click(nameField())
    test.key("Ctrl+A")
    test.text("Piece")
    test.key("Return")
    waitUntil(test, function() return not test.call("onlr.text", "nodes/start.lua"):find('name = "Mine"', 1, true) end, 2)
    test.click(x, y)
    save(test)
    check(read("nodes/start.lua") == start, "the base's own name leaves no change")

    -- a file with changes that are not saved asks when it is deleted on disk, and when the editor's are kept, a save writes it again
    -- (DESIGN 13.6)
    local function rename(name)
      test.click(x, y)
      test.wait()
      -- the field's left part: once the name differs from the base's, the inspector's Reset mark takes the field's right (DESIGN 13.5)
      test.click(nameField(true))
      test.key("Ctrl+A")
      test.text(name)
      test.key("Return")
      waitText('name = "' .. name .. '"')
    end
    local function answer(title)
      local asked
      waitUntil(test, function()
        asked = test.dialog()
        return asked ~= nil
      end, 4)
      test.match(asked and asked.title, title, "the editor asks")
      test.key("Return")
      waitUntil(test, function() return test.dialog() == nil end, 2)
    end
    rename("Kept")
    os.remove("nodes/start.lua")
    answer("nodes/start.lua was deleted")
    save(test)
    check(read("nodes/start.lua"):find('name = "Kept"'), "the editor's changes are written again:\n" .. read("nodes/start.lua"))
    -- a person's comment that came while the editor held changes is the person's: the save asks before it writes over it (DESIGN 4.2)
    rename("Twice")
    local noted = read("nodes/start.lua") .. "-- a person's note\n"
    file = assert(io.open("nodes/start.lua", "wb"))
    file:write(noted)
    file:close()
    answer("nodes/start.lua changed on disk")
    test.key("Ctrl+S")
    answer("Save nodes/start.lua")
    check(read("nodes/start.lua"):find('name = "Twice"') and not read("nodes/start.lua"):find("a person's note"), "Replace writes the editor's")
    -- several files that a person wrote are one question, which names them: they stay as they are when the user keeps them, and nothing plays; each has
    -- a question of its own when the user wants it; and all are written at once
    local NOTED = { "nodes/noted1.lua", "nodes/noted2.lua", "nodes/noted3.lua" }
    local lone = 'return { -- a note\n  format = 1,\n  id = "n0ted%d",\n  name = "Lone",\n}\n'
    for i, path in ipairs(NOTED) do
      help.write(path, lone:format(i))
    end
    settle(test)
    for i, path in ipairs(NOTED) do
      test.match(help.act(test, "setField", path, "n0ted" .. i, "posX", 10), { ok = true }, "a change of " .. path)
    end
    local function said(text)
      return help.said(test, text)[1] ~= nil
    end
    local function asks(key, title, keys)
      test.key(key)
      local asked = test.dialog()
      test.match(asked, { title = title }, key .. " asks")
      for _, each in ipairs(keys) do
        test.key(each)
      end
      return asked and asked.message or ""
    end
    local message = asks("Ctrl+S", "Save 3 files", { "Escape" })
    check(message:find(table.concat(NOTED, "\n"), 1, true), "the question names the files: " .. message)
    check(test.dialog() == nil and said("3 files are not saved, so their code and comments stay."), "Keep the files asks no more")
    asks("F5", "Save 3 files", { "Escape" })
    check(said("The project is not saved, so the game does not play."), "nothing plays, and the console says why")
    test.match(test.call("onlr.unsavedFiles"), NOTED, "every one is as its author wrote it")
    asks("Ctrl+S", "Save 3 files", { "Right", "Return" })
    test.match(test.dialog(), { title = "Save " .. NOTED[1] }, "Ask for each asks for the first")
    test.key("Return")
    test.match(test.dialog(), { title = "Save " .. NOTED[2] }, "and for the second")
    test.key("Escape")
    test.match(test.dialog(), { title = "Save " .. NOTED[3] }, "and for the third")
    test.key("Escape")
    test.match(test.call("onlr.unsavedFiles"), { NOTED[2], NOTED[3] }, "the first is saved")
    check(read(NOTED[2]) == lone:format(2), "a file that is kept is as its author wrote it:\n" .. read(NOTED[2]))
    asks("Ctrl+S", "Save 2 files", { "Return" })
    test.match(test.call("onlr.unsavedFiles"), {}, "Replace all writes them")
    check(read(NOTED[3]):find("posX = 10", 1, true) and not read(NOTED[3]):find("a note", 1, true), "with their values:\n" .. read(NOTED[3]))
    for _, path in ipairs(NOTED) do
      os.remove(path)
    end
    settle(test)
    file = assert(io.open("nodes/start.lua", "wb"))
    file:write(start)
    file:close()
    settle(test)

    -- the view of a deleted node file is empty, and stays so when the preview draws its views again, as after a change of an image (DESIGN 12.3)
    help.write("nodes/lone.lua", 'return {\n  format = 1,\n  id = "l0ne00",\n  name = "Lone",\n  components = { onlr = { sprite = { image = "images/coin.png" } } },\n}\n')
    settle(test)
    test.call("onlr.openFile", "nodes/lone.lua")
    local lone
    check(waitUntil(test, function()
      for _, panel in ipairs(test.panels()) do
        local shown = panel.type == "onlr.view" and test.panel(panel.id).test
        lone = shown and shown.file == "nodes/lone.lua" and shown.drawn and panel.id or lone
      end
      return lone ~= nil
    end, 10), "a view shows the new node file")
    os.remove("nodes/lone.lua")
    check(waitUntil(test, function() return test.panel(lone).test.file == nil end, 4), "the view lets the deleted file go")
    help.write("images/coin.png", read("images/coin.png") .. "\n")
    test.wait(0.5)
    test.match(test.panel(lone).test.drawn, false, "and its picture, also after an image changed")
    test.screenshot("files-deleted.png")
    test.call("ecs.layout.close")

    -- New asks for the name in the kind's folder, wherever it was chosen: a script of images/ goes into components/, and a node file of a
    -- folder of a package's into the package's own nodes/; an undo takes the file away and a redo brings it back (DESIGN 13.7)
    local function new(from, kind, name)
      test.call("files.reveal", from)
      test.wait()
      local panel = panelOf(test, "files.tree")
      local shown = test.rect(panel)
      test.click(shown.x + shown.width - 30, shown.y + shown.height - 20, 3)
      test.choose("New")
      test.choose(kind)
      test.wait()
      local dir = test.panel(panel).test.dir
      test.text(name)
      test.key("Return")
      return dir
    end
    local function undoAndRedo(path)
      local made = read(path)
      test.key("Ctrl+Z")
      check(waitUntil(test, function() return not help.exists(path) end, 4), "an undo takes " .. path .. " away")
      test.key("Ctrl+Y")
      check(waitUntil(test, function() return help.exists(path) end, 4) and read(path) == made, "a redo brings it back")
      test.key("Ctrl+Z")
      check(waitUntil(test, function() return not help.exists(path) end, 4), "and an undo takes it away again")
    end
    showTab(test, "files.tree", "console.log", 30)
    test.match(new("images/coin.png", "Script", "walker"), "components/", "New › Script in images/ asks in components/")
    check(waitUntil(test, function() return help.exists("components/walker.lua") end, 4), "the script is in components/")
    test.match(test.panel(panelOf(test, "files.tree")).test, { dir = "components/", selected = "components/walker.lua" }, "and chosen there")
    undoAndRedo("components/walker.lua")
    test.match(new("packages/moonshine/effects/crt.glsl", "Node", "gloom"), "packages/moonshine/nodes/", "New › Node in a package asks in its nodes/")
    check(waitUntil(test, function() return help.exists("packages/moonshine/nodes/gloom.lua") end, 4), "the node file is in the package")
    check(waitUntil(test, function()
      return (test.call("onlr.chosen") or {}).file == "packages/moonshine/nodes/gloom.lua"
    end, 4), "and a node view shows it")
    undoAndRedo("packages/moonshine/nodes/gloom.lua")
    -- its view, empty now, has the focus
    test.call("ecs.layout.close")

    -- the changes of a file that an undo of New, or a delete, takes away come back with it, those that are not saved too, and the editor asks
    -- nothing, as it does of a file that goes outside it (DESIGN 13.6)
    do
      local project, FRESH = test.call("history.open", "onlr"), "nodes/fresh.lua"
      local first = test.call("onlr.historyState").position
      new("nodes/start.lua", "Node", "fresh")
      check(waitUntil(test, function() return help.exists(FRESH) end, 4), "New makes " .. FRESH)
      settle(test)
      local function add(name)
        check(help.act(test, "addNode", FRESH, "", { name = name }).ok, "a node is added: " .. name)
        return test.call("onlr.text", FRESH)
      end
      local one = add("One")
      test.call("onlr.save")
      local two, last = add("Two"), test.call("onlr.historyState")
      local function isBack(what)
        check(help.exists(FRESH) and test.call("onlr.text", FRESH) == two, what .. " brings back the file with its nodes:\n" .. test.call("onlr.text", FRESH))
        settle(test)
        test.match(test.call("onlr.historyState"), last, "every record is there still, and as many are done")
        test.match(test.call("onlr.unsavedFiles"), { FRESH }, "and what was not saved is not")
        check(test.dialog() == nil, "nothing is asked")
      end
      -- one key at a time, so the news of the disk come between; then all in one step, as a click in the History panel takes them
      for _ = first + 1, last.position do
        test.key("Ctrl+Z")
        test.wait(0.3)
      end
      check(not help.exists(FRESH) and test.dialog() == nil, "undos of the nodes and of New take the file away, and ask nothing")
      for _ = first + 1, last.position do
        test.key("Ctrl+Y")
        test.wait(0.3)
      end
      isBack("redo")
      test.call("history.goTo", project, first)
      settle(test)
      check(not help.exists(FRESH) and test.dialog() == nil, "so does a step back before New")
      test.call("history.goTo", project, last.position)
      isBack("a step to the last record")
      -- Delete asks once, and Ctrl+Z goes on from the file to its changes
      help.deleteFile(test, FRESH)
      check(test.dialog() == nil, "and nothing more is asked")
      test.key("Ctrl+Z")
      check(waitUntil(test, function() return help.exists(FRESH) end, 4), "an undo brings it back")
      settle(test)
      test.match({ test.call("onlr.text", FRESH), test.dialog() }, { two }, "with the node that was not saved")
      for _ = 1, 4 do
        test.key("Ctrl+Z")
        if test.call("onlr.text", FRESH) == one then
          break
        end
      end
      check(test.call("onlr.text", FRESH) == one, "and an undo takes that node away:\n" .. test.call("onlr.text", FRESH))
      test.call("history.goTo", project, first)
      settle(test)
      -- the view of the file, empty now
      for _, each in ipairs(test.panels()) do
        if each.type == "onlr.view" and each.title == "Node view" then
          local empty = test.rect(each.id)
          test.click(empty.x + empty.width / 2, empty.y + empty.height / 2)
          test.call("ecs.layout.close")
        end
      end
    end

    -- a folder that goes takes its files along: a kind's folder that New made goes with the file at an undo, and the graph's panel shows the
    -- file no more; a view of a node file in a deleted folder is empty (DESIGN 13.6)
    local function openIn(type, file)
      for _, panel in ipairs(test.panels()) do
        if panel.type == type and (test.panel(panel.id).test or {}).file == file then
          return true
        end
      end
      return false
    end
    test.match(new("images/coin.png", "Ira-Script", "steps"), "", "New › Ira-Script asks at the top, as there is no ira-scripts/ yet")
    check(waitUntil(test, function() return openIn("onlr.graph", "ira-scripts/steps.lua") end, 4), "the graph is made and shown")
    settle(test)
    test.key("Ctrl+Z")
    check(waitUntil(test, function() return not openIn("onlr.graph", "ira-scripts/steps.lua") end, 4), "an undo takes it away, and its panel shows it no more")
    check(not help.exists("ira-scripts/steps.lua"), "the file is gone")
    test.key("Alt+W")
    test.key("1")
    test.call("fs.write", help.here(test) .. "nodes/deep/lone.lua", 'return {\n  format = 1,\n  id = "l0ne01",\n  name = "Lone",\n}\n')
    settle(test)
    test.call("onlr.openFile", "nodes/deep/lone.lua")
    check(waitUntil(test, function() return openIn("onlr.view", "nodes/deep/lone.lua") end, 4), "a view shows a node file of a new folder")
    -- as the files panel's Delete does: the folder goes in one step, and the watch names it alone
    check(test.call("fs.trash", help.here(test) .. "nodes/deep"), "the folder goes to the trash")
    check(waitUntil(test, function() return not openIn("onlr.view", "nodes/deep/lone.lua") end, 4), "and the view lets the file go")
    test.call("ecs.layout.close")
    settle(test)

    -- a file without an ending that comes and goes, as the one that Vim tries a folder with at each save, is no folder that took scripts
    -- along, so the preview does not start again, whether the editor reads both at once or one after the other; a folder of images that goes
    -- starts it
    local function starts()
      local count = 0
      for _, entry in ipairs(test.call("console.entries")) do
        count = count + (entry.text:find("the preview runs the engine", 1, true) and entry.count or 0)
      end
      return count
    end
    -- the start after nodes/deep went is counted first
    check(waitUntil(test, function() return test.call("onlr.previewReady") end, 30), "the preview runs again")
    test.wait()
    local before = starts()
    for _, seconds in ipairs({ 0, 0.4 }) do
      help.write("images/4913", "")
      test.wait(seconds)
      os.remove("images/4913")
      test.wait(1)
      settle(test)
      test.match(starts(), before, ("a file that goes %g seconds after it came starts no preview"):format(seconds))
    end
    help.makeFolder(test, "images/more")
    test.wait(0.5)
    check(test.call("fs.trash", help.here(test) .. "images/more"), "a folder of images goes")
    check(waitUntil(test, function() return starts() > before end, 6), "and the preview starts again without it")
    settle(test)

    -- a file that goes while the watch loses changes, as more come at once than the system keeps, is let go too
    help.write("nodes/lost.lua", 'return {\n  format = 1,\n  id = "l0st01",\n  name = "Lost",\n}\n')
    settle(test)
    test.call("onlr.openFile", "nodes/lost.lua")
    check(waitUntil(test, function() return openIn("onlr.view", "nodes/lost.lua") end, 4), "a view shows a node file")
    for i = 1, 9000 do
      help.write("images/lost.txt", tostring(i))
    end
    os.remove("images/lost.txt")
    os.remove("nodes/lost.lua")
    check(waitUntil(test, function() return not openIn("onlr.view", "nodes/lost.lua") end, 6), "the view lets the lost file go")
    test.call("ecs.layout.close")
    settle(test)

    -- a node file that does not load, such as one with git's conflict marks, shows in its view with its error; a right click on it,
    -- Select all and Paste do nothing, and raise no error (DESIGN 4.2)
    test.click(at(56, 56))
    test.key("Ctrl+C")
    file = assert(io.open("nodes/start.lua", "wb"))
    file:write("<<<<<<< HEAD\n" .. start .. "=======\n" .. start .. ">>>>>>> other\n")
    file:close()
    -- the preview gets the text that fails too, so the view goes empty, not on with the nodes that the file no longer holds (DESIGN 12.2)
    local function redShows()
      return test.pixel(at(56, 56)) == "#FF0000"
    end
    local function waitFor(wanted)
      return waitUntil(test, function()
        return redShows() == wanted
      end, 4)
    end
    check(waitFor(false), "a node file that does not load empties its view")
    local errorsBefore = #test.errors()
    local ex, ey = at(300, 300)
    test.click(ex, ey, 3)
    waitUntil(test, function() return test.menu() ~= nil end, 2)
    test.key("Escape")
    test.click(ex, ey)
    test.key("Ctrl+A")
    test.key("Ctrl+V")
    test.wait()
    test.match(test.errors()[errorsBefore + 1], nil, "a node file that does not load raises nothing")
    file = assert(io.open("nodes/start.lua", "wb"))
    file:write(start)
    file:close()
    check(waitFor(true), "the file written again on disk shows again")

    -- an instance's change that names no node is marked in the inspector, which offers to clear it; an instance whose base does not
    -- load is a node with an error, and the rest of the file loads (DESIGN 9, 13.6)
    file = assert(io.open("nodes/start.lua", "wb"))
    file:write((start:gsub('%["p4rt00"%] = {', '["ghost"] = {\n            posX = 1,\n          },\n          ["p4rt00"] = {', 1)))
    file:close()
    settle(test)
    test.click(at(210, 50))
    local ghost
    waitUntil(test, function()
      ghost = test.panel(panelOf(test, "onlr.inspector")).test.rects["unused:ghost"]
      return ghost ~= nil
    end, 4)
    check(ghost, "the inspector marks the change that names no node")
    test.click(help.inspected(test, "unused:ghost"))
    save(test)
    check(read("nodes/start.lua") == start, "Clear takes the change out:\n" .. read("nodes/start.lua"))
    errorsBefore = #test.errors()
    file = assert(io.open("nodes/start.lua", "wb"))
    file:write((start:gsub('base = "nodes/part.lua"', 'base = "nodes/gone.lua"', 1)))
    file:close()
    settle(test)
    local rx, ry = row(4)
    test.click(rx, ry)
    test.match(chosen(), { "p4rt01" }, "the node hierarchy shows Part, whose base does not load, among the file's nodes")
    test.match(test.errors()[errorsBefore + 1], nil, "a base that does not load raises nothing")
    file = assert(io.open("nodes/start.lua", "wb"))
    file:write(start)
    file:close()
    settle(test)
    check(read("nodes/start.lua") == start, "the file is left as it was")
    check(waitUntil(test, function()
      return test.pixel(at(56, 56)) == "#FF0000"
    end, 10), "node A shows again after restoring start.lua")

    -- followPanel refreshes onlr.typeNames synchronously across multi-step History jumps that add/remove scripts (DESIGN 13.6)
    do
      local project = test.call("history.open", "onlr")
      local first = test.call("onlr.historyState").position
      new("images/coin.png", "Script", "jumptest")
      check(waitUntil(test, function()
        return help.exists("components/jumptest.lua") and has(test.call("onlr.typeNames"), "jumptest")
      end, 4), "New Script adds jumptest to onlr.typeNames")
      local afterNew = test.call("onlr.historyState").position
      test.call("history.goTo", project, first)
      check(not help.exists("components/jumptest.lua") and not has(test.call("onlr.typeNames"), "jumptest"),
        "history.goTo back before New Script drops jumptest from onlr.typeNames synchronously")
      test.call("history.goTo", project, afterNew)
      check(help.exists("components/jumptest.lua") and has(test.call("onlr.typeNames"), "jumptest"),
        "history.goTo forward restores jumptest in onlr.typeNames synchronously")
      test.call("history.goTo", project, first)
      settle(test)
    end

    help.noFault(test)
  end,
}
