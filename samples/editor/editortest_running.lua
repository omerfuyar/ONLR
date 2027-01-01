-- The editor's test of a running node's values (DESIGN 12.6, 16): the inspector shows them as a node file's, with the fields of its groups
-- and the items of its lists, and a change of one goes to the game alone, until its Keep writes it. Runs beside editortest.lua on a copy
-- of the sample of its own.

local help = dofile("editorhelp.lua")
local check, panelOf, waitUntil = help.check, help.panelOf, help.waitUntil
help.playInWindow()

local FILE = "nodes/start.lua"

-- a component with a value in each kind of place: it holds an item of a list, takes one out of others, and tells what it reads
help.write("components/tuned.lua", [[
local onlr = require("onlr")

local Tuned = {}

Tuned.mode = onlr.property.choice("walk", { choices = { "walk", "fly" } })
Tuned.lift = onlr.property.number(3, { when = { mode = "fly" } })
Tuned.lean = onlr.property.number(math.pi / 2, { angle = { mode = "walk" } })
Tuned.jump = onlr.property.group({
  label = onlr.property.string("jump"),
  air = onlr.property.group({ drag = onlr.property.number(0.5), turns = onlr.property.bool(false) }),
})
Tuned.waves = onlr.property.list(onlr.property.group({
  name = onlr.property.string(""),
  count = onlr.property.integer(1),
  from = onlr.property.node(),
}))
Tuned.path = onlr.property.list(onlr.property.vector())
Tuned.spare = onlr.property.list(onlr.property.integer())
Tuned.queue = onlr.property.list(onlr.property.integer())
Tuned.gone = onlr.property.list(onlr.property.integer())
Tuned.aims = onlr.property.list(onlr.property.node())
Tuned.power = onlr.property.integer(10, { min = 0, max = 100 })
Tuned.fade = onlr.property.curve({ { x = 0, y = 1 }, { x = 1, y = 0 } })
Tuned.told = onlr.property.string("")
Tuned.lists = onlr.property.string("")

function Tuned:load()
  self.second = self.waves[2]
  table.remove(self.queue, 1)
end

function Tuned:update()
  self.told = ("%s %s %s %.2f"):format(self.jump.air.drag, self.second.count, self.path[2].x, self.fade:at(0.25))
  local counts = {}
  for i, wave in ipairs(self.waves) do
    counts[i] = wave.count
  end
  self.lists = ("power %d, waves %s, aims %d, gone %d"):format(self.power, table.concat(counts, " "), #self.aims, #self.gone)
  -- once its list has four, the first goes, as a wave that started does
  if #self.gone == 4 then
    table.remove(self.gone, 1)
  end
end

return Tuned
]])
local start = help.read(FILE)
local function add(before, values)
  local at = assert(start:find(before, 1, true), "start.lua has no " .. before)
  start = start:sub(1, at - 1) .. values .. start:sub(at)
end
add('        thing = {\n          friend = "bbbbbb",', [[
        tuned = {
          aims = { "bbbbbb", "aaaaaa" },
          gone = { 1, 2, 3 },
          path = { { x = 1, y = 2 }, { x = 3, y = 4 } },
          queue = { 4, 5, 6 },
          spare = { 1, 2 },
          waves = { { count = 2, from = "bbbbbb", name = "first" }, { count = 3, from = "bbbbbb", name = "second" } },
        },
]])
-- which runs before A's others, so its card is the first
add('      components = {\n        onlr = {', '      componentOrder = { "tuned" },\n')
-- B draws through a shader with a value of its own
local green = assert(start:find('name = "B"', 1, true))
local onlr = assert(start:find("onlr = {\n", green, true)) + #"onlr = {\n"
start = start:sub(1, onlr - 1) .. '          shader = { passes = { { shader = "fade.glsl" } } },\n' .. start:sub(onlr)
help.write(FILE, start)

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    local viewId, inspector = panelOf(test, "onlr.view"), panelOf(test, "onlr.inspector")
    local function text()
      return "\n" .. test.call("onlr.text", FILE)
    end
    local function rects()
      return test.panel(inspector).test.rects or {}
    end
    -- the components of a node of the file, by its place under the first node
    local function file(i)
      return assert(load(test.call("onlr.text", FILE)))().children[i].components
    end
    local function type(id, typed)
      test.click(help.inspected(test, id, 0.3))
      test.key("Ctrl+A")
      test.text(typed)
      test.key("Return")
    end
    local function hasKeep(id, there)
      return waitUntil(test, function() return (rects()[id .. ":keep"] ~= nil) == there end, 4)
    end
    local function keep(id)
      check(hasKeep(id, true), id .. " has a Keep")
      test.click(help.inspected(test, id .. ":keep"))
      test.wait(0.2)
    end

    help.ready(test)
    help.waitTypes(test, { "thing", "tuned", "onlr.shader" })
    help.closeViewer(test)
    -- a list that is locked in the node file stays as it is there, with every item in it (DESIGN 13.4)
    test.call("onlr.choose", FILE, { "aaaaaa" })
    check(waitUntil(test, function() return rects()["aaaaaa:tuned:spare:lock"] ~= nil end, 4), "the inspector shows A")
    test.click(help.inspected(test, "aaaaaa:tuned:spare:lock"))

    test.key("F5")
    local view = test.rect(viewId)
    check(waitUntil(test, function()
      return test.panel(viewId).title == "Running game" and test.call("onlr.running").tree and test.panel(viewId).test.drawn
    end, 20), "the node view shows the running game")
    local function choose(name, wx, wy)
      local key
      check(waitUntil(test, function()
        for _, node in ipairs(test.call("onlr.running").tree) do
          key = node.name == name and "run" .. node.n or key
        end
        local shown = test.panel(viewId).test
        test.click(view.x + (wx - shown.x) * shown.zoom, view.y + (wy - shown.y) * shown.zoom)
        test.wait(0.3)
        return rects()[tostring(key) .. ":name"] ~= nil
      end, 10), "a click chooses the running " .. name)
      return key
    end
    -- what the game has now
    local function game(typeName)
      return test.call("onlr.running").values[1].components[typeName]
    end
    local function has(typeName, wanted, what)
      check(waitUntil(test, function() return wanted(game(typeName)) end, 4), what)
    end

    local a = choose("A", 56, 56)
    local before = text()
    check(rects()[a .. ":tuned:heading"].y < rects()[a .. ":onlr.paint:heading"].y, "the cards are in the order that the components run in")
    -- a property shows while its when holds, and an angle in degrees, as in a node file's card
    check(rects()[a .. ":tuned:lift"] == nil and rects()[a .. ":tuned:mode"] ~= nil, "a property whose when does not hold is hidden")
    type(a .. ":tuned:lean", "45")
    has("tuned", function(t) return math.abs(t.lean - math.pi / 4) < 1e-3 end, "an angle is typed in degrees")

    -- a field of a group in a group: the game gets the one value, and Keep writes that alone
    help.fold(test, a .. ":tuned:jump")
    help.fold(test, a .. ":tuned:jump.air")
    check(hasKeep(a .. ":tuned:jump.air.drag", false), "a field that nobody changed has no Keep")
    type(a .. ":tuned:jump.air.drag", "0.7")
    has("tuned", function(t) return t.told:find("^0.7 ") and t.jump.air.turns == false end, "the script reads the new field")
    check(text() == before, "the node file is as it was:" .. text())
    keep(a .. ":tuned:jump.air.drag")
    check(file(1).tuned.jump.air.drag == 0.7 and file(1).tuned.jump.label == nil and file(1).tuned.jump.air.turns == nil,
      "Keep writes the one field into the node file:" .. text())
    check(hasKeep(a .. ":tuned:jump.air.drag", false), "and a kept field has no Keep any more")
    test.key("Ctrl+Z")
    check(waitUntil(test, function() return text() == before end, 4), "one undo takes the kept field out of the file:" .. text())

    -- a group of numbers on one row has one Keep, which writes the one that the user changed
    type(a .. ":thing:box.width", "64")
    has("thing", function(t) return t.box.width == 64 and t.box.height == 32 end, "a number of a group on one row")
    keep(a .. ":thing:box")
    check(file(1).thing.box.width == 64 and file(1).thing.box.height == nil, "Keep writes the one number:" .. text())

    -- an item of a list, in place: the script has the item from before
    help.fold(test, a .. ":tuned:waves")
    help.fold(test, a .. ":tuned:waves#2")
    type(a .. ":tuned:waves#2.count", "9")
    has("tuned", function(t) return t.told:find("^0.7 9 ") end, "the script's own item has the new count")
    keep(a .. ":tuned:waves#2.count")
    local waves = file(1).tuned.waves
    check(#waves == 2 and waves[2].count == 9 and waves[2].from == "bbbbbb" and waves[1].count == 2, "Keep writes it into the item of the file:" .. text())
    help.fold(test, a .. ":tuned:waves")
    -- of a list that the script took the first item out of, the items have other numbers than the file's
    before = text()
    help.fold(test, a .. ":tuned:queue")
    type(a .. ":tuned:queue#1", "9")
    has("tuned", function(t) return t.queue[1] == 9 and t.queue[2] == 6 end, "an item of a list that the script changed takes a value")
    keep(a .. ":tuned:queue#1")
    check(text() == before, "and its Keep, dimmed, writes nothing:" .. text())

    -- nor does the Keep of an item that the user takes out of it
    test.click(help.inspected(test, a .. ":tuned:queue#1:remove"))
    has("tuned", function(t) return #t.queue == 1 and t.queue[1] == 6 end, "an item goes out of a list that the script changed")
    keep(a .. ":tuned:queue")
    check(text() == before, "and the list's Keep, dimmed, writes nothing:" .. text())
    help.fold(test, a .. ":tuned:queue")

    -- the inspector of a running node adds items to a list and takes them out, as a node file's does; the script tells what it has
    local function lists(wanted, what)
      has("tuned", function(t) return t.lists:find(wanted, 1, true) ~= nil end, what .. ": " .. game("tuned").lists)
    end
    help.fold(test, a .. ":tuned:waves")
    test.click(help.inspected(test, a .. ":tuned:waves:add"))
    lists("waves 2 9 1,", "+ gives the running list an item with its defaults")
    check(hasKeep(a .. ":tuned:waves", true) and text() == before, "the list has a Keep in its heading, and the node file is as it was:" .. text())
    help.fold(test, a .. ":tuned:waves#3")
    type(a .. ":tuned:waves#3.count", "7")
    lists("waves 2 9 7,", "the new item's value is the user's")
    check(hasKeep(a .. ":tuned:waves#3.count", false), "which the list's Keep writes, and none of its own")
    test.click(help.inspected(test, a .. ":tuned:waves#1:remove"))
    lists("waves 9 7,", "\u{00D7} takes an item out")
    check(game("tuned").told:find("^0.7 9 "), "and leaves the others as they are, so the script's own item is in it still")
    keep(a .. ":tuned:waves")
    waves = file(1).tuned.waves
    check(#waves == 2 and waves[1].count == 9 and waves[1].from == "bbbbbb" and waves[1].name == "second" and waves[2].count == 7,
      "Keep writes the whole list, with what the inspector cannot change in it:" .. text())
    check(hasKeep(a .. ":tuned:waves", false), "and a kept list has no Keep any more")
    test.key("Ctrl+Z")
    check(waitUntil(test, function() return text() == before end, 4) and hasKeep(a .. ":tuned:waves", true), "one undo takes the list back:" .. text())
    -- which Keep still takes the place of, but not of one that changed in the node file since
    help.act(test, "setProperty", FILE, { "aaaaaa" }, "tuned", "waves", { { count = 4, from = "bbbbbb", name = "first" } })
    local changed = text()
    test.wait(0.2)
    keep(a .. ":tuned:waves")
    check(text() == changed, "Keep does not write over a list that changed in the node file:" .. text())
    test.key("Ctrl+Z")
    check(waitUntil(test, function() return text() == before end, 4), "undo of the node file's change:" .. text())
    keep(a .. ":tuned:waves")
    check(#file(1).tuned.waves == 2 and file(1).tuned.waves[2].count == 7, "and Keep writes it again:" .. text())
    help.fold(test, a .. ":tuned:waves")

    -- a list that a script takes an item out of after the user's change: Keep writes the user's list, and what is changed after it is no more
    -- known by its number
    help.fold(test, a .. ":tuned:gone")
    test.click(help.inspected(test, a .. ":tuned:gone:add"))
    lists("gone 3", "the script takes the first out of its four")
    test.wait(0.3)
    keep(a .. ":tuned:gone")
    check(table.concat(file(1).tuned.gone, " ") == "1 2 3 0", "Keep writes the user's list, not the script's:" .. text())
    before = text()
    type(a .. ":tuned:gone#1", "8")
    has("tuned", function(t) return t.gone[1] == 8 end, "an item of it takes a value")
    keep(a .. ":tuned:gone")
    check(text() == before, "which is another in the node file, so Keep is dimmed:" .. text())
    help.fold(test, a .. ":tuned:gone")

    -- a node is not chosen in the running game: its list gives items away, and gets none
    help.fold(test, a .. ":tuned:aims")
    test.click(help.inspected(test, a .. ":tuned:aims:add"))
    test.click(help.inspected(test, a .. ":tuned:aims#1:remove"))
    lists("aims 1,", "a list of nodes loses an item and gets none")
    keep(a .. ":tuned:aims")
    check(#file(1).tuned.aims == 1 and file(1).tuned.aims[1] == "aaaaaa", "and Keep writes the node that is left:" .. text())
    help.fold(test, a .. ":tuned:aims")

    -- the game follows a drag, whose Keep comes at the release, so nothing moves under the pointer
    before = text()
    local x, y = help.inspected(test, a .. ":tuned:power:slide", 0.3)
    local wide = rects()[a .. ":tuned:power:slide"].width
    test.press(x, y)
    test.move(x + 20, y)
    test.move(x + 30, y)
    check(waitUntil(test, function() return not game("tuned").lists:find("power 10,", 1, true) end, 4), "the script reads a slider's value in mid-drag")
    test.wait(0.3)
    check(rects()[a .. ":tuned:power:keep"] == nil and rects()[a .. ":tuned:power:slide"].width == wide, "and no Keep comes up yet")
    test.key("Escape")
    lists("power 10,", "Escape gives the game the value from before the drag")
    test.release(x + 30, y)
    test.wait(0.3)
    check(rects()[a .. ":tuned:power:keep"] == nil, "which needs no Keep")
    test.drag(x, y, x + 30, y)
    local power = game("tuned").power
    check(power ~= 10, "the inspector shows the value of the release at once")
    lists(("power %d,"):format(power), "and the game has it")
    keep(a .. ":tuned:power")
    check(file(1).tuned.power == power, "which Keep writes:" .. text())

    -- a vector in a list, one of its numbers
    help.fold(test, a .. ":tuned:path")
    type(a .. ":tuned:path#2:x", "30")
    has("tuned", function(t) return t.told:find("^0.7 9 30 ") and t.path[2].y == 4 end, "the script reads the point's new place")
    keep(a .. ":tuned:path#2")
    local path = file(1).tuned.path
    check(path[2].x == 30 and path[2].y == 4 and path[1].x == 1, "which Keep writes with its other number:" .. text())

    -- an item of the list that is locked in the node file
    before = text()
    help.fold(test, a .. ":tuned:spare")
    type(a .. ":tuned:spare#1", "5")
    has("tuned", function(t) return t.spare[1] == 5 end, "an item of a locked list changes in the game")
    keep(a .. ":tuned:spare#1")
    check(text() == before, "and stays as it is in the node file:" .. text())

    -- a curve stays one that the script reads with at
    check(game("tuned").told:find("0.75$"), "the curve at a quarter: " .. game("tuned").told)
    test.click(help.inspected(test, a .. ":tuned:fade", 0.5, 0.1))
    has("tuned", function(t) return #t.fade == 3 and not t.told:find("0.75$") end, "a click on the curve gives it a point")
    keep(a .. ":tuned:fade")
    check(#(file(1).tuned.fade or {}) == 3, "which Keep writes:" .. text())

    -- a value of a shader's pass, which starts with the shader's own
    local b = choose("B", 136, 56)
    help.fold(test, b .. ":onlr.shader:passes")
    help.fold(test, b .. ":onlr.shader:passes#1")
    local amount = b .. ":onlr.shader:passes#1.values.amount"
    check(waitUntil(test, function() return rects()[amount] ~= nil end, 10), "the pass shows its shader's values")
    type(amount, "0.9")
    has("onlr.shader", function(t) return t.passes[1].shader == "fade.glsl" and t.passes[1].values.amount == 0.9 end, "the pass gets a new value")
    check(hasKeep(amount, true), "with a Keep")
    type(amount, "0.5")
    check(hasKeep(amount, false), "and none when it is what the shader starts it with")
    type(amount, "0.9")
    keep(amount)
    check(file(2).onlr.shader.passes[1].values.amount == 0.9 and file(2).onlr.shader.passes[1].shader == "fade.glsl",
      "Keep writes it into the pass of the file:" .. text())

    -- the project closes while its game plays and the inspector shows a running node: the panels let the game go with it (DESIGN 12.1)
    test.call("onlr.discard", FILE)
    test.call("onlr.close")
    test.wait()
    test.match(test.call("onlr.folder"), "", "the project is closed")
    test.match(test.call("onlr.running").playing, false, "and no game plays for the panels")
    check(rects()[amount] == nil, "nor does the inspector show its node")
    help.noFault(test)
  end,
}
