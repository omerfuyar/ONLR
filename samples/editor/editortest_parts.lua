-- The editor's test of the UI workspace and of the parts that packages give (DESIGN 11.2, 13.4, 13.16, 16): a click on a part, a drag of one onto the
-- view and into the node hierarchy, and Add part in the menus put it where they say, a node that goes into a row loses its onlr.anchor, and the
-- package comes in with its first part.

local help = dofile("editorhelp.lua")
local check, panelOf, waitUntil = help.check, help.panelOf, help.waitUntil

local FILE = "nodes/menu.lua"
local UI = 7 -- the workspace's number

help.write(FILE, [[
return {
  format = 1,
  id = "menu00",
  name = "Menu",
}
]])

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    -- a drag goes where the pointer does, and not onto a line with another node, which editortest_lines.lua tests
    test.call("onlr.setSetting", "lines", false)

    -- The workspace: its view follows the Node workspace's, and shows the whole screen
    test.call("ecs.workspace.switch" .. UI)
    test.wait(0.1)
    local viewId, partsId, treeId = panelOf(test, "onlr.view", UI), panelOf(test, "onlr.parts", UI), panelOf(test, "onlr.hierarchy", UI)
    panelOf(test, "onlr.screens", UI)
    local function view()
      return test.panel(viewId).test
    end
    -- whether the view came to rest with the whole of a screen in it, the manifest's when no size is given
    local function shownWhole(width, height)
      local s, box = view(), test.rect(viewId)
      if not s.drawn or not s.zoom or s.gliding then
        return false
      end
      width, height = width or 320, height or 240
      local left, top = -s.x * s.zoom, -s.y * s.zoom
      return left > 0 and top > 0 and left + width * s.zoom < box.width and top + height * s.zoom < box.height
        and math.max(width * s.zoom / box.width, height * s.zoom / box.height) > 0.7
    end
    check(view().kind == "ui" and view().follow, "the view follows the Node workspace's")
    check(waitUntil(test, shownWhole, 20), ("the view shows the whole screen: %g, %g at %g"):format(view().x or 0, view().y or 0, view().zoom or 0))

    -- A node file that is opened in this workspace shows in its view, and the Node workspace's keeps its own
    local function nodeWorkspaces()
      return test.panel(panelOf(test, "onlr.view")).test.file
    end
    local before = nodeWorkspaces()
    test.call("onlr.openFile", FILE)
    check(waitUntil(test, function() return view().file == FILE end, 5), "the view shows the file, not " .. tostring(view().file))
    check(not view().follow and nodeWorkspaces() == before and before ~= FILE, "the Node workspace's view keeps its file: " .. tostring(nodeWorkspaces()))
    check(waitUntil(test, shownWhole, 10), "the view shows the whole screen of another file")

    -- its dropdown lists the node files that hold an interface
    local function listed()
      local box = test.rect(viewId)
      test.click(box.x + 60, box.y + 16)
      test.wait(0.1)
      local out = {}
      for _, entry in ipairs(test.menu() or {}) do
        out[#out + 1] = entry.label
      end
      test.key("Escape")
      test.wait(0.05)
      return table.concat(out, ", ")
    end
    test.match(listed(), "Follow Node workspace, Node files with an interface, No node file has an interface", "the dropdown before there is one")

    local function file()
      return assert(loadstring(test.call("onlr.text", FILE)))()
    end
    -- the names of the nodes under a node, in their order
    local function names(node)
      local out = {}
      for i, child in ipairs(node.children or {}) do
        out[i] = child.name
      end
      return table.concat(out, ", ")
    end
    local function child(node, name)
      for _, each in ipairs(node.children or {}) do
        if each.name == name then
          return each
        end
      end
      error(("no node %s under %s, which has %s"):format(name, tostring(node.name), names(node)))
    end
    local function anchor(node)
      return node.components.onlr and node.components.onlr.anchor
    end
    local function waitNames(node, wanted, what)
      local function now()
        local at = file()
        for name in node:gmatch("[^/]+") do
          at = child(at, name)
        end
        return names(at)
      end
      waitUntil(test, function()
        local ran, have = pcall(now)
        return ran and have == wanted
      end, 8)
      test.match(now(), wanted, what)
    end
    local function part(name)
      return help.placeIn(test, "onlr.parts", "part:suit." .. name, 0.5, 0.4, UI)
    end
    local function click(name)
      test.click(part(name))
    end
    local function choose(...)
      local at = file()
      for _, name in ipairs({ ... }) do
        at = child(at, name)
      end
      -- a choice that is no step of the history, so an Undo takes back a change
      test.call("onlr.choose", FILE, { at.id }, true, false)
      test.wait(0.05)
      return at
    end

    -- A click: the first part brings its package, and a click right after it goes into it, once the types are known
    check(#test.panel(partsId).test.tiles == 10, "suit gives ten parts, not " .. #test.panel(partsId).test.tiles)
    check(not help.exists("packages/suit/manifest.lua"), "the project starts without suit")
    click("Panel")
    test.wait(0.05)
    click("Button")
    waitNames("", "Panel", "the panel goes under the first node")
    local function said(text)
      check(waitUntil(test, function() return #help.said(test, text) > 0 end, 5), "the console says: " .. text)
    end
    said("Added ONLR's suit package to the project, in packages/suit, for a panel.")
    waitNames("Panel", "Button", "the button goes into the chosen panel")
    local panel = child(file(), "Panel")
    check(anchor(panel).align == "center" and anchor(panel).valign == "middle" and not panel.posX and not panel.posY, "the panel stands in the middle")
    check(anchor(child(panel, "Button")) == nil and child(panel, "Button").components.suit.button, "what a panel arranges has no anchor")
    help.waitTypes(test, { "suit.button", "suit.layout", "suit.slider", "suit.label", "suit.checkbox" })
    test.match(listed(), "Follow Node workspace, Node files with an interface, " .. FILE, "the dropdown lists the file now")

    -- beside a button, which holds nothing, as one step of the history
    click("Checkbox")
    waitNames("Panel", "Button, Checkbox", "the checkbox goes beside the button")
    choose("Panel", "Button")
    click("Label")
    waitNames("Panel", "Button, Label, Checkbox", "the label goes after the chosen button")
    test.key("Ctrl+Z")
    waitNames("Panel", "Button, Checkbox", "one Undo takes the label away")
    test.key("Ctrl+Y")
    waitNames("Panel", "Button, Label, Checkbox", "and Redo brings it back")
    -- the panel is as large as what it holds: 32 of padding, a button, two of 24 and the gaps
    local function shape(path)
      for _, node in ipairs(test.call("onlr.view", FILE).nodes) do
        if node.path == path then
          return table.concat(node.rect or {}, " ")
        end
      end
    end
    check(waitUntil(test, function() return shape(panel.id) == "0 0 192 136" end, 5), "the panel fits what it holds, not " .. tostring(shape(panel.id)))
    test.match(child(file(), "Panel").components.onlr.shape.height, 216, "and its file keeps its own size")
    -- what the layout sets cannot be changed: the Shape tool has no handle and says why, and so does the number in the inspector
    choose("Panel")
    test.call("onlr.toolShape")
    check(waitUntil(test, function() return view().noHandles == "suit.layout sets its size: Fit is on" end, 5), "the view says what sets the size: " .. tostring(view().noHandles))
    check(next(view().handles or {}) == nil, "a panel that fits has no handles")
    test.call("onlr.toolMove")
    test.move(help.placeIn(test, "onlr.inspector", panel.id .. ":onlr.shape:height", 0.5, 0.5, UI))
    check(waitUntil(test, function()
      local tip = test.tooltip()
      return tip ~= nil and tip.text:find("suit.layout sets it: Fit is on", 1, true) ~= nil
    end, 5), "and the height says it too: " .. tostring(test.tooltip() and test.tooltip().text))
    choose()
    click("Row")
    waitNames("", "Panel, Row", "a row under the first node")
    check(anchor(child(file(), "Row")).align == "center" and child(file(), "Row").posY == 96, "the row keeps its anchor there, below the panel")
    help.act(test, "setField", FILE, { child(file(), "Row").id }, "posY", 0)
    waitUntil(test, function() return child(file(), "Row").posY == nil end, 5)

    -- A drag onto the view: a part keeps to the sides that it is nearest to
    local function inView(x, y)
      local s, box = view(), test.rect(viewId)
      return box.x + (x - s.x) * s.zoom, box.y + (y - s.y) * s.zoom
    end
    local function drag(name, x, y)
      local fromX, fromY = part(name)
      test.press(fromX, fromY)
      test.move(fromX + 12, fromY + 12)
      test.wait(0.05)
      test.move(x, y)
      test.wait(0.1)
      local landing = view().landing
      return landing, function()
        test.release(x, y)
        test.wait(0.1)
        check(view().landing == nil, "the view shows no landing after the drop")
      end
    end
    local landing, drop = drag("Picture button", inView(280, 200))
    check(landing and landing.parent == "menu00" and not landing.holds and not landing.box, "the button lands on the screen")
    drop()
    waitNames("", "Panel, Row, Picture button", "the dropped button")
    local button = child(file(), "Picture button")
    check(anchor(button).align == "right" and anchor(button).valign == "bottom" and button.posX == -8 and button.posY == -8,
      ("the button keeps to the corner: %s %s %s %s"):format(tostring(anchor(button).align), tostring(anchor(button).valign), tostring(button.posX), tostring(button.posY)))

    -- a click puts a part where no other at the same sides is: above the chosen one here, as both keep to the bottom, and past those above it
    local function placed(name)
      local node = child(file(), name)
      return ("%s %s %g %g"):format(anchor(node).align, anchor(node).valign, node.posX or 0, node.posY or 0)
    end
    click("Button")
    waitNames("", "Panel, Row, Picture button, Button", "a button beside the chosen one")
    test.match(placed("Button"), "right bottom -8 -80", "above it, with room between")
    choose("Picture button")
    click("Label")
    waitNames("", "Panel, Row, Picture button, Label, Button", "a label beside it")
    test.match(placed("Label"), "right bottom -8 -128", "above the button that is there")
    test.key("Ctrl+Z")
    test.key("Ctrl+Z")
    choose()
    click("Label")
    waitNames("", "Panel, Row, Picture button, Label", "a label under the first node")
    test.match(placed("Label"), "center middle 0 88", "below the panel, which is in the middle")
    test.key("Ctrl+Z")
    waitNames("", "Panel, Row, Picture button", "the corner as it was")

    -- over a row it goes among its nodes, where a line shows; the empty row is 336 wide, in the middle of the screen, and then as
    -- wide as its buttons
    landing, drop = drag("Button", inView(100, 120))
    check(landing and landing.holds and landing.parent == child(file(), "Row").id and not landing.line, "the row takes the first button, without a line")
    drop()
    waitNames("Row", "Button", "the button in the row")
    check(anchor(child(child(file(), "Row"), "Button")) == nil and not child(child(file(), "Row"), "Button").posX, "the row lines it up")
    check(waitUntil(test, function()
      for _, node in ipairs(test.call("onlr.view", FILE).nodes) do
        if node.path == child(child(file(), "Row"), "Button").id then
          return node.place[5] == 80 and node.place[6] == 100
        end
      end
    end, 5), "the button stands at the row's start")
    landing, drop = drag("Checkbox", inView(200, 120))
    check(landing and landing.holds and landing.index == 2 and landing.line and landing.line[1] == landing.line[3] and landing.line[1] > 160, "a line after the button")
    drop()
    waitNames("Row", "Button, Checkbox", "the checkbox after it")
    landing, drop = drag("Label", inView(10, 120))
    check(landing and landing.index == 1 and landing.line and landing.line[1] < 0, "a line before the button")
    drop()
    waitNames("Row", "Label, Button, Checkbox", "the label before both")
    for _ = 1, 2 do
      test.key("Ctrl+Z")
    end
    waitNames("Row", "Button", "two Undos take both away")

    -- a phone hides a part of its screen, which a part does not count from
    test.click(help.placeIn(test, "onlr.screens", "picture:390x844", 0.5, 0.5, UI))
    check(waitUntil(test, function() return shownWhole(390, 844) end, 10), "the view shows the whole phone")
    _, drop = drag("Label", inView(100, 69))
    drop()
    waitNames("", "Panel, Row, Picture button, Label", "the label at the phone's top")
    local label = child(file(), "Label")
    check(anchor(label).align == "left" and anchor(label).valign == "top" and label.posX == 20 and label.posY == 10,
      ("it counts from under the notch: %s %s"):format(tostring(label.posX), tostring(label.posY)))
    test.key("Ctrl+Z")
    test.click(help.placeIn(test, "onlr.screens", "picture:manifest", 0.5, 0.5, UI))
    check(waitUntil(test, shownWhole, 10), "the view shows the manifest's screen again")

    -- a part that is dragged goes onto a line too, here with its middle on the screen's
    test.call("onlr.setSetting", "lines", true)
    _, drop = drag("Label", inView(161, 250))
    local lines = view().lines or {}
    drop()
    waitNames("", "Panel, Row, Picture button, Label", "the label under the panel")
    local middle
    for _, line in ipairs(lines) do
      middle = middle or line[1] == 160 and line[3] == 160 and line[2] <= 0
    end
    check(middle, "the line down the screen's middle, not " .. table.concat(lines[1] or {}, " "))
    label = child(file(), "Label")
    check(anchor(label).align == "center" and label.posX == nil, "it stands in the middle")
    test.key("Ctrl+Z")
    test.call("onlr.setSetting", "lines", false)

    -- The node hierarchy takes a part before, into or after the node of a row
    local function row(name, above)
      local box, at = test.rect(treeId), file()
      for each in name:gmatch("[^/]+") do
        at = child(at, each)
      end
      -- the middle of its eye is the middle of its row
      local eye = test.panel(treeId).test.marks[at.id .. ":hidden"]
      check(eye ~= nil, "the node hierarchy shows " .. name)
      return box.x + 90, box.y + eye.y + eye.height / 2 - (above and 8 or 0)
    end
    choose("Panel", "Button")
    test.wait(0.2)
    _, drop = drag("Slider", row("Panel/Label", true))
    drop()
    waitNames("Panel", "Button, Slider, Label, Checkbox", "the slider before the label")
    test.key("Ctrl+Z")
    waitNames("Panel", "Button, Label, Checkbox", "the slider is away")

    -- Add part, in the menu of a node of the tree, and in the view's
    local function menu(x, y, first, second)
      test.click(x, y, 3)
      test.wait(0.1)
      test.choose(first)
      test.wait(0.1)
      test.choose(second)
      test.wait(0.2)
    end
    local x, y = row("Row")
    menu(x, y, "Add part", "Slider")
    waitNames("Row", "Button, Slider", "Add part puts it into the row")
    test.key("Ctrl+Z")
    x, y = inView(30, 200)
    menu(x, y, "Add part here", "Label")
    waitNames("", "Panel, Row, Picture button, Label", "Add part here")
    label = child(file(), "Label")
    check(anchor(label).align == "left" and anchor(label).valign == "bottom", "it stands where the menu opened")

    -- A node that moves into a row loses its anchor, which the console says, and Undo gives it back; within a row it keeps one that it was given
    x, y = row("Label")
    test.drag(x, y, row("Row"))
    waitNames("Row", "Button, Label", "the label moves into the row")
    check(anchor(child(child(file(), "Row"), "Label")) == nil, "and has no anchor there")
    said("Row arranges Label now, so its onlr.anchor is off.")
    test.key("Ctrl+Z")
    waitNames("", "Panel, Row, Picture button, Label", "the label is back")
    check(anchor(child(file(), "Label")).align == "left", "with its anchor")
    -- what is pasted into one, too
    choose("Label")
    test.key("Ctrl+C")
    choose("Row")
    test.key("Ctrl+V")
    waitNames("Row", "Button, Label", "the pasted label")
    check(anchor(child(child(file(), "Row"), "Label")) == nil, "a pasted node has no anchor in a row")
    test.key("Ctrl+Z")

    -- A list that scrolls shows as in the game: it goes to a row that is chosen, and takes no click where a row is cut away (DESIGN 11.13);
    -- on a high screen, which has room for all of it
    test.click(help.placeIn(test, "onlr.screens", "picture:360x800", 0.5, 0.5, UI))
    check(waitUntil(test, function() return shownWhole(360, 800) end, 10), "the view shows a high screen")
    choose()
    click("List")
    waitNames("", "Panel, Row, Picture button, Label, List", "the list")
    local buttons = {}
    for i = 1, 6 do
      choose("List")
      click("Button")
      buttons[i] = "Button"
      waitNames("List", table.concat(buttons, ", "), "a button in the list")
    end
    local list = child(file(), "List")
    -- where a node's top left is on the screen, and its size
    local function boxOf(id)
      for _, node in ipairs(test.call("onlr.view", FILE).nodes) do
        if node.path == id then
          return node.place[5] + node.rect[1], node.place[6] + node.rect[2], node.rect[3], node.rect[4]
        end
      end
    end
    local function rowAt(i, wanted, what)
      check(waitUntil(test, function()
        local _, top = boxOf(list.id)
        local _, at = boxOf(list.children[i].id)
        return at and at - top == wanted
      end, 5), ("%s: %s"):format(what, tostring((select(2, boxOf(list.children[i].id))))))
    end
    rowAt(6, 216 - 16 - 40, "the list goes to the new row, its last")
    test.call("onlr.choose", FILE, { list.children[1].id }, true, false)
    rowAt(1, 16, "and back to the first, which is chosen")
    local left, top, width, height = boxOf(list.id)
    local _, last, _, tall = boxOf(list.children[6].id)
    check(last > top + height, "the last row is out of the list")
    test.click(inView(left + width / 2, last + tall / 2))
    test.wait(0.1)
    check((test.panel(treeId).test.chosen or {})[1] ~= list.children[6].id, "a click takes no row that does not show")
    test.click(inView(left + width / 2, top + 16 + 48 + 20))
    check(waitUntil(test, function() return (test.panel(treeId).test.chosen or {})[1] == list.children[2].id end, 5), "and takes one that does")

    -- A project whose copy of the package is from before its parts says so
    local manifest = help.read("packages/suit/manifest.lua")
    help.write("packages/suit/manifest.lua", (manifest:gsub("\n  parts = %b{},", "")))
    check(waitUntil(test, function() return #test.panel(partsId).test.tiles == 0 end, 8), "an old copy gives no parts")
    help.write("packages/suit/manifest.lua", manifest)
    check(waitUntil(test, function() return #test.panel(partsId).test.tiles == 10 end, 8), "the new one gives them again")

    -- while the panels show the running game, it says that parts go into the node file, and shows that again
    test.call("onlr.playFile")
    check(waitUntil(test, function() return test.panel(partsId).test.showFile ~= nil end, 20), "the running game takes no parts")
    test.match(#test.panel(partsId).test.tiles, 0, "no part shows")
    local button, panel = test.panel(partsId).test.showFile, test.rect(partsId)
    test.click(panel.x + button.x + 20, panel.y + button.y + button.height / 2)
    check(waitUntil(test, function() return #test.panel(partsId).test.tiles == 10 end, 5), "the node file takes them")
    test.call("onlr.stop")
    help.noFault(test)
  end,
}
