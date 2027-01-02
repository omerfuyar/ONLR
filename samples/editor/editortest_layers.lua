-- The editor's test of the project's layers (DESIGN 7.2, 13.2, 16): the sections of Project settings, which show with what a package reads;
-- a layer that is added, renamed in every node as one change, and removed, which a node that uses it prevents; and the boxes of the grids,
-- which the manifest holds as the engine reads them.
-- Runs beside editortest.lua on a copy of the sample of its own.
local help = dofile("editorhelp.lua")
local check, panelOf, waitUntil = help.check, help.panelOf, help.waitUntil

-- a component of the project's own whose properties take a layer, in a list and in a group too, and one that another starts on by itself
help.write("components/guard.lua", [[
local onlr = require("onlr")

local Guard = {}
Guard.fears = onlr.property.list(onlr.property.string("ghost", { pick = "layer" }))
Guard.sight = onlr.property.group({ layer = onlr.property.string("default", { pick = "layer" }), far = onlr.property.number(10) })
Guard.home = onlr.property.string("", { pick = "layer" })
Guard.title = onlr.property.string("")

function Guard:hide()
  self.sight.layer = "ghost"
  self.title = "ghost"
end

return Guard
]])
-- a node with it, whose title is no layer, and an instance whose base has it too
help.write("nodes/guard.lua", [[
return {
  format = 1,
  id = "gu4rd0",
  name = "Guard",
  components = { guard = { title = "ghost" } },
}
]])
help.write("nodes/yard.lua", [[
return {
  format = 1,
  id = "y4rd00",
  name = "Yard",
  children = {
    { id = "gu4rd1", name = "One", components = { guard = { fears = { "ghost" }, sight = { layer = "ghost" }, title = "ghost" } } },
    { id = "gu4rd2", instance = { base = "nodes/guard.lua", changes = { ["gu4rd0"] = { components = { guard = { home = "ghost" } } } } } },
  },
}
]])

