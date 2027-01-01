-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
local help = dofile("editorhelp.lua")
local read, write, check, panelOf, waitUntil, inspected = help.read, help.write, help.check, help.panelOf, help.waitUntil, help.inspected

local START, PART, OUTER = "nodes/start.lua", "nodes/part.lua", "nodes/outer.lua"
local TIP = "p4rt01/t1p000"

-- What an instance changes of its base (DESIGN 13.5): the list that the inspector's button opens, its rows' buttons and its Apply all; the same
-- buttons in the inspector's rows and headings; what stays on the instance; references and groups; nodes that the instance adds, and Revert; what a
-- component needs; the node hierarchy's marks and menu; an instance in an instance's base, and a package's base. An apply is one step of the history for both files.
local function changesTest(test)
  local inspector, hierarchy = panelOf(test, "onlr.inspector"), panelOf(test, "onlr.hierarchy")
  local original = { [START] = read(START), [PART] = read(PART), [OUTER] = read(OUTER) }

  local function rects()
    return test.panel(inspector).test.rects or {}
  end
  local function waitRow(id)
    check(waitUntil(test, function()
      return rects()[id] ~= nil
    end), "the inspector shows " .. id)
  end
  local function press(id)
    waitRow(id)
    test.click(inspected(test, id))
  end
  local function choose(path, file)
    test.call("onlr.choose", file or START, { path })
    waitRow(path .. ":name")
  end
  local function setField(path, name, value)
    help.act(test, "setField", START, { path }, name, value)
  end
  local function setProperty(path, type, name, value)
    help.act(test, "setProperty", START, { path }, type, name, value)
  end
  -- a node file's table, as the editor holds it
  local function parse(path)
    return assert(load(test.call("onlr.text", path), path, "t", {}))()
  end
  -- what start.lua's instance of part.lua writes of a node of its base
  local function change(key)
    for _, child in ipairs(parse(START).children) do
      if child.id == "p4rt01" then
        return child.instance.changes and child.instance.changes[key] or {}
      end
    end
  end
  local function waitFor(what, fn)
    check(waitUntil(test, fn), what)
  end

  -- the open list of changes: its rows, and its elements' rectangles; nil when it is closed
  local function list()
    return test.panel(inspector).test.changes
  end
  local function openList()
    press("changes")
    waitFor("the button opens the list of changes", function()
      return list() ~= nil
    end)
    test.wait()
  end
  local function closeList()
    test.key("Escape")
    waitFor("Escape closes the list of changes", function()
      return list() == nil
    end)
  end
  -- the place of an element in the list, across pixels from its middle
  local function inList(id, across)
    local popup, r = test.popup(1), list().rects[id]
    check(r ~= nil, "the list of changes shows " .. id)
    return popup.x + r.x + r.width / 2 + (across or 0), popup.y + r.y + r.height / 2
  end
  local function pressInList(id)
    test.click(inList(id))
  end
  -- what a button of the list says while the pointer is over it, such as why it is dimmed
  local function waitSays(id, wanted)
    test.move(inList(id))
    local text
    check(waitUntil(test, function()
      text = test.tooltip() and test.tooltip().text
      return text == wanted
    end), ("the tooltip of %s is %q in place of %q"):format(id, tostring(text), wanted))
  end
  local function waitRows(what, rows)
    local wanted = table.concat(rows, "\n")
    local shown
    check(waitUntil(test, function()
      shown = list() and table.concat(list().rows, "\n") or "(no list)"
      return shown == wanted
    end), ("%s: the list shows\n%s\nin place of\n%s"):format(what, tostring(shown), wanted))
  end

  -- answers the question, which must hold some texts
  local function answer(button, ...)
    waitFor("Apply to base asks", function()
      return test.dialog() ~= nil
    end)
    local question = test.dialog()
    check(question.title == "Apply to base", "the question's title: " .. tostring(question.title))
    for _, text in ipairs({ ... }) do
      check(question.message:find(text, 1, true) ~= nil, ("the question says %q: %s"):format(text, question.message))
    end
    local r = question.rects[button == "Apply" and 1 or 2]
    test.click(r.x + r.width / 2, r.y + r.height / 2)
    waitFor("the question closes", function()
      return test.dialog() == nil
    end)
  end
  local function asksNothing(what)
    test.wait(0.2)
    check(test.dialog() == nil, what .. " asks nothing")
  end
  -- the files as they were, for the next part
  local function putBack()
    if list() then
      closeList()
    end
    help.save(test)
    for path, text in pairs(original) do
      write(path, text)
    end
    waitFor("the editor reads the files put back", function()
      return test.call("onlr.text", START) == original[START] and test.call("onlr.text", PART) == original[PART]
        and test.call("onlr.text", OUTER) == original[OUTER]
    end)
  end

  -- 1. The list: a row for each change, by nodes, with the base's value and the instance's
  choose("p4rt01")
  setField("p4rt01", "sclX", 2)
  setField("p4rt01", "name", "BigPart")
  setField("p4rt01", "tags", { "hero" })
  setProperty("p4rt01/t1p000", "thing", "speed", 20)
  help.act(test, "addComponent", START, { "p4rt01" }, "marker")
  local flag = help.act(test, "addNode", START, "p4rt01", { name = "Flag" }).id
  openList()
  local all = { "Name: Part -> BigPart", "Tags: none -> hero", "Position: 0, 0 -> 200, 40", "Scale: 1, 1 -> 2, 1", "marker: added", "Flag: added node",
    "thing Speed: 5 -> 20" }
  waitRows("an instance's changes", all)

  -- a row's apply asks, as outer.lua holds start.lua: Cancel changes nothing, and the list shows again
  pressInList("p4rt01:sclX:apply")
  answer("Cancel", "Apply Scale of BigPart to nodes/part.lua?", "1 other instance in 1 file: nodes/outer.lua")
  check(parse(PART).sclX == nil, "Cancel changes nothing")
  waitRows("after Cancel", all)
  pressInList("p4rt01:sclX:apply")
  answer("Apply")
  waitFor("the scale goes from the instance to its base", function()
    return parse(PART).sclX == 2 and change("p4rt00").sclX == nil
  end)
  local less = { all[1], all[2], all[3], all[5], all[6], all[7] }
  waitRows("the list stays open after an apply", less)

  -- one step of the history is both files, also by the keys in the list
  test.key("Ctrl+Z")
  waitFor("one Ctrl+Z puts both files back", function()
    return parse(PART).sclX == nil and change("p4rt00").sclX == 2
  end)
  waitRows("after Ctrl+Z", all)
  test.key("Ctrl+Shift+Z")
  waitFor("one Ctrl+Shift+Z applies it again", function()
    return parse(PART).sclX == 2 and change("p4rt00").sclX == nil
  end)
  waitRows("after Ctrl+Shift+Z", less)

  -- the other button puts the base's value back, removes a component that the instance adds, or the node
  pressInList("p4rt01:tags:reset")
  pressInList("p4rt01:marker:reset")
  pressInList(flag .. ":reset")
  waitRows("after the other buttons", { all[1], all[3], all[7] })
  check(change("p4rt00").tags == nil and change("p4rt00").components == nil and change("p4rt00").children == nil, "and the instance has none of them")

  -- a click on a row goes to its node, whose inspector shows the value; a list of a node of the base holds its changes alone
  test.click(inList("p4rt01/t1p000:thing:speed:apply", -200))
  waitFor("a click on a row closes the list and chooses its node", function()
    return list() == nil and rects()["p4rt01/t1p000:thing:speed:reset"] ~= nil
  end)
  local box, row = test.rect(inspector), rects()["p4rt01/t1p000:thing:speed:reset"]
  waitFor("and the inspector scrolls to the value", function()
    row = rects()["p4rt01/t1p000:thing:speed:reset"]
    return row.y >= 0 and row.y + row.height <= box.height
  end)
  openList()
  waitRows("a node's own changes", { all[7] })
  pressInList("p4rt01/t1p000:thing:speed:reset")
  waitFor("the list closes when nothing is left", function()
    return list() == nil
  end)
  check(change("t1p000").components == nil, "and the change is gone")

  -- 2. The same buttons in the inspector's rows
  choose("p4rt01")
  press("p4rt01:name:apply")
  answer("Apply", "Apply Name of BigPart to nodes/part.lua?")
  waitFor("a row's Name goes to the base", function()
    return parse(PART).name == "BigPart" and change("p4rt00").name == nil
  end)
  setField("p4rt01", "tags", { "hero" })
  press("p4rt01:tags:apply")
  answer("Apply")
  waitFor("and so do Tags", function()
    return parse(PART).tags and parse(PART).tags[1] == "hero"
  end)
  setField("p4rt01", "sclY", 3)
  press("p4rt01:sclX:reset")
  waitFor("the other button reverts it to the base's Scale", function()
    return change("p4rt00").sclY == nil and rects()["p4rt01:sclX:reset"] == nil
  end)

  -- 3. Apply all leaves the first node's Active, Name, Position and Rotation, and the list shows what stays
  setField("p4rt01", "name", "LocalPart")
  setField("p4rt01", "z", 5)
  setField("p4rt01", "rot", math.pi / 2)
  setField("p4rt01", "sclY", 3)
  setField("p4rt01", "active", false)
  setField("p4rt01/t1p000", "posX", 12)
  openList()
  waitRows("before Apply all", { "Active: on -> off", "Name: BigPart -> LocalPart", "Position: 0, 0, 0 -> 200, 40, 5", "Rotation: 0\u{00B0} -> 90\u{00B0}",
    "Scale: 2, 1 -> 2, 3", "Position: 0, 64 -> 12, 64" })
  pressInList("applyAll")
  answer("Apply", "Apply 2 changes of LocalPart to nodes/part.lua?", "This instance keeps Active, Name, Position and Rotation.")
  waitFor("Apply all gives the base the scale and the place of its own node", function()
    return parse(PART).sclY == 3 and parse(PART).children[1].posX == 12
  end)
  local part, mine = parse(PART), change("p4rt00")
  check(part.active == nil and part.name == "BigPart" and part.posX == nil and part.z == nil and part.rot == nil, "and nothing of the instance's own")
  check(mine.active == false and mine.name == "LocalPart" and mine.posX == 200 and mine.posY == 40 and mine.z == 5 and mine.rot ~= nil, "which it keeps")
  waitRows("what stays", { "Active: on -> off", "Name: BigPart -> LocalPart", "Position: 0, 0, 0 -> 200, 40, 5", "Rotation: 0\u{00B0} -> 90\u{00B0}" })
  check(help.said(test, "Applied 2 changes of LocalPart to nodes/part.lua (1 other instance in 1 file). This instance keeps Active, Name, Position and Rotation.")[1],
    "the console says what was applied and what stays")
  pressInList("applyAll")
  asksNothing("Apply all with nothing to apply")
  pressInList("p4rt01:active:apply")
  answer("Apply")
  waitFor("Active goes by its own button", function()
    return parse(PART).active == false
  end)
  closeList()

  -- 4. A value that is the type's default leaves the base's file
  choose("p4rt01/t1p000")
  setProperty("p4rt01/t1p000", "thing", "speed", 10)
  press("p4rt01/t1p000:thing:speed:apply")
  answer("Apply")
  waitFor("the default takes the value out of the base's file", function()
    local thing = parse(PART).children[1].components.thing
    return thing ~= nil and thing.speed == nil
  end)
  check(next(change("t1p000")) == nil, "and out of the instance's change")

  -- 5. An added component goes by its heading's button, and a pair of numbers by its row's
  putBack()
  choose("p4rt01")
  help.act(test, "addComponent", START, { "p4rt01" }, "thing")
  press("p4rt01:thing:applyComp")
  answer("Apply", "Apply thing of Part to nodes/part.lua?")
  waitFor("the component goes to the base", function()
    return parse(PART).components.thing ~= nil and change("p4rt00").components == nil
  end)
  choose("p4rt01/t1p000")
  setProperty("p4rt01/t1p000", "onlr.shape", "width", 48)
  press("p4rt01/t1p000:onlr.shape:width:apply")
  answer("Apply", "Apply onlr.shape Size of Tip")
  waitFor("and the size too", function()
    return parse(PART).children[1].components.onlr.shape.width == 48
  end)

  -- 6. A reference to a node of the base is written as the base names it, and one to another node stays; a base's reference is read from the
  -- instance's file, so choosing the same node again is no change
  setProperty("p4rt01", "thing", "target", "p4rt01/t1p000")
  setProperty("p4rt01", "thing", "friend", "bbbbbb")
  setProperty("p4rt01", "thing", "count", 7)
  choose("p4rt01")
  press("p4rt01:thing:friend:apply")
  asksNothing("a reference that the base cannot hold")
  openList()
  waitRows("references", { "Position: 0, 0 -> 200, 40", "thing Count: 1 -> 7", "thing Target: none -> Tip", "thing Friend: none -> B" })
  pressInList("applyAll")
  answer("Apply", "Apply 2 changes of Part", "This instance keeps Position and thing Friend.")
  waitFor("Apply all writes the reference as the base names the node", function()
    local thing = parse(PART).components.thing
    return thing.target == "t1p000" and thing.count == 7
  end)
  check(parse(PART).components.thing.friend == nil and change("p4rt00").components.thing.friend == "bbbbbb", "and the other one stays")
  closeList()
  setProperty("p4rt01", "thing", "target", "p4rt01/t1p000")
  check(change("p4rt00").components.thing.target == nil, "the base's own node again is no change")

  -- an instance writes the fields of a group that differ, so the base's other fields still reach it
  setProperty("p4rt01", "thing", "box", { width = 48, height = 32 })
  local own = change("p4rt00").components.thing.box
  check(own.width == 48 and own.height == nil, "a group's change holds the field that differs alone")
  openList()
  waitRows("a group", { "Position: 0, 0 -> 200, 40", "thing Friend: none -> B", "thing Box: W 32 -> W 48" })
  pressInList("p4rt01:thing:box:apply")
  answer("Apply", "Apply thing Box of Part")
  waitFor("the group goes to the base whole", function()
    local held = parse(PART).components.thing.box
    return held ~= nil and held.width == 48 and change("p4rt00").components.thing.box == nil
  end)
  closeList()

  -- a click on a list's row opens the folded component and the list
  setProperty("p4rt01", "thing", "tags", { "one" })
  help.fold(test, "p4rt01:thing")
  check(rects()["p4rt01:thing:tags:reset"] == nil, "a folded component shows no rows")
  openList()
  waitRows("a list", { "Position: 0, 0 -> 200, 40", "thing Friend: none -> B", "thing Tags: none -> one" })
  test.click(inList("p4rt01:thing:tags:apply", -200))
  waitRow("p4rt01:thing:tags#1")

  -- the heading's menu reverts all that the instance changes of a component
  setProperty("p4rt01", "thing", "count", 99)
  local x, y = inspected(test, "p4rt01:thing:heading", 0.2)
  test.click(x, y, 3)
  waitFor("the heading's menu opens", function()
    return test.menu() ~= nil
  end)
  test.choose("Revert to base")
  waitFor("and reverts to the base's values", function()
    return change("p4rt00").components == nil
  end)
  check(parse(PART).components.thing.count == 7, "which stay as they are")

  -- 7. A node that the instance adds goes to the base with all under it. What names it, in each file that holds the instance, names it through the
  -- instance; its own values name the base's nodes by the base's ids, a node whose id the base has gets another, and what names a node outside stays
  putBack()
  local flag = help.act(test, "addNode", START, "p4rt01", { name = "Flag", components = { thing = {} }, children = { { name = "Pole", components = { thing = {} } } } }).id
  local pole = change("p4rt00").children[1].children[1].id
  -- the base's Tip gets Pole's id
  for _, path in ipairs({ PART, OUTER }) do
    write(path, (original[path]:gsub("t1p000", pole)))
  end
  local tip = "p4rt01/" .. pole
  waitFor("the editor reads the base's new id", function()
    return test.call("onlr.text", PART):find(pole, 1, true) ~= nil and test.call("onlr.text", OUTER):find(pole, 1, true) ~= nil
  end)
  setProperty(flag, "thing", "target", tip)
  setProperty(flag, "thing", "friend", "bbbbbb")
  setProperty(pole, "thing", "target", flag)
  setProperty("aaaaaa", "thing", "target", flag)
  setProperty(tip, "thing", "target", flag)
  help.act(test, "setProperty", OUTER, { "0uter0" }, "thing", "target", "h0ld01/" .. flag)
  help.act(test, "setField", OUTER, { "h0ld01/" .. pole }, "posX", 5)
  local function texts()
    return { test.call("onlr.text", START), test.call("onlr.text", PART), test.call("onlr.text", OUTER) }
  end
  local before = texts()
  choose("p4rt01")
  openList()
  waitRows("an added node", { "Position: 0, 0 -> 200, 40", "Flag: added node", "thing Target: none -> Flag" })
  waitSays(tip .. ":thing:target:apply", "It names Flag, which nodes/part.lua does not have.")
  pressInList(flag .. ":apply")
  answer("Apply", "Apply Flag of Part to nodes/part.lua?", "1 other instance in 1 file: nodes/outer.lua",
    "thing Friend of Flag stays on the instance: it names B, which nodes/part.lua does not have.")
  waitFor("the added node goes to the base", function()
    return #parse(PART).children == 2 and change("p4rt00").children == nil
  end)
  local held = parse(PART).children[2]
  local newPole = held.children[1].id
  check(held.id == flag and held.name == "Flag" and newPole ~= pole and held.children[1].name == "Pole", "with the node under it, which gets a free id")
  check(held.components.thing.target == pole and held.children[1].components.thing.target == flag, "their values name the base's nodes by its ids")
  check(held.components.thing.friend == nil and change(flag).components.thing.friend == "bbbbbb", "and what names a node outside stays on the instance")
  check(parse(START).children[1].components.thing.target == "p4rt01/" .. flag and change(pole).components.thing.target == "p4rt01/" .. flag,
    "what named it in the file names it through the instance")
  local outer = parse(OUTER)
  local outerChanges = outer.children[1].instance.changes
  check(outer.components.thing.target == "h0ld01/p4rt01/" .. flag and outerChanges[pole] == nil and outerChanges["p4rt01/" .. newPole].posX == 5,
    "and so in the file that holds this one")
  waitRows("after the apply", { "Position: 0, 0 -> 200, 40", "thing Target: none -> Flag", "thing Friend: none -> B" })
  test.key("Ctrl+Z")
  waitFor("one Ctrl+Z puts the three files back", function()
    return table.concat(texts()) == table.concat(before)
  end)

  -- Apply all takes the node, and the value that names it
  waitRows("after Ctrl+Z", { "Position: 0, 0 -> 200, 40", "Flag: added node", "thing Target: none -> Flag" })
  pressInList("applyAll")
  answer("Apply", "Apply 2 changes of Part to nodes/part.lua?", "This instance keeps Position.")
  waitFor("Apply all gives the base the node and the value that names it", function()
    return #parse(PART).children == 2 and parse(PART).children[1].components.thing.target == flag
  end)
  check(change("p4rt00").children == nil and next(change(pole)) == nil, "and the instance has neither")
  closeList()

  -- a node that holds the base cannot go into it
  putBack()
  local again = test.call("onlr.addInstance", START, "p4rt01", PART, 0, 0)
  choose("p4rt01")
  openList()
  waitRows("a node that holds the base", { "Position: 0, 0 -> 200, 40", "Part: added node" })
  waitSays(again .. ":apply", "It holds nodes/part.lua, which cannot hold itself.")
  pressInList("applyAll")
  asksNothing("Apply all with that node alone")
  pressInList(again .. ":reset")
  waitRows("the other button removes it", { "Position: 0, 0 -> 200, 40" })
  test.match(test.panel(hierarchy).test.chosen, { "p4rt01" }, "and the instance stays chosen")
  closeList()

  -- Revert takes every change away, as one step: values, a component and a node that the instance adds, and what names that node; the instance keeps its
  -- own place and what is locked in the inspector, whose buttons rest in the list too
  putBack()
  choose(TIP)
  setProperty(TIP, "thing", "speed", 20)
  setProperty(TIP, "thing", "count", 3)
  press(TIP .. ":thing:speed:lock")
  setField("p4rt01", "sclX", 2)
  help.act(test, "addComponent", START, { "p4rt01" }, "marker")
  flag = help.act(test, "addNode", START, "p4rt01", { name = "Flag" }).id
  setProperty("aaaaaa", "thing", "target", flag)
  before = texts()
  choose("p4rt01")
  openList()
  local rowsBefore = { "Position: 0, 0 -> 200, 40", "Scale: 1, 1 -> 2, 1", "marker: added", "Flag: added node", "thing Speed: 5 -> 20", "thing Count: 1 -> 3" }
  waitRows("before Revert", rowsBefore)
  waitSays(TIP .. ":thing:speed:reset", "Locked in Inspector")
  waitSays(TIP .. ":thing:speed:apply", "Locked in Inspector")
  waitSays("revertAll", "Revert 4 changes to nodes/part.lua. This instance keeps Position and thing Speed of Tip.")
  pressInList("revertAll")
  waitRows("after Revert", { "Position: 0, 0 -> 200, 40", "thing Speed: 5 -> 20" })
  check(change("p4rt00").children == nil and change("p4rt00").components == nil and parse(START).children[1].components.thing.target == nil,
    "the instance has no more nodes and components than its base, and nothing names the node")
  check(parse(PART).sclX == nil, "and the base stays as it was")
  pressInList("revertAll")
  waitRows("Revert with nothing to revert", { "Position: 0, 0 -> 200, 40", "thing Speed: 5 -> 20" })
  test.key("Ctrl+Z")
  waitFor("one Ctrl+Z brings all back", function()
    return table.concat(texts()) == table.concat(before)
  end)
  closeList()
  test.call("onlr.setSetting", "lockedValues", {})

  -- Inner field locks, added-component property locks, and added-node locks block Revert and Apply to base (DESIGN 13.4, 13.5).
  putBack()
  setProperty(TIP, "thing", "skin", { image = "images/coin.png", frame = 2 })
  help.act(test, "addComponent", START, { "p4rt01" }, "marker")
  local lockedFlag = help.act(test, "addNode", START, "p4rt01", { name = "LockedFlag" }).id
  test.call("onlr.setSetting", "lockedValues", {
    [START] = {
      [TIP] = { ["thing.skin.frame"] = true },
      ["p4rt01"] = { ["marker.label"] = true },
      [lockedFlag] = { ["posX"] = true },
    },
  })
  choose("p4rt01")
  openList()
  waitSays(TIP .. ":thing:skin:apply", "Locked in Inspector")
  waitSays(TIP .. ":thing:skin:reset", "Locked in Inspector")
  waitSays("p4rt01:marker:apply", "Locked in Inspector")
  waitSays("p4rt01:marker:reset", "Locked in Inspector")
  waitSays(lockedFlag .. ":apply", "Locked in Inspector")
  waitSays(lockedFlag .. ":reset", "Locked in Inspector")
  pressInList("revertAll")
  waitRows("Revert keeps group with inner lock, added component with lock, and added node with lock", {
    "Position: 0, 0 -> 200, 40",
    "marker: added",
    "LockedFlag: added node",
    "thing Skin: Image none, Frame 1 -> Image coin.png, Frame 2",
  })
  closeList()
  -- The Inspector heading mark buttons for thing.skin are also disabled when thing.skin.frame is locked.
  choose(TIP)
  press(TIP .. ":thing:skin:reset")
  test.wait(0.15)
  check(test.call("onlr.text", START):find("frame = 2", 1, true) ~= nil, "Inspector heading Revert is disabled when an inner field is locked")
  test.call("onlr.setSetting", "lockedValues", {})
  putBack()

  -- 8. The node hierarchy marks what an instance changes of what it is, and its menu applies all
  putBack()
  local function marked()
    local names = {}
    for path in pairs(test.panel(hierarchy).test.changed) do
      names[#names + 1] = path
    end
    table.sort(names)
    return table.concat(names, " ")
  end
  local function waitMarks(wanted)
    local shown
    check(waitUntil(test, function()
      shown = marked()
      return shown == wanted
    end), ("the node hierarchy marks %q in place of %q"):format(tostring(shown), wanted))
  end
  choose("p4rt01")
  waitMarks("")
  setField("p4rt01/t1p000", "posX", 12)
  waitMarks("p4rt01 p4rt01/t1p000")
  setField("p4rt01/t1p000", "posX", 14)
  waitMarks("p4rt01 p4rt01/t1p000")
  setField("p4rt01/t1p000", "posX", 0)
  waitMarks("")
  setField("p4rt01", "sclX", 4)
  waitMarks("p4rt01")
  test.key("Ctrl+Z")
  waitMarks("")
  test.key("Ctrl+Shift+Z")
  waitMarks("p4rt01")
  local tree = test.rect(hierarchy)
  test.click(tree.x + 60, tree.y + 71 + 21 * 3, 3)
  waitFor("the node hierarchy's menu opens", function()
    return test.menu() ~= nil
  end)
  test.choose("Apply all to base")
  answer("Apply", "Apply 1 change of Part to nodes/part.lua?", "This instance keeps Position.")
  waitFor("and applies all", function()
    return parse(PART).sclX == 4
  end)
  waitMarks("")
  setField("p4rt01", "sclX", 5)
  waitMarks("p4rt01")
  test.click(tree.x + 60, tree.y + 71 + 21 * 3, 3)
  waitFor("the menu opens again", function()
    return test.menu() ~= nil
  end)
  test.choose("Revert to base")
  waitMarks("")
  check(change("p4rt00").sclX == nil and change("p4rt00").posX == 200, "Revert to base in the menu keeps the instance's place")

  -- 9. A node of an instance in the base goes to the instance's own base, start.lua, and not on to part.lua
  putBack()
  test.call("onlr.openFile", OUTER)
  -- a base's reference names the node that it is in this file
  choose("h0ld01/aaaaaa", OUTER)
  help.act(test, "setProperty", OUTER, { "h0ld01/aaaaaa" }, "thing", "target", "h0ld01/p4rt01/t1p000")
  openList()
  waitRows("a reference of the base", { "thing Target: B -> Tip" })
  pressInList("h0ld01/aaaaaa:thing:target:reset")
  waitFor("the list closes", function()
    return list() == nil
  end)
  choose("h0ld01/p4rt01/t1p000", OUTER)
  help.act(test, "setField", OUTER, { "h0ld01/p4rt01/t1p000" }, "name", "NestedTip")
  openList()
  waitRows("a node of an instance in the base", { "Active: on -> off", "Name: Tip -> NestedTip" })
  pressInList("applyAll")
  -- nothing else holds start.lua, so it asks nothing
  waitFor("start.lua's instance of part.lua gets the changes", function()
    return change("t1p000").name == "NestedTip" and change("t1p000").active == false
  end)
  check(parse(PART).children[1].name == "Tip", "and part.lua stays")
  waitFor("the list closes", function()
    return list() == nil
  end)
  test.call("onlr.openFile", START)

  -- 10. A component takes along those that it needs, in one step
  putBack()
  choose("p4rt01")
  help.act(test, "addComponent", START, { "p4rt01" }, "onlr.typing")
  setProperty("p4rt01", "onlr.text", "text", "Hi")
  press("p4rt01:onlr.typing:applyComp")
  answer("Apply", "Apply onlr.typing of Part", "This also adds onlr.text, which onlr.typing needs.")
  waitFor("onlr.typing brings onlr.text and its text", function()
    local held = parse(PART).components.onlr
    return held.typing ~= nil and held.text ~= nil and held.text.text == "Hi" and change("p4rt00").components == nil
  end)
  test.key("Ctrl+Z")
  waitFor("one Ctrl+Z puts both back", function()
    local held, back = parse(PART).components.onlr, change("p4rt00").components
    return held.typing == nil and held.text == nil and back ~= nil and back.onlr.typing ~= nil and back.onlr.text ~= nil
  end)

  -- 11. The question counts the instances of a node file that is new
  putBack()
  write("nodes/extra_ref.lua", [[
---@type onlr.NodeFile
return {
  format = 1,
  id = "ex7r00",
  name = "Extra",
  instance = {
    base = "nodes/part.lua",
  },
}
]])
  local function hasFile(path)
    for _, one in ipairs(test.call("onlr.nodeFiles") or {}) do
      if one == path then
        return true
      end
    end
    return false
  end
  waitFor("the editor finds the new node file", function()
    return hasFile("nodes/extra_ref.lua")
  end)
  setField("p4rt01", "sclX", 3)
  choose("p4rt01")
  press("p4rt01:sclX:apply")
  answer("Cancel", "2 other instances in 2 files: nodes/extra_ref.lua, nodes/outer.lua")
  help.remove(test, "nodes/extra_ref.lua")
  waitFor("and misses it when it is gone", function()
    return not hasFile("nodes/extra_ref.lua")
  end)

  -- 12. None and Clear take away what the base names: the instance writes an empty text for it, in a group too, which the list shows, reverts
  -- and applies as any change
  putBack()
  local function setBase(name, value)
    help.act(test, "setProperty", PART, { "t1p000" }, "thing", name, value)
  end
  local function thingOf()
    return (change("t1p000").components or {}).thing or {}
  end
  local function chooseNone(id)
    press(id .. ":list")
    waitFor("the target opens its list", function()
      return test.menu() ~= nil
    end)
    test.choose("None")
  end
  setBase("picture", "images/coin.png")
  setBase("target", "p4rt00")
  setBase("skin", { image = "images/coin.png", frame = 3 })
  choose(TIP)
  press(TIP .. ":thing:target:clear")
  waitFor("Clear takes away the base's node", function()
    return thingOf().target == ""
  end)
  waitFor("and there is nothing left to clear", function()
    return rects()[TIP .. ":thing:target:clear"] == nil and rects()[TIP .. ":thing:target:reset"] ~= nil
  end)
  chooseNone(TIP .. ":thing:picture")
  waitFor("None takes away the base's file", function()
    return thingOf().picture == ""
  end)
  test.click(inspected(test, TIP .. ":thing:skin"))
  chooseNone(TIP .. ":thing:skin.image")
  waitFor("and a group's file alone", function()
    local skin = thingOf().skin
    return skin ~= nil and skin.image == "" and skin.frame == nil
  end)
  setProperty(TIP, "thing", "skin", { frame = 4 })
  check(thingOf().skin.image == "" and thingOf().skin.frame == 4, "which another field of the group leaves away")
  openList()
  waitRows("none in an instance", { "thing Picture: coin.png -> none", "thing Target: Part -> none",
    "thing Skin: Image coin.png, Frame 3 -> Image none, Frame 4" })
  pressInList(TIP .. ":thing:target:reset")
  waitFor("the base's node comes back", function()
    return thingOf().target == nil
  end)
  pressInList(TIP .. ":thing:picture:apply")
  answer("Apply", "Apply thing Picture of Tip")
  pressInList(TIP .. ":thing:skin:apply")
  answer("Apply", "Apply thing Skin of Tip")
  waitFor("the base names no file any more", function()
    local held = parse(PART).children[1].components.thing
    return held.picture == nil and held.skin.image == nil and held.skin.frame == 4 and change("t1p000").components == nil
  end)
  closeList()

  -- a base that is an instance itself gets an empty text, as its own base names the node
  test.call("onlr.openFile", OUTER)
  choose("h0ld01/" .. TIP, OUTER)
  press("h0ld01/" .. TIP .. ":thing:target:clear")
  press("h0ld01/" .. TIP .. ":thing:target:apply")
  waitFor("start.lua's instance gets none, and part.lua keeps its node", function()
    return thingOf().target == "" and parse(PART).children[1].components.thing.target == "p4rt00"
  end)
  test.call("onlr.openFile", START)

  -- 13. Paste values gives an instance all that the copied component has: also its defaults and its none, where the base has other values
  putBack()
  setBase("picture", "images/coin.png")
  local function menuOf(path, label)
    choose(path)
    local x, y = inspected(test, path .. ":thing:heading", 0.2)
    test.click(x, y, 3)
    waitFor("the heading's menu opens", function()
      return test.menu() ~= nil
    end)
    test.choose(label)
  end
  menuOf("bbbbbb", "Copy values")
  menuOf(TIP, "Paste values")
  waitFor("the instance has the copied component's defaults", function()
    return thingOf().speed == 10 and thingOf().picture == ""
  end)

  -- 14. A package's node file takes no changes: the buttons that apply are dimmed, and the others work
  putBack()
  help.makeFolder(test, "packages/demo/nodes")
  local widget = [[
---@type onlr.NodeFile
return {
  format = 1,
  id = "pkgn00",
  name = "Widget",
}
]]
  write("packages/demo/nodes/widget.lua", widget)
  write(START, (original[START]:gsub("\n  },\n}%s*$", [[

    {
      id = "wdg001",
      instance = {
        base = "packages/demo/nodes/widget.lua",
        changes = {
          ["pkgn00"] = {
            sclX = 2,
          },
        },
      },
    },
  },
}
]])))
  waitFor("the editor reads the package's node file and its instance", function()
    return test.call("onlr.text", "packages/demo/nodes/widget.lua") == widget and test.call("onlr.text", START):find("wdg001", 1, true) ~= nil
  end)
  choose("wdg001")
  press("wdg001:sclX:apply")
  asksNothing("a row's apply to a package's file")
  check(rects()["openBase"] ~= nil, "Open base stays")
  openList()
  waitRows("a package's instance", { "Scale: 1, 1 -> 2, 1" })
  pressInList("applyAll")
  asksNothing("Apply all to a package's file")
  check(test.call("onlr.text", "packages/demo/nodes/widget.lua") == widget, "and the package's file stays")
  pressInList("wdg001:sclX:reset")
  waitFor("the base's value comes back", function()
    return not test.call("onlr.text", START):find("sclX = 2", 1, true)
  end)
  putBack()
  help.remove(test, "packages/demo")
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    changesTest(test)
    help.noFault(test)
  end,
}
