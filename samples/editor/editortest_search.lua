-- The editor's test of what the search finds inside the project's files (DESIGN 13.8, 16): the lines of scripts and shaders, the texts of
-- nodes and those of graphs' blocks, after every name; where each opens; and that those opened last are found again.
-- Runs beside editortest.lua on a copy of the sample of its own.
local help = dofile("editorhelp.lua")
local check, panelOf, waitUntil = help.check, help.panelOf, help.waitUntil

-- a script with a comment, a function, a use of it, and a line that is longer than a row, with letters of several bytes before the word
help.write("components/purse.lua", "-- Counts the coins.\nlocal Purse = {}\n\nfunction Purse:takeCoins(count)\n  self.coins = self.coins + count\nend\n\n"
  .. "function Purse:load()\n    self:takeCoins(3) -- " .. ("\u{e7}\u{f6}\u{fc} "):rep(40) .. "every coin of the start\nend\n\nreturn Purse\n")
help.write("shine.glsl", "// how much the coins shine\nextern number shine;\n\nvec4 effect(vec4 color, Image image, vec2 at, vec2 place) {\n"
  .. "  return Texel(image, at) * color * shine;\n}\n")
-- a type whose properties hold texts by themselves, in a list and in a group, a node's id, and what no text is
help.write("components/sign.lua", [[
local onlr = require("onlr")

local Sign = {}
Sign.text = onlr.property.string("")
Sign.lines = onlr.property.list(onlr.property.string(""))
Sign.paint = onlr.property.group({ ink = onlr.property.string("black"), size = onlr.property.number(12) })
Sign.layer = onlr.property.string("default")
Sign.beside = onlr.property.node()

return Sign
]])
help.write("nodes/hud.lua", [[
return {
  format = 1,
  id = "hud000",
  name = "Hud",
  children = {
    { id = "t1tl30", name = "Title", components = { sign = { text = "Take every coin", beside = "c0unt0" } } },
    { id = "c0unt0", name = "Count", components = { sign = { lines = { "No coin yet", "One coin,\nand more", "No coin yet" }, paint = { ink = "coin yellow" }, layer = "ghost" } } },
    { id = "gr1d00", name = "Floor", components = { onlr = { grid = { columns = 2, rows = 2, cells = { "8887 0", "0 8887" } } } } },
  },
}
]])
-- an instance, whose file holds only the text that it changes
help.write("nodes/menu.lua", [[
return {
  format = 1,
  id = "m3nu00",
  name = "Menu",
  children = {
    { id = "hud001", instance = { base = "nodes/hud.lua", changes = { ["t1tl30"] = { components = { sign = { text = "Spend each coin" } } } } } },
  },
}
]])

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    -- the tests beside this one are scripts of the project's folder too, which hold every word of this one
    for _, entry in ipairs(test.call("fs.list", help.here(test), "")) do
      if entry.name:match("^editor.*%.lua$") then
        help.remove(test, entry.name)
      end
    end
    help.makeFolder(test, "ira-scripts")
    help.write("ira-scripts/shop.lua", [[
return {
  format = 1,
  properties = { { name = "coinsLeft", kind = "integer", default = 3 } },
  blocks = {
    { id = "st4rt0", type = "event.load", x = 0, y = 0, flow = { out = "pr1nt0" } },
    { id = "pr1nt0", type = "debug.print", x = 240, y = 0, values = { value = "A coin for a sword" } },
    { id = "r34d00", type = "property.get", x = 0, y = 200, values = { name = "coinsLeft" } },
  },
  functions = {
    { id = "fn0000", name = "onHit", flow = true, blocks = {
      { id = "fi0000", type = "function.in", x = 0, y = 0, flow = { out = "fp0000" } },
      { id = "fp0000", type = "debug.print", x = 240, y = 0, values = { value = "Hit the boss" } },
    } },
  },
}
]])
    help.ready(test)

    -- What the palette shows for a query, once it does not change any more.
    local function find(query)
      test.key("Ctrl+A")
      test.text(query)
      local last
      waitUntil(test, function()
        local before = last
        last = table.concat(test.call("onlr.paletteShown").shown, "\n")
        return before == last
      end, 4)
      return test.call("onlr.paletteShown").shown
    end
    local function open()
      test.key("Ctrl+K")
      check(waitUntil(test, function() return test.call("onlr.paletteShown") ~= nil end, 2), "the palette opens")
    end
    -- Opens a result of a query, by the row that shows it.
    local function choose(query, row)
      open()
      local shown = find(query)
      for i, line in ipairs(shown) do
        if line == row then
          for _ = 2, i do
            test.key("Down")
          end
          test.key("Return")
          check(waitUntil(test, function() return test.call("onlr.paletteShown") == nil end, 2), "Return closes the palette")
          return
        end
      end
      error("no result is " .. row .. ":\n" .. table.concat(shown, "\n"), 0)
    end

    -- names come first, then the lines and the texts that hold what is typed, in the files' order: a function's own line is not found again,
    -- a list's text shows once, on one line, an instance's file has the text that it changes, and a block is found by its name alone
    open()
    test.match(find("coin"), {
      "File coin.png images/coin.png",
      "Function Purse:takeCoins components/purse.lua:4",
      "Block Get Property  coinsLeft ira-scripts/shop.lua",
      "Text -- Counts the coins. components/purse.lua:1",
      "Text self.coins = self.coins + count components/purse.lua:5",
      "Text self:takeCoins(3) -- " .. ("\u{e7}\u{f6}\u{fc} "):rep(40) .. "every coin of the start components/purse.lua:9",
      "Text Print: \"A coin for a sword\" ira-scripts/shop.lua",
      "Text Title: \"Take every coin\" nodes/hud.lua  Text",
      "Text Count: \"No coin yet\" nodes/hud.lua  Lines",
      "Text Count: \"One coin, and more\" nodes/hud.lua  Lines",
      "Text Count: \"coin yellow\" nodes/hud.lua  Paint",
      "Text Title: \"Spend each coin\" nodes/menu.lua  Text",
      "Text // how much the coins shine shine.glsl:1",
    }, "a search inside the files")
    -- what holds all that is typed comes before what holds each of its words, and that before what the place holds a word of
    test.match(find("every coin"), {
      "Text self:takeCoins(3) -- " .. ("\u{e7}\u{f6}\u{fc} "):rep(40) .. "every coin of the start components/purse.lua:9",
      "Text Title: \"Take every coin\" nodes/hud.lua  Text",
    }, "all that is typed")
    test.match(find("coin take"), {
      "Function Purse:takeCoins components/purse.lua:4",
      "Text self:takeCoins(3) -- " .. ("\u{e7}\u{f6}\u{fc} "):rep(40) .. "every coin of the start components/purse.lua:9",
      "Text Title: \"Take every coin\" nodes/hud.lua  Text",
    }, "each of its words")
    test.match(find("hud text take"), { "Text Title: \"Take every coin\" nodes/hud.lua  Text" }, "a file, a property and a word")
    test.match(find("layer ghost"), { "Text Count: \"ghost\" nodes/hud.lua  Layer" }, "property name and value (layer ghost)")
    test.match(find("paint yellow"), { "Text Count: \"coin yellow\" nodes/hud.lua  Paint" }, "group property name and value")
    test.match(find("onhit boss"), { "Text Print: \"Hit the boss\" ira-scripts/shop.lua  onHit" }, "graph function name and block text")
    -- a node's id and a grid's cells are no words of the author's, and the engine's files are not looked into
    test.match(find("c0unt0"), {}, "a node's id")
    test.match(find("8887"), {}, "a grid's cells")
    test.match(find("onlr.property.vector3"), {}, "a line of the engine")
    test.key("Escape")
    waitUntil(test, function() return test.call("onlr.paletteShown") == nil end, 2)

    -- a line opens in the code editor, here a command that writes the line's number into a file's name
    test.setSetting("console.editor", "touch {file}.at{line}")
    choose("count coins", "Text self.coins = self.coins + count components/purse.lua:5")
    check(waitUntil(test, function() return help.exists("components/purse.lua.at5") end, 5), "the code editor opens the script at its line")
    test.setSetting("console.editor", nil)
    -- a node's text opens its file with the node chosen, an instance's in the file that changes it
    local function chosen()
      local held = test.call("onlr.chosen")
      return ("%s %s"):format(tostring(held.file), table.concat(held.paths, ", "))
    end
    choose("take every", "Text Title: \"Take every coin\" nodes/hud.lua  Text")
    check(waitUntil(test, function() return chosen() == "nodes/hud.lua t1tl30" end, 5), "the text's node is chosen: " .. chosen())
    choose("spend each", "Text Title: \"Spend each coin\" nodes/menu.lua  Text")
    check(waitUntil(test, function() return chosen() == "nodes/menu.lua hud001/t1tl30" end, 5), "the instance's node is chosen: " .. chosen())
    -- a block's text opens its graph with the block chosen
    choose("sword", "Text Print: \"A coin for a sword\" ira-scripts/shop.lua")
    check(waitUntil(test, function()
      for _, panel in ipairs(test.panels()) do
        local graph = panel.type == "onlr.graph" and test.panel(panel.id).test or {}
        if graph.file == "ira-scripts/shop.lua" and table.concat(graph.chosen) == "pr1nt0" then
          return true
        end
      end
      return false
    end, 5), "the text's block is chosen")

    -- those opened last show again before anything is typed, the newest first
    local recent = {
      "Text Print: \"A coin for a sword\" ira-scripts/shop.lua",
      "Text Title: \"Spend each coin\" nodes/menu.lua  Text",
      "Text Title: \"Take every coin\" nodes/hud.lua  Text",
      "Text self.coins = self.coins + count components/purse.lua:5",
    }
    open()
    test.match(test.call("onlr.paletteShown").shown, recent, "the texts opened last")
    test.key("Escape")
    waitUntil(test, function() return test.call("onlr.paletteShown") == nil end, 2)
    -- a change of the editor's is found at once, also before it is saved, and a line that changed on disk is another one
    check(help.act(test, "setProperty", "nodes/hud.lua", "t1tl30", "sign", "text", "Take each coin"), "the text changes")
    help.write("components/purse.lua", "local Purse = {}\n\nfunction Purse:load()\n  self.coins = 0\nend\n\nreturn Purse\n")
    test.wait(1)
    open()
    test.match(test.call("onlr.paletteShown").shown, { recent[1], recent[2] }, "a text that is no more is not shown")
    test.match(find("each coin"), { "Text Title: \"Take each coin\" nodes/hud.lua  Text", recent[2] }, "the changed text")
    test.match(find("self.coins"), { "Text self.coins = 0 components/purse.lua:4" }, "the changed script")
    test.key("Escape")

    help.noFault(test)
  end,
}
