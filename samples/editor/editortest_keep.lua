-- The editor's test of Keep (DESIGN 12.6, 16): a value that the user changes while the game plays goes into the node file with its row's
-- Keep, and only then. Runs beside editortest.lua on a copy of the sample of its own.

local help = dofile("editorhelp.lua")
local check, panelOf, waitUntil = help.check, help.panelOf, help.waitUntil
help.playInWindow()

local FILE, SHOT = "nodes/start.lua", "nodes/shot.lua"

-- what a game does to its tree: a node of its own with a component, an instance of another node file, one of whose nodes goes to
-- another parent, and a tag that a script puts on a node
help.write("components/maker.lua", [[
local onlr = require("onlr")

local Maker = {}

function Maker:load()
  local made = onlr.tree.newNode("Made", self.node)
  made.posX, made.posY = 40, 160
  made:addComponent("onlr.shape")
  made:addComponent("onlr.paint")
  onlr.tree.spawn("nodes/shot.lua", 120, 160, self.node):getChildren()[1]:setParent(self.node)
  self.node:getChildren()[1]:addTag("alerted")
end

return Maker
]])
help.write(SHOT, [[
return {
  format = 1,
  id = "sh0t00",
  name = "Shot",
  components = { thing = { speed = 7 }, onlr = { shape = {}, paint = {} } },
  children = {
    { id = "tr41l0", name = "Trail", posX = 200, posY = 160, components = { thing = {}, onlr = { shape = {}, paint = {} } } },
  },
}
]])

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    local viewId, inspector = panelOf(test, "onlr.view"), panelOf(test, "onlr.inspector")
    local function text(file)
      return "\n" .. test.call("onlr.text", file or FILE)
    end
    local function rects()
      return test.panel(inspector).test.rects or {}
    end
    -- a node of a file, by its name
    local function nodeOf(name, file)
      local function find(node)
        if node.name == name then
          return node
        end
        for _, child in ipairs(node.children or {}) do
          local found = find(child)
          if found then
            return found
          end
        end
      end
      return assert(find(assert(load(test.call("onlr.text", file or FILE)))()), "no node " .. name)
    end

    help.ready(test)
    help.waitTypes(test, { "thing", "onlr.shape", "onlr.paint" })
    help.closeViewer(test)
    check(help.act(test, "addComponent", FILE, "st4rt0", "maker").ok, "the test's component is on Start")
    -- a value that is locked in the node file stays as it is there (DESIGN 13.4)
    test.call("onlr.choose", FILE, { "aaaaaa" })
    check(waitUntil(test, function() return rects()["aaaaaa:thing:count:lock"] ~= nil end, 4), "the inspector shows A")
    test.click(help.inspected(test, "aaaaaa:thing:count:lock"))

    test.key("F5")
    local view = test.rect(viewId)
    -- the number of a running node, once the game sent its tree
    local function numberOf(name)
      for _, node in ipairs(test.call("onlr.running").tree or {}) do
        if node.name == name then
          return node.n
        end
      end
    end
    check(waitUntil(test, function()
      local shown = test.panel(viewId).test
      return test.panel(viewId).title == "Running game" and numberOf("Trail") ~= nil and shown.drawn
    end, 20), "the node view shows the running game")
    -- chooses a running node by a click on it in the node view, and gives the start of its rows' ids
    local function choose(name, wx, wy)
      local shown, key = test.panel(viewId).test, "run" .. numberOf(name)
      check(waitUntil(test, function()
        test.click(view.x + (wx - shown.x) * shown.zoom, view.y + (wy - shown.y) * shown.zoom)
        test.wait(0.3)
        return rects()[key .. ":name"] ~= nil
      end, 10), "a click chooses the running " .. name)
      return key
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
      test.click(help.inspected(test, id .. ":keep"))
      test.wait(0.2)
    end

    -- A's speed, 25 in the file: a change gets a Keep in its row, and the file has it only after a click there
    local a = choose("A", 56, 56)
    check(hasKeep(a .. ":thing:speed", false), "a value that nobody changed has no Keep")
    local before = text()
    type(a .. ":thing:speed", "60")
    check(hasKeep(a .. ":thing:speed", true), "a changed value has a Keep")
    check(text() == before, "and the node file is as it was:" .. text())
    keep(a .. ":thing:speed")
    check(nodeOf("A").components.thing.speed == 60, "Keep writes it into the node file:" .. text())
    check(hasKeep(a .. ":thing:speed", false), "a kept value has no Keep any more")
    -- one undo takes it back, and Keep is there again, as the game still has the value
    test.key("Ctrl+Z")
    check(waitUntil(test, function() return text() == before end, 4), "one undo takes the kept value out of the file:" .. text())
    check(hasKeep(a .. ":thing:speed", true) and test.panel(viewId).title == "Running game", "and its row has its Keep again")
    keep(a .. ":thing:speed")
    -- a value set back to what the node file has needs no Keep
    type(a .. ":thing:label", "other")
    check(hasKeep(a .. ":thing:label", true), "a changed text has a Keep")
    type(a .. ":thing:label", "thing")
    check(hasKeep(a .. ":thing:label", false), "and none when it is what the node file has")
    -- the value that is locked in the node file: its Keep is dimmed
    type(a .. ":thing:count", "5")
    check(hasKeep(a .. ":thing:count", true), "a locked value's change has its Keep too")
    keep(a .. ":thing:count")
    check(nodeOf("A").components.thing.count == nil, "but it writes nothing:" .. text())

    -- a drag in the view of the running game changes the place, whose row keeps both numbers as one change
    before = text()
    local shown = test.panel(viewId).test
    local x, y = view.x + (56 - shown.x) * shown.zoom, view.y + (56 - shown.y) * shown.zoom
    test.drag(x, y, x + 16 * shown.zoom, y + 24 * shown.zoom)
    check(hasKeep(a .. ":posX", true), "a drag in the view gives the place a Keep")
    keep(a .. ":posX")
    check(nodeOf("A").posX > 50 and nodeOf("A").posY > 56, "which writes both of its numbers:" .. text())
    test.key("Ctrl+Z")
    check(waitUntil(test, function() return text() == before end, 4), "one undo takes both back:" .. text())

    -- a component's on and off, in its heading
    test.click(help.inspected(test, a .. ":onlr.paint:enabled"))
    check(hasKeep(a .. ":onlr.paint:enabled", true), "a component that is turned off has a Keep in its heading")
    keep(a .. ":onlr.paint:enabled")
    check(nodeOf("A").components.onlr.paint.enabled == false, "which writes that it is off:" .. text())

    -- the tags: the one that the user adds, and not the script's
    test.click(help.inspected(test, a .. ":tags:add"))
    test.wait(0.2)
    test.text("boss")
    test.wait(0.2)
    test.key("Return")
    check(hasKeep(a .. ":tags", true), "a new tag gives the tags a Keep")
    -- the game's answer puts the tag's chip into the row, which moves its Keep
    check(waitUntil(test, function() return rects()[a .. ":tags:boss"] ~= nil end, 4), "and the row shows the tag")
    keep(a .. ":tags")
    local kept = nodeOf("A").tags or {}
    check(#kept == 1 and kept[1] == "boss", "which writes the user's tag alone:" .. text())

    -- a node of an instance: its value is a change of the instance in the file that plays, and the base stays
    local base = text("nodes/part.lua")
    local tip = choose("Tip", 208, 112)
    type(tip .. ":thing:speed", "9")
    check(hasKeep(tip .. ":thing:speed", true), "an instance's node has a Keep")
    keep(tip .. ":thing:speed")
    check(text():find("%[\"t1p000\"%] = {%s*components = {%s*thing = {%s*speed = 9,") ~= nil, "which writes a change of the instance:" .. text())
    check(text("nodes/part.lua") == base, "and not its base:" .. text("nodes/part.lua"))

    -- a node that a script spawned goes into the spawned file, also after it went to another parent
    local start = text()
    for name, place in pairs({ Shot = { 136, 176 }, Trail = { 216, 176 } }) do
      local key = choose(name, place[1], place[2])
      type(key .. ":thing:speed", "33")
      check(hasKeep(key .. ":thing:speed", true), "the spawned " .. name .. " has a Keep")
      keep(key .. ":thing:speed")
      check(nodeOf(name, SHOT).components.thing.speed == 33, "which writes into the spawned file:" .. text(SHOT))
    end
    check(text() == start, "and not into the file that plays:" .. text())

    -- a node that a script made is in no node file, so its Keep is dimmed
    local made = choose("Made", 56, 176)
    type(made .. ":posX", "44")
    check(hasKeep(made .. ":posX", true), "the change of a made node shows a Keep")
    keep(made .. ":posX")
    check(text() == start, "which writes nothing:" .. text())

    -- Stop: the kept values are in the file, and the others are gone
    test.key("Shift+F5")
    check(waitUntil(test, function() return not test.call("onlr.running").playing end, 10), "the game stops")
    check(nodeOf("A").components.thing.speed == 60 and nodeOf("A").components.thing.label == nil, "the file has the kept value alone:" .. text())
    help.noFault(test)
  end,
}
