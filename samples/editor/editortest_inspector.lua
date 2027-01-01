-- The editor's test of the inspector (DESIGN 16): node fields, vectors, linked scale, live drag, component menu, locks, sliders, lists, angles, files and references.
-- Runs beside editortest.lua on a copy of the sample of its own.

local help = dofile("editorhelp.lua")
local read, check, panelOf, waitUntil, save = help.read, help.check, help.panelOf, help.waitUntil, help.save

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    local start = read("nodes/start.lua")
    local view = test.rect(panelOf(test, "onlr.view"))
    local tree = test.rect(panelOf(test, "onlr.hierarchy"))
    local function at(x, y)
      return view.x + x + 40, view.y + y + 40
    end
    local function row(i)
      return tree.x + 60, tree.y + 71 + 21 * (i - 1)
    end
    local function chosen()
      return test.panel(panelOf(test, "onlr.hierarchy")).test.chosen
    end
    local function waitText(needle, seconds)
      return help.waitText(test, needle, seconds)
    end
    local function inspected(id, across, down)
      return help.inspected(test, id, across, down)
    end
    local function fold(id)
      help.fold(test, id)
    end

    help.ready(test)
    help.waitTypes(test, { "thing", "onlr.shape" })
    -- with Own place, the move gizmo sits at A's corner, leaving A's middle pixel red
    test.call("onlr.pivotOwn")
    help.closeViewer(test)

    -- the inspector shows the chosen node: a new name, typed in its Name field and ended with Return, is one change
    local x, y = at(70, 70)
    test.click(x, y)
    waitUntil(test, function() return test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:name"] ~= nil end, 2)
    local inspector = test.rect(panelOf(test, "onlr.inspector"))
    test.click(inspector.x + 200, inspector.y + 76)
    test.key("Ctrl+A")
    test.text("Hero")
    test.key("Return")
    waitText('name = "Hero"')
    test.click(x, y)
    save(test)
    check(read("nodes/start.lua") == start:gsub('name = "A"', 'name = "Hero"'), "the inspector renames the node:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "the name is undone")
    -- two names typed within history.mergeTime are one record, so one undo gives the name before both back (DESIGN 13.6); the test
    -- makes the time long, as a build with the sanitizers draws the window of 1920 by 1080 slowly
    test.setSetting("history.mergeTime", 5)
    for _, name in ipairs({ "Hero", "Champion" }) do
      test.click(inspector.x + 200, inspector.y + 76)
      test.key("Ctrl+A")
      test.text(name)
      test.key("Return")
    end
    waitText('name = "Champion"')
    test.click(x, y)
    save(test)
    check(read("nodes/start.lua") == start:gsub('name = "A"', 'name = "Champion"'), "both names are typed:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "one undo takes back both names:\n" .. read("nodes/start.lua"))
    test.setSetting("history.mergeTime", nil)
    test.wait(1.1)

    -- a node's own field that differs from its default has a reset, as a property has: A's Position X of 40 goes back to 0, as one
    -- change, and its Name, which has no default, has none (DESIGN 13.4)
    do
      local rects = test.panel(panelOf(test, "onlr.inspector")).test.rects
      -- Position's x, y and z are a vector row (z wraps to a second line when the column is narrow, OpenECS-std DESIGN 5), as Scale's x and y are (DESIGN 13.4)
      check(rects["aaaaaa:posX"] and rects["aaaaaa:posY"] and rects["aaaaaa:z"] and rects["aaaaaa:posX"].y == rects["aaaaaa:posY"].y
        and rects["aaaaaa:z"].y >= rects["aaaaaa:posY"].y and rects["aaaaaa:sclX"].y == rects["aaaaaa:sclY"].y, "a node's vectors are rows")
      local reset = rects["aaaaaa:posX:default"]
      check(reset ~= nil and rects["aaaaaa:name:default"] == nil and rects["aaaaaa:rot:default"] == nil, "Position has a reset, and Rotation and Name none")
      test.click(inspector.x + reset.x + reset.width / 2, inspector.y + reset.y + reset.height / 2)
      waitUntil(test, function() return not test.call("onlr.text", "nodes/start.lua"):find("posX = 40,", 1, true) end, 2)
      save(test)
      local reset0 = read("nodes/start.lua")
      check(not reset0:find("posX = 40,") and reset0 ~= start, "the reset puts back Position's default:\n" .. reset0)
      test.key("Ctrl+Z")
      save(test)
      check(read("nodes/start.lua") == start, "one undo takes back the reset:\n" .. read("nodes/start.lua"))
      -- Scale defaults to linked when sclX == sclY: editing sclX updates both sclX and sclY atomically
      local scaleLink = assert(rects["aaaaaa:scaleLink"], "Inspector shows aaaaaa:scaleLink")
      check(scaleLink.y == rects["aaaaaa:sclX"].y, "scaleLink sits on the Scale row")
      local sxRect = rects["aaaaaa:sclX"]
      test.click(inspector.x + sxRect.x + sxRect.width / 2, inspector.y + sxRect.y + sxRect.height / 2)
      test.key("Ctrl+A")
      test.text("2")
      test.key("Return")
      waitText("sclX = 2,")
      save(test)
      check(read("nodes/start.lua"):find("sclX = 2,") and read("nodes/start.lua"):find("sclY = 2,"),
        "linked Scale scales both sclX and sclY:\n" .. read("nodes/start.lua"))
      test.key("Ctrl+Z")
      save(test)
      check(read("nodes/start.lua") == start, "one undo restores both sclX and sclY")
      test.click(inspector.x + scaleLink.x + scaleLink.width / 2, inspector.y + scaleLink.y + scaleLink.height / 2)
      test.wait()
      sxRect = assert(test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:sclX"])
      test.click(inspector.x + sxRect.x + sxRect.width / 2, inspector.y + sxRect.y + sxRect.height / 2)
      test.key("Ctrl+A")
      test.text("3")
      test.key("Return")
      waitText("sclX = 3,")
      save(test)
      check(read("nodes/start.lua"):find("sclX = 3,") and not read("nodes/start.lua"):find("sclY = 3,"),
        "unlinked Scale changes sclX alone:\n" .. read("nodes/start.lua"))
      test.key("Ctrl+Z")
      save(test)
      check(read("nodes/start.lua") == start, "unlinked Scale edit is undone")
      scaleLink = assert(test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:scaleLink"])
      test.click(inspector.x + scaleLink.x + scaleLink.width / 2, inspector.y + scaleLink.y + scaleLink.height / 2)
      test.wait(0.1)
    end

    -- a drag sideways on a number in the inspector shows each value in the preview at once, and the file and the history get only the
    -- release's, as one change (DESIGN 13.4): A's Position X dragged 100 units right moves its red square away before the release
    do
      local posX = test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:posX"]
      check(posX ~= nil, "the inspector shows A's Position X")
      local fieldX, fieldY = inspector.x + posX.x + posX.width / 2, inspector.y + posX.y + posX.height / 2
      test.press(fieldX, fieldY)
      test.move(fieldX + 50, fieldY)
      test.move(fieldX + 100, fieldY)
      check(waitUntil(test, function()
        return test.pixel(at(56, 56)) ~= "#FF0000" and test.pixel(at(156, 56)) == "#FF0000"
      end, 4), "the preview moves A while its Position X is dragged")
      save(test)
      check(read("nodes/start.lua") == start, "the file waits for the release:\n" .. read("nodes/start.lua"))
      test.release(fieldX + 100, fieldY)
      waitText("posX = 140,")
      save(test)
      check(read("nodes/start.lua") == start:gsub("posX = 40,", "posX = 140,", 1), "the release writes the dragged number:\n" .. read("nodes/start.lua"))
      test.key("Ctrl+Z")
      save(test)
      check(read("nodes/start.lua") == start, "one undo takes back the drag:\n" .. read("nodes/start.lua"))
      check(waitUntil(test, function()
        return test.pixel(at(56, 56)) == "#FF0000"
      end, 4), "and the preview shows A where it was")

      -- Escape ends a drag without a change, and the preview shows A where it was too
      test.press(fieldX, fieldY)
      test.move(fieldX + 50, fieldY)
      test.move(fieldX + 100, fieldY)
      check(waitUntil(test, function()
        return test.pixel(at(156, 56)) == "#FF0000"
      end, 4), "the preview moves A while its Position X is dragged again")
      test.key("Escape")
      test.release(fieldX + 100, fieldY)
      check(waitUntil(test, function()
        return test.pixel(at(56, 56)) == "#FF0000" and test.pixel(at(156, 56)) ~= "#FF0000"
      end, 4), "Escape during the drag puts A back in the preview")
      save(test)
      check(read("nodes/start.lua") == start, "and the file stays as it was:\n" .. read("nodes/start.lua"))
    end

    -- a component's menu in the inspector copies its values, and pastes them onto the same type of another node, as one
    -- change: A's thing onto B's; Up goes round from the first entry to the last, Remove Component, then skips Paste while
    -- nothing is copied
    local rx, ry = row(2)
    test.click(rx, ry)
    waitUntil(test, function() return test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:heading"] ~= nil end, 2)
    local hx, hy = inspected("aaaaaa:thing:heading", 0.2)
    -- the heading shows where its type comes from, its file's picture, and its tooltip names the file (DESIGN 13.4)
    test.move(hx, hy)
    check(waitUntil(test, function()
      local tip = test.tooltip()
      return tip ~= nil and tip.text == "A test component with every property kind. From components/thing.lua"
    end, 4), "the heading's tooltip names its file: " .. tostring(test.tooltip() and test.tooltip().text))
    -- and its Open button, at the heading's right, opens the script where it is edited
    test.move(inspected("aaaaaa:thing:open"))
    check(waitUntil(test, function()
      local tip = test.tooltip()
      return tip ~= nil and tip.text == "Open in the code editor"
    end, 4), "the heading's Open opens the script: " .. tostring(test.tooltip() and test.tooltip().text))
    test.click(hx, hy, 3)
    test.key("Up")
    test.key("Up")
    test.key("Return")
    rx, ry = row(3)
    test.click(rx, ry)
    waitUntil(test, function() return test.panel(panelOf(test, "onlr.inspector")).test.rects["bbbbbb:thing:heading"] ~= nil end, 2)
    hx, hy = inspected("bbbbbb:thing:heading", 0.2)
    test.click(hx, hy, 3)
    test.key("Up")
    test.key("Up")
    test.key("Return")
    waitUntil(test, function()
      local _, c = test.call("onlr.text", "nodes/start.lua"):gsub("speed = 25", "")
      return c == 2
    end, 2)
    save(test)
    local _, speeds = read("nodes/start.lua"):gsub("speed = 25", "")
    check(speeds == 2, "B's thing has A's values:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "the paste is one change, undone")

    -- the menu's first entry, Move up, moves A's thing above its paint: the node file keeps the order, which the inspector shows, and
    -- the move is one change (DESIGN 13.4). The shape is first, as the paint needs it, so the game runs it before (DESIGN 5)
    rx, ry = row(2)
    test.click(rx, ry)
    waitUntil(test, function() return test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:heading"] ~= nil end, 2)
    hx, hy = inspected("aaaaaa:thing:heading", 0.2)
    test.click(hx, hy, 3)
    test.key("Return")
    waitText('componentOrder = {')
    save(test)
    check(read("nodes/start.lua"):find('componentOrder = {%s*"onlr.shape",%s*"thing",%s*"onlr.paint",%s*}'),
      "Move up writes the order:\n" .. read("nodes/start.lua"))
    -- the preview says which properties a save keeps, as the engine's onlr.save decides: values, curves, gradients, references,
    -- and groups and lists of them, so onlr.saved's pick offers no image or sound (DESIGN 7.3, 12.5)
    do
      local kept = {}
      for _, decl in ipairs((test.call("onlr.typeInfo", "thing") or {}).properties or {}) do
        kept[decl.name] = decl.kept
      end
      check(kept.speed and kept.box and kept.tags and kept.offset and kept.target and kept.friend,
        "a save keeps thing's values, references, its group and its list")
      check(kept.picture == false and kept.sound == false, "a save keeps no image or sound")
    end
    -- adjacent width and height share a Size row with a proportional link, and component rows have a gap between them
    do
      local ordered = test.panel(panelOf(test, "onlr.inspector")).test.rects
      check(ordered["aaaaaa:onlr.shape:heading"].y < ordered["aaaaaa:thing:heading"].y
        and ordered["aaaaaa:thing:heading"].y < ordered["aaaaaa:onlr.paint:heading"].y, "the inspector shows thing above the paint")
      local kindRect = ordered["aaaaaa:onlr.shape:kind"]
      local width, height = ordered["aaaaaa:onlr.shape:width"], ordered["aaaaaa:onlr.shape:height"]
      local sizeLink = ordered["aaaaaa:onlr.shape:sizeLink"]
      check(kindRect and width and height and sizeLink and width.y == height.y and sizeLink.y == width.y,
        "the shape's Width, Height and sizeLink share the Size row")
      check(width.y - (kindRect.y + kindRect.height) >= 4, "component rows do not touch")
    end
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "the move is one change, undone")
    -- a drag of the paint's heading onto thing's lower half moves the paint after it, as one change. The shape cannot go there, as the paint
    -- needs it, and the pointer says so (DESIGN 13.4)
    do
      local ordered = test.panel(panelOf(test, "onlr.inspector")).test.rects
      check(ordered["aaaaaa:onlr.shape:heading"].y < ordered["aaaaaa:onlr.paint:heading"].y
        and ordered["aaaaaa:onlr.paint:heading"].y < ordered["aaaaaa:thing:heading"].y, "the shape, the paint, which needs it, and thing")
      local panel = test.rect(panelOf(test, "onlr.inspector"))
      local card = ordered["aaaaaa:thing"]
      local toX, toY = panel.x + 40, panel.y + math.min(card.y + card.height, panel.height) - 8
      local fromX, fromY = inspected("aaaaaa:onlr.shape:heading", 0.2)
      test.press(fromX, fromY)
      test.move(fromX, fromY + 12)
      test.move(toX, toY)
      local note = test.panel(panelOf(test, "onlr.inspector")).test.note
      check(note == "onlr.paint needs onlr.shape, which runs first", "the pointer says why the shape cannot go there: " .. tostring(note))
      test.release(toX, toY)
      save(test)
      check(read("nodes/start.lua") == start, "the shape stays:\n" .. read("nodes/start.lua"))
      fromX, fromY = inspected("aaaaaa:onlr.paint:heading", 0.2)
      test.drag(fromX, fromY, toX, toY)
      waitText('componentOrder = {')
      save(test)
      check(read("nodes/start.lua"):find('componentOrder = {%s*"onlr.shape",%s*"thing",%s*"onlr.paint",%s*}'),
        "a drag of a component's heading writes the order:\n" .. read("nodes/start.lua"))
      test.key("Ctrl+Z")
      save(test)
      check(read("nodes/start.lua") == start, "the drag is one change, undone")
    end
    -- linking onlr.shape's Size row scales height proportionally when width changes
    do
      local sx, sy = inspected("aaaaaa:onlr.shape:sizeLink")
      test.click(sx, sy)
      test.wait(0.1)
      local wx, wy = inspected("aaaaaa:onlr.shape:width", 0.3)
      test.click(wx, wy)
      test.key("Ctrl+A")
      test.text("64")
      test.key("Return")
      waitText("width = 64,")
      save(test)
      check(read("nodes/start.lua"):find("height = 64") and read("nodes/start.lua"):find("width = 64"),
        "linked onlr.shape Size updates width and height atomically:\n" .. read("nodes/start.lua"))
      test.key("Ctrl+Z")
      save(test)
      check(read("nodes/start.lua") == start, "one undo restores both shape width and height")
      sx, sy = inspected("aaaaaa:onlr.shape:sizeLink")
      test.click(sx, sy)
      test.wait(0.1)
    end

    -- onlr.paint's lineWidth is hidden while mode is "fill" and shown when mode is "line" (DESIGN 6.2, when)
    do
      local rects = test.panel(panelOf(test, "onlr.inspector")).test.rects
      check(rects["aaaaaa:onlr.paint:mode"] ~= nil and rects["aaaaaa:onlr.paint:lineWidth"] == nil,
        "onlr.paint hides lineWidth while mode is fill")
      local mx, my = inspected("aaaaaa:onlr.paint:mode")
      test.click(mx, my)
      test.wait(0.1)
      test.choose("line")
      check(waitUntil(test, function()
        local r = test.panel(panelOf(test, "onlr.inspector")).test.rects
        return r and r["aaaaaa:onlr.paint:lineWidth"] ~= nil
      end, 2), "onlr.paint shows lineWidth when mode becomes line")
      test.key("Ctrl+Z")
      test.wait(0.1)
      save(test)
      check(read("nodes/start.lua") == start and test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:onlr.paint:lineWidth"] == nil,
        "Undo puts fill back and hides lineWidth again")
    end

    -- the heading's Open button opens the type's script with the command that console.editor names: here one that marks the file, so
    -- no code editor starts; the menu does not repeat it (DESIGN 13.4)
    test.setSetting("console.editor", "touch {file}.opened")
    hx, hy = inspected("aaaaaa:thing:heading", 0.2)
    test.click(hx, hy, 3)
    local entries = test.menu()
    test.match(entries and entries[1] and entries[1].label, "Move up", "the component's menu starts with Move up, not Open")
    test.key("Escape")
    test.click(inspected("aaaaaa:thing:open"))
    local opened = false
    for _ = 1, 20 do
      test.wait(0.1)
      opened = help.exists("components/thing.lua.opened")
      if opened then
        break
      end
    end
    check(opened, "Open opens components/thing.lua")
    os.remove("components/thing.lua.opened")
    test.setSetting("console.editor", nil)

    -- the lock keeps A in the inspector while B is chosen, until it is turned off (DESIGN 13.4)
    test.click(inspected("lock"))
    waitUntil(test, function() return test.panel(panelOf(test, "onlr.inspector")).test.lock ~= nil end, 2)
    rx, ry = row(3)
    test.click(rx, ry)
    waitUntil(test, function() return chosen()[1] == "bbbbbb" end, 2)
    local locked = test.panel(panelOf(test, "onlr.inspector")).test
    check(locked.rects["aaaaaa:thing:heading"] and not locked.rects["bbbbbb:thing:heading"], "the locked inspector shows A")
    test.match(locked.lock, { file = "nodes/start.lua", paths = { "aaaaaa" } }, "the lock is kept in the panel's state")
    test.click(inspected("lock"))
    waitUntil(test, function() return test.panel(panelOf(test, "onlr.inspector")).test.rects["bbbbbb:thing:heading"] ~= nil end, 2)
    check(test.panel(panelOf(test, "onlr.inspector")).test.rects["bbbbbb:thing:heading"], "unlocked, it shows B")

    -- a number with a range shows a slider: a drag to its end is one change, at the release (DESIGN 13.4)
    rx, ry = row(2)
    test.click(rx, ry)
    waitUntil(test, function() return test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:speed:slide"] ~= nil end, 2)
    local sx, sy = inspected("aaaaaa:thing:speed:slide", 0.05)
    local inspect = test.rect(panelOf(test, "onlr.inspector"))
    test.drag(sx, sy, inspect.x + inspect.width, sy)
    waitText("speed = 100,")
    save(test)
    check(read("nodes/start.lua"):find("speed = 100,"), "the slider sets the speed:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "the slider's drag is one change, undone")

    -- A's paint and shape fold, which brings up thing's rows below them
    fold("aaaaaa:onlr.paint")
    fold("aaaaaa:onlr.shape")

    -- component heading tooltip reads explicit Component.description, not --- comments (DESIGN 6.2, 13.4)
    test.move(inspected("aaaaaa:thing:heading", 0.2))
    check(waitUntil(test, function()
      local tip = test.tooltip()
      return tip and tip.text == "A test component with every property kind. From components/thing.lua"
    end, 4), "thing heading tooltip uses explicit description: " .. tostring(test.tooltip() and test.tooltip().text))
    -- compact numeric group Thing.box has one row lock, no per-field locks (DESIGN 13.4)
    check(test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:box:lock"] ~= nil
      and test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:box.width:lock"] == nil,
      "compact numeric group keeps one lock at row start")
    -- a list starts folded, and a click on its heading opens it (DESIGN 13.4); its Add adds a tag, also when no instance marks its
    -- value, as one change
    fold("aaaaaa:thing:tags")
    test.click(inspected("aaaaaa:thing:tags:add"))
    waitText("tags = {")
    save(test)
    check(read("nodes/start.lua"):find("tags = {"), "Add puts a tag in the list:\n" .. read("nodes/start.lua"))
    -- an item's × is at the end of its row, and takes it out of the list
    local itemRect = test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:tags#1"]
    local removeRect = test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:tags#1:remove"]
    check(itemRect and removeRect and removeRect.x > itemRect.x + itemRect.width - 1 and math.abs(removeRect.y - itemRect.y) < 4,
      "a tag's × is beside its field")
    -- after the history's time for merging changes of one property, so the removal is a change of its own
    test.wait((test.setting("history.mergeTime") or 1) + 0.1)
    test.click(inspected("aaaaaa:thing:tags#1:remove"))
    waitUntil(test, function() return not test.call("onlr.text", "nodes/start.lua"):find("tags = {", 1, true) end, 2)
    save(test)
    check(read("nodes/start.lua") == start, "× takes the tag out, and the list is as it was:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "the added tag and its removal are each one change, undone")
    -- per-item list locks: locking #2 disables its remove, parent lock shows count in tooltip, removing #1 shifts lock to #1 (DESIGN 13.4)
    test.click(inspected("aaaaaa:thing:tags:add"))
    test.wait(0.15)
    test.click(inspected("aaaaaa:thing:tags:add"))
    test.wait(0.15)
    test.click(inspected("aaaaaa:thing:tags#2:lock"))
    test.wait()
    test.move(inspected("aaaaaa:thing:tags:lock"))
    check(waitUntil(test, function()
      local tip = test.tooltip()
      return tip and tip.text == "Lock value in Inspector (1 locked inside)"
    end, 4), "tags lock tooltip counts locked items inside: " .. tostring(test.tooltip() and test.tooltip().text))
    test.click(inspected("aaaaaa:thing:tags#2:remove"))
    test.wait()
    check(test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:tags#2"] ~= nil, "locked tag #2 cannot be removed")
    test.click(inspected("aaaaaa:thing:tags#1:remove"))
    waitUntil(test, function() return test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:tags#2"] == nil end, 2)
    check(test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:tags#2"] == nil
      and test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:tags#1"] ~= nil, "removing #1 keeps one tag")
    test.move(inspected("aaaaaa:thing:tags#1:lock"))
    check(waitUntil(test, function()
      local tip = test.tooltip()
      return tip and tip.text == "Locked in Inspector (click to unlock)"
    end, 4), "removing #1 shifts lock from #2 down to #1")
    test.click(inspected("aaaaaa:thing:tags#1:lock"))
    test.wait()
    test.click(inspected("aaaaaa:thing:tags#1:remove"))
    waitUntil(test, function() return not test.call("onlr.text", "nodes/start.lua"):find("tags = {", 1, true) end, 2)
    save(test)
    check(read("nodes/start.lua") == start, "list lock test restored start.lua")
    -- a list folds as a component does: a click on Tags' heading hides its items and Add, and another shows them (DESIGN 13.4)
    test.click(inspected("aaaaaa:thing:tags:heading", 0.2))
    waitUntil(test, function() return test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:tags:add"] == nil end, 2)
    check(test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:tags:add"] == nil, "a click on Tags folds the list")
    test.click(inspected("aaaaaa:thing:tags:heading", 0.2))
    waitUntil(test, function() return test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:tags:add"] ~= nil end, 2)
    check(test.panel(panelOf(test, "onlr.inspector")).test.rects["aaaaaa:thing:tags:add"] ~= nil, "and another opens it")

    -- an angle's field takes degrees, and the file keeps radians, as scripts read them: 45 in Turn is a quarter of pi; Lean is an
    -- angle only while mode is fly, so in walk a typed 2 stays 2 (DESIGN 6.2)
    help.typeInto(test, "aaaaaa:thing:turn", "45")
    local turned = tonumber(read("nodes/start.lua"):match("turn = ([-%d%.e]+)"))
    check(turned and math.abs(turned - math.pi / 4) < 1e-9, "45 degrees are written as radians:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save(test)
    help.typeInto(test, "aaaaaa:thing:lean", "2")
    check(read("nodes/start.lua"):find("lean = 2,"), "a number that is not an angle now stays as typed:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "both are undone")

    -- a file's row is a path with a button for the system's dialog: a whole path in the project is kept from the project's
    -- folder, and one outside it is refused (DESIGN 13.4)
    test.click(inspected("aaaaaa:thing:picture:path", 0.3))
    test.key("Ctrl+A")
    test.text(help.here(test) .. "images/coin.png")
    test.key("Return")
    waitText('picture = "images/coin.png"')
    save(test)
    check(read("nodes/start.lua"):find('picture = "images/coin.png"'), "a whole path in the project is kept from its folder:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "the path is undone")
    test.click(inspected("aaaaaa:thing:picture:path", 0.3))
    test.key("Ctrl+A")
    test.text("/outside/coin.png")
    test.key("Return")
    test.wait()
    save(test)
    check(read("nodes/start.lua") == start, "a path outside the project is refused")
    -- a file from outside the project dropped on a file's row is copied into the project first, after asking, as a drop on a node
    -- view is (DESIGN 13.4)
    local gem = help.here(test) .. "../gem_inspector.png"
    local gemFile = assert(io.open(gem, "wb"))
    gemFile:write(read("images/coin.png"))
    gemFile:close()
    local gx, gy = inspected("aaaaaa:thing:picture:path", 0.3)
    test.dropFiles(gx, gy, { gem })
    test.match(test.dialog(), { title = "Copy into the project" }, "a file from outside dropped on a row asks")
    test.key("Return")
    waitText('picture = "images/gem_inspector.png"')
    save(test)
    check(read("images/gem_inspector.png") == read("images/coin.png") and read("nodes/start.lua"):find('picture = "images/gem_inspector.png"'),
      "the copy is in images/, and the row names it:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save(test)
    os.remove("images/gem_inspector.png")
    os.remove(gem)
    check(read("nodes/start.lua") == start, "the drop on the row is undone")

    -- a sound's row has a Stream toggle beside its file, which the node file keeps with the path (DESIGN 6.2)
    test.click(inspected("aaaaaa:thing:sound:stream", 0.5))
    waitText("stream = true")
    save(test)
    check(read("nodes/start.lua"):find("sound = {%s*stream = true,?%s*}"), "Stream is kept with the sound:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save(test)
    check(read("nodes/start.lua") == start, "Stream is undone")

    -- a node's row has Pick, which waits for a click on a node: in the node view, A picks itself for its target, and the choice stays;
    -- in the node hierarchy, B is picked back (DESIGN 13.4)
    test.click(inspected("aaaaaa:thing:target:pick", 0.5))
    local px, py = at(70, 70)
    test.click(px, py)
    waitText('target = "aaaaaa"')
    save(test)
    check(read("nodes/start.lua"):find('friend = "bbbbbb",%s*speed = 25,%s*target = "aaaaaa"'), "Pick and a click in the view set the target:\n" .. read("nodes/start.lua"))
    test.match(chosen(), { "aaaaaa" }, "and A stays chosen")
    test.click(inspected("aaaaaa:thing:target:pick", 0.5))
    rx, ry = row(3)
    test.click(rx, ry)
    waitText('target = "bbbbbb"')
    save(test)
    check(read("nodes/start.lua") == start, "Pick and a click in the node hierarchy set it back:\n" .. read("nodes/start.lua"))
    test.match(chosen(), { "aaaaaa" }, "and A is still chosen")
    -- Escape ends a pick in every panel of ONLR's: with the Transform bar focused, a click on A afterwards only chooses it (DESIGN 13.4)
    test.click(inspected("aaaaaa:thing:target:pick", 0.5))
    local bar = test.rect(panelOf(test, "onlr.transform"))
    test.click(bar.x + bar.width - 3, bar.y + 3)
    test.key("Escape")
    test.click(px, py)
    test.wait()
    save(test)
    check(read("nodes/start.lua") == start, "Escape in the Transform bar ends the pick:\n" .. read("nodes/start.lua"))

    -- Open, beside a reference's target button, opens what it names (DESIGN 13.4): a node's chooses B, which Ctrl+Z takes back; a file's
    -- that holds none is dimmed, and a click on it does nothing
    test.click(inspected("aaaaaa:thing:target:open", 0.5))
    waitUntil(test, function() return chosen()[1] == "bbbbbb" end, 2)
    test.match(chosen(), { "bbbbbb" }, "a node reference's Open chooses the node that it names")
    test.key("Ctrl+Z")
    waitUntil(test, function() return chosen()[1] == "aaaaaa" end, 2)
    test.match(chosen(), { "aaaaaa" }, "and Ctrl+Z chooses A again")
    test.click(inspected("aaaaaa:thing:picture:open", 0.5))
    test.wait()
    test.match(chosen(), { "aaaaaa" }, "an empty file reference's Open does nothing")
    fold("aaaaaa:onlr.shape")
    fold("aaaaaa:onlr.paint")

    -- a property with when shows only while the property that it names has one of its values: a rectangle shows its width,
    -- and a circle its radius in its place (DESIGN 6.2)
    local panelState
    check(waitUntil(test, function()
      panelState = test.panel(panelOf(test, "onlr.inspector")).test
      return panelState.rects["aaaaaa:onlr.shape:width"] and not panelState.rects["aaaaaa:onlr.shape:radius"]
    end, 4), "a rectangle shows its width only")

    -- a multiline text, as onlr.text's, shows all its lines, and Shift+Return starts one (DESIGN 6.2, 13.4)
    help.act(test, "addComponent", "nodes/start.lua", "bbbbbb", "onlr.text")
    test.call("onlr.choose", "nodes/start.lua", { "bbbbbb" })
    waitUntil(test, function()
      return test.panel(panelOf(test, "onlr.inspector")).test.rects["bbbbbb:onlr.text:text"] ~= nil
    end, 4)
    test.click(inspected("bbbbbb:onlr.text:text", 0.5))
    test.key("Ctrl+A")
    test.text("Two")
    test.key("Shift+Return")
    test.text("lines")
    test.key("Return")
    waitText('text = "Two\\nlines"')
    check(test.call("onlr.text", "nodes/start.lua"):find('text = "Two\\nlines"', 1, true), "the text has both lines:\n" .. test.call("onlr.text", "nodes/start.lua"))
    test.key("Ctrl+Z")
    test.key("Ctrl+Z")

    -- chosen nodes whose values differ (DESIGN 13.4): a part that is the same on all of them shows, and another is empty; a change of a part
    -- leaves each node the other parts of its own, a linked number follows by each node's ratio, and + gives each one's list an item
    do
      local START, BOTH = "nodes/start.lua", "aaaaaa,bbbbbb"
      help.makeFolder(test, "sounds")
      for _, name in ipairs({ "beep.wav", "hum.wav" }) do
        help.write("sounds/" .. name, read("../../../../samples/audio/sounds/" .. name))
      end
      local function give(path, typeName, values)
        for name, value in pairs(values) do
          local ok = help.act(test, "setProperty", START, { path }, typeName, name, value)
          check(ok.ok, tostring(ok.error))
        end
      end
      -- what the two nodes hold of a property, in one line each
      local function held(typeName, name)
        local function line(value)
          if type(value) ~= "table" then
            return tostring(value)
          end
          local keys, parts = {}, {}
          for key in pairs(value) do
            keys[#keys + 1] = key
          end
          table.sort(keys)
          for i, key in ipairs(keys) do
            parts[i] = (type(key) == "number" and "" or key .. " ") .. line(value[key])
          end
          return table.concat(parts, ", ")
        end
        local both = {}
        for i = 1, 2 do
          local values = assert(load(test.call("onlr.text", START), START, "t", {}))().children[i].components
          for part in typeName:gmatch("[^.]+") do
            values = values[part]
          end
          both[i] = line(values[name])
        end
        return table.concat(both, " | ")
      end
      local function waitHeld(typeName, name, wanted, what)
        check(waitUntil(test, function()
          return held(typeName, name) == wanted
        end), ("%s: %s in place of %s"):format(what, held(typeName, name), wanted))
      end
      local function typed(id, text)
        test.click(inspected(id, 0.4))
        test.key("Ctrl+A")
        test.text(text)
        test.key("Return")
      end
      give("aaaaaa", "thing", { offset = { x = 1, y = 11 }, skin = { image = "images/coin.png", frame = 3 }, sound = "sounds/beep.wav", tags = { "one" } })
      give("bbbbbb", "thing", { offset = { x = 2, y = 22 }, skin = { frame = 5 }, sound = "sounds/hum.wav", tags = { "two", "three" } })
      give("aaaaaa", "onlr.shape", { width = 10, height = 20 })
      give("bbbbbb", "onlr.shape", { width = 30, height = 90 })
      test.call("onlr.choose", START, { "aaaaaa", "bbbbbb" })
      check(waitUntil(test, function()
        return test.panel(panelOf(test, "onlr.inspector")).test.rects[BOTH .. ":thing:offset:x"] ~= nil
      end), "the inspector shows what both nodes have")

      typed(BOTH .. ":thing:offset:x", "7")
      waitHeld("thing", "offset", "x 7, y 11 | x 7, y 22", "a vector's x")
      typed(BOTH .. ":thing:box.width", "50")
      waitHeld("thing", "box", "width 50 | width 50", "a group's field, without the others, which have their defaults (DESIGN 4.2)")
      typed(BOTH .. ":thing:offset:y", "8")
      waitHeld("thing", "offset", "x 7, y 8 | x 7, y 8", "and its y")
      test.click(inspected(BOTH .. ":thing:sound:stream", 0.5))
      waitHeld("thing", "sound", "path sounds/beep.wav, stream true | path sounds/hum.wav, stream true", "a sound's Stream")

      -- a check box that is ticked on one of them shows a dash in the accent; a click ticks it for both, and the next takes it off both. So do
      -- the nodes' Active and a component's box in its heading, and a number, with its slider, takes a sum and a drag for both
      local accent = test.setting("ecs.colorAccent")
      local function box(id)
        test.move(inspector.x + 4, inspector.y + 4)
        test.wait()
        return test.pixel(inspected(id, 0.5, 0.25)) == accent, test.pixel(inspected(id, 0.5, 0.5)) == accent
      end
      give("aaaaaa", "thing", { solid = false })
      test.wait(0.2)
      test.match({ box(BOTH .. ":thing:solid") }, { true, false }, "a dash where one node is solid")
      test.click(inspected(BOTH .. ":thing:solid"))
      waitHeld("thing", "solid", "nil | nil", "a click on a dash, which gives both the default, true")
      test.click(inspected(BOTH .. ":thing:solid"))
      waitHeld("thing", "solid", "false | false", "the next click")
      test.match({ box(BOTH .. ":thing:solid") }, { false, false }, "an empty box where neither is solid")
      give("bbbbbb", "thing", { enabled = false })
      test.wait(0.2)
      test.match({ box(BOTH .. ":thing:enabled") }, { true, false }, "a dash where one node's thing is off")
      test.click(inspected(BOTH .. ":thing:enabled"))
      waitHeld("thing", "enabled", "nil | nil", "a click on the heading's dash")
      check(test.call("onlr.setFields", START, { bbbbbb = { active = false } }, "Disable"), "B is not active")
      test.wait(0.2)
      test.match({ box(BOTH .. ":active") }, { true, false }, "a dash where one node is active")
      test.click(inspected(BOTH .. ":active"))
      check(waitUntil(test, function()
        return not test.call("onlr.text", START):find("active = false", 1, true)
      end), "a click on Active's dash")

      waitHeld("thing", "speed", "25 | nil", "the speeds")
      local slideX, slideY = inspected(BOTH .. ":thing:speed:slide", 0.5)
      test.press(slideX, slideY)
      test.move(slideX + 20, slideY)
      test.key("Escape")
      test.release(slideX + 20, slideY)
      test.wait(0.2)
      waitHeld("thing", "speed", "25 | nil", "Escape during the drag of the slider of both")
      test.click(slideX, slideY)
      waitHeld("thing", "speed", "50 | 50", "a press on the slider of both")
      give("aaaaaa", "thing", { count = 3 })
      test.wait(0.2)
      typed(BOTH .. ":thing:count", "2*3")
      waitHeld("thing", "count", "6 | 6", "a sum typed for both")

      -- Escape during a drag that moved both nodes in the preview puts each back at its own place
      local placeX, placeY = inspected(BOTH .. ":posY", 0.5)
      test.press(placeX, placeY)
      test.move(placeX + 25, placeY)
      test.move(placeX + 50, placeY)
      check(waitUntil(test, function()
        return test.pixel(at(45, 95)) == "#FF0000" and test.pixel(at(125, 95)) == "#00FF00"
      end), "a drag of both nodes' Position Y moves both in the preview")
      test.key("Escape")
      test.release(placeX + 50, placeY)
      check(waitUntil(test, function()
        return test.pixel(at(45, 45)) == "#FF0000" and test.pixel(at(125, 45)) == "#00FF00"
      end), "Escape puts both back in the preview")
      test.click(inspected(BOTH .. ":thing:skin"))
      typed(BOTH .. ":thing:skin.frame", "9")
      waitHeld("thing", "skin", "frame 9, image images/coin.png | frame 9", "a group's field")
      if not test.panel(panelOf(test, "onlr.inspector")).test.rects[BOTH .. ":thing:tags:add"] then
        test.click(inspected(BOTH .. ":thing:tags"))
      end
      test.click(inspected(BOTH .. ":thing:tags:add"))
      waitHeld("thing", "tags", "one,  | two, three, ", "a list's new item")
      -- the items that both lists have show, and a change goes to each node's: items without a name match by their number, and those with
      -- one by it, at its place in each list; × takes an item out of both, and the locks of those after it follow each node's
      local function shownItems(name)
        local rects, list = test.panel(panelOf(test, "onlr.inspector")).test.rects or {}, {}
        for i = 1, 9 do
          list[#list + 1] = rects[("%s:thing:%s#%d:remove"):format(BOTH, name, i)] and i or nil
        end
        return table.concat(list, " ")
      end
      check(waitUntil(test, function() return shownItems("tags") == "1 2" end), "the two items that both lists have: " .. shownItems("tags"))
      typed(BOTH .. ":thing:tags#2", "both")
      waitHeld("thing", "tags", "one, both | two, both, ", "an item of both lists, by its number")
      test.click(inspected(BOTH .. ":thing:tags#1:remove"))
      waitHeld("thing", "tags", "both | both, ", "an item that is taken out of both")
      give("aaaaaa", "thing", { waves = { { name = "easy", count = 5 }, { name = "hard", count = 7 }, { count = 1 } } })
      give("bbbbbb", "thing", { waves = { { name = "boss" }, { name = "hard", count = 9 }, { name = "easy", count = 5 } } })
      test.wait(0.2)
      test.click(inspected(BOTH .. ":thing:waves"))
      check(waitUntil(test, function() return shownItems("waves") == "1 2" end), "easy and hard, which both have: " .. shownItems("waves"))
      test.call("onlr.setSetting", "lockedValues", { [START] = { bbbbbb = { ["thing.waves#3.name"] = true } } })
      test.wait(0.2)
      test.click(inspected(BOTH .. ":thing:waves#1"))
      typed(BOTH .. ":thing:waves#1.name", "locked")
      test.click(inspected(BOTH .. ":thing:waves#1:remove"))
      test.wait(0.2)
      waitHeld("thing", "waves", "count 5, name easy, count 7, name hard, count 1 | name boss, count 9, name hard, count 5, name easy", "a locked name, and its item")
      typed(BOTH .. ":thing:waves#1.count", "6")
      waitHeld("thing", "waves", "count 6, name easy, count 7, name hard, count 1 | name boss, count 9, name hard, count 6, name easy", "easy's count in both lists")
      test.click(inspected(BOTH .. ":thing:waves#2:remove"))
      waitHeld("thing", "waves", "count 6, name easy, count 1 | name boss, count 6, name easy", "hard taken out of both")
      test.match(test.call("onlr.setting", "lockedValues"), { [START] = { bbbbbb = { ["thing.waves#2.name"] = true } } }, "the lock follows easy in B's list")
      test.click(inspected(BOTH .. ":onlr.shape:sizeLink"))
      typed(BOTH .. ":onlr.shape:width", "20")
      waitHeld("onlr.shape", "height", "40 | 60", "a linked height")

      -- the preview follows a drag of a part before the release, each node with the other parts of its own: B's origin keeps its y
      give("bbbbbb", "onlr.shape", { origin = { x = 0, y = 20 } })
      check(waitUntil(test, function()
        return test.pixel(at(130, 25)) == "#00FF00"
      end), "B stands higher by its origin")
      local dragX, dragY = inspected(BOTH .. ":onlr.shape:origin:x", 0.4)
      test.press(dragX, dragY)
      test.move(dragX + 15, dragY)
      test.move(dragX + 30, dragY)
      check(waitUntil(test, function()
        return test.pixel(at(100, 25)) == "#00FF00" and test.pixel(at(20, 45)) == "#FF0000"
      end), "a drag of both origins' x moves both shapes to the left, and B stays higher")
      test.release(dragX + 30, dragY)
      waitHeld("onlr.shape", "origin", "x 30, y 0 | x 30, y 20", "the dragged x")
    end

    -- Paired angle properties (top-level conditional angle pairs and group min/max angle pairs) show and accept degrees,
    -- saving radians, and Inspector file drag-and-drop rejects wrong file kinds and accepts shader Image uniforms (DESIGN 6.2, 13.4).
    do
      local START = "nodes/start.lua"
      local function typed(id, valueText)
        test.click(inspected(id, 0.4))
        test.key("Ctrl+A")
        test.text(valueText)
        test.key("Return")
      end
      help.write("components/angles.lua", [[
local onlr = require("onlr")
local Angles = {}
Angles.mode = onlr.property.choice("hinge", { choices = { "hinge", "slide" } })
Angles.lower = onlr.property.number(-math.pi / 4, { angle = { mode = "hinge" } })
Angles.upper = onlr.property.number(math.pi / 4, { angle = { mode = "hinge" } })
Angles.spin = onlr.property.group({
  min = onlr.property.number(0, { angle = true }),
  max = onlr.property.number(math.pi / 2, { angle = true }),
})
Angles.arc = onlr.property.number(math.pi / 2, { min = 0.01, max = 2 * math.pi, angle = true })
return Angles
]])
      help.write("tint.glsl", [[
extern Image extra;
vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) { return Texel(tex, uv) * Texel(extra, uv) * color; }
]])
      help.settle(test)
      help.waitTypes(test, { "angles" })
      test.call("onlr.choose", START, { "aaaaaa" })
      check(help.act(test, "addComponent", START, { "aaaaaa" }, "angles"), "add angles component")
      test.wait(0.2)
      -- Type 45 degrees into paired hinge lower -> stored as pi/4 (~0.7854 rad)
      typed("aaaaaa:angles:lower", "45")
      check(waitUntil(test, function()
        local txt = test.call("onlr.text", START)
        local n = tonumber(txt:match("lower = ([%d%.%-e]+)"))
        return n and math.abs(n - math.pi / 4) < 1e-3
      end, 4), "paired top-level angle field converts degrees to radians:\n" .. test.call("onlr.text", START))
      -- Open spin group and type 90 degrees into paired spin.min -> stored as pi/2 (~1.5708 rad)
      test.click(inspected("aaaaaa:angles:spin"))
      typed("aaaaaa:angles:spin.min", "90")
      check(waitUntil(test, function()
        local txt = test.call("onlr.text", START)
        local n = tonumber(txt:match("min = ([%d%.%-e]+)"))
        return n and math.abs(n - math.pi / 2) < 1e-3
      end, 4), "paired group angle field converts degrees to radians:\n" .. test.call("onlr.text", START))
      -- Switch mode to slide -> lower is now plain number, typing 10 stores 10
      check(help.act(test, "setProperty", START, "aaaaaa", "angles", "mode", "slide"), "switch angles mode to slide")
      test.wait(0.1)
      typed("aaaaaa:angles:lower", "10")
      check(waitUntil(test, function()
        return test.call("onlr.text", START):find("lower = 10,", 1, true) ~= nil
      end, 4), "paired non-angle field stores raw number when angle condition is false:\n" .. test.call("onlr.text", START))
      -- Bounded angle boundary clamp: typing 360° clamps math.rad(360) to 2*pi without failing validation.
      typed("aaaaaa:angles:arc", "360")
      check(waitUntil(test, function()
        local txt = test.call("onlr.text", START)
        local n = tonumber(txt:match("arc = ([%d%.%-e]+)"))
        return n and math.abs(n - 2 * math.pi) < 1e-4
      end, 4), "bounded angle max in degrees clamps cleanly to radian bound:\n" .. test.call("onlr.text", START))

      -- Multi-select Inspector: neededBy unions across all selected nodes, and Add component offers types lacking on any node.
      check(help.act(test, "removeComponent", START, { "aaaaaa" }, "onlr.paint"), "remove paint from A alone")
      test.call("onlr.choose", START, { "aaaaaa", "bbbbbb" })
      local multiKey = "aaaaaa,bbbbbb"
      check(waitUntil(test, function()
        local r = test.panel(panelOf(test, "onlr.inspector")).test.rects
        return r and r[multiKey .. ":onlr.shape:neededBy"] ~= nil
      end, 4), "multi-select Inspector shows Needed by from second selected node even when first lacks paint")
      -- Clicking onlr.shape:enabled must stay disabled (no change to shape enabled) because B needs it.
      local beforeNeededClick = test.call("onlr.text", START)
      test.click(inspected(multiKey .. ":onlr.shape:enabled"))
      test.wait(0.15)
      check(test.call("onlr.text", START) == beforeNeededClick, "multi-select shape Enabled toggle is disabled when any selected node needs it")
      -- Select B first, then A: Add component must still offer onlr.paint because A lacks it.
      test.call("onlr.choose", START, { "bbbbbb", "aaaaaa" })
      local revKey = "bbbbbb,aaaaaa"
      test.click(inspected(revKey .. ":addComponent"))
      check(waitUntil(test, function()
        return test.menu() ~= nil
      end, 4), "Add component menu opens for multi-select")
      test.text("onlr.paint")
      test.wait(0.1)
      test.key("Return")
      check(waitUntil(test, function()
        local txt = test.call("onlr.text", START)
        local _, countPaint = txt:gsub("paint = {", "")
        return countPaint >= 2
      end, 4), "Add component offers and adds a component missing from a non-first selected node")
      test.call("onlr.choose", START, { "aaaaaa" })

      -- Running-node neededBy supports flat component value tables (without .values wrapper).
      local flatNeeded = test.call("onlr.neededBy", {
        n = 2,
        components = {
          ["onlr.shape"] = { enabled = true },
          ["onlr.paint"] = { enabled = true },
        },
      }, "onlr.shape", "")
      test.match(flatNeeded, { "onlr.paint" }, "neededBy reads flat running-game component tables")

      -- File drag-and-drop kind validation: dropping a .lua node file onto an image row is rejected; dropping an image onto a shader Image uniform works.
      local beforeDrop = test.call("onlr.text", START)
      local picX, picY = inspected("aaaaaa:thing:picture:path", 0.3)
      test.dropFiles(picX, picY, { help.here(test) .. "nodes/start.lua" })
      test.wait(0.2)
      check(test.call("onlr.text", START) == beforeDrop, "dropping a .lua file onto an image row is rejected")
      check(help.act(test, "addComponent", START, { "aaaaaa" }, "onlr.shader"), "add onlr.shader")
      check(help.act(test, "setProperty", START, "aaaaaa", "onlr.shader", "passes", { { shader = "tint.glsl", values = {} } }), "set shader pass")
      test.wait(0.3)
      test.click(inspected("aaaaaa:onlr.shader:passes"))
      test.click(inspected("aaaaaa:onlr.shader:passes#1"))
      local shX, shY = inspected("aaaaaa:onlr.shader:passes#1.shader:path", 0.3)
      local beforeShaderDrop = test.call("onlr.text", START)
      test.dropFiles(shX, shY, { help.here(test) .. "nodes/start.lua" })
      test.wait(0.2)
      check(test.call("onlr.text", START) == beforeShaderDrop, "dropping a non-shader .lua file onto a shader row is rejected")
      local uX, uY = inspected("aaaaaa:onlr.shader:passes#1.values.extra:path", 0.3)
      test.dropFiles(uX, uY, { help.here(test) .. "nodes/start.lua" })
      test.wait(0.2)
      check(test.call("onlr.text", START) == beforeShaderDrop, "dropping a .lua file onto a shader Image uniform is rejected")
      test.dropFiles(uX, uY, { help.here(test) .. "images/coin.png" })
      check(waitUntil(test, function()
        return test.call("onlr.text", START):find('extra = "images/coin.png"', 1, true) ~= nil
      end, 4), "dropping an image onto a shader Image uniform sets the uniform:\n" .. test.call("onlr.text", START))
      help.act(test, "removeComponent", START, { "aaaaaa" }, "onlr.shader")
      help.act(test, "removeComponent", START, { "aaaaaa" }, "angles")
      help.remove(test, "components/angles.lua")
      help.remove(test, "tint.glsl")
      help.settle(test)

      -- Unified list drag-to-reorder and right-click Move up/Move down (DESIGN 13.4):
      -- works on both plain lists (grip handle, moving per-item locks along with the item) and lists of groups (heading drag).
      check(help.act(test, "setProperty", START, "aaaaaa", "thing", "tags", { "alpha", "beta", "gamma" }), "seed thing.tags list")
      check(help.act(test, "setProperty", START, "aaaaaa", "thing", "waves", {
        { name = "first", count = 1 },
        { name = "second", count = 2 },
      }), "seed thing.waves list")
      test.call("onlr.choose", START, { "aaaaaa" })
      -- Open tags and waves sections (if not already open)
      local function ensureOpen(sectionId, childId)
        local r = test.panel(panelOf(test, "onlr.inspector")).test.rects
        if not r or not r[childId] then
          test.click(inspected(sectionId .. ":heading", 0.2))
          check(waitUntil(test, function()
            local cur = test.panel(panelOf(test, "onlr.inspector")).test.rects
            return cur and cur[childId] ~= nil
          end, 4), "section opens to show " .. childId)
        end
      end
      ensureOpen("aaaaaa:thing:tags", "aaaaaa:thing:tags#1:drag")
      ensureOpen("aaaaaa:thing:waves", "aaaaaa:thing:waves#1:heading")
      test.screenshot("inspector-list-reorder.png")
      -- Lock item #1 ("alpha"), then drag its grip onto the lower half of item #3 ("gamma") -> order becomes beta, gamma, alpha and lock moves to #3!
      test.click(inspected("aaaaaa:thing:tags#1:lock"))
      check(waitUntil(test, function()
        local lv = test.call("onlr.setting", "lockedValues")
        return lv and lv[START] and lv[START]["aaaaaa"] and lv[START]["aaaaaa"]["thing.tags#1"] == true
      end, 4), "tags#1 lock set before reorder")
      do
        local fx, fy = inspected("aaaaaa:thing:tags#1:drag")
        local tx, ty = inspected("aaaaaa:thing:tags#3:row", 0.5, 0.85)
        test.drag(fx, fy, tx, ty)
      end
      check(waitUntil(test, function()
        return test.call("onlr.text", START):find('"beta",%s*"gamma",%s*"alpha"') ~= nil
      end, 4), "dragging tags#1 grip after tags#3 reorders plain list:\n" .. test.call("onlr.text", START))
      do
        local lv = test.call("onlr.setting", "lockedValues")
        check(lv and lv[START] and lv[START]["aaaaaa"] and lv[START]["aaaaaa"]["thing.tags#3"] == true
          and lv[START]["aaaaaa"]["thing.tags#1"] == nil, "reordering plain list moves item lock from #1 to #3")
      end
      -- Right-click Move up on item #3 ("alpha") moves it before #2 ("gamma") -> beta, alpha, gamma
      do
        local rx3, ry3 = inspected("aaaaaa:thing:tags#3:row", 0.15, 0.5)
        test.click(rx3, ry3, 3)
        check(waitUntil(test, function() return test.menu() ~= nil end, 4), "right-click on plain list item opens reorder menu")
        test.choose("Move up")
      end
      check(waitUntil(test, function()
        return test.call("onlr.text", START):find('"beta",%s*"alpha",%s*"gamma"') ~= nil
      end, 4), "right-click Move up reorders plain list item:\n" .. test.call("onlr.text", START))
      -- Unlock item #2 so cleanup stays clean
      test.click(inspected("aaaaaa:thing:tags#2:lock"))
      test.wait(0.1)
      -- Drag waves#1 ("first") heading onto lower half of waves#2 ("second") -> order becomes second, first
      do
        -- Bring waves#2 into view first so waves#1's coordinates do not shift between the two lookups
        local tx, ty = inspected("aaaaaa:thing:waves#2", 0.5, 0.85)
        local fx, fy = inspected("aaaaaa:thing:waves#1:heading", 0.25)
        tx, ty = inspected("aaaaaa:thing:waves#2", 0.5, 0.85)
        test.screenshot("inspector-waves-reorder.png")
        test.drag(fx, fy, tx, ty)
      end
      check(waitUntil(test, function()
        local txt = test.call("onlr.text", START)
        local pSec = txt:find('name = "second"', 1, true)
        local pFirst = txt:find('name = "first"', 1, true)
        return pSec and pFirst and pSec < pFirst
      end, 4), "dragging group list item heading reorders waves:\n" .. test.call("onlr.text", START))
      -- Right-click Move up on waves#2 ("first") puts it back before "second"
      do
        local rx2, ry2 = inspected("aaaaaa:thing:waves#2:heading", 0.25)
        test.click(rx2, ry2, 3)
        check(waitUntil(test, function() return test.menu() ~= nil end, 4), "right-click on group list item heading opens reorder menu")
        test.choose("Move up")
      end
      check(waitUntil(test, function()
        local txt = test.call("onlr.text", START)
        local pSec = txt:find('name = "second"', 1, true)
        local pFirst = txt:find('name = "first"', 1, true)
        return pSec and pFirst and pFirst < pSec
      end, 4), "right-click Move up restores group list item order:\n" .. test.call("onlr.text", START))
      check(help.act(test, "setProperty", START, "aaaaaa", "thing", "tags", {}), "clear test tags")
      check(help.act(test, "setProperty", START, "aaaaaa", "thing", "waves", {}), "clear test waves")
    end

    help.noFault(test)
  end,
}
