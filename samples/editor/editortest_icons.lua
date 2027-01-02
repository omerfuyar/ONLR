-- The editor's test of the node view's icons (DESIGN 13.3, 16): a node with nothing to see, itself and under it, shows an icon of what it
-- is, by which it is found, chosen and moved, and its name while the pointer is on it; the Icons overlay, the eye and the lock; and the
-- same in a view of the running game. Runs beside editortest.lua on a copy of the sample of its own.

local help = dofile("editorhelp.lua")
local check, panelOf, waitUntil = help.check, help.panelOf, help.waitUntil
help.playInWindow()

local FILE = "nodes/places.lua"

-- a script, a type that names its icon, and one that names an icon that nothing has
help.write("components/spawner.lua", "return {}\n")
help.write("components/alarm.lua", 'return { editorIcon = "onlr.timer" }\n')
help.write("components/odd.lua", 'return { editorIcon = "no.such" }\n')
-- a script that draws in the game, by a stencil and with the font that its load set, and one that looks otherwise in the editor
help.write("components/bar.lua", [[
local Bar = {}

function Bar:load()
  love.graphics.setFont(love.graphics.newFont(40))
end

function Bar:draw()
  love.graphics.stencil(function()
    love.graphics.rectangle("fill", 0, 0, 60, 20)
  end)
  love.graphics.setStencilTest("greater", 0)
  love.graphics.setColor(0, 1, 1)
  love.graphics.rectangle("fill", 0, 0, 120, 20)
  love.graphics.setStencilTest()
  love.graphics.setColor(1, 1, 1)
  love.graphics.rectangle("fill", 0, 30, love.graphics.getFont():getHeight(), 10)
end

return Bar
]])
help.write("components/both.lua", [[
local Both = {}

function Both:draw()
  love.graphics.setColor(1, 0, 0)
  love.graphics.rectangle("fill", 0, 0, 60, 20)
end

function Both:drawEditor()
  love.graphics.setColor(0, 0, 1)
  love.graphics.rectangle("fill", 0, 0, 60, 20)
end

return Both
]])
help.write(FILE, [[
return {
  format = 1,
  id = "l3v3l0",
  name = "Level",
  children = {
    { id = "gr0und", name = "Ground", posX = 300, posY = 200, components = { onlr = { shape = { width = 200, height = 40 }, paint = { color = { 0, 1, 0, 1 } } } } },
    { id = "sp4wn0", name = "Spawn", posX = 40, posY = 40 },
    { id = "sp4wn1", name = "Bats", posX = 100, posY = 40, components = { spawner = {} } },
    { id = "al4rm0", name = "Alarm", posX = 160, posY = 40, components = { alarm = {}, spawner = {} } },
    { id = "0dd000", name = "Odd", posX = 220, posY = 40, components = { odd = {} } },
    { id = "gr0up0", name = "Group", posX = 40, posY = 120, children = {
      { id = "sh4pe0", name = "Shape", posX = 60, components = { onlr = { shape = { width = 20, height = 20 } } } },
    } },
    { id = "p4irs0", name = "First", posX = 280, posY = 40, children = { { id = "p4irs1", name = "Second" } } },
    { id = "b4r000", name = "Bar", posX = 40, posY = 280, components = { bar = {} } },
    { id = "b0th00", name = "Both", posX = 200, posY = 280, components = { both = {} } },
    { id = "p1le00", name = "Low", posX = 40, posY = 200, components = { onlr = { shape = { width = 40, height = 40 } } } },
    { id = "p1le01", name = "Middle", posX = 40, posY = 200, components = { onlr = { shape = { width = 40, height = 40 } } } },
    { id = "p1le02", name = "High", posX = 40, posY = 200, components = { onlr = { shape = { width = 40, height = 40 } } } },
  },
}
]])

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    help.waitTypes(test, { "alarm", "bar", "both", "odd", "spawner", "onlr.shape" })
    test.call("onlr.openFile", FILE)
    local id = panelOf(test, "onlr.view")
    for _, panel in ipairs(test.panels()) do
      if panel.type == "onlr.view" and panel.workspace == 1 and panel.title == "places.lua" then
        id = panel.id
      end
    end
    local view = test.rect(id)
    -- the icons that show, by their nodes' names, in the running game as in the node file
    local function icons()
      local found = {}
      for _, icon in ipairs(test.panel(id).test.icons or {}) do
        found[icon.path] = icon
      end
      return found
    end
    local function at(path)
      local icon = icons()[path]
      check(icon ~= nil, "the view shows " .. path)
      return view.x + icon.x, view.y + icon.y
    end
    local function chosen()
      return (test.call("onlr.chosen") or {}).paths or {}
    end
    local function names()
      return table.concat(test.panel(id).test.names or {}, ", ")
    end
    check(waitUntil(test, function() return icons().p4irs1 ~= nil end, 20), "the view shows the icons")

    -- the icon says what the node is: a cross for an empty node, a script's page, the one that a type names, which comes before a
    -- script's, and the page again where nothing has the named one; a node that holds a seen one shows a square, and a seen one nothing
    local shown = icons()
    test.match({ shown.sp4wn0.icon, shown.sp4wn1.icon, shown.al4rm0.icon, shown["0dd000"].icon, shown.p4irs1.icon },
      { "onlr.empty", "fileCode", "onlr.timer", "no.such", "onlr.empty" }, "the icons")
    check(shown.gr0up0 and not shown.gr0up0.icon and shown.l3v3l0 and not shown.l3v3l0.icon, "nodes that hold seen ones show squares")
    check(not shown.gr0und and not shown.sh4pe0, "a seen node shows no icon")
    -- what a script draws in the game does not show in a node file, whose components do not load, and its node shows an icon; one that draws
    -- something here has a square, as nothing says where it draws
    local function colorAt(x, y)
      return test.pixel(view.x + 40 + x, view.y + 40 + y)
    end
    check(shown.b4r000.icon == "fileCode" and shown.b0th00 and not shown.b0th00.icon, "an icon for a script that draws in the game alone")
    test.match({ colorAt(70, 295) ~= "#00FFFF", colorAt(230, 295) }, { true, "#0000FF" }, "what the scripts draw in a node file")
    -- they are as large at every zoom, at their nodes' places
    test.match({ shown.sp4wn0.x, shown.sp4wn0.y }, { 80, 80 }, "the icon's place")
    local function seen(path)
      -- the icon's middle, which every picture covers, has the icon's colour, not its box's
      local x, y = at(path)
      return test.pixel(x, y) ~= test.pixel(x - 8, y - 8)
    end
    check(seen("sp4wn0") and seen("0dd000"), "the icons are drawn, also for a name that nothing has")

    -- a click on an icon chooses its node, also beside its place, and a drag moves it, with the choice on the icons that lie there first
    local x, y = at("sp4wn1")
    test.click(x + 7, y - 7)
    test.match(chosen(), { "sp4wn1" }, "a click on an icon")
    test.call("onlr.pivotOwn")
    x, y = at("sp4wn0")
    test.drag(x, y, x + 20, y + 10)
    check(help.waitText(test, 'name = "Spawn",\n      posX = 60,\n      posY = 50,', 4, FILE), "a drag of an icon moves its node:\n" .. test.call("onlr.text", FILE))
    test.key("Ctrl+Z")
    -- two at one place: the one that draws last first, and another click there takes the one under it
    test.click(at("p4irs0"))
    test.match(chosen(), { "p4irs1" }, "the icon above")
    test.wait(0.6)
    test.click(at("p4irs0"))
    test.match(chosen(), { "p4irs0" }, "another click takes the icon under it")

    -- of three nodes at one place, each click takes the one under the last, and the first again after them, also where the square of the
    -- chosen one's gizmo takes the press, 14 pixels from its place; a drag from there moves the one that the click chose, under the others
    local pile = { view.x + 94, view.y + 254 }
    local function clickPile()
      test.wait(0.6)
      test.click(pile[1], pile[2])
      return chosen()
    end
    test.match({ clickPile(), clickPile(), clickPile(), clickPile(), clickPile() },
      { { "p1le02" }, { "p1le01" }, { "p1le00" }, { "p1le02" }, { "p1le01" } }, "the clicks on three nodes")
    test.drag(pile[1], pile[2], pile[1] + 20, pile[2] + 10)
    check(help.waitText(test, 'name = "Middle",\n      posX = 60,\n      posY = 210,', 4, FILE), "a drag moves the chosen one:\n" .. test.call("onlr.text", FILE))
    test.key("Ctrl+Z")
    -- a click on the gizmo's arrow, past the nodes, keeps the choice
    test.wait(0.6)
    test.click(view.x + 80 + 56, view.y + 240)
    test.match(chosen(), { "p1le01" }, "a click on the arrow")

    -- the names of the nodes whose icons are under the pointer show, and no more once it left
    test.move(at("p4irs0"))
    check(waitUntil(test, function() return names() == "Second, First" end, 2), "the names under the pointer: " .. names())
    test.move(view.x + 400, view.y + 400)
    check(waitUntil(test, function() return names() == "" end, 2), "no name beside the icons: " .. names())
    test.move(at("gr0up0"))
    check(waitUntil(test, function() return names() == "Group" end, 2), "a square's name: " .. names())
    test.move(view.x + view.width / 2, view.y - 60)
    check(waitUntil(test, function() return names() == "" end, 2), "no name once the pointer left the view: " .. names())

    -- a node that gets something to see shows no icon, and the node above it a square; undone, the icons are back
    help.act(test, "addComponent", FILE, { "p4irs1" }, "onlr.shape")
    check(waitUntil(test, function() return not icons().p4irs1 and icons().p4irs0 and not icons().p4irs0.icon end, 5), "a shape takes the icons away")
    test.key("Ctrl+Z")
    check(waitUntil(test, function() return icons().p4irs1 and icons().p4irs0.icon == "onlr.empty" end, 5), "undone, the icons are back")

    -- a hidden node shows no icon, and a locked one takes no click
    test.call("onlr.choose", FILE, { "sp4wn1" })
    test.call("onlr.hideChosen")
    check(waitUntil(test, function() return not icons().sp4wn1 end, 2), "a hidden node shows no icon")
    test.call("onlr.hideChosen")
    check(waitUntil(test, function() return icons().sp4wn1 end, 2), "shown again")
    test.call("onlr.lockChosen")
    test.click(view.x + 400, view.y + 400)
    test.click(at("sp4wn1"))
    test.match(chosen(), {}, "a locked node takes no click")
    test.call("onlr.choose", FILE, { "sp4wn1" })
    test.call("onlr.lockChosen")

    -- without the overlay no icon shows, but a chosen node's, and neither a click nor a rectangle takes one that does not show
    x, y = at("sp4wn0")
    test.call("onlr.toggleOverlay", "icons")
    check(waitUntil(test, function() return next(icons()) == "sp4wn1" and next(icons(), "sp4wn1") == nil end, 2), "the chosen node's icon alone")
    test.click(x, y)
    test.match(chosen(), {}, "a click takes no icon that does not show")
    check(next(icons()) == nil, "no icon shows")
    test.drag(view.x + 60, view.y + 60, view.x + 300, view.y + 110)
    test.match(chosen(), {}, "nor does a rectangle")
    test.call("onlr.toggleOverlay", "icons")
    check(waitUntil(test, function() return icons().al4rm0 end, 2), "the overlay shows them again")
    test.drag(view.x + 60, view.y + 60, view.x + 300, view.y + 110)
    test.match(chosen(), { "sp4wn0", "sp4wn1", "al4rm0", "0dd000" }, "a rectangle chooses the nodes whose icons it holds")

    -- Changing a script's editorIcon invalidates cached markers on onlr.types and redraws the open view.
    help.write("components/alarm.lua", 'return { editorIcon = "onlr.camera" }\n')
    check(waitUntil(test, function()
      return icons().al4rm0 and icons().al4rm0.icon == "onlr.camera"
    end, 6), "editing editorIcon updates node view marker on onlr.types")
    help.write("components/alarm.lua", 'return { editorIcon = "onlr.timer" }\n')
    check(waitUntil(test, function()
      return icons().al4rm0 and icons().al4rm0.icon == "onlr.timer"
    end, 6), "restoring editorIcon updates marker back")

    -- a type may name an SVG file of the project, whose picture is drawn anew once the file changed; one that is not there gives the
    -- usual picture. What is no icon's name is an error of the type, in the editor alone: its node shows on
    local function named(icon, what)
      check(waitUntil(test, function()
        return icons().al4rm0 and icons().al4rm0.icon == icon
      end, 6), what)
    end
    help.write("components/alarm.lua", 'return { editorIcon = "images/alarm.svg" }\n')
    named("fileCode", "a picture that is not there")
    help.write("images/alarm.svg", '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16"><path d="M2 2h12v12H2z" fill="currentColor"/></svg>\n')
    named("onlr.file.images/alarm.svg", "the SVG file's picture")
    help.write("components/alarm.lua", "return { editorIcon = { 1 } }\n")
    check(waitUntil(test, function()
      local info = test.call("onlr.typeInfo", "alarm")
      return info and tostring(info.error):find("editorIcon is an icon's name", 1, true) ~= nil
    end, 6), "an icon that is no name is an error")
    help.write("components/alarm.lua", 'return { editorHolds = "children" }\n')
    check(waitUntil(test, function()
      local info = test.call("onlr.typeInfo", "alarm")
      return info and tostring(info.error):find("editorHolds is true for a type", 1, true) ~= nil
    end, 6), "so is a mark that holds nothing true or false")
    help.write("components/alarm.lua", 'return { editorIcon = "onlr.timer" }\n')
    named("onlr.timer", "and the clock is back")

    -- the running game's nodes show the same, by the components that the game says they have
    test.click(view.x + 400, view.y + 400)
    test.call("onlr.playFile")
    local function byPlace()
      local found = {}
      for _, icon in ipairs(test.panel(id).test.icons or {}) do
        found[icon.x .. " " .. icon.y] = (found[icon.x .. " " .. icon.y] or "") .. (icon.icon or "square") .. " "
      end
      return found
    end
    local live = waitUntil(test, function()
      local found = byPlace()
      return found["140 80"] == "fileCode " and found["200 80"] == "onlr.timer " and test.call("onlr.running").playing
    end, 40)
    check(live, "the running game's icons")
    local found = byPlace()
    test.match({ found["80 80"], found["260 80"], found["320 80"], found["80 160"] }, { "onlr.empty ", "no.such ", "onlr.empty onlr.empty ", "square " },
      "the running game's icons, by their places")
    -- a script's draw shows there, as its load has run, by its stencil and with the font that it set, under a square in place of the icon;
    -- one with a drawEditor keeps that
    check(waitUntil(test, function() return colorAt(70, 295) == "#00FFFF" end, 5), "the running bar shows: " .. colorAt(70, 295))
    test.match({ colorAt(130, 295) == "#00FFFF", colorAt(75, 315), colorAt(230, 295) }, { false, "#FFFFFF", "#0000FF" }, "what the scripts draw in the game")
    test.match({ found["80 320"], found["240 320"] }, { "square ", "square " }, "the squares of the nodes that draw")
    test.move(view.x + 200, view.y + 80)
    check(waitUntil(test, function() return names() == "Alarm" end, 2), "a running node's name: " .. names())
    test.click(view.x + 200, view.y + 80)
    check(waitUntil(test, function()
      local values = test.call("onlr.running").values
      return values and values[1] and values[1].name == "Alarm"
    end, 5), "a click chooses the running node")
    test.call("onlr.stop")
    help.noFault(test)
  end,
}
