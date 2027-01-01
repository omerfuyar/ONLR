-- The editor's test (DESIGN 16): startup, packages, layout, title-bar menus, Search everything, shader values, sandboxing and session.
-- Each editortest_<part>.lua runs beside it on a copy of the sample of its own, such as build/tests/work/editor-nodeview/.

local help = dofile("editorhelp.lua")
local read, check, panelOf, waitUntil, save = help.read, help.check, help.panelOf, help.waitUntil, help.save

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    -- the editor starts with no warning of fs in the console, as a listed folder that is not there gives (DESIGN 13.11)
    test.match((test.panel(panelOf(test, "console.log")).test.sources or {}).fs, nil, "the editor lists no folder that is not there")

    -- ONLR's packages, which the editor reads to offer a newer one (DESIGN 11.2): each has its own version, and one that wraps a library,
    -- which its library/ holds, or ports a library's shaders, as moonshine's effects, names the library's version, source and licence
    -- in library; the engine wraps none
    for _, name in ipairs({ "anim8", "astar", "audio", "baton", "binser", "bump", "flux", "moonshine", "onlr", "particles", "physics", "shadows", "smiti18n", "statemachine", "suit", "tick" }) do
      local text = read("../../../../packages/" .. name .. "/manifest.lua")
      local chunk = load(text, name, "t", {})
      local ok, manifest = pcall(assert(chunk, name .. "'s manifest loads"))
      check(ok and type(manifest) == "table" and manifest.name == name and manifest.source == nil, name .. "'s manifest")
      check(type(manifest.version) == "string" and manifest.version:match("^%d+%.%d+%.%d+$"), name .. "'s version is the package's own")
      local wraps = name ~= "onlr" and (read("../../../../packages/" .. name .. "/init.lua") ~= "" or read("../../../../packages/" .. name .. "/library/ONLR.md") ~= "")
      check((manifest.library ~= nil) == wraps, name .. (wraps and " names its library" or " names no library"))
      check(not wraps or (manifest.library.version and manifest.library.source and manifest.library.license), name .. "'s library")
    end
    -- the link's two ends write and read messages with one file, runner/wire.lua, so they never write them each in its own way
    -- (DESIGN 12.2)
    for _, name in ipairs({ "link.lua", "runner/link.lua" }) do
      local text = read("../../../../plugins/onlr/" .. name)
      check(text:find("wire.lua", 1, true) or text:find('part("wire")', 1, true), name .. " loads wire.lua")
      check(not text:find("function link.write", 1, true) and not text:find('"^(%d+) (%d+)', 1, true), name .. " writes no message itself")
    end

    local view = test.rect(panelOf(test, "onlr.view"))
    help.ready(test)
    help.waitTypes(test, { "thing", "onlr.shape" })
    test.match(test.panel(panelOf(test, "onlr.view")), { title = "start.lua", unsaved = false })
    -- the editor keeps its session, so it starts again with this project, its panels and their locks (DESIGN 13.2)
    test.match(test.setting("ecs.keepSession"), true, "the editor keeps its session")
    -- a new console shows the game's prints, which are info: OpenECS-std's console starts at Warning, and the preset sets Info (DESIGN 12.1, 13.1)
    test.match(test.setting("console.show"), "Info", "the console starts at Info")
    -- the pivot starts at Own middle (DESIGN 13.3)
    test.match(test.call("onlr.setting", "pivot"), "bounds", "the pivot starts at Own middle")
    local kept = test.session().pluginState.onlr.state
    check(kept.folder and kept.folder:find("editor/$"), "the session holds the project: " .. tostring(kept.folder))
    -- the projects opened last are ONLR's own, in its data folder, not the session's, so a project's session keeps them (DESIGN 13.2)
    check(test.call("onlr.recent")[1] == kept.folder and kept.recent == nil, "the projects opened last: " .. tostring(test.call("onlr.recent")[1]))

    -- the title bar holds the editor's menus, then the core's Panel and Window, and one button, the search's box at the right: Play,
    -- Pause and Step are in the Game bar (DESIGN 13.2, 13.8)
    local parts = {}
    for _, part in ipairs(test.titleBar()) do
      if part.kind == "menu" or part.kind == "button" then
        parts[#parts + 1] = { kind = part.kind, label = part.label, rect = part.rect }
      end
    end
    test.match(#parts, 6, "the title bar has its five menus and the search's box")
    test.match(parts, {
      { kind = "menu", label = "File" }, { kind = "menu", label = "Edit" }, { kind = "menu", label = "Game" },
      { kind = "menu", label = "Panel" }, { kind = "menu", label = "Window" },
      { kind = "button", label = "Search everything" },
    })
    -- the menus' entries have short names (similar to Unity): Undo and Redo, not the history's descriptions, and the Game menu's names say
    -- what they act on
    local function menuLabels(part)
      test.click(part.rect.x + part.rect.width / 2, part.rect.y + part.rect.height / 2)
      waitUntil(test, function() return test.menu() ~= nil end, 2)
      local labels = {}
      for _, entry in ipairs(test.menu() or {}) do
        labels[#labels + 1] = entry.label
      end
      test.key("Escape")
      waitUntil(test, function() return test.menu() == nil end, 2)
      return table.concat(labels, ", ")
    end
    local edit, game = menuLabels(parts[2]), menuLabels(parts[3])
    check(edit:find("^Undo, Redo, Copy"), "the Edit menu starts with Undo and Redo: " .. edit)
    check(game:find("Play this node", 1, true) and game:find("Restart LÖVE link", 1, true), "the Game menu: " .. game)
    do
      -- Panel lists the panel types in a submenu for each folder, onlr then std, and in each by category, with a bullet on each type
      -- open in the current workspace; Window holds the layout's entries alone (DESIGN 13.1, 13.2)
      local function entries()
        local byLabel, order = {}, {}
        for i, entry in ipairs(test.menu() or {}) do
          byLabel[entry.label] = { at = i, keys = entry.keys }
          order[#order + 1] = entry.label
        end
        return byLabel, table.concat(order, ", ")
      end
      test.click(parts[4].rect.x + parts[4].rect.width / 2, parts[4].rect.y + parts[4].rect.height / 2)
      waitUntil(test, function() return test.menu() ~= nil end, 2)
      local _, folders = entries()
      test.choose("onlr")
      local _, categories = entries()
      test.choose("Node")
      local node, nodes = entries()
      test.key("Escape")
      test.choose("Project")
      local project, projects = entries()
      for _ = 1, 3 do
        test.key("Escape")
      end
      waitUntil(test, function() return test.menu() == nil end, 2)
      check(folders == "onlr, std", "the Panel menu's folders: " .. folders)
      check(categories == "Animation, Graphs, Node, Project, Sound, Tiles, Toolbars", "ONLR's categories: " .. categories)
      check(nodes == "Frame times, Game, Inspector, Node hierarchy, Node view, Parts, Screens, Search" and projects == "Export, Packages, Project settings, Start",
        "Node's and Project's panels: " .. nodes .. "; " .. projects)
      check(node.Inspector.keys == "\u{2022}" and project["Project settings"].keys == nil, "open panel types in Node are marked with a bullet")
      local window = menuLabels(parts[5])
      check(not window:find("Project settings", 1, true) and not window:find("Export", 1, true), "the Window menu: " .. window)
    end
    -- the preset puts the asset viewer under the inspector, in the same column
    local inspector, viewer = test.rect(panelOf(test, "onlr.inspector")), test.rect(panelOf(test, "viewer.file"))
    check(math.abs(viewer.x - inspector.x) < 2 and viewer.y > inspector.y + inspector.height - 2, "the asset viewer is under the inspector")
    -- the Edit workspace as the owner drew it (DESIGN 13.1): the hierarchy, 290 of 2000, at the left; Transform and Game side by side in a
    -- row of 40 over the node view; the files and the console under both; Action, the inspector and the viewer, 440 of 2000, at the right
    do
      local function rectOf(type)
        return test.rect(panelOf(test, type))
      end
      local function hidden(type)
        return not pcall(test.rect, panelOf(test, type))
      end
      local hierarchy, transform, gameBar, viewRect, files, action = rectOf("onlr.hierarchy"), rectOf("onlr.transform"), rectOf("onlr.game"),
        rectOf("onlr.view"), rectOf("files.tree"), rectOf("onlr.action")
      local overlays = rectOf("onlr.overlays")
      -- the columns keep the owner's proportions of 2000 across, 290, 1270 and 440, at the preset's 1920
      local across = hierarchy.width + transform.width + gameBar.width + overlays.width + inspector.width
      check(math.abs(hierarchy.width / across - 0.145) < 0.01 and math.abs(inspector.width / across - 0.22) < 0.01
        and action.width == inspector.width, "the columns' widths: " .. hierarchy.width .. ", " .. inspector.width)
      check(transform.height == 40 and gameBar.height == 40 and transform.y == gameBar.y and gameBar.x > transform.x + transform.width - 2,
        "Transform and Game share a row of 40")
      check(overlays.height == 40 and overlays.y == gameBar.y and overlays.x > gameBar.x + gameBar.width - 2, "Overlays is at the Game bar's right")
      check(viewRect.y >= transform.y + 40 and math.abs(viewRect.x - transform.x) < 2, "the node view is under them")
      check(files.y >= viewRect.y + viewRect.height and files.y >= hierarchy.y + hierarchy.height and math.abs(files.x - hierarchy.x) < 2
        and files.x + files.width >= viewRect.x + viewRect.width - 2, "the files panel is under the hierarchy and the node view, across both")
      check(hidden("console.log") and hidden("history.list"), "the console and the history are tabs behind the files and the inspector")
      check(action.y + action.height <= inspector.y + 1 and math.abs(action.height - 40) <= 1, "Action is over the inspector: " .. action.height)
    end
    help.closeViewer(test)
    -- opening a project that lacks LÖVE's definitions, as the sample does, gives it them, for a code editor
    check(read(".onlr/love2d/love.lua"):find("---@class love", 1, true), "the project holds LÖVE's definitions")

    local function chosen()
      return test.panel(panelOf(test, "onlr.hierarchy")).test.chosen
    end

    -- Ctrl+K opens the search over everything in the palette (DESIGN 13.8): "tip" finds part.lua's node Tip first, and Return opens
    -- its file, chooses it and closes the palette; "marker:load" finds the function that the marker script defines, at its line
    test.key("Ctrl+K")
    waitUntil(test, function() return test.call("onlr.paletteShown") ~= nil end, 2)
    test.text("tip")
    waitUntil(test, function()
      local p = test.call("onlr.paletteShown")
      return p and p.shown and p.shown[1] == "Node Tip nodes/part.lua"
    end, 2)
    local found = test.call("onlr.paletteShown").shown
    check(found[1] == "Node Tip nodes/part.lua", "the search finds Tip: " .. tostring(found[1]))
    test.key("Return")
    waitUntil(test, function() return test.call("onlr.paletteShown") == nil and chosen()[1] == "t1p000" end, 2)
    test.match(chosen(), { "t1p000" }, "Return chooses Tip")
    check(test.call("onlr.paletteShown") == nil, "Return closes the palette")
    -- the files panel follows: it chooses the node file of what is chosen (DESIGN 13.7)
    test.match(test.panel(panelOf(test, "files.tree")).test, { selected = "nodes/part.lua", dir = "nodes/" }, "the files panel shows part.lua in its grid")
    -- the title bar's box at its right, before the window's buttons, shows the keys; a click opens the palette below it, empty, with
    -- what was opened last, and Escape closes it
    do
      local items = test.titleBar()
      local box, boxAt, minimize
      for i, item in ipairs(items) do
        if item.look == "field" then
          box, boxAt = item, i
        elseif item.label == "minimize" then
          minimize = i
        end
      end
      test.match({ box and box.label, box and box.keys, box and box.side }, { "Search everything", "Ctrl+K", "right" }, "the title bar's search box")
      check(boxAt and minimize and boxAt < minimize, "the search box is before the window's buttons")
      check(math.abs(box.rect.width - 260) < 0.5, "the preset makes the box 260 wide: " .. box.rect.width)
      test.click(box.rect.x + box.rect.width / 2, box.rect.y + box.rect.height / 2)
      waitUntil(test, function() return test.call("onlr.paletteShown") ~= nil and test.popup(1) ~= nil end, 2)
      local palette = test.popup(1)
      check(palette.y >= box.rect.y + box.rect.height - 1, "the palette opens below the box")
      test.match(test.call("onlr.paletteShown"), { query = "", shown = { "Node Tip nodes/part.lua" } }, "the empty palette shows what was opened last")
      test.key("Escape")
      waitUntil(test, function() return test.call("onlr.paletteShown") == nil end, 2)
      check(test.call("onlr.paletteShown") == nil, "Escape closes the palette")
      -- without the title bar, the palette opens at the middle of the window's top, which the preset opens 1920 wide
      test.setSetting("ecs.titleBar", false)
      test.wait(0.1)
      test.key("Ctrl+K")
      waitUntil(test, function() return test.popup(1) ~= nil end, 2)
      palette = test.popup(1)
      check(palette.y < 2 and math.abs(palette.x + palette.width / 2 - 960) < 2, ("the palette at the window's top: %s, %s"):format(palette.x, palette.y))
      test.key("Escape")
      test.setSetting("ecs.titleBar", nil)
      test.wait(0.1)
    end
    test.key("Ctrl+K")
    waitUntil(test, function() return test.call("onlr.paletteShown") ~= nil end, 2)
    test.text("marker:load")
    waitUntil(test, function()
      local p = test.call("onlr.paletteShown")
      return p and p.shown and p.shown[1] == "Function Marker:load components/marker.lua:8"
    end, 2)
    found = test.call("onlr.paletteShown").shown
    check(found[1] == "Function Marker:load components/marker.lua:8", "the search finds the function: " .. tostring(found[1]))
    test.key("Escape")
    waitUntil(test, function() return test.call("onlr.paletteShown") == nil end, 2)
    -- a function that is a value, of a table or of a local, is found by its name too; the closest results come first (DESIGN 13.8): the
    -- name itself, then those that start with what is typed, then those that hold it, whatever the order of their files and lines
    help.write("moves.lua", "local Moves = {}\n\nMoves.walkFar = function() end\nlocal walkNear = function() end\nlocal tipOver = function() end\n"
      .. "Moves.near = walkNear\nMoves.over = tipOver\n\nreturn Moves\n")
    test.wait(1)
    test.key("Ctrl+K")
    waitUntil(test, function() return test.call("onlr.paletteShown") ~= nil end, 2)
    local function firstTwo(query, wanted)
      test.key("Ctrl+A")
      test.text(query)
      local function shown()
        local p = test.call("onlr.paletteShown")
        return table.concat(p and p.shown or {}, ", ", 1, math.min(2, #(p and p.shown or {})))
      end
      waitUntil(test, function() return shown() == wanted end, 4)
      check(shown() == wanted, "the first results of " .. query .. ": " .. shown())
    end
    firstTwo("walk", "Function walkNear moves.lua:4, Function Moves.walkFar moves.lua:3")
    test.key("Down")
    waitUntil(test, function() return test.call("onlr.paletteShown").selected == 2 end, 2)
    firstTwo("TIP ", "Node Tip nodes/part.lua, Function tipOver moves.lua:5")
    check(test.call("onlr.paletteShown").selected == 1, "typing chooses the first again")
    test.key("Escape")
    waitUntil(test, function() return test.call("onlr.paletteShown") == nil end, 2)
    help.remove(test, "moves.lua")
    test.wait(0.3)
    test.click(view.x + 5, view.y + view.height - 5)
    test.wait()

    -- a shader's values (DESIGN 6.7, 12.5): the inspector shows a row for each value that the GLSL file declares, as the preview
    -- read it: amount a number with a slider, of its note's range, and tint a colour, by its note. The file works on a computer
    -- and fails as GLSL ES, so the rows show a warning. A typed value goes into the node file, and an undo takes it out
    local shaded = read("nodes/shaded.lua")
    test.key("Ctrl+K")
    waitUntil(test, function() return test.call("onlr.paletteShown") ~= nil end, 2)
    test.text("shaded")
    waitUntil(test, function()
      local p = test.call("onlr.paletteShown")
      return p and p.shown and p.shown[1] and p.shown[1]:find("Shaded", 1, true) ~= nil
    end, 2)
    test.key("Return")
    waitUntil(test, function() return chosen()[1] == "sh4d00" end, 2)
    test.match(chosen(), { "sh4d00" }, "the search chooses Shaded")
    local values = "sh4d00:onlr.shader:passes#1.values"
    local function shown(id)
      return test.panel(panelOf(test, "onlr.inspector")).test.rects[id] ~= nil
    end
    -- the list of passes and each pass start folded, and open at a click on their headings (DESIGN 13.4)
    check(waitUntil(test, function()
      return shown("sh4d00:onlr.shader:passes:heading")
    end, 10), "the inspector shows the shader's passes")
    help.fold(test, "sh4d00:onlr.shader:passes")
    help.fold(test, "sh4d00:onlr.shader:passes#1")
    check(waitUntil(test, function()
      return shown(values .. ".amount")
    end, 10), "the inspector shows the shader's values")
    check(shown(values .. ".amount:slide") and shown(values .. ".tint:pick"), "amount has a slider, and tint a colour")
    check(shown(values .. ":warning"), "a shader that fails as GLSL ES shows a warning")
    help.typeInto(test, values .. ".amount", "0.25")
    check(read("nodes/shaded.lua"):find("amount = 0.25,", 1, true), "a typed value goes into the node file:\n" .. read("nodes/shaded.lua"))
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/shaded.lua") == shaded, "and its undo takes it out")
    -- Panel's Search opens the Search panel, which stays open, and shows what was opened last too, the newest first
    test.call("onlr.search")
    waitUntil(test, function() return help.hasPanel(test, "onlr.search") end, 2)
    found = test.panel(panelOf(test, "onlr.search")).test.shown
    test.match({ found[1], found[2] }, { "Node Shaded nodes/shaded.lua", "Node Tip nodes/part.lua" }, "the Search panel shows what was opened last")
    test.call("ecs.layout.close")
    waitUntil(test, function() return not help.hasPanel(test, "onlr.search") end, 2)

    -- a node file's getmetatable gives nothing for a text, so the file cannot reach the strings' table, which is the editor's
    -- string, and change it for the whole editor (DESIGN 4.1)
    local upper, partBefore = string.upper, read("nodes/part.lua")
    local function writePart(text)
      local part = assert(io.open("nodes/part.lua", "wb"))
      part:write(text)
      part:close()
      test.wait(1)
    end
    writePart('local strings = getmetatable("")\nif strings then strings.__index.upper = nil end\n' .. partBefore)
    local spoiled = string.upper == nil
    string.upper = upper
    writePart(partBefore)
    check(not spoiled, "a node file changes nothing of the editor's string")

    help.noFault(test)

    -- the session keeps what the panels read back alone, no test's data, such as the elements' rectangles or the Git panel's history,
    -- which their testState gives (OpenECS DESIGN 4.1)
    local function testData(value, path)
      if type(value) ~= "table" then
        return nil
      end
      for key, inner in pairs(value) do
        if key == "rects" or key == "history" or key == "marks" or key == "tiles" then
          return path .. "." .. tostring(key)
        end
        local foundData = testData(inner, path .. "." .. tostring(key))
        if foundData then
          return foundData
        end
      end
    end
    test.match(testData(test.session().workspaces, "workspaces"), nil, "the session keeps no test's data")
  end,
}
