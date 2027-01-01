-- The editor's test of the node hierarchy (DESIGN 16): instance changes, delete cleanup, duplication, selection history, hide/lock marks,
-- search, inline rename, drag reorder, Save as Node File, drag onto Files, Open Base and New variant.
-- Runs beside editortest.lua on a copy of the sample of its own.

local help = dofile("editorhelp.lua")
local read, check, panelOf, showTab, waitUntil, save = help.read, help.check, help.panelOf, help.showTab, help.waitUntil, help.save

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    local start, outer = read("nodes/start.lua"), read("nodes/outer.lua")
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
    local function waitText(needle, seconds)
      return help.waitText(test, needle, seconds)
    end

    help.ready(test)
    -- a drag goes where the pointer does, and not onto a line with another node, which editortest_lines.lua tests
    test.call("onlr.setSetting", "lines", false)
    help.waitTypes(test, { "thing", "onlr.shape" })
    test.call("onlr.pivotOwn")

    -- a node of an instance's base is changed by a change of the instance
    local x, y = at(208, 112)
    test.drag(x, y, x + 10, y + 20)
    waitText('["t1p000"] = {\n            posX = 10,\n            posY = 84,\n          },')
    save(test)
    local changed = read("nodes/start.lua")
    check(changed:find('%["t1p000"%] = {\n            posX = 10,\n            posY = 84,\n          },'), "the instance holds the change:\n" .. changed)
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "the change of the instance is undone, and its table with it")

    -- deleting a node clears what names it, in every node file, as one change
    x, y = at(136, 56)
    test.click(x, y)
    test.key("Delete")
    waitUntil(test, function() return not test.call("onlr.text", "nodes/start.lua"):find("bbbbbb", 1, true) end, 2)
    save(test)
    local deleted = read("nodes/start.lua")
    check(not deleted:find("bbbbbb"), "the node is gone, and the properties that named it:\n" .. deleted)
    check(deleted:find("speed = 25"), "the node's other values stay")
    local outerNow = read("nodes/outer.lua")
    check(not outerNow:find("bbbbbb"), "another file's change and property that named the node are gone:\n" .. outerNow)
    check(outerNow:find('%["p4rt01/t1p000"%]'), "its other change stays")
    test.key("Ctrl+Z")
    waitText("bbbbbb")
    save(test)
    check(read("nodes/start.lua") == start and read("nodes/outer.lua") == outer, "one undo puts both files back")
    -- undoing it opens a view of the file that the change was made in when none shows it, and not of the files that it kept right
    -- (DESIGN 13.6)
    local opened = false
    for _, panel in ipairs(test.panels()) do
      opened = opened or (panel.type == "onlr.view" and panel.title == "outer.lua")
    end
    check(not opened, "the undo opens no view of the other file that it changed")

    -- Ctrl+D duplicates the chosen node: the copy has a new id, and names what the first one names
    x, y = at(70, 70)
    test.click(x, y)
    test.key("Ctrl+D")
    waitUntil(test, function()
      local _, c = test.call("onlr.text", "nodes/start.lua"):gsub('name = "A"', "")
      return c == 2
    end, 2)
    save(test)
    local doubled = read("nodes/start.lua")
    local _, count = doubled:gsub('name = "A"', "")
    check(count == 2, "the node is there twice:\n" .. doubled)
    _, count = doubled:gsub('id = "aaaaaa"', "")
    check(count == 1, "the copy has an id of its own")
    _, count = doubled:gsub('target = "bbbbbb"', "")
    check(count == 2, "the copy names the node that the first one names")
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "the copy is undone")

    -- choosing is a record of the history, which marks no file unsaved: after A and then B are chosen, undo chooses A again,
    -- so Delete deletes A; and the copy that Duplicate chose is one record with the copy, so one undo takes both (DESIGN 13.6)
    test.click(x, y)
    local bx, by = at(136, 56)
    test.click(bx, by)
    test.match(test.panel(panelOf(test, "onlr.view")), { unsaved = false }, "choosing marks nothing unsaved")
    test.key("Ctrl+Z")
    test.key("Delete")
    waitUntil(test, function() return not test.call("onlr.text", "nodes/start.lua"):find('id = "aaaaaa"', 1, true) end, 2)
    save(test)
    deleted = read("nodes/start.lua")
    check(not deleted:find('id = "aaaaaa"') and deleted:find('id = "bbbbbb"'), "undo chose A again, which Delete deleted:\n" .. deleted)
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "the delete is undone")
    -- the undo chooses A again, as it was chosen before the delete; redo chooses nothing, and undo A again (DESIGN 13.6)
    test.match(chosen(), { "aaaaaa" }, "undo chooses the deleted node again")
    test.key("Ctrl+Y")
    test.match(chosen(), {}, "redo of the delete chooses nothing")
    test.key("Ctrl+Z")
    test.match(chosen(), { "aaaaaa" }, "and undo chooses it again")
    test.click(x, y)
    test.key("Ctrl+D")
    test.key("Ctrl+Z")
    -- Backspace deletes as Delete does (DESIGN 13.9)
    test.key("Backspace")
    save(test)
    deleted = read("nodes/start.lua")
    check(not deleted:find('id = "aaaaaa"'), "one undo took the copy and its choice, so A was chosen, and Backspace deleted it:\n" .. deleted)
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "the delete is undone")

    -- in the node hierarchy, a click chooses a node alone, Ctrl adds a node or takes it out, and Shift chooses the shown nodes from
    -- the last one clicked; the rows are Start, A, B and Part (DESIGN 13.4)
    local rx, ry = row(2)
    test.click(rx, ry)
    test.match(chosen(), { "aaaaaa" }, "a click chooses A")
    rx, ry = row(3)
    test.click(rx, ry, nil, "Ctrl")
    test.match(chosen(), { "bbbbbb", "aaaaaa" }, "Ctrl adds B")
    rx, ry = row(2)
    test.click(rx, ry, nil, "Ctrl")
    test.match(chosen(), { "bbbbbb" }, "Ctrl takes A out")
    rx, ry = row(4)
    test.click(rx, ry, nil, "Shift")
    check(#chosen() == 2 and chosen()[1] == "bbbbbb", "Shift chooses B and Part: " .. table.concat(chosen(), ", "))
    -- Shift+A adds every node under the chosen ones, Part's Tip too, and Ctrl+A chooses every node of the file (DESIGN 13.4)
    test.key("Shift+A")
    local function has(list, path)
      for _, p in ipairs(list) do
        if p == path then
          return true
        end
      end
    end
    local with = chosen()
    check(#with == 3 and has(with, "bbbbbb") and has(with, "p4rt01") and has(with, "p4rt01/t1p000"),
      "Shift+A chooses B, Part and Tip: " .. table.concat(with, ", "))
    test.key("Ctrl+A")
    local all = chosen()
    check(has(all, "aaaaaa") and has(all, "p4rt01/t1p000") and #all > #with, "Ctrl+A chooses every node: " .. table.concat(all, ", "))
    -- Duplicate takes the topmost of the chosen nodes, with all under them, once: with every node chosen that is Start, which is the file's
    -- first node and is not duplicated, so the file stays as it was, and A, B and Part are not copied apart from it
    test.key("Ctrl+D")
    test.wait()
    save(test)
    check(read("nodes/start.lua") == start, "Duplicate copies a chosen node's chosen children with it, not again:\n" .. read("nodes/start.lua"))

    -- a closed node above a chosen one is open while that is chosen, so its row shows, and the user's own open nodes stay as they are; after
    -- a click in the tree it closes once the pointer leaves the panel, so no row moves under it (DESIGN 13.4)
    local TIP = "p4rt01/t1p000"
    local function treeState()
      return test.panel(panelOf(test, "onlr.hierarchy")).test
    end
    local function rowShows()
      return has(treeState().shown, TIP)
    end
    check(rowShows() and not treeState().open.p4rt01, "Part is open while Tip is chosen with all, and not by the user")
    test.click(at(136, 56))
    test.match(chosen(), { "bbbbbb" }, "a click in the view chooses B")
    check(waitUntil(test, function() return not rowShows() end, 2), "Part closes once B is chosen in the view")
    test.click(at(208, 112))
    test.match(chosen(), { TIP }, "a click in the view chooses Tip")
    check(waitUntil(test, rowShows, 2), "Part opens for Tip, which was chosen in the view")
    test.match(treeState(), { lent = { p4rt01 = true } }, "for as long as it is chosen")
    -- a click in a test comes without a move, by which the panel knows that the pointer is over it
    test.move(row(3))
    test.click(row(3))
    test.match(chosen(), { "bbbbbb" }, "a click in the tree chooses B")
    check(rowShows(), "Part stays open while the pointer is over the tree")
    test.move(at(300, 300))
    check(waitUntil(test, function() return not rowShows() end, 2), "Part closes when the pointer leaves the tree")
    -- a node that is open for the choice closes by its arrow, and one that the user closes stays closed while what is in it is chosen
    test.click(at(208, 112))
    check(waitUntil(test, rowShows, 2), "Part opens again")
    local arrowX, arrowY = row(4)
    test.move(arrowX - 24, arrowY)
    test.click(arrowX - 24, arrowY)
    check(waitUntil(test, function() return not rowShows() end, 2), "a click on its arrow closes Part")
    -- an arrow chooses nothing, so the inspector stays at the node that the user works on, whose row a click on it in the view shows again
    test.match(chosen(), { TIP }, "Tip stays chosen in the closed Part")
    test.click(at(208, 112))
    check(waitUntil(test, rowShows, 2), "a click on the chosen Tip in the view opens Part")
    test.match(chosen(), { TIP }, "and keeps it chosen")
    test.click(row(4))
    test.call("onlr.choose", "nodes/start.lua", { "p4rt01", TIP }, false, false)
    check(waitUntil(test, rowShows, 2), "Part opens for a choice of both")
    test.key("Left")
    check(waitUntil(test, function() return not rowShows() end, 2), "Left closes Part, though Tip is chosen too")
    test.match(chosen(), { "p4rt01", TIP }, "and chooses nothing")
    test.wait(0.3)
    check(not rowShows(), "it stays closed")
    -- a search shows its own rows; its end shows the chosen node again, and so does F2, whose field must show
    test.call("onlr.choose", "nodes/start.lua", { TIP }, false, false)
    test.click(tree.x + 150, tree.y + 42)
    test.text("Start")
    test.key("Return")
    check(waitUntil(test, function() return not rowShows() end, 2), "a search for Start hides Tip")
    test.key("F2")
    check(waitUntil(test, rowShows, 2), "F2 ends the search and shows Tip's row, to type its name there")
    test.key("Escape")
    -- the tree scrolls to a node chosen elsewhere, also in a long list that builds only its rows in view
    local many = {}
    for i = 1, 60 do
      many[i] = { name = "N" .. i }
    end
    local made = help.act(test, "addNode", "nodes/start.lua", "bbbbbb", { name = "Many", children = many })
    check(made.ok, "60 nodes are added")
    test.wait()
    local ids = {}
    for id in test.call("onlr.text", "nodes/start.lua"):gmatch('id = "(%w+)",%s*name = "N%d+"') do
      ids[#ids + 1] = id
    end
    check(#ids == 60, "each has an id: " .. #ids)
    local function inTree(id)
      local eye = treeState().marks[id .. ":hidden"]
      return eye ~= nil and eye.y > 60 and eye.y + eye.height <= tree.height
    end
    for _, i in ipairs({ 60, 1, 45 }) do
      test.call("onlr.choose", "nodes/start.lua", { ids[i] }, false, false)
      check(waitUntil(test, function() return inTree(ids[i]) end, 2), "the tree scrolls to N" .. i)
    end
    test.click(tree.x + 150, tree.y + 42)
    test.text("N1")
    test.wait()
    test.key("Ctrl+A")
    test.key("Backspace")
    test.key("Return")
    check(waitUntil(test, function() return inTree(ids[45]) end, 2), "the end of a search shows the chosen node")
    test.call("onlr.choose", "nodes/start.lua", { "bbbbbb" }, false, false)
    check(waitUntil(test, function() return not has(treeState().shown, ids[45]) end, 2), "B and Many close when B itself is chosen")
    for _ = 1, 12 do
      if test.call("onlr.text", "nodes/start.lua"):find('"Many"', 1, true) then
        test.key("Ctrl+Z")
        test.wait()
      end
    end
    save(test)
    check(read("nodes/start.lua") == start, "the nodes are taken back:\n" .. read("nodes/start.lua"))

    -- as in every tree (OpenECS-std DESIGN 5), Right opens the chosen node and Left closes it: Part shows Tip under it
    test.move(at(300, 300))
    rx, ry = row(4)
    test.click(rx, ry)
    test.key("Right")
    test.match(test.panel(panelOf(test, "onlr.hierarchy")).test.open, { p4rt01 = true }, "Right opens Part")
    test.key("Left")
    check(not test.panel(panelOf(test, "onlr.hierarchy")).test.open.p4rt01, "Left closes it")
    test.wait(0.5)

    -- H hides the chosen node in the node view, and L locks it there: a click in the view chooses neither. The marks are the
    -- project's settings, not the node file's, and H and L again take them off (DESIGN 13.3, 13.4)
    local function settings()
      return read(".onlr/editor.lua")
    end
    rx, ry = row(2)
    test.click(rx, ry)
    test.key("H")
    waitUntil(test, function() return settings():find('hidden = {%s*%["nodes/start.lua"%] = {%s*aaaaaa = true') ~= nil end, 2)
    check(settings():find('hidden = {%s*%["nodes/start.lua"%] = {%s*aaaaaa = true'), "H hides A:\n" .. settings())
    local vx, vy = at(70, 70)
    test.click(vx, vy)
    test.match(chosen(), {}, "a hidden node is not chosen in the view: " .. table.concat(chosen(), ","))
    test.click(rx, ry)
    test.key("H")
    test.key("L")
    waitUntil(test, function() return settings():find('locked = {%s*%["nodes/start.lua"%] = {%s*aaaaaa = true') ~= nil end, 2)
    check(settings():find('locked = {%s*%["nodes/start.lua"%] = {%s*aaaaaa = true') and not settings():find("hidden = {%s*%["),
      "H shows A again, and L locks it:\n" .. settings())
    test.click(vx, vy)
    test.match(chosen(), {}, "a locked node is not chosen in the view")
    test.click(rx, ry)
    test.key("L")
    waitUntil(test, function() return not settings():find('aaaaaa = true', 1, true) end, 2)
    test.click(vx, vy)
    test.match(chosen(), { "aaaaaa" }, "an unlocked node is chosen again")
    -- each row has an eye and a lock at its end, which a click turns as H and L do, and which choose nothing; they are icons, as
    -- square as the row is high, not words
    local function markAt(id)
      local r = assert(test.panel(panelOf(test, "onlr.hierarchy")).test.marks[id], "the node hierarchy shows " .. id)
      return tree.x + r.x + r.width / 2, tree.y + r.y + r.height / 2
    end
    for _, mark in ipairs({ "hidden", "locked" }) do
      local r = test.panel(panelOf(test, "onlr.hierarchy")).test.marks["bbbbbb:" .. mark]
      check(r.width <= r.height + 1, "B's " .. mark .. " mark is an icon, " .. r.width .. " wide and " .. r.height .. " high")
    end
    test.click(markAt("bbbbbb:hidden"))
    waitUntil(test, function() return settings():find('hidden = {%s*%["nodes/start.lua"%] = {%s*bbbbbb = true') ~= nil end, 2)
    check(settings():find('hidden = {%s*%["nodes/start.lua"%] = {%s*bbbbbb = true'), "a click on B's eye hides it:\n" .. settings())
    test.match(chosen(), { "aaaaaa" }, "and chooses nothing")
    test.click(markAt("bbbbbb:hidden"))
    waitUntil(test, function() return not settings():find("bbbbbb = true", 1, true) end, 2)
    check(not settings():find("bbbbbb = true"), "another click shows it again:\n" .. settings())
    check(read("nodes/start.lua") == start, "the marks leave the node file as it was")

    -- the search shows the nodes whose name holds the text, and with t:, those with a component of a type: thing is on A, B
    -- and Part's Tip, so Start, A, B, Part and Tip show, opened
    test.click(tree.x + 150, tree.y + 42)
    test.text("t:thing")
    test.wait()
    rx, ry = row(5)
    test.click(rx, ry)
    test.match(chosen(), { "p4rt01/t1p000" }, "the search shows Tip, under Part, opened")
    test.click(tree.x + 150, tree.y + 42)
    test.key("Ctrl+A")
    test.key("Backspace")
    test.key("Return")
    test.wait()

    -- F2 renames the chosen node in its row, whose field has the whole name selected, and Return takes the name
    rx, ry = row(2)
    test.click(rx, ry)
    test.key("F2")
    test.wait()
    test.text("Lead")
    test.key("Return")
    waitText('name = "Lead"')
    save(test)
    check(read("nodes/start.lua") == start:gsub('name = "A"', 'name = "Lead"'), "F2 renames the node:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save(test)
    -- the menu shows the keys that run its entries, and Delete before Backspace, which deletes too
    test.click(rx, ry, 3)
    local keysOf = {}
    for _, entry in ipairs(test.menu() or {}) do
      keysOf[entry.label or ""] = entry.keys
    end
    for label, keys in pairs({ Rename = "F2", Delete = "Delete", Duplicate = "Ctrl+D", ["Select all"] = "Ctrl+A", ["Hide in Node view"] = "H" }) do
      check(keysOf[label] == keys, ("%s shows its key, and not %s"):format(label, tostring(keysOf[label])))
    end
    test.key("Escape")
    -- so does Rename in the node's menu
    test.click(rx, ry, 3)
    test.choose("Rename")
    test.wait()
    test.text("Head")
    test.key("Return")
    waitText('name = "Head"')
    save(test)
    check(read("nodes/start.lua") == start:gsub('name = "A"', 'name = "Head"'), "the menu renames the node:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save(test)
    -- Escape leaves the name as it was
    test.click(rx, ry)
    test.key("F2")
    test.wait()
    test.text("Gone")
    test.key("Escape")
    save(test)
    check(read("nodes/start.lua") == start, "Escape leaves the node's name:\n" .. read("nodes/start.lua"))

    -- a node dragged in the node hierarchy moves in the tree: onto the upper quarter of a row before that node, and onto its middle into it
    -- (DESIGN 13.4); each move is one change
    local fromX, fromY = row(3)
    local toX, toY = row(2)
    test.drag(fromX, fromY, toX, toY - 8)
    waitUntil(test, function()
      local t = test.call("onlr.text", "nodes/start.lua")
      local b, a = t:find('"bbbbbb"', 1, true), t:find('"aaaaaa"', 1, true)
      return b and a and b < a
    end, 2)
    save(test)
    local moved = read("nodes/start.lua")
    check(moved:find('"bbbbbb"', 1, true) < moved:find('"aaaaaa"', 1, true), "B moves before A:\n" .. moved)
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "the move is undone")
    fromX, fromY = row(2)
    toX, toY = row(3)
    test.drag(fromX, fromY, toX, toY)
    waitUntil(test, function()
      return test.call("onlr.text", "nodes/start.lua"):find('name = "B",.-children = {%s*{%s*id = "aaaaaa"') ~= nil
    end, 2)
    save(test)
    moved = read("nodes/start.lua")
    check(moved:find('name = "B",.-children = {%s*{%s*id = "aaaaaa"'), "A moves into B:\n" .. moved)
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "the move into B is undone")

    -- while a node is dragged, the tree marks where it lands, and never a landing inside the node itself: B held over A's middle draws a
    -- box around A, and Start held there, A's parent, draws none, so A's row differs between the two; it would be the same with a box in
    -- both (DESIGN 13.4)
    local ax, ay = row(2)
    local function held(i)
      local hx, hy = row(i)
      test.press(hx, hy)
      test.move(hx, hy + 12)
      test.move(ax, ay)
      local pixels = {}
      for px = tree.x + 2, tree.x + tree.width - 2 do
        pixels[#pixels + 1] = test.pixel(px, ay)
      end
      test.key("Escape")
      test.release(ax, ay)
      return pixels
    end
    local boxed, refused = held(3), held(1)
    local differs = false
    for i, pixel in ipairs(boxed) do
      differs = differs or pixel ~= refused[i]
    end
    check(differs, "a node held over its own child draws no box, as one held over another node does")
    save(test)
    check(read("nodes/start.lua") == start, "a drag that Escape ends moves nothing")
    test.wait(0.2)

    -- Save as Node File, the last entry of a node's menu in the node hierarchy that A can use, writes the node to a new node file named after it, and
    -- puts an instance of it in its place; Up goes round from the menu's first entry to its last
    test.click(at(70, 70))
    waitUntil(test, function() return chosen()[1] == "aaaaaa" end, 2)
    rx, ry = row(2)
    test.click(rx, ry, 3)
    test.key("Up")
    test.key("Return")
    waitUntil(test, function() return read("nodes/a.lua") ~= "" end, 2)
    local hero = read("nodes/a.lua")
    check(hero:find('id = "aaaaaa"') and hero:find("speed = 25"), "the new node file holds the node:\n" .. hero)
    check(not hero:find("bbbbbb"), "without the values that name a node outside it")
    -- the instance is chosen in the node's place, so a click on it is no change
    local instance = chosen()[1]
    test.click(at(70, 70))
    test.match(chosen(), { instance }, "the instance is chosen")
    save(test)
    local heldText = read("nodes/start.lua")
    check(heldText:find('base = "nodes/a.lua"'), "an instance is in the node's place:\n" .. heldText)
    check(heldText:find('%["aaaaaa"%] = {\n            components = {\n              thing = {\n                friend = "bbbbbb",\n                target = "bbbbbb",'),
      "and its change sets the values that name the node outside")
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start and read("nodes/a.lua") == "", "undoing it puts the node back, and deletes the new file")
    test.match(chosen(), { "aaaaaa" }, "and chooses the node again")
    -- wait past the 50 ms folder watch so a deletion from the undo itself never drops its redo record before Ctrl+Y
    test.wait(0.1)
    -- a redo writes it again, and an undo deletes it again (DESIGN 13.5)
    do
      local function becomes(key, text)
        for _ = 1, 3 do
          test.key(key)
          for _ = 1, 30 do
            if read("nodes/a.lua") == text then
              return true
            end
            test.wait(0.1)
          end
        end
        return false
      end
      check(becomes("Ctrl+Y", hero), "a redo writes the new file again:\n" .. read("nodes/a.lua"))
      check(becomes("Ctrl+Z", ""), "the undo deletes it again")
    end

    -- a node dragged onto the files panel is saved as a node file in the folder that it lands on, or in nodes/ when that folder is outside
    -- it, as Save as node file does, and an instance takes its place, as one change (DESIGN 13.5)
    do
      local filesRect = showTab(test, "files.tree", "console.log", 30)
      fromX, fromY = row(3)
      -- dropped on the tree's top, the project's folder, it goes to nodes/
      local choiceBefore = test.call("onlr.chosen")
      test.drag(fromX, fromY, filesRect.x + 60, filesRect.y + 49)
      waitUntil(test, function() return read("nodes/b.lua") ~= "" end, 2)
      save(test)
      check(read("nodes/b.lua") ~= "" and read("nodes/start.lua"):find('base = "nodes/b.lua"', 1, true),
        "B dropped on the files panel becomes nodes/b.lua, an instance in its place:\n" .. read("nodes/start.lua"))
      test.key("Ctrl+Z")
      save(test)
      check(read("nodes/start.lua") == start, "one change takes the drop back:\n" .. read("nodes/start.lua"))
      check(read("nodes/b.lua") == "", "the undo deletes nodes/b.lua")
      -- the undo opens no view of outer.lua, which the change kept right (DESIGN 13.6)
      for _, panel in ipairs(test.panels()) do
        check(not (panel.type == "onlr.view" and test.panel(panel.id).test.file == "nodes/outer.lua"), "the undo opens no view of outer.lua")
      end
      -- with A and B chosen, a drag of B saves each of them, as one change
      test.call("onlr.choose", "nodes/start.lua", { "aaaaaa", "bbbbbb" })
      test.wait(0.1)
      test.drag(fromX, fromY, filesRect.x + 60, filesRect.y + 49)
      waitUntil(test, function() return read("nodes/a.lua") ~= "" and read("nodes/b.lua") ~= "" end, 2)
      save(test)
      local both = read("nodes/start.lua")
      check(read("nodes/a.lua"):find('id = "aaaaaa"', 1, true) and read("nodes/b.lua"):find('id = "bbbbbb"', 1, true)
        and both:find('base = "nodes/a.lua"', 1, true) and both:find('base = "nodes/b.lua"', 1, true),
        "a drag of B with A chosen saves both, an instance in each one's place:\n" .. both)
      check(#chosen() == 2 and both:find('id = "' .. chosen()[1] .. '",\n      instance', 1, true) and both:find('id = "' .. chosen()[2] .. '",\n      instance', 1, true),
        "the instances are chosen in their place: " .. table.concat(chosen(), " "))
      test.key("Ctrl+Z")
      save(test)
      check(read("nodes/start.lua") == start and read("nodes/a.lua") == "" and read("nodes/b.lua") == "",
        "one change takes both back, and deletes their files:\n" .. read("nodes/start.lua"))
      -- what an instance in the saved node changes to name a node outside goes to the new instance too, as the new file has no such node
      test.call("onlr.moveNodes", "nodes/start.lua", { "p4rt01" }, "aaaaaa", 1)
      -- a chosen node goes with the chosen one that holds it, and is not saved apart
      test.call("onlr.choose", "nodes/start.lua", { "p4rt01", "aaaaaa" })
      test.wait(0.1)
      fromX, fromY = row(2)
      test.drag(fromX, fromY, filesRect.x + 60, filesRect.y + 49)
      waitUntil(test, function() return read("nodes/a.lua") ~= "" end, 2)
      check(read("nodes/a.lua"):find('id = "p4rt01"', 1, true) and read("nodes/part_2.lua") == "" and #chosen() == 2
        and chosen()[1] == chosen()[2] .. "/p4rt01", "Part goes with A, and both stay chosen: " .. table.concat(chosen(), " "))
      test.key("Ctrl+Z")
      waitUntil(test, function() return read("nodes/a.lua") == "" end, 2)
      help.act(test, "setProperty", "nodes/start.lua", { TIP }, "thing", "friend", "bbbbbb")
      test.call("onlr.saveAsNodeFile", "nodes/start.lua", { "aaaaaa" }, { "nodes/held.lua" })
      local after, new = test.call("onlr.text", "nodes/start.lua"), read("nodes/held.lua")
      check(after:find('["p4rt01/t1p000"] = {\n            components = {\n              thing = {\n                friend = "bbbbbb",', 1, true),
        "Tip still names B:\n" .. after)
      check(new:find('["p4rt00"] = {', 1, true) and not new:find("t1p000", 1, true), "and the new file holds nothing of that change:\n" .. new)
      for _ = 1, 4 do
        test.key("Ctrl+Z")
      end
      check(test.call("onlr.text", "nodes/start.lua") == start, "three changes and a choice take that back:\n" .. test.call("onlr.text", "nodes/start.lua"))
      test.wait(0.1)
      -- Dropping multiple scripts or multiple assets onto Hierarchy is one atomic undoable record (DESIGN 13.6)
      help.write("components/drop_a.lua", "return {}\n")
      help.write("components/drop_b.lua", "return {}\n")
      help.settle(test)
      help.waitTypes(test, { "drop_a", "drop_b" })
      local here = help.here(test)
      local ax, ay = row(2)
      test.dropFiles(ax, ay, { here .. "components/drop_a.lua", here .. "components/drop_b.lua" })
      check(waitUntil(test, function()
        local txt = test.call("onlr.text", "nodes/start.lua")
        return txt:find("drop_a = {", 1, true) ~= nil and txt:find("drop_b = {", 1, true) ~= nil
      end, 4), "dropping two scripts onto A adds both components:\n" .. test.call("onlr.text", "nodes/start.lua"))
      test.key("Ctrl+Z")
      check(waitUntil(test, function()
        return test.call("onlr.text", "nodes/start.lua") == start
      end, 4), "one Undo removes both dropped scripts:\n" .. test.call("onlr.text", "nodes/start.lua"))
      local rootX, rootY = row(1)
      test.dropFiles(rootX, rootY, { here .. "images/coin.png", here .. "nodes/part.lua" })
      check(waitUntil(test, function()
        local txt = test.call("onlr.text", "nodes/start.lua")
        local _, parts = txt:gsub('base = "nodes/part.lua"', "")
        return txt:find('image = "images/coin.png"', 1, true) ~= nil and parts >= 2
      end, 4), "dropping an image and a node file onto Start adds both children:\n" .. test.call("onlr.text", "nodes/start.lua"))
      test.key("Ctrl+Z")
      check(waitUntil(test, function()
        return test.call("onlr.text", "nodes/start.lua") == start
      end, 4), "one Undo removes both dropped children:\n" .. test.call("onlr.text", "nodes/start.lua"))
      os.remove("components/drop_a.lua")
      os.remove("components/drop_b.lua")
      help.settle(test)
      test.call("onlr.choose", choiceBefore.file, choiceBefore.paths)
    end

    -- Open Base, the last entry of an instance's menu in the node hierarchy, opens its base in a node view
    rx, ry = row(4)
    test.click(rx, ry, 3)
    test.key("Up")
    test.key("Return")
    local openedBase = waitUntil(test, function()
      for _, panel in ipairs(test.panels()) do
        if panel.type == "onlr.view" and test.panel(panel.id).title == "part.lua" then
          return true
        end
      end
      return false
    end, 2)
    check(openedBase, "Open Base opens part.lua")

    -- each node file keeps the nodes that the user opened in its tree, also while another file shows (DESIGN 13.4)
    local function shows(file)
      return waitUntil(test, function() return treeState().file == file end, 2)
    end
    check(shows("nodes/part.lua"), "the tree shows part.lua")
    test.call("onlr.openFile", "nodes/start.lua")
    check(shows("nodes/start.lua"), "the tree shows start.lua")
    test.click(row(4))
    test.key("Right")
    test.match(treeState().open, { p4rt01 = true }, "Right opens Part")
    test.call("onlr.openFile", "nodes/part.lua")
    check(shows("nodes/part.lua") and not treeState().open.p4rt01, "part.lua's tree has its own open nodes")
    test.call("onlr.openFile", "nodes/start.lua")
    check(shows("nodes/start.lua") and treeState().open.p4rt01, "Part is open again in start.lua's tree")

    -- New variant, in the menu of the empty space, makes a file, which is a change as any other: an undo takes the file back, and not the
    -- change before it, and a redo makes it again and shows it (DESIGN 13.6)
    help.act(test, "setField", "nodes/start.lua", { "bbbbbb" }, "posX", 77)
    local before = test.call("onlr.text", "nodes/start.lua")
    test.click(tree.x + 60, tree.y + tree.height - 20, 3)
    test.choose("New variant")
    check(shows("nodes/start_variant.lua"), "New variant makes nodes/start_variant.lua and shows it")
    check(read("nodes/start_variant.lua"):find('base = "nodes/start.lua"', 1, true), "an instance of start.lua:\n" .. read("nodes/start_variant.lua"))
    test.key("Ctrl+Z")
    check(waitUntil(test, function() return not help.exists("nodes/start_variant.lua") end, 2), "an undo takes the file away")
    check(test.call("onlr.text", "nodes/start.lua") == before, "and leaves the change before it")
    test.wait(0.3)
    check(treeState().file ~= "nodes/start_variant.lua", "no panel shows the file")
    test.key("Ctrl+Y")
    check(shows("nodes/start_variant.lua") and help.exists("nodes/start_variant.lua"), "a redo makes it again and shows it")

    help.noFault(test)
  end,
}
