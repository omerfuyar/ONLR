-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
local help = dofile("editorhelp.lua")
local read, write, check, panelOf = help.read, help.write, help.check, help.panelOf

local FILE = "ira-scripts/chooser.lua"

-- An ira-script's properties that name a file or a node, and its choices (DESIGN 6.8, 13.9): the kinds are offered as a script's are, a
-- choice's words are rows under its kind, which its default, a Set and an Equal of it offer, and the inspector shows each on the node.
local function kindsTest(test)
  help.makeFolder(test, "ira-scripts")
  write(FILE, [[
---@type onlr.Graph
return {
  format = 1,
  properties = {
    { name = "mode", kind = "string", default = "" },
    { name = "jump", kind = "number", default = 2, options = { description = "How high", min = 0 } },
  },
  blocks = {
    { id = "g3tmod", type = "property.get", x = 60, y = 200, values = { name = "mode" } },
    { id = "eq0al0", type = "math.equal", x = 280, y = 200, values = { b = "" }, inputs = { a = "g3tmod.value" } },
    { id = "l0ad00", type = "event.load", x = 60, y = 40, flow = { out = "s3tmod" } },
    { id = "s3tmod", type = "property.set", x = 280, y = 40, values = { name = "mode", value = "second" } },
  },
}
]])
  write("nodes/start.lua", (read("nodes/start.lua"):gsub('(id = "aaaaaa".-components = {\n)', '%1        chooser = {},\n', 1)))
  test.wait(0.5)
  test.call("onlr.openGraph", FILE)
  local graph = panelOf(test, "onlr.graph", 2)
  test.waitUntil(function()
    return test.panel(graph).test.file == FILE
  end, 5, "the graph shows")
  local function rects()
    return test.panel(graph).test.rects or {}
  end
  local function centre(id)
    test.waitUntil(function()
      return rects()[id] ~= nil
    end, 5, "the graph panel shows " .. id)
    local board, r = test.rect(graph), rects()[id]
    return board.x + r.x + r.width / 2, board.y + r.y + r.height / 2
  end
  local function choose(id, label)
    test.click(centre(id))
    test.wait(0.2)
    test.choose(label)
    test.wait(0.2)
  end
  local function has(text, what)
    help.save(test)
    check(read(FILE):find(text, 1, true), what .. ":\n" .. read(FILE))
  end

  -- the first save of a file that the editor did not write asks, and Save is chosen (DESIGN 4.2)
  choose("property:1:kind", "choice")
  test.key("Ctrl+S")
  test.waitUntil(function()
    return test.dialog() ~= nil
  end, 5, "the save asks")
  test.key("Return")
  test.wait(0.2)

  -- a string becomes a choice of two words, and Set's typed text, no word of it, is a dropdown of them
  has('kind = "choice"', "the kind is a choice")
  has('"first",', "with a first word")
  choose("property:1:default", "second")
  has('default = "second"', "the default is one of the words")
  test.click(centre("property:1:word2"))
  test.wait(0.1)
  test.key("Ctrl+A")
  test.text("hard")
  test.key("Return")
  test.wait(0.2)
  has('default = "hard"', "a new name of a word is the default's")
  has('value = "hard"', "and that of the block that sets it")
  test.click(centre("property:1:word:add"))
  test.wait(0.2)
  has('"choice3"', "+ adds a word")
  choose("eq0al0:value:b", "choice3")
  has('b = "choice3"', "an Equal of the choice offers its words")
  -- a word that is there already is refused
  test.click(centre("property:1:word3"))
  test.wait(0.1)
  test.key("Ctrl+A")
  test.text("hard")
  test.key("Return")
  test.wait(0.2)
  has('"choice3"', "a word of the choice's is not taken twice")
  test.key("Escape")
  -- × takes a word out; the block that sets it is then red, and an undo gives both back
  test.click(centre("property:1:word2:remove"))
  test.wait(0.3)
  help.save(test)
  check(not read(FILE):find('default = "hard"', 1, true), "the default goes with its word:\n" .. read(FILE))
  test.waitUntil(function()
    return test.panel(graph).test.problem == "s3tmod"
  end, 8, "the block that sets the word that is gone says so")
  test.key("Ctrl+Z")
  test.waitUntil(function()
    return test.panel(graph).test.problem == nil
  end, 8, "an undo gives the word back")

  -- a number becomes a node file, and after an undo a sound, which has no default, and keeps its description but no range
  choose("property:2:kind", "node file")
  has('kind = "nodeFile"', "node file is a kind too")
  test.key("Ctrl+Z")
  test.wait(0.2)
  choose("property:2:kind", "sound")
  check(rects()["property:2:default"] == nil, "a sound has no default")
  help.save(test)
  check(read(FILE):find('description = "How high"', 1, true) and not read(FILE):find("min = 0", 1, true), "its options are a sound's:\n" .. read(FILE))
  test.screenshot("graph-kinds.png")

  -- the inspector shows both on a node, as a script's
  test.call("ecs.workspace.switch1")
  test.call("onlr.choose", "nodes/start.lua", { "aaaaaa" }, false, false)
  -- the preview answers what the saved graph declares in its own time
  test.waitUntil(function()
    return test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:chooser:mode"] ~= nil
  end, 10, "the inspector shows the graph's properties")
  test.click(help.inspected(test, "aaaaaa:chooser:mode"))
  test.wait(0.2)
  test.choose("choice3")
  test.wait(0.2)
  help.waitText(test, 'mode = "choice3"', 5, "nodes/start.lua")
  help.inspected(test, "aaaaaa:chooser:jump")
  test.screenshot("graph-kinds-inspector.png")
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    kindsTest(test)
    help.noFault(test)
  end,
}