-- a component that shows in a node view how the manifest scales images: green for nearest, red for linear
help.write("components/lens.lua", [[
local Lens = {}

function Lens:drawEditor()
  local nearest = love.graphics.getDefaultFilter() == "nearest"
  love.graphics.setColor(nearest and 0 or 1, nearest and 1 or 0, 0)
  love.graphics.rectangle("fill", 0, 0, 40, 40)
end

return Lens
]])

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    -- the tests beside this one are scripts of the project's folder too, and name its layers
    for _, entry in ipairs(test.call("fs.list", help.here(test), "")) do
      if entry.name:match("^editor.*%.lua$") then
        help.remove(test, entry.name)
      end
    end
    -- an ira-script with a block that sets a layer, and one whose text is no layer
    help.makeFolder(test, "ira-scripts")
    help.write("ira-scripts/haunt.lua", [[
return {
  format = 1,
  blocks = {
    { id = "se0000", type = "property.set", x = 240, y = 0, values = { name = "layer", value = "ghost" } },
    { id = "tx0000", type = "value.text", x = 0, y = 0, values = { value = "ghost" } },
  },
}
]])
    help.ready(test)
    help.waitTypes(test, { "guard" })
    local GUARD, YARD, MANIFEST = "nodes/guard.lua", "nodes/yard.lua", "manifest.lua"

    test.call("onlr.showProjectSettings")
    test.wait(0.2)
    local settings = panelOf(test, "onlr.settings")
    local function shows(id)
      return test.panel(settings).test.rects[id] ~= nil
    end
    local function at(id)
      return help.placeIn(test, "onlr.settings", id)
    end
    local function press(id)
      test.click(at(id))
      test.wait()
    end
    -- types a name into a layer's field, and gives it with Return
    local function name(id, text)
      press(id)
      test.key("Ctrl+A")
      test.text(text)
      test.wait()
      test.key("Return")
      test.wait()
    end
    -- a file's text on one line, as the editor would save it now
    local function held(path)
      return (test.call("onlr.text", path):gsub("%s+", " "))
    end
    local function holds(path, text, message)
      check(held(path):find(text, 1, true) ~= nil, message .. ": " .. held(path))
    end
    local function lacks(path, text, message)
      check(held(path):find(text, 1, true) == nil, message .. ": " .. held(path))
    end
    -- the console's lines that hold a text, in the order of the letters
    local function said(text)
      local found = help.said(test, text)
      table.sort(found)
      return table.concat(found, "\n")
    end

    -- the guard has layers, so their names show, and no grid, as no package of the project reads which of them meet
    check(shows("layer:1") and not shows("collisions:heading") and not shows("shadows:heading"), "a component that takes a layer shows Layers alone")
    check(test.call("onlr.addPackage", "bump"), "bump is added")
    check(waitUntil(test, function()
      return shows("collisions:heading") and not shows("shadows:heading")
    end), "bump reads collisions, so its grid shows")

    -- a new layer: its name is typed at once, and Return adds it after the others
    press("layer:add")
    check(waitUntil(test, function()
      return shows("layer:new")
    end), "the + shows an empty field")
    test.text("player")
    test.wait()
    test.key("Return")
    holds(MANIFEST, 'layers = { "default", "player", }', "the manifest declares the new layer")
    check(shows("layer:2") and not shows("layer:new"), "and it shows after the others")
    -- a name that is taken keeps the typing, and Escape adds nothing
    press("layer:add")
    test.text("player")
    test.wait()
    test.key("Return")
    check(shows("layer:new"), "a name that is taken is refused")
    test.key("Escape")
    test.wait()
    check(not shows("layer:new"), "Escape leaves the new layer out")
    holds(MANIFEST, 'layers = { "default", "player", }', "and the layers are as they were")
    press("layer:add")
    test.text(" ghost ")
    test.wait()
    test.key("Return")
    holds(MANIFEST, 'layers = { "default", "player", "ghost", }', "a name is written without the spaces around it")

    -- the boxes: one for each pair of a symmetric grid, which the manifest names once when it is off
    check(shows("collisions:1:3") and shows("collisions:3:3") and not shows("collisions:3:1"), "a pair has one box")
    press("collisions:2:3")
    holds(MANIFEST, "matrices = { collisions = { player = { ghost = false, }, }, }", "a click takes the box off")
    press("collisions:2:3")
    lacks(MANIFEST, "matrices", "another ticks it again, and the manifest holds only what differs")
    -- written the other way round by hand, it is the same pair, and stays where it was
    test.call("onlr.setManifest", "matrices.collisions", { ghost = { default = false, player = false } })
    test.wait()
    press("collisions:1:3")
    holds(MANIFEST, "matrices = { collisions = { ghost = { player = false, }, }, }", "a box ticks the pair that the manifest has the other way round")

    -- shadows differ by which is the light's, so its grid has a box for each way
    check(test.call("onlr.addPackage", "shadows"), "shadows is added")
    check(waitUntil(test, function()
      return shows("shadows:3:1") and shows("shadows:1:3")
    end), "shadows reads its own, whose grid has both ways")
    press("shadows:3:1")
    holds(MANIFEST, "shadows = { ghost = { default = false, }, }, }", "the row is the light's layer")

    -- a layer that nodes use stays: its × is dimmed, and says how many and where. Of an instance only what it changes counts, and a text that
    -- is no layer does not
    test.match(test.call("onlr.whyLayerStays", "ghost"), "2 nodes use it, in nodes/yard.lua", "what uses ghost")
    test.match(test.call("onlr.whyLayerStays", "default"), "New components start on it", "default stays")
    press("layer:3:remove")
    holds(MANIFEST, 'layers = { "default", "player", "ghost", }', "a click on a dimmed × removes nothing")
    test.match(test.call("onlr.whyLayerStays", "player"), nil, "nothing uses player")

    -- a rename is one change of the manifest, its grids and every node that uses the layer; what is no layer stays as it is, and the console
    -- names the script's lines and the block that still have it
    name("layer:3", "spirit")
    holds(MANIFEST, 'layers = { "default", "player", "spirit", }, matrices = { collisions = { spirit = { player = false, }, }, shadows = { spirit = { default = false, }, }, }',
      "the manifest has the new name in all three")
    holds(YARD, 'guard = { fears = { "spirit", }, sight = { layer = "spirit", }, title = "ghost", }', "in a list and in a group, and not in a text that is no layer")
    holds(YARD, 'guard = { home = "spirit", }', "in an instance's change")
    holds(GUARD, 'guard = { title = "ghost", }', "and not in a file that has no such layer")
    test.match(said("still names the layer"), "A block of ira-scripts/haunt.lua still names the layer ghost, which is spirit now.\n"
      .. "components/guard.lua:10 still names the layer ghost, which is spirit now.\n"
      .. "components/guard.lua:4 still names the layer ghost, which is spirit now.", "the block and the script's lines")
    -- a name that is taken, and one of spaces, stay typed and change nothing
    name("layer:3", "player")
    test.key("Escape")
    name("layer:3", "  ")
    test.key("Escape")
    holds(MANIFEST, 'layers = { "default", "player", "spirit", }', "no two layers have one name, and none is empty")
    -- one undo gives all of it back
    test.key("Ctrl+Z")
    test.wait(0.2)
    holds(MANIFEST, 'layers = { "default", "player", "ghost", }, matrices = { collisions = { ghost = { player = false, }, }, shadows = { ghost = { default = false, }, }, }',
      "an undo gives the manifest its name back")
    holds(YARD, 'guard = { fears = { "ghost", }, sight = { layer = "ghost", }, title = "ghost", }', "and the nodes")

    -- a layer that no node uses goes, with what the grids say of it
    press("layer:2:remove")
    holds(MANIFEST, 'layers = { "default", "ghost", }, matrices = { shadows = { ghost = { default = false, }, }, }', "× removes the layer from the list and the grids")
    lacks(MANIFEST, "collisions", "and a grid that says nothing more")
    help.act(test, "setProperty", YARD, { "gu4rd1" }, "guard", "fears", {})
    help.act(test, "setProperty", YARD, { "gu4rd1" }, "guard", "sight", nil)
    test.match(test.call("onlr.whyLayerStays", "ghost"), "1 node uses it, in nodes/yard.lua", "one node less uses it")
    help.act(test, "setProperty", YARD, { "gu4rd2" }, "guard", "home", nil)
    test.wait()
    press("layer:2:remove")
    lacks(MANIFEST, "layers", "a project whose only layer is default declares none")
    lacks(MANIFEST, "ghost", "and no grid")

    -- 16 are the most
    for i = 1, 15 do
      check(test.call("onlr.addLayer", "l" .. i), "layer " .. i + 1)
    end
    test.wait()
    press("layer:add")
    check(shows("layer:16") and shows("collisions:1:16") and not shows("layer:new"), "with 16 layers the + is dimmed")
    test.match(tostring(select(2, test.call("onlr.addLayer", "more"))), "A project has at most 16 layers.", "and a script is told")

    -- Partial instance group override must not count omitted layer fields' defaults as phantom uses of that layer.
    help.write("components/spotter.lua", [[
local onlr = require("onlr")
local Spotter = {}
Spotter.watch = onlr.property.group({
  layer = onlr.property.string("l1", { pick = "layer" }),
  range = onlr.property.number(5),
})
return Spotter
]])
    help.write("nodes/spotter_base.lua", [[
return {
  format = 1,
  id = "sp0tb0",
  name = "SpotterBase",
  components = { spotter = { watch = { layer = "default" } } },
}
]])
    help.write("nodes/spotter_inst.lua", [[
return {
  format = 1,
  id = "sp0ti0",
  name = "SpotterHost",
  children = {
    { id = "sp0ti1", instance = { base = "nodes/spotter_base.lua", changes = { ["sp0tb0"] = { components = { spotter = { watch = { range = 20 } } } } } } },
  },
}
]])
    help.waitTypes(test, { "spotter" })
    check(waitUntil(test, function()
      return test.call("onlr.file", "nodes/spotter_inst.lua") ~= nil
    end, 4), "spotter_inst loads")
    test.match(test.call("onlr.whyLayerStays", "l1"), nil, "partial instance group override omits default layer l1 and does not block deletion")
    help.remove(test, "nodes/spotter_inst.lua")
    help.remove(test, "nodes/spotter_base.lua")
    help.remove(test, "components/spotter.lua")
    help.settle(test)

    -- the preview has the manifest as the editor holds it, which is not saved here: a light may be on a layer that was just added, and images
    -- are scaled as Project settings says. A light on a layer that is not there fails, and its world with it. The light is a small one, as a
    -- computer that draws in software takes long for soft edges
    help.write("nodes/lamp.lua", [[
return {
  format = 1,
  id = "l4mp00",
  name = "Lamp",
  components = { lens = {} },
  children = {
    { id = "l4mp01", name = "Room", posX = 100, components = { shadows = { world = { quality = "low" } } }, children = {
      { id = "l4mp02", name = "Light", components = { shadows = { light = { layer = "l4", radius = 20, blur = false } } } },
    } },
  },
}
]])
    help.waitTypes(test, { "lens", "shadows.light", "shadows.world" })
    test.call("onlr.openFile", "nodes/lamp.lua")
    local lamp ---@type integer
    local views ---@type string
    check(waitUntil(test, function()
      views = ""
      for _, panel in ipairs(test.panels()) do
        local state = panel.type == "onlr.view" and test.panel(panel.id).test
        if state and state.file == "nodes/lamp.lua" and state.drawn then
          lamp = panel.id
          return true
        end
        views = state and ("%s %s, drawn %s, error %s;"):format(views, tostring(state.file), tostring(state.drawn), tostring(state.error)) or views
      end
    end, 30), "the lamp's file shows:" .. tostring(views) .. " the preview is ready: " .. tostring(test.call("onlr.previewReady")))
    local function fails()
      for _, icon in ipairs(test.panel(lamp).test.icons) do
        if icon.failed then
          return true
        end
      end
      return false
    end
    local function lens()
      local view = test.rect(lamp)
      return test.pixel(view.x + 60, view.y + 60)
    end
    test.wait(0.5)
    check(not fails(), "a light on a layer that is not saved yet works")
    test.call("onlr.setValues", "nodes/lamp.lua", { "l4mp02" }, "shadows.light", { layer = "nowhere" }, "Set layer", "")
    check(waitUntil(test, fails), "one on a layer that is not there fails")
    test.key("Ctrl+Z")
    check(waitUntil(test, function()
      return not fails()
    end), "and works again after an undo")
    check(lens() == "#FF0000", "images are scaled linear without a default filter")
    test.call("onlr.setManifest", "defaultFilter", "nearest")
    check(waitUntil(test, function()
      return lens() == "#00FF00"
    end), "and as the default filter says once it is chosen")

    -- a component that does not load says nothing of its texts, so one that has the layer's name keeps the layer, and it is not renamed
    help.write("components/broken.lua", "return nil + 1\n")
    help.write("nodes/broken.lua", 'return { format = 1, id = "br0ken", name = "Broken", components = { broken = { on = "l3" } } }\n')
    help.waitTypes(test, { "broken" })
    check(waitUntil(test, function()
      return test.call("onlr.whyLayerStays", "l3") == "1 node uses it, in nodes/broken.lua"
    end), "a text of such a component counts")
    test.match(tostring(select(2, test.call("onlr.renameLayer", "l3", "third"))),
      "The component broken is not read yet, and its nodes may be on this layer. Try again once it loads.", "and stops the rename")
    help.noFault(test)
  end,
}
