-- A part of the editor's test (DESIGN 16): what a file that is deleted, or moved out of its kind's folder, leaves. An instance whose base is gone
-- shows so and stays as it is, in its file and in a file that holds an instance of that one; a panel that showed the file shows it again once an undo
-- brings it back, unless it showed another by then; and the inspector and the viewer follow a file on disk (DESIGN 13.4 to 13.7).

local help = dofile("editorhelp.lua")
local check, panelOf, waitUntil, settle = help.check, help.panelOf, help.waitUntil, help.settle
local START, OUTER, PART, GRAPH = "nodes/start.lua", "nodes/outer.lua", "nodes/part.lua", "ira-scripts/steps.lua"

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    help.waitTypes(test, { "thing", "onlr.shape" })
    -- with Own place, the move gizmo sits at a node's corner, leaving its middle pixel as it is
    test.call("onlr.pivotOwn")
    help.showTab(test, "files.tree", "console.log", 30)
    local start = help.read(START)
    local viewId, tree = panelOf(test, "onlr.view"), test.rect(panelOf(test, "onlr.hierarchy"))
    -- a second view beside it makes tabs of them, so its place is read each time
    local function at(x, y)
      local view = test.rect(viewId)
      return view.x + x + 40, view.y + y + 40
    end
    local function row(i)
      return tree.x + 60, tree.y + 71 + 21 * (i - 1)
    end
    local function inspected()
      return test.panel(panelOf(test, "onlr.inspector")).test
    end
    -- the inspector shows a row, or shows it no more
    local function shows(id, wanted, what)
      check(waitUntil(test, function() return (inspected().rects[id] ~= nil) == wanted end, 4), what)
    end
    -- the choices since the delete are undone before it
    local function undoBrings(path)
      for _ = 1, 10 do
        test.key("Ctrl+Z")
        if waitUntil(test, function() return help.exists(path) end, 0.3) then
          break
        end
      end
      check(help.exists(path), "an undo brings " .. path .. " back")
      settle(test)
    end

    -- Part's base goes: the view draws Part no more, and the inspector goes from the deleted file to the chosen node, whose values nobody knows
    test.call("onlr.choose", START, { "p4rt01" })
    shows("p4rt01:posX", true, "the inspector shows Part's values")
    test.match(test.pixel(at(216, 56)), "#0000FF", "the view draws Part")
    help.deleteFile(test, PART)
    check(waitUntil(test, function() return test.pixel(at(216, 56)) ~= "#0000FF" end, 4), "the view draws the nodes of a deleted base no more")
    shows("openBase", true, "the inspector shows the chosen node in place of the deleted file")
    check(inspected().file == nil and not inspected().rects["p4rt01:posX"], "and no values, as its base has them")
    test.screenshot("deleted-base.png")

    -- nothing changes it: not the arrow keys, nor a drag that moves another node with it, nor a drop into it, nor a service, which says why
    test.click(at(300, 300))
    test.call("onlr.choose", START, { "p4rt01" })
    test.key("Right")
    check(test.call("onlr.text", START) == start, "the arrow keys leave it")
    test.call("onlr.choose", START, { "aaaaaa", "p4rt01" })
    shows("aaaaaa:posX", true, "with a node beside it, the inspector shows that one's values")
    local x, y = at(56, 56)
    test.drag(x, y, x + 32, y)
    check(help.waitText(test, "posX = 72,"), "a drag moves the other node:\n" .. test.call("onlr.text", START))
    check(test.call("onlr.text", START) == (start:gsub("posX = 40,", "posX = 72,", 1)), "and leaves the instance:\n" .. test.call("onlr.text", START))
    test.key("Ctrl+Z")
    check(waitUntil(test, function() return test.call("onlr.text", START) == start end, 2), "an undo takes the move back")
    local toX, toY = row(4)
    local fromX, fromY = row(3)
    test.drag(fromX, fromY, toX, toY)
    test.wait(0.2)
    check(test.call("onlr.text", START) == start, "no node goes into it:\n" .. test.call("onlr.text", START))
    test.click(toX, toY, 3)
    waitUntil(test, function() return test.menu() ~= nil end, 2)
    local dim = {}
    for _, entry in ipairs(test.menu() or {}) do
      dim[entry.label] = not entry.enabled
    end
    test.match(dim, { ["Add child"] = true, Rename = true, ["Open base"] = true, Duplicate = false, Delete = false }, "its menu offers what can be done")
    test.key("Escape")
    test.match(help.act(test, "setField", START, "p4rt01", "posX", 5),
      { ok = false, error = "Node p4rt01 cannot be changed: nodes/part.lua, its base, does not load." }, "setField refuses it")
    test.match(help.act(test, "addNode", START, "p4rt01", { name = "Child" }),
      { ok = false, error = "Nothing goes into this instance while nodes/part.lua does not load." }, "and so does addNode")

    -- the instance itself, which start.lua holds, is duplicated, moved in the tree and deleted as any node
    local function changes(what, act, holds)
      test.call("onlr.choose", START, { "p4rt01" })
      act()
      check(waitUntil(test, function() return holds(test.call("onlr.text", START)) end, 2), what .. ":\n" .. test.call("onlr.text", START))
      test.key("Ctrl+Z")
      check(waitUntil(test, function() return test.call("onlr.text", START) == start end, 2), "an undo takes it back: " .. what)
    end
    test.click(row(4))
    changes("a duplicate", function() test.key("Ctrl+D") end, function(text) return select(2, text:gsub('base = "nodes/part.lua"', "")) == 2 end)
    changes("a move in the tree", function()
      local x1, y1 = row(4)
      local x2, y2 = row(2)
      test.drag(x1, y1, x2, y2 - 8)
    end, function(text) return text:find('id = "p4rt01"', 1, true) < text:find('id = "aaaaaa"', 1, true) end)
    changes("a delete", function() test.key("Delete") end, function(text) return not text:find("p4rt01", 1, true) end)
    help.noFault(test)

    -- an instance of start.lua changes a node of the file that is gone, which is no change of a node that nobody has, so nothing offers to clear it
    test.call("onlr.openFile", OUTER)
    test.call("onlr.choose", OUTER, { "h0ld01" })
    shows("h0ld01:posX", true, "an instance whose own base loads shows its values")
    settle(test)
    check(not inspected().rects["unused:p4rt01/t1p000"], "and no error of its change of a node in the deleted file")
    undoBrings(PART)
    test.call("onlr.openFile", START)
    check(waitUntil(test, function() return test.pixel(at(216, 56)) == "#0000FF" end, 6), "the view draws Part again")
    test.call("onlr.choose", START, { "p4rt01" })
    shows("p4rt01:posX", true, "and the inspector shows its values")

    -- what a node view and the node hierarchy show, of all their files
    local function shown()
      local files = {}
      for _, panel in ipairs(test.panels()) do
        if panel.type == "onlr.view" and panel.workspace == 1 then
          files[#files + 1] = test.panel(panel.id).test.file or "none"
        end
      end
      table.sort(files)
      local hierarchy = test.panel(panelOf(test, "onlr.hierarchy")).test
      return { files = files, tree = hierarchy.file or "none", chosen = hierarchy.chosen }
    end
    local function shownIs(wanted, what)
      waitUntil(test, function() return pcall(test.match, shown(), wanted) end, 4)
      test.match(shown(), wanted, what)
    end
    test.call("onlr.openFile", OUTER)
    test.call("onlr.choose", OUTER, { "h0ld01" })
    shownIs({ files = { OUTER, START }, tree = OUTER, chosen = { "h0ld01" } }, "a view shows outer.lua")
    help.deleteFile(test, OUTER)
    shownIs({ files = { START, "none" }, tree = "none" }, "its view and the hierarchy show it no more")
    undoBrings(OUTER)
    shownIs({ files = { OUTER, START }, tree = OUTER, chosen = { "h0ld01" } }, "and show it again, with its chosen node")
    help.deleteFile(test, OUTER)
    test.call("onlr.openFile", PART)
    shownIs({ files = { PART, START } }, "the empty view takes another file")
    help.showTab(test, "files.tree", "console.log", 30)
    undoBrings(OUTER)
    shownIs({ files = { PART, START } }, "and keeps it")
    -- a node file is one by its folder, so a view lets go of one that moves out of nodes/ as of one that is gone (13.7)
    test.call("onlr.choose", PART, { "t1p000" })
    test.call("onlr.save")
    for _, to in ipairs({ "shared/part.lua", "tilesets/part.lua", "ira-scripts/part.lua" }) do
      check(help.act(test, "renameFile", PART, to).ok, PART .. " moves to " .. to)
      shownIs({ files = { START, "none" }, tree = "none" }, "a view shows " .. to .. " no more")
      test.call("onlr.undo")
      shownIs({ files = { PART, START }, tree = PART, chosen = { "t1p000" } }, "until it is back from " .. to)
    end

    -- a graph's panel does as a node view does
    local function graphs()
      local files = {}
      for _, panel in ipairs(test.panels()) do
        local file = panel.type == "onlr.graph" and test.panel(panel.id).test.file
        files[#files + 1] = file or nil
      end
      return table.concat(files, " ")
    end
    help.makeFolder(test, "ira-scripts")
    help.write(GRAPH, "return {\n  format = 1,\n  blocks = {},\n}\n")
    settle(test)
    test.call("onlr.openGraph", GRAPH)
    check(waitUntil(test, function() return graphs() == GRAPH end, 4), "a panel shows the graph: " .. graphs())
    test.key("Alt+W")
    test.key("1")
    help.deleteFile(test, GRAPH)
    check(waitUntil(test, function() return graphs() == "" end, 4), "and shows it no more: " .. graphs())
    undoBrings(GRAPH)
    check(waitUntil(test, function() return graphs() == GRAPH end, 4), "until it is back: " .. graphs())
    for _, to in ipairs({ "tilesets/steps.lua", "nodes/steps.lua", "shared/steps.lua", "ira-shaders/steps.lua" }) do
      check(help.act(test, "renameFile", GRAPH, to).ok, GRAPH .. " moves to " .. to)
      check(waitUntil(test, function() return graphs() == "" end, 4), "a panel of ira-scripts shows " .. to .. " no more: " .. graphs())
      test.call("onlr.undo")
      check(waitUntil(test, function() return graphs() == GRAPH end, 4), "until it is back from " .. to .. ": " .. graphs())
    end

    -- a script that the viewer shows is read again when a code editor saves it: its second page's line numbers come; and it shows no more when its
    -- folder goes, of which the disk tells nothing but the folder (13.6)
    local viewer = test.rect(panelOf(test, "viewer.file"))
    local function lower()
      local least = 255
      for px = viewer.x + 8, viewer.x + 40 do
        for py = viewer.y + viewer.height - 40, viewer.y + viewer.height - 16, 2 do
          least = math.min(least, 255 - tonumber(test.pixel(px, py):sub(2, 3), 16))
        end
      end
      return least
    end
    help.makeFolder(test, "components/seen")
    help.write("components/seen/shown.lua", "return {}\n")
    settle(test)
    test.call("viewer.show", help.here(test) .. "components/seen/shown.lua")
    test.wait(0.3)
    local empty = lower()
    help.write("components/seen/shown.lua", ("-- a line\n"):rep(100) .. "return {}\n")
    check(waitUntil(test, function() return lower() < empty - 40 end, 4), "the viewer shows the file as it is on disk now")
    assert(os.rename("components/seen", "seen.away"))
    check(waitUntil(test, function() return lower() >= empty end, 4), "and no more of it once its folder is gone")
    help.noFault(test)
  end,
}
