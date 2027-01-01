-- The editor's test of what uses a file (DESIGN 13.7, 16): the inspector's row Used by and the menu Show uses, there and in the files panel,
-- which goes to a node, and to a block in its graph's function, as Search does too (13.8); a rename, which changes what names the file in
-- every node file, graph and tileset, says which lines of scripts still name it, and is a record of the history, which an undo goes past (13.6),
-- and which gives each file its text back, also where something named the new path before; and the names that no component can have (6.1).
-- Runs beside editortest.lua on a copy of the sample of its own.

local help = dofile("editorhelp.lua")
local read, check, panelOf, waitUntil = help.read, help.check, help.panelOf, help.waitUntil

local COIN, LEVEL, DOOR, GROUND = "images/coin.png", "nodes/level.lua", "ira-scripts/door.lua", "tilesets/ground.lua"

-- a component in a folder, whose type is foes.bat, a module, and a script that names both and the image; its comment is no use of it
help.write("components/shop.lua", [[
-- it sells what images/coin.png shows: "images/coin.png"
local prices = require("shared.prices")

local Shop = {}

function Shop:load()
  self.price = prices.of(2)
  self.sign = "images/coin.png"
  self.bat = self.node.components.foes.bat
end

return Shop
]])
-- nodes that name them: a component, values, an instance and a change of one of its nodes; and a node called foes, as the folder is
help.write(LEVEL, [[
return {
  format = 1,
  id = "l3v3l0",
  name = "Level",
  children = {
    { id = "b4t000", name = "Bat", components = { foes = { bat = { speed = 2 } }, thing = { picture = "images/coin.png" },
      onlr = { saved = { properties = { "foes.bat.speed", "thing.speed" } } } } },
    { id = "f03s00", name = "foes", components = { door = {} },
      children = { { id = "s1gn00", name = "Sign", components = { thing = { picture = "images/coin.png" } } } } },
    { id = "p4rt02", instance = { base = "nodes/part.lua", changes = { ["t1p000"] = { components = { thing = { picture = "images/coin.png" } } } } } },
  },
}
]])

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    -- the tests beside this one are scripts of the project's folder too, and name its files
    for _, entry in ipairs(test.call("fs.list", help.here(test), "")) do
      if entry.name:match("^editor.*%.lua$") then
        help.remove(test, entry.name)
      end
    end
    for _, folder in ipairs({ "components/foes", "shared", "ira-scripts", "tilesets" }) do
      help.makeFolder(test, folder)
    end
    help.write("components/foes/bat.lua", [[
local onlr = require("onlr")

local Bat = {}

Bat.speed = onlr.property.number(1)

--- Flies away.
---@param speed number
function Bat:fly(speed)
  self.speed = speed
end

return Bat
]])
    help.write("shared/prices.lua", [[
local prices = {}

--- What a coin is worth.
---@param worth number
---@return number price
function prices.of(worth)
  return worth * 2
end

return prices
]])
    help.write(GROUND, 'return { format = 1, image = "images/coin.png", tileWidth = 8, tileHeight = 8 }\n')
    -- an ira-script that needs the component, gets it and calls it, calls the module, and holds the image's path in a function
    help.write(DOOR, [[
return {
  format = 1,
  needs = { "foes.bat" },
  properties = {},
  blocks = {
    { id = "up0000", type = "event.update", x = 0, y = 0, flow = { out = "ca0001" } },
    { id = "gc0000", type = "node.getComponent", x = 0, y = 160, values = { type = "foes.bat" } },
    { id = "ca0000", type = "call.function", x = 540, y = 0,
      call = { code = "fly", label = "bat:fly", method = true,
        inputs = { { kind = "foes.bat", name = "bat" }, { kind = "number", name = "speed" } }, outputs = {} },
      inputs = { bat = "gc0000.component", speed = "ca0001.price" } },
    { id = "ca0001", type = "call.function", x = 240, y = 0, flow = { out = "ca0000" },
      call = { code = 'require("shared.prices").of', label = "of", inputs = { { kind = "number", name = "worth" } },
        outputs = { { kind = "number", name = "price" } } },
      values = { worth = 3 } },
  },
  functions = {
    { id = "fn0000", name = "Show", flow = true, inputs = { { kind = "foes.bat", name = "who" } }, blocks = {
      { id = "fi0000", type = "function.in", x = 0, y = 0, flow = { out = "fo0000" } },
      { id = "fo0000", type = "function.out", x = 480, y = 0 },
      { id = "tx0000", type = "value.text", x = 240, y = 160, values = { value = "images/coin.png" } },
    } },
  },
}
]])
    help.ready(test)
    help.settle(test)
    help.waitTypes(test, { "thing", "foes.bat", "door", "shop", "onlr.saved" })
    -- in the editor's own form, as a save of a file written by hand asks first (DESIGN 4.2)
    local DATA = { LEVEL, DOOR, GROUND }
    local function texts()
      local all = {}
      for _, path in ipairs(DATA) do
        all[path] = test.call("onlr.text", path)
      end
      return all
    end
    local before = texts()
    for path, text in pairs(before) do
      help.write(path, text)
    end
    help.settle(test)

    local inspector, files = panelOf(test, "onlr.inspector"), panelOf(test, "files.tree")
    local function rows()
      return test.panel(inspector).test.rects or {}
    end
    -- the middle of a file's tile, once the files panel shows its folder
    local function tile(path)
      test.call("files.reveal", path)
      check(waitUntil(test, function()
        return (test.panel(files).test.tileRects or {})[path] ~= nil
      end, 4), "the files panel shows " .. path)
      test.wait(0.6)
      local box, rect = test.rect(files), test.panel(files).test.tileRects[path]
      return box.x + rect.x + rect.width / 2, box.y + rect.y + rect.height / 2
    end
    local function choose(path)
      test.click(tile(path))
      check(waitUntil(test, function()
        return test.panel(inspector).test.file == path
      end, 4), "the inspector shows " .. path)
    end
    -- the entries of the open menu, a heading with a colon after it
    local function menu()
      check(waitUntil(test, function() return test.menu() ~= nil end, 4), "a menu is open")
      local labels = {}
      for i, entry in ipairs(test.menu()) do
        labels[i] = entry.enabled == false and entry.label .. ":" or entry.label
      end
      return labels
    end
    local ALL = {
      "nodes/level.lua:", "Bat", "foes \u{203A} Sign", "Part \u{203A} Tip", "ira-scripts/door.lua:", "Show \u{203A} Text",
      "tilesets/ground.lua:", "Image", "components/shop.lua:", "line 8",
    }

    -- a click on a file shows how many places use it, and Show uses lists them; a click on one chooses the node
    help.showTab(test, "files.tree", "console.log", 30)
    choose(COIN)
    check(rows().showUses ~= nil, "the image's rows have Show uses")
    test.click(help.inspected(test, "showUses"))
    test.match(menu(), ALL, "Show uses lists every place")
    test.choose("foes \u{203A} Sign")
    check(waitUntil(test, function()
      return table.concat(test.panel(panelOf(test, "onlr.hierarchy")).test.chosen or {}) == "s1gn00"
    end, 4), "a click on a node's entry chooses it: " .. table.concat(test.panel(panelOf(test, "onlr.hierarchy")).test.chosen or {}, ", "))

    -- the files panel's menu has it too; a block in a function shows in the function, and one of the graph itself out of it
    local function graphState()
      return test.panel(panelOf(test, "onlr.graph", 2)).test
    end
    local x, y = tile(COIN)
    test.click(x, y, 3)
    menu()
    test.choose("Show uses")
    test.match(menu(), ALL, "the files panel's Show uses lists the same places")
    test.choose("Show \u{203A} Text")
    check(waitUntil(test, function()
      local state = graphState()
      return state.file == DOOR and state.inside[1] == "fn0000" and state.chosen[1] == "tx0000"
    end, 6), "a click on a block's entry goes into its function: " .. tostring(graphState().file) .. " " .. table.concat(graphState().inside, ","))
    test.call("onlr.showBlock", DOOR, "gc0000")
    check(waitUntil(test, function()
      return graphState().inside[1] == nil and graphState().chosen[1] == "gc0000"
    end, 4), "showing a block of the graph comes out of the function")
    -- Search finds a function's block too, by its label and the function's name
    test.key("Ctrl+K")
    test.wait(0.2)
    test.text("door.lua show text")
    test.wait(0.3)
    local found = table.concat((test.call("onlr.paletteShown") or {}).shown or {}, " | ")
    test.key("Escape")
    test.wait(0.1)
    test.key("Escape")
    check(found == "Block Text ira-scripts/door.lua  Show", "Search finds a function's block: " .. found)
    test.call("ecs.workspace.switch1")
    test.wait(0.2)

    -- a component's file, by its type; a folder, by what is in it; and a file that nothing names
    local function usesOf(path)
      local list = {}
      for i, use in ipairs(help.act(test, "usesOf", path).result) do
        list[i] = use.file .. " " .. (use.name or use.block)
      end
      return table.concat(list, "\n")
    end
    local BAT = "nodes/level.lua Bat\nira-scripts/door.lua Needs foes.bat\nira-scripts/door.lua gc0000\nira-scripts/door.lua ca0000\n"
      .. "ira-scripts/door.lua fi0000\ncomponents/shop.lua line 9"
    check(usesOf("components/foes/bat.lua") == BAT, "a component is used by its type:\n" .. usesOf("components/foes/bat.lua"))
    check(usesOf("components/foes") == BAT, "a folder is used by what is in it:\n" .. usesOf("components/foes"))
    check(usesOf("shared/prices.lua") == "ira-scripts/door.lua ca0001\ncomponents/shop.lua line 2", "a module is used by what requires it:\n"
      .. usesOf("shared/prices.lua"))
    check(usesOf(DOOR) == "nodes/level.lua foes", "an ira-script is used by its type:\n" .. usesOf(DOOR))
    choose("components/shop.lua")
    check(not rows().showUses, "a file that nothing names has no list to show")

    -- a rename changes them all, and says which lines of scripts it leaves (DESIGN 13.7)
    local function rename(from, to)
      local moved = help.act(test, "renameFile", from, to)
      local ok, why = moved.ok, moved.error
      check(ok, ("%s is renamed to %s: %s"):format(from, to, tostring(why)))
    end
    local function console(text)
      return help.said(test, text)[1] ~= nil
    end
    -- the editor's own marks of a node file's nodes too: the eye, and a value's lock, by its component (DESIGN 13.3)
    test.call("onlr.setSetting", "hidden", { [LEVEL] = { b4t000 = true }, ["nodes/start.lua"] = { aaaaaa = true } })
    test.call("onlr.setSetting", "lockedValues", { [LEVEL] = { b4t000 = { ["foes.bat.speed"] = true, ["thing.speed"] = true } } })
    -- changes of a node before, among and after the renames, for the undo below
    local function move(file, x)
      local moved = help.act(test, "setField", file, "b4t000", "posX", x)
      check(moved.ok, tostring(moved.error))
    end
    local start = test.call("onlr.historyState").position
    move(LEVEL, 12)
    rename(COIN, "images/gold.png")
    rename("components/foes", "components/enemies")
    move(LEVEL, 24)
    rename("components/enemies/bat.lua", "components/enemies/owl.lua")
    rename("shared/prices.lua", "shared/costs.lua")
    rename(DOOR, "ira-scripts/gate.lua")
    DATA[2] = "ira-scripts/gate.lua"
    local level, gate, ground = read(LEVEL), read("ira-scripts/gate.lua"), read(GROUND)
    check(not level:find("coin.png", 1, true) and select(2, level:gsub("images/gold.png", "")) == 3, "the nodes name the image's new path:\n" .. level)
    check(level:find("enemies = {%s*owl = {%s*speed = 2") and level:find("gate = {}", 1, true) and level:find('name = "foes"', 1, true),
      "and the components' new types, while a node keeps its name:\n" .. level)
    check(level:find('"enemies.owl.speed",%s*"thing.speed"'), "and onlr.saved the component's property:\n" .. level)
    check(ground:find('image = "images/gold.png"', 1, true), "so does the tileset:\n" .. ground)
    for _, text in ipairs({ 'needs = {\n    "enemies.owl",', 'type = "enemies.owl"', 'kind = "enemies.owl"', 'label = "owl:fly"', 'owl = "gc0000.component"',
      'require(\\"shared.costs\\").of', 'value = "images/gold.png"' }) do
      check(gate:find(text, 1, true), "the graph has " .. text .. ":\n" .. gate)
    end
    check(gate:find('kind = "enemies.owl",\n          name = "who"', 1, true), "and its function's pin the component's new type:\n" .. gate)
    check(not gate:find("bat", 1, true), "and nothing of the old names:\n" .. gate)
    test.match(test.call("onlr.setting", "lockedValues"), { [LEVEL] = { b4t000 = { ["enemies.owl.speed"] = true, ["thing.speed"] = true } } },
      "the value stays locked")
    rename(LEVEL, "nodes/world.lua")
    DATA[1] = "nodes/world.lua"
    move("nodes/world.lua", 36)
    test.match(test.call("onlr.setting", "hidden"), { ["nodes/world.lua"] = { b4t000 = true }, ["nodes/start.lua"] = { aaaaaa = true } },
      "a renamed node file keeps its hidden nodes")
    check(read("components/shop.lua"):find('"images/coin.png"\n  self.bat', 1, true), "a script stays as its author wrote it")
    check(waitUntil(test, function()
      return console("components/shop.lua:8 still names images/coin.png, which is images/gold.png now.")
    end, 4), "the console says which line still names the image")
    check(console("components/shop.lua:9 still names components/foes, which is components/enemies now."), "and the component")
    check(console("components/shop.lua:2 still names shared/prices.lua, which is shared/costs.lua now."), "and the module")
    check(not console("components/shop.lua:1 "), "but no comment")

    -- each rename is a record as each change is, so an undo gives the files their names back and goes on to the changes before, and a redo
    -- makes all again; the news of the disk that follow drop nothing (DESIGN 13.6)
    local after, held, project = texts(), test.call("onlr.historyState"), test.call("history.open", "onlr")
    check(held.position == start + 9 and held.count == held.position, "the renames and the changes are nine records: " .. held.position - start)
    local function goTo(position, paths, wanted, what)
      test.call("history.goTo", project, position)
      DATA = paths
      for path, text in pairs(texts()) do
        check(text == wanted[path], ("%s %s:\n%s"):format(path, what, text))
      end
      help.settle(test)
      test.match(test.call("onlr.historyState"), { position = position, count = held.count }, "every record is there still")
    end
    local renamed = DATA
    goTo(start, { LEVEL, DOOR, GROUND }, before, "is as it was before every rename")
    check(help.exists(COIN) and help.exists("components/foes/bat.lua") and help.exists("shared/prices.lua"), "under the names that they had")
    goTo(held.position, renamed, after, "is as it was after them")
    goTo(start, { LEVEL, DOOR, GROUND }, before, "is as it was at first")
    test.call("onlr.save")
    for path, text in pairs(before) do
      check(read(path) == text, path .. " is on disk as it was:\n" .. read(path))
    end
    check(not console("is not there"), "and nothing asks for a file by its old name")

    -- a file that is written outside the editor loses its changes from before a rename too (DESIGN 13.6)
    move(LEVEL, 12)
    rename(LEVEL, "nodes/world.lua")
    test.wait(0.5)
    help.write("nodes/world.lua", read("nodes/world.lua") .. "-- written outside the editor\n")
    help.settle(test)
    test.match(test.call("onlr.historyState"), { position = start + 1, count = start + 1 }, "the rename is left, and no change")
    test.call("onlr.undo")
    check(help.exists(LEVEL) and read(LEVEL):find("written outside", 1, true) and not help.exists("nodes/world.lua"), "its undo renames it back")

    -- the save of a file that a person wrote asks, and a rename goes on whatever the answer is, so its undo does too: the file stays as it is on disk,
    -- and the editor keeps its changes, and the names, unsaved. OpenECS answers with Keep the file here, as a test's call waits for no one
    local written, plain = read(LEVEL), test.call("onlr.text", LEVEL)
    local function asked()
      return #help.said(test, "'Save nodes/")
    end
    move(LEVEL, 48)
    local position = test.call("onlr.historyState").position
    rename(COIN, "images/gold.png")
    rename(LEVEL, "nodes/world.lua")
    local kept = test.call("onlr.text", "nodes/world.lua")
    check(kept:find("posX = 48", 1, true) and select(2, kept:gsub("images/gold.png", "")) == 3, "the changes go along, with the image's new name:\n" .. kept)
    check(read("nodes/world.lua") == written, "and the file is as its author wrote it:\n" .. read("nodes/world.lua"))
    test.match(test.call("onlr.unsavedFiles"), { "nodes/world.lua" }, "so it is not saved")
    test.call("history.goTo", project, position - 1)
    help.settle(test)
    test.match(test.call("onlr.historyState"), { position = position - 1, count = position + 2 }, "every record is there after the undos")
    check(read(LEVEL) == written and test.call("onlr.text", LEVEL) == plain, "and the file as it was:\n" .. test.call("onlr.text", LEVEL))
    test.match(test.call("onlr.unsavedFiles"), {}, "with nothing to save")
    test.call("history.goTo", project, position + 2)
    help.settle(test)
    check(test.call("onlr.text", "nodes/world.lua") == kept and read("nodes/world.lua") == written, "a redo makes them again")
    test.match(asked(), 1, "the user is asked once, at the first rename")
    test.call("history.goTo", project, position - 1)
    help.settle(test)

    -- nodes that name what is not there, as a script or an image that is gone, before a rename gives a file that name: an undo leaves them their
    -- names, and gives back only those that the rename changed; so does a redo, and a move of two files, which is one change (DESIGN 13.6)
    local GAPS = "nodes/gaps.lua"
    help.write(GAPS, [[
return {
  format = 1,
  id = "g4p000",
  name = "Gaps",
  components = { door = {}, thing = { picture = "images/coin.png" } },
  children = {
    { id = "g4p001", name = "Gone", components = { gate = {}, thing = { picture = "images/gold.png" } } },
    { id = "g4p002", name = "Away", components = { thing = { picture = "pictures/coin.png" } } },
  },
}
]])
    help.write("images/gem.png", read(COIN))
    help.makeFolder(test, "pictures")
    help.settle(test)
    help.write(GAPS, test.call("onlr.text", GAPS))
    help.settle(test)
    local function undone(what, change)
      local first, done = read(GAPS), test.call("onlr.historyState").position
      change()
      local second, now = read(GAPS), test.call("onlr.historyState").position
      check(second ~= first and now > done, what .. " changes the names in the file:\n" .. second)
      for _, step in ipairs({ { done, first, "undo" }, { now, second, "redo" }, { done, first, "second undo" } }) do
        test.call("history.goTo", project, step[1])
        check(read(GAPS) == step[2], ("the %s of %s gives the file its text:\n%s"):format(step[3], what, read(GAPS)))
      end
      help.settle(test)
    end
    undone("a rename of an image", function()
      rename(COIN, "images/gold.png")
    end)
    undone("a rename of an ira-script", function()
      rename(DOOR, "ira-scripts/gate.lua")
    end)
    undone("a rename in the files panel", function()
      choose(DOOR)
      test.key("F2")
      test.wait()
      test.key("Ctrl+A")
      test.text("gate.lua")
      test.key("Return")
      check(waitUntil(test, function() return help.exists("ira-scripts/gate.lua") end, 4), "the files panel renames the ira-script")
    end)
    undone("a move of two files", function()
      local x, y = tile(COIN)
      local box, state = test.rect(files), test.panel(files).test
      local gem, folder = state.tileRects["images/gem.png"], state.treeRects.pictures
      test.click(x, y)
      test.click(box.x + gem.x + gem.width / 2, box.y + gem.y + gem.height / 2, 1, "Ctrl")
      test.drag(x, y, box.x + folder.x + folder.width / 2, box.y + folder.y + folder.height / 2)
      check(waitUntil(test, function() return help.exists("pictures/coin.png") and help.exists("pictures/gem.png") end, 4), "the files panel moves both images")
    end)

    -- a name that is taken for a component, or is none in Lua, is refused, and nothing changes; an ira-script has the name lamp (DESIGN 6.1)
    test.call("onlr.newGraph", "ira-scripts/lamp.lua")
    test.call("onlr.newScript", "components/bump/speed.lua", "")
    test.call("onlr.save")
    local names = test.call("onlr.historyState")
    local function refused(from, to, message)
      local moved = help.act(test, "renameFile", from, to)
      local ok, why = moved.ok, moved.error
      test.match(why, message, to .. " is refused")
      -- a folder is there when a file in it is, as Windows opens no folder
      local inside = from:find("%.lua$") and "" or "/bat.lua"
      check(not ok and help.exists(from .. inside) and not help.exists(to .. inside), from .. " stays where it is")
    end
    refused("components/shop.lua", "components/lamp.lua", "ira-scripts/lamp.lua has the name lamp already.")
    refused("ira-scripts/lamp.lua", "ira-scripts/shop.lua", "components/shop.lua has the name shop already.")
    refused("components/shop.lua", "components/lamp/small.lua", "ira-scripts/lamp.lua has the name lamp already.")
    refused("components/shop.lua", "components/foes.lua", "The folder components/foes/ has the name foes already.")
    refused("components/foes", "components/shop", "components/shop.lua has the name shop already.")
    refused("components/foes", "components/onlr", "The package onlr has the name onlr already.")
    refused("components/shop.lua", "components/my-shop.lua", "my-shop cannot be a component's name: it takes letters, digits and _, and no digit first.")
    refused("components/foes", "components/2 foes", "2 foes cannot be a component's name: it takes letters, digits and _, and no digit first.")
    refused("components/shop.lua", "components/end.lua", "end is a word of Lua, so it cannot be a component's name.")
    test.match(select(2, test.call("onlr.newScript", "components/foes/bat/wing.lua", "")), "components/foes/bat.lua has the name foes.bat already.",
      "so is a new script")
    test.match(select(2, test.call("onlr.newGraph", "ira-scripts/foes/bat.lua")), "components/foes/bat.lua has the name foes.bat already.", "a new ira-script")
    test.match(select(2, test.call("onlr.addPackage", "bump")), "The folder components/bump/ has the name bump already, so the package is not added.", "and a package")
    check(not help.exists("components/foes/bat/wing.lua") and not help.exists("ira-scripts/foes/bat.lua") and not help.exists("packages/bump/manifest.lua"),
      "and nothing comes")
    test.match(test.call("onlr.historyState"), names, "nothing is recorded")
    -- in the files panel, the field stays, and the panel says why
    choose("components/shop.lua")
    test.key("F2")
    test.wait()
    test.key("Ctrl+A")
    test.text("lamp.lua")
    test.key("Return")
    test.wait()
    test.match({ test.panel(files).test.message, help.exists("components/shop.lua") }, { "ira-scripts/lamp.lua has the name lamp already.", true },
      "the files panel says why")
    test.key("Escape")
    -- a script with an init.lua has the folder for itself, so a file beside it is a module and has any name; a file that is no Lua file has any too
    for _, move in ipairs({ { "shared/prices.lua", "shared/init.lua" }, { "shared", "components/till" }, { "components/shop.lua", "components/till/my-shop.lua" } }) do
      rename(move[1], move[2])
    end

    -- Moving a dirty handwritten node file out of editor management aborts cleanly if Save is declined, preserving unsaved edits.
    local DRAFT = "nodes/draft.lua"
    help.write(DRAFT, '-- handwritten note\nreturn {\n  format = 1,\n  id = "dr4ft0",\n  name = "Draft",\n}\n')
    help.settle(test)
    test.match(help.act(test, "setField", DRAFT, "dr4ft0", "name", "EditedDraft"), { ok = true }, "dirty handwritten node file")
    choose(DRAFT)
    test.key("F2")
    test.wait()
    test.key("Ctrl+A")
    test.text("draft.txt")
    test.key("Return")
    check(waitUntil(test, function() return test.dialog() ~= nil end, 4), "moving dirty handwritten node file asks to save")
    test.match(test.dialog(), { title = "Save " .. DRAFT }, "dialog names the leaving file")
    test.key("Escape")
    check(waitUntil(test, function() return test.dialog() == nil end, 4), "declining save closes the dialog")
    test.wait(0.2)
    check(help.exists(DRAFT) and not help.exists("nodes/draft.txt"), "declining save aborts the move")
    check(test.call("onlr.text", DRAFT):find('name = "EditedDraft"', 1, true) ~= nil, "and preserves the unsaved edit in memory")
    test.key("Escape")
    test.key("Ctrl+Z")
    test.wait(0.1)
    help.remove(test, DRAFT)
    help.settle(test)

    -- LÖVE and the editor find these by their names, so nothing needs to name them
    choose("main.lua")
    check(not rows().showUses, "main.lua has no uses to show")
    help.noFault(test)
  end,
}
