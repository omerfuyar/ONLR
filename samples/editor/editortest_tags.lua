-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
local help = dofile("editorhelp.lua")
local read, check, panelOf = help.read, help.check, help.panelOf

-- a component whose properties take a tag or a layer, which this part alone has
do
  local f = assert(io.open("components/chaser.lua", "wb"))
  f:write([[local onlr = require("onlr")
local Chaser = {}
Chaser.prey = onlr.property.string("coin", { pick = "tag" })
Chaser.leader = onlr.property.string("", { pick = "tag", required = true })
Chaser.fears = onlr.property.list(onlr.property.string("", { pick = "tag" }))
Chaser.layer = onlr.property.string("default", { pick = "layer" })
Chaser.home = onlr.property.string("", { pick = "layer" })
return Chaser
]])
  f:close()
end

-- The inspector's Tags row (DESIGN 13.4): its chips, its menu of the project's tags with New tag, several chosen nodes, and an
-- instance, whose own list takes the place of its base's (DESIGN 9).
local function tagsTest(test)
  local inspector = panelOf(test, "onlr.inspector")
  local tree = test.rect(panelOf(test, "onlr.hierarchy"))
  local function rects()
    return test.panel(inspector).test.rects or {}
  end
  -- the rows of the node hierarchy are Start, A, B and Part
  local function choose(i, id, mods)
    test.click(tree.x + 60, tree.y + 71 + 21 * (i - 1), nil, mods)
    check(help.waitUntil(test, function()
      return rects()[id .. ":tags:add"] ~= nil
    end), "the inspector shows the Tags row of " .. id)
  end
  local function labels()
    local out = {}
    for _, entry in ipairs(test.menu() or {}) do
      out[#out + 1] = entry.label
    end
    return table.concat(out, ", ")
  end
  local function add(id)
    test.click(help.inspected(test, id .. ":tags:add"))
  end
  local function saved(path)
    help.save(test)
    return (read(path):gsub("%s+", " "))
  end

  -- clicking New tag without typing warns in the console instead of crashing on nil search text
  choose(2, "aaaaaa")
  add("aaaaaa")
  test.choose("New tag")
  check(help.waitUntil(test, function()
    for _, line in ipairs(test.panel(panelOf(test, "console.log")).test.order or {}) do
      if type(line) == "string" and line:find("Type the new tag's name", 1, true) then
        return true
      end
    end
  end, 4), "clicking New tag without typing warns in the console")

  -- New tag, named by the menu's search, on a node without tags
  choose(2, "aaaaaa")
  add("aaaaaa")
  test.match(labels(), "New tag", "no node has a tag, so the menu makes one")
  test.text("flying")
  test.key("Return")
  check(rects()["aaaaaa:tags:flying"], "a new tag shows as a chip")
  add("aaaaaa")
  test.text("enemy")
  test.key("Return")
  check(saved("nodes/start.lua"):find('tags = { "enemy", "flying", }', 1, true), "the file holds the tags by their names: " .. read("nodes/start.lua"))

  -- another node's menu offers the project's tags, and not those that it has
  choose(3, "bbbbbb")
  add("bbbbbb")
  check(labels():find("enemy") and labels():find("flying"), "the menu lists the tags in use: " .. labels())
  test.choose("enemy")
  add("bbbbbb")
  check(not labels():find("enemy") and labels():find("flying"), "and not one that the node has: " .. labels())
  test.key("Escape")

  -- an instance's own list, whose mark reverts it to its base's, which has none
  choose(4, "p4rt01")
  add("p4rt01")
  test.choose("flying")
  check(saved("nodes/start.lua"):find('["p4rt00"] = { posX = 200, posY = 40, tags = { "flying", }, }', 1, true),
    "an instance's tags are its change: " .. read("nodes/start.lua"))
  check(not read("nodes/part.lua"):find("tags", 1, true), "its base's file stays as it was")
  test.click(help.inspected(test, "p4rt01:tags:reset"))
  check(not saved("nodes/start.lua"):find('"flying", }, }, }, }', 1, true) and not rects()["p4rt01:tags:flying"],
    "its reset reverts it to the base's: " .. read("nodes/start.lua"))

  -- a chip's click takes the tag off, and an undo gives it back
  choose(2, "aaaaaa")
  test.click(help.inspected(test, "aaaaaa:tags:enemy"))
  check(not rects()["aaaaaa:tags:enemy"] and rects()["aaaaaa:tags:flying"], "a click on a chip takes its tag off")
  test.key("Ctrl+Z")
  check(rects()["aaaaaa:tags:enemy"], "an undo gives it back")

  -- of two chosen nodes, A with enemy and flying and B with enemy, the menu gives both the tag that one lacks, as one change
  test.click(tree.x + 60, tree.y + 71 + 21 * 2, nil, "Ctrl")
  check(help.waitUntil(test, function()
    return rects()["bbbbbb,aaaaaa:tags:flying"] ~= nil
  end), "two nodes show the tags of both")
  add("bbbbbb,aaaaaa")
  check(labels():find("flying") and not labels():find("enemy"), "the menu offers the tag that one of them lacks: " .. labels())
  test.choose("flying")
  local _, count = saved("nodes/start.lua"):gsub('tags = { "enemy", "flying", }', "")
  check(count == 2, "both have both tags: " .. read("nodes/start.lua"))
  test.key("Ctrl+Z")
  _, count = saved("nodes/start.lua"):gsub('tags = { "enemy", "flying", }', "")
  check(count == 1, "one undo takes it off again: " .. read("nodes/start.lua"))

  -- a property whose pick is "tag" (DESIGN 6.2) is a dropdown with the same menu, with None, and its default is one of the tags
  choose(2, "aaaaaa")
  help.act(test, "addComponent", "nodes/start.lua", { "aaaaaa" }, "chaser")
  test.click(help.inspected(test, "aaaaaa:chaser:prey"))
  test.match(labels(), "New tag, None, coin, enemy, flying", "the dropdown's menu")
  test.choose("enemy")
  check(saved("nodes/start.lua"):find('chaser = { prey = "enemy", }', 1, true), "it holds the tag as a text: " .. read("nodes/start.lua"))
  test.click(help.inspected(test, "aaaaaa:chaser:prey"))
  test.text("boss")
  test.key("Return")
  check(saved("nodes/start.lua"):find('chaser = { prey = "boss", }', 1, true), "New tag chooses the tag that it makes: " .. read("nodes/start.lua"))
  add("aaaaaa")
  check(labels():find("boss", 1, true), "which the Tags row offers then: " .. labels())
  test.key("Escape")
  test.click(help.inspected(test, "aaaaaa:chaser:prey"))
  test.choose("None")
  check(saved("nodes/start.lua"):find('chaser = { prey = "", }', 1, true), "None is an empty text: " .. read("nodes/start.lua"))
  -- each item of a list of them is one too
  test.click(help.inspected(test, "aaaaaa:chaser:fears"))
  test.click(help.inspected(test, "aaaaaa:chaser:fears:add"))
  test.click(help.inspected(test, "aaaaaa:chaser:fears#1"))
  test.choose("flying")
  check(saved("nodes/start.lua"):find('fears = { "flying", }', 1, true), "a list's item holds its tag: " .. read("nodes/start.lua"))


  -- a property whose pick is "layer" is a dropdown of the manifest's layers (DESIGN 3.2, 6.2): one, default, when it declares none; a layer that
  -- it does not declare stands first, and None where the property's default is empty
  local function layersOf(name)
    test.click(help.inspected(test, "aaaaaa:chaser:" .. name))
    return labels()
  end
  test.match(layersOf("layer"), "default", "a manifest without layers has one")
  test.key("Escape")
  test.call("onlr.setManifest", "layers", { "default", "player", "ghost" })
  test.wait(0.2)
  test.match(layersOf("layer"), "default, player, ghost", "the manifest's layers, in its order")
  test.choose("ghost")
  check(saved("nodes/start.lua"):find('layer = "ghost"', 1, true), "it holds the layer as a text: " .. read("nodes/start.lua"))
  test.match(layersOf("home"), "None, default, player, ghost", "None, where the property's default is empty")
  test.choose("player")
  check(saved("nodes/start.lua"):find('home = "player"', 1, true), "it holds the layer: " .. read("nodes/start.lua"))
  test.match(layersOf("home"), "None, default, player, ghost", "None still stands in it, two above the chosen one")
  test.key("Up")
  test.key("Up")
  test.key("Return")
  check(not saved("nodes/start.lua"):find("home = ", 1, true), "None is the default again: " .. read("nodes/start.lua"))
  test.call("onlr.setManifest", "layers", { "default", "player" })
  test.wait(0.2)
  test.match(layersOf("layer"), "ghost, default, player", "a layer that the manifest lost stands first, as the node has it")
  test.key("Escape")
  test.call("onlr.setManifest", "layers", nil)

  help.act(test, "removeComponent", "nodes/start.lua", { "aaaaaa" }, "chaser")

  -- Node hierarchy filters by #tag, and Search (Ctrl+K) finds nodes by tag with #tag in their detail.
  test.click(tree.x + 60, tree.y + 10)
  test.key("Ctrl+F")
  test.text("#flying")
  check(help.waitUntil(test, function()
    local marks = test.panel(panelOf(test, "onlr.hierarchy")).test.marks or {}
    return marks["aaaaaa:hidden"] ~= nil and marks["bbbbbb:hidden"] == nil
  end, 4), "hierarchy #flying shows A and hides B")
  test.key("Escape")
  test.key("Escape")
  test.call("onlr.search")
  local searchId = panelOf(test, "onlr.search")
  test.text("#flying")
  check(help.waitUntil(test, function()
    local shown = test.panel(searchId).test.shown or {}
    local sawA, sawB = false, false
    for _, line in ipairs(shown) do
      if line:find("Node A ", 1, true) and line:find("#flying", 1, true) then sawA = true end
      if line:find("Node B ", 1, true) then sawB = true end
    end
    return sawA and not sawB
  end, 4), "Search finds A by #flying with tag in detail")
  test.key("Ctrl+A")
  test.text("#enemy")
  check(help.waitUntil(test, function()
    local shown = test.panel(searchId).test.shown or {}
    local sawA, sawB = false, false
    for _, line in ipairs(shown) do
      if line:find("Node A ", 1, true) and line:find("#enemy", 1, true) then sawA = true end
      if line:find("Node B ", 1, true) and line:find("#enemy", 1, true) then sawB = true end
    end
    return sawA and sawB
  end, 4), "Search finds both A and B by #enemy")
  test.call("ecs.layout.close")

  -- the running game's node shows its tags, and a change goes to the game (DESIGN 12.6)
  test.key("F5")
  local function running(tag)
    for id in pairs(rects()) do
      local node = id:match("^(run%d+):tags:" .. tag .. "$")
      if node then
        return node
      end
    end
  end
  local node
  local view, shown = test.rect(panelOf(test, "onlr.view")), test.panel(panelOf(test, "onlr.view")).test
  check(help.waitUntil(test, function()
    -- A's square, 32 pixels wide from its place, 40, 40
    test.click(view.x + (56 - shown.x) * shown.zoom, view.y + (56 - shown.y) * shown.zoom)
    test.wait(0.3)
    node = running("enemy")
    return node ~= nil
  end, 20), "a running node shows its tags")
  test.click(help.inspected(test, node .. ":tags:flying"))
  check(help.waitUntil(test, function()
    return running("enemy") and not running("flying")
  end), "a chip's click takes the tag off in the game")
  add(node)
  test.choose("flying")
  check(help.waitUntil(test, function()
    return running("flying") ~= nil
  end), "and the menu adds one")
  test.call("onlr.stop")
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    tagsTest(test)
    help.noFault(test)
  end,
}
