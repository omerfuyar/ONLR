-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
local help = dofile("editorhelp.lua")
local read, check, panelOf, waitUntil, inspected = help.read, help.check, help.panelOf, help.waitUntil, help.inspected

-- Applying an instance's changes back to its base node file (DESIGN 13.5): single row, component, node, and whole instance,
-- generic fields from resolve.FIELDS (including tags), default pruning, added components vs refused added children, nested instances
-- targeting their direct base, internal vs external references, impact confirmation, and single-step undo/redo across both files.
local function applyBaseTest(test)
  local inspector = panelOf(test, "onlr.inspector")
  local function rects()
    return test.panel(inspector).test.rects or {}
  end
  local function choose(file, path, expectId)
    test.call("onlr.choose", file, { path })
    check(waitUntil(test, function()
      return rects()[expectId] ~= nil
    end, 10), "the inspector shows " .. expectId .. " for " .. file .. ":" .. path)
  end
  local function saveAll()
    help.save(test)
  end
  local function waitDialog()
    check(waitUntil(test, function()
      return test.dialog() ~= nil
    end, 10), "the Apply to base confirmation dialog opens")
    return test.dialog()
  end
  local function confirmDialog(buttonIndex)
    local d = waitDialog()
    local r = d.rects and d.rects[buttonIndex or 1]
    if r then
      test.click(r.x + r.width / 2, r.y + r.height / 2)
    else
      test.key((buttonIndex or 1) == 1 and "Return" or "Escape")
    end
    check(waitUntil(test, function()
      return test.dialog() == nil
    end, 10), "the confirmation dialog closes")
    return d
  end
  local function openFile(path)
    test.call("onlr.openFile", path)
  end
  local function resetFiles(origStart, origPart, origOuter)
    local function put(path, text)
      local f = assert(io.open(path, "wb"))
      f:write(text)
      f:close()
    end
    put("nodes/start.lua", origStart)
    put("nodes/part.lua", origPart)
    put("nodes/outer.lua", origOuter)
    check(waitUntil(test, function()
      return test.call("onlr.text", "nodes/start.lua") == origStart
        and test.call("onlr.text", "nodes/part.lua") == origPart
        and test.call("onlr.text", "nodes/outer.lua") == origOuter
    end, 10), "restored sample files reload")
  end
  local function parse(path)
    local chunk = assert(load(test.call("onlr.text", path), path, "t", {}))
    return chunk()
  end
  local function p4rt01Change(key)
    local data = parse("nodes/start.lua")
    for _, child in ipairs(data.children or {}) do
      if child.id == "p4rt01" then
        return child.instance and child.instance.changes and child.instance.changes[key]
      end
    end
  end
  local function compact(text)
    return (text:gsub("%s+", " "))
  end

  local function consoleLines()
    return test.panel(panelOf(test, "console.log")).test.order or {}
  end
  local function consoleHas(needle)
    for _, line in ipairs(consoleLines()) do
      if type(line) == "string" and line:find(needle, 1, true) then
        return line
      end
    end
  end
  local function putFile(path, text)
    local f = assert(io.open(path, "wb"))
    f:write(text)
    f:close()
  end

  local origStart = read("nodes/start.lua")
  local origPart = read("nodes/part.lua")
  local origOuter = read("nodes/outer.lua")

  -- 1. Impact confirmation dialog (Cancel changes nothing; Apply updates both files in one undo record)
  --    plus single-field Apply for generic resolve.FIELDS (Scale, Name, Tags)
  choose("nodes/start.lua", "p4rt01", "applyBase")
  test.call("onlr.setField", "nodes/start.lua", { "p4rt01" }, "sclX", 2)
  test.call("onlr.setField", "nodes/start.lua", { "p4rt01" }, "name", "BigPart")
  test.call("onlr.setField", "nodes/start.lua", { "p4rt01" }, "tags", { "hero" })
  check(waitUntil(test, function()
    return rects()["p4rt01:sclX:apply"] ~= nil and rects()["p4rt01:name:apply"] ~= nil and rects()["p4rt01:tags:apply"] ~= nil
  end), "overridden Scale, Name, and Tags rows show Apply buttons")

  -- Click Scale Apply -> Cancel -> nothing changes
  test.click(inspected(test, "p4rt01:sclX:apply"))
  local d = waitDialog()
  check(d.title == "Apply to base" and d.message:find("1 other instance in 1 file", 1, true) and d.message:find("nodes/outer.lua", 1, true),
    "confirmation names other instance and outer.lua: " .. tostring(d.message))
  local cancelRect = d.rects and d.rects[2]
  if cancelRect then
    test.click(cancelRect.x + cancelRect.width / 2, cancelRect.y + cancelRect.height / 2)
  else
    test.key("Escape")
  end
  check(waitUntil(test, function()
    return test.dialog() == nil
  end), "Cancel closes dialog")
  check(not test.call("onlr.text", "nodes/part.lua"):find("sclX", 1, true), "Cancel leaves base untouched")

  -- Click Scale Apply -> Apply -> both files update; one Ctrl+Z undoes both, Ctrl+Shift+Z redoes both
  test.click(inspected(test, "p4rt01:sclX:apply"))
  confirmDialog(1)
  check(waitUntil(test, function()
    return compact(test.call("onlr.text", "nodes/part.lua")):find("sclX = 2", 1, true) ~= nil
  end), "Scale applied to nodes/part.lua")
  check(not compact(test.call("onlr.text", "nodes/start.lua")):find("sclX = 2", 1, true), "Scale override cleared from instance")

  -- Single-step undo puts back both files
  test.key("Ctrl+Z")
  check(waitUntil(test, function()
    return not test.call("onlr.text", "nodes/part.lua"):find("sclX = 2", 1, true)
      and test.call("onlr.text", "nodes/start.lua"):find("sclX = 2", 1, true) ~= nil
  end), "one Ctrl+Z restores both start.lua and part.lua")
  test.key("Ctrl+Shift+Z")
  check(waitUntil(test, function()
    return test.call("onlr.text", "nodes/part.lua"):find("sclX = 2", 1, true) ~= nil
      and not test.call("onlr.text", "nodes/start.lua"):find("sclX = 2", 1, true)
  end), "one Ctrl+Shift+Z reapplies both files")

  -- Per-row Name and Tags apply explicitly even though Name is skipped by Apply all
  test.click(inspected(test, "p4rt01:name:apply"))
  confirmDialog(1)
  check(waitUntil(test, function()
    return test.call("onlr.text", "nodes/part.lua"):find('name = "BigPart"', 1, true) ~= nil
  end), "per-row Name applies to base")
  test.click(inspected(test, "p4rt01:tags:apply"))
  confirmDialog(1)
  check(waitUntil(test, function()
    return compact(test.call("onlr.text", "nodes/part.lua")):find('tags = { "hero", }', 1, true) ~= nil
  end), "per-row Tags applies to base generically via resolve.FIELDS")

  -- 2. Apply all skips root Active, Name, Position (posX, posY, z), and Rotation, while applying Scale, Tags, and child changes
  test.call("onlr.setField", "nodes/start.lua", { "p4rt01" }, "name", "LocalPart")
  test.call("onlr.setField", "nodes/start.lua", { "p4rt01" }, "z", 5)
  test.call("onlr.setField", "nodes/start.lua", { "p4rt01" }, "rot", 1)
  test.call("onlr.setField", "nodes/start.lua", { "p4rt01" }, "sclY", 3)
  test.call("onlr.setField", "nodes/start.lua", { "p4rt01" }, "active", false)
  test.call("onlr.setField", "nodes/start.lua", { "p4rt01/t1p000" }, "posX", 12)
  check(waitUntil(test, function()
    return rects()["applyBase"] ~= nil
  end), "Apply to base button is visible")
  test.click(inspected(test, "applyBase"))
  confirmDialog(1)
  check(waitUntil(test, function()
    local part = compact(test.call("onlr.text", "nodes/part.lua"))
    return part:find("sclY = 3", 1, true) ~= nil and part:find("posX = 12", 1, true) ~= nil
  end), "Apply to base pushes root sclY and child posX")
  local partText = compact(test.call("onlr.text", "nodes/part.lua"))
  local startText = compact(test.call("onlr.text", "nodes/start.lua"))
  check(not partText:find("active = false", 1, true) and not partText:find('name = "LocalPart"', 1, true)
    and not partText:find("z = 5", 1, true) and not partText:find("rot = 1", 1, true),
    "Apply to base skips root active, name, z, and rot on base: " .. partText)
  check(startText:find("active = false", 1, true) and startText:find('name = "LocalPart"', 1, true)
    and startText:find("z = 5", 1, true) and startText:find("rot = 1", 1, true)
    and startText:find("posX = 200", 1, true) and startText:find("posY = 40", 1, true),
    "Apply to base keeps root active, name, posX, posY, z, and rot on instance: " .. startText)

  -- Per-row Active still applies explicitly even though whole-instance Apply skips it
  check(waitUntil(test, function()
    return rects()["p4rt01:active:apply"] ~= nil
  end), "overridden Active row shows Apply button")
  test.click(inspected(test, "p4rt01:active:apply"))
  confirmDialog(1)
  check(waitUntil(test, function()
    return compact(test.call("onlr.text", "nodes/part.lua")):find("active = false", 1, true) ~= nil
  end), "per-row Active applies to base")

  -- 3. Default pruning edge case + child Apply node:
  --    base child t1p000 has thing.speed = 5; component default is 10; override to 10 and apply -> base drops speed
  choose("nodes/start.lua", "p4rt01/t1p000", "applyNode")
  test.call("onlr.setProperty", "nodes/start.lua", { "p4rt01/t1p000" }, "thing", "speed", 10)
  check(waitUntil(test, function()
    return rects()["p4rt01/t1p000:thing:speed:apply"] ~= nil
  end), "child thing.speed shows Apply button")
  test.click(inspected(test, "p4rt01/t1p000:thing:speed:apply"))
  confirmDialog(1)
  check(waitUntil(test, function()
    local part = parse("nodes/part.lua")
    local tip = part.children and part.children[1]
    return tip and tip.components and tip.components.thing and tip.components.thing.speed == nil
  end), "applying component default prunes speed from base")
  check(p4rt01Change("t1p000") == nil, "and removes override from instance")

  -- 4. Added component via header button, paired property, and Reset to base
  choose("nodes/start.lua", "p4rt01", "applyBase")
  test.call("onlr.addComponent", "nodes/start.lua", { "p4rt01" }, "thing")
  check(waitUntil(test, function()
    return rects()["p4rt01:thing:applyComp"] ~= nil
  end), "added component shows header Apply button")
  test.click(inspected(test, "p4rt01:thing:applyComp"))
  confirmDialog(1)
  check(waitUntil(test, function()
    local part = parse("nodes/part.lua")
    return part.components and part.components.thing ~= nil
  end), "added component moved to base")
  local rootChange = p4rt01Change("p4rt00")
  check(not (rootChange and rootChange.components and rootChange.components.thing), "and removed from instance")

  -- Paired property (onlr.shape width/height) apply on child t1p000
  choose("nodes/start.lua", "p4rt01/t1p000", "applyNode")
  test.call("onlr.setProperty", "nodes/start.lua", { "p4rt01/t1p000" }, "onlr.shape", "width", 48)
  check(waitUntil(test, function()
    return rects()["p4rt01/t1p000:onlr.shape:width:apply"] ~= nil
  end), "paired shape size shows Apply button")
  test.click(inspected(test, "p4rt01/t1p000:onlr.shape:width:apply"))
  confirmDialog(1)
  check(waitUntil(test, function()
    local tip = parse("nodes/part.lua").children[1]
    return tip.components.onlr.shape.width == 48
  end), "paired shape width applied to base")

  -- 5. References: internal ref rewrites to base id; external ref refuses single apply, kept during Apply all
  test.call("onlr.setProperty", "nodes/start.lua", { "p4rt01" }, "thing", "target", "p4rt01/t1p000")
  test.call("onlr.setProperty", "nodes/start.lua", { "p4rt01" }, "thing", "friend", "bbbbbb")
  test.call("onlr.setProperty", "nodes/start.lua", { "p4rt01" }, "thing", "count", 7)
  choose("nodes/start.lua", "p4rt01", "applyBase")

  -- Single external ref apply refuses without changing base
  check(waitUntil(test, function()
    return rects()["p4rt01:thing:friend:apply"] ~= nil
  end), "external ref property shows Apply button")
  test.click(inspected(test, "p4rt01:thing:friend:apply"))
  confirmDialog(1)
  test.wait(0.2)
  check(parse("nodes/part.lua").components.thing.friend == nil, "external ref is refused and not written to base")
  check(p4rt01Change("p4rt00").components.thing.friend == "bbbbbb", "external ref stays on instance")

  -- Apply all pushes internal ref (rewritten to t1p000) and count = 7, while keeping external friend = "bbbbbb"
  test.click(inspected(test, "applyBase"))
  confirmDialog(1)
  check(waitUntil(test, function()
    local thing = parse("nodes/part.lua").components.thing
    return thing.target == "t1p000" and thing.count == 7
  end), "Apply all rewrites internal ref and applies valid property")
  check(parse("nodes/part.lua").components.thing.friend == nil, "base still has no external ref")
  check(p4rt01Change("p4rt00").components.thing.friend == "bbbbbb", "instance keeps external ref")

  -- Component Reset to base from right-click menu on thing
  test.call("onlr.setProperty", "nodes/start.lua", { "p4rt01" }, "thing", "count", 99)
  check(waitUntil(test, function()
    return rects()["p4rt01:thing:heading"] ~= nil
  end), "thing heading shows")
  local hx, hy = inspected(test, "p4rt01:thing:heading", 0.2)
  test.click(hx, hy, 3)
  check(waitUntil(test, function()
    return test.menu() ~= nil
  end), "component menu opens")
  test.choose("Reset to base")
  check(waitUntil(test, function()
    local rc = p4rt01Change("p4rt00")
    return not (rc and rc.components and rc.components.thing and rc.components.thing.count ~= nil)
  end), "Reset to base clears overridden count")

  -- 6. Apply node on child t1p000 (overrides enabled + name)
  choose("nodes/start.lua", "p4rt01/t1p000", "applyNode")
  test.call("onlr.setField", "nodes/start.lua", { "p4rt01/t1p000" }, "name", "Spark")
  test.call("onlr.setProperty", "nodes/start.lua", { "p4rt01/t1p000" }, "thing", "enabled", false)
  check(waitUntil(test, function()
    return rects()["applyNode"] ~= nil
  end), "Apply node button is visible")
  test.click(inspected(test, "applyNode"))
  confirmDialog(1)
  check(waitUntil(test, function()
    local part = compact(test.call("onlr.text", "nodes/part.lua"))
    return part:find('name = "Spark"', 1, true) ~= nil and part:find("enabled = false", 1, true) ~= nil
  end), "Apply node pushes child name and enabled to base")

  -- 7. Added child alone leaves Apply disabled; with another override, applies valid changes and keeps the child with a warning
  test.call("onlr.addNode", "nodes/start.lua", "p4rt01")
  local beforePart = test.call("onlr.text", "nodes/part.lua")
  choose("nodes/start.lua", "p4rt01", "applyBase")
  test.click(inspected(test, "applyBase"))
  test.wait(0.2)
  check(test.dialog() == nil, "added-child-only Apply does not pop confirmation dialog")
  check(test.call("onlr.text", "nodes/part.lua") == beforePart, "added-child-only Apply leaves base untouched")

  test.call("onlr.setField", "nodes/start.lua", { "p4rt01" }, "sclX", 5)
  check(waitUntil(test, function()
    return rects()["applyBase"] ~= nil
  end), "Apply to base button stays visible with override and added child")
  test.click(inspected(test, "applyBase"))
  local keptDialog = confirmDialog(1)
  check(keptDialog.message:find("Added children stay on the instance", 1, true) ~= nil,
    "confirmation notes added children stay on the instance: " .. tostring(keptDialog.message))
  check(waitUntil(test, function()
    return parse("nodes/part.lua").sclX == 5
  end), "Apply to base applies sclX while keeping added child")
  check(p4rt01Change("p4rt00") and p4rt01Change("p4rt00").children and #p4rt01Change("p4rt00").children == 1,
    "added child stays on instance")
  check(waitUntil(test, function()
    return consoleHas("Kept on instance: added child") ~= nil
  end, 5), "console warns that added child was kept on instance")

  -- 8. Hierarchy right-click menu "Apply to base" on p4rt01
  saveAll()
  resetFiles(origStart, origPart, origOuter)
  test.call("onlr.setField", "nodes/start.lua", { "p4rt01" }, "sclX", 4)
  local treeRect = test.rect(panelOf(test, "onlr.hierarchy"))
  test.click(treeRect.x + 60, treeRect.y + 71 + 21 * 3, 3)
  check(waitUntil(test, function()
    return test.menu() ~= nil
  end), "hierarchy menu opens on p4rt01")
  test.choose("Apply to base")
  confirmDialog(1)
  check(waitUntil(test, function()
    return parse("nodes/part.lua").sclX == 4
  end), "Hierarchy menu Apply to base updates base")

  -- 9. Nested instance applies to its direct base (nodes/start.lua), leaving nodes/part.lua untouched
  saveAll()
  resetFiles(origStart, origPart, origOuter)
  openFile("nodes/outer.lua")
  choose("nodes/outer.lua", "h0ld01/p4rt01/t1p000", "applyNode")
  test.call("onlr.setField", "nodes/outer.lua", { "h0ld01/p4rt01/t1p000" }, "name", "NestedTip")
  test.click(inspected(test, "applyNode"))
  -- no other instances of nodes/start.lua exist, so no dialog pops
  check(waitUntil(test, function()
    local data = parse("nodes/start.lua")
    for _, child in ipairs(data.children or {}) do
      if child.id == "h0ld01" then
        return false
      end
    end
    for _, child in ipairs(data.children or {}) do
      if child.id == "p4rt01" then
        local c = child.instance and child.instance.changes and child.instance.changes["t1p000"]
        return c and c.name == "NestedTip" and c.active == false
      end
    end
  end), "nested instance change applied to direct base nodes/start.lua")
  check(parse("nodes/part.lua").children[1].name ~= "NestedTip", "outer base nodes/part.lua stays untouched")

  -- 10. Added component brings along missing node-level needs (onlr.typing -> onlr.text) in one undo record
  saveAll()
  resetFiles(origStart, origPart, origOuter)
  choose("nodes/start.lua", "p4rt01", "applyBase")
  test.call("onlr.addComponent", "nodes/start.lua", { "p4rt01" }, "onlr.typing")
  test.call("onlr.setProperty", "nodes/start.lua", { "p4rt01" }, "onlr.text", "text", "Hi")
  check(waitUntil(test, function()
    return rects()["p4rt01:onlr.typing:applyComp"] ~= nil
  end), "added onlr.typing shows header Apply button")
  test.click(inspected(test, "p4rt01:onlr.typing:applyComp"))
  local needDialog = confirmDialog(1)
  check(needDialog.message:find("onlr.typing", 1, true) ~= nil and needDialog.message:find("onlr.text", 1, true) ~= nil,
    "confirmation names both onlr.typing and needed onlr.text: " .. tostring(needDialog.message))
  check(waitUntil(test, function()
    local part = parse("nodes/part.lua")
    return part.components and part.components.onlr and part.components.onlr.typing ~= nil
      and part.components.onlr.text ~= nil and part.components.onlr.text.text == "Hi"
  end), "applying onlr.typing also moves needed onlr.text and its text to base")
  local rcNeed = p4rt01Change("p4rt00")
  check(not (rcNeed and rcNeed.components and rcNeed.components.onlr and (rcNeed.components.onlr.typing or rcNeed.components.onlr.text)),
    "both onlr.typing and onlr.text are cleared from instance")
  -- Single Ctrl+Z restores both files
  test.key("Ctrl+Z")
  check(waitUntil(test, function()
    local part = parse("nodes/part.lua")
    local hasOnBase = part.components and part.components.onlr and (part.components.onlr.typing or part.components.onlr.text)
    local rc = p4rt01Change("p4rt00")
    local hasOnInst = rc and rc.components and rc.components.onlr and rc.components.onlr.typing and rc.components.onlr.text
    return not hasOnBase and hasOnInst ~= nil
  end), "one Ctrl+Z restores both onlr.typing and onlr.text back to instance")

  -- 11. Summary/confirmation count matches console applied count (including added component with multiple values)
  saveAll()
  resetFiles(origStart, origPart, origOuter)
  choose("nodes/start.lua", "p4rt01", "applyBase")
  test.call("onlr.setField", "nodes/start.lua", { "p4rt01" }, "sclY", 3)
  test.call("onlr.addComponent", "nodes/start.lua", { "p4rt01" }, "thing")
  test.call("onlr.setProperty", "nodes/start.lua", { "p4rt01" }, "thing", "speed", 42)
  test.call("onlr.setProperty", "nodes/start.lua", { "p4rt01" }, "thing", "count", 9)
  test.click(inspected(test, "applyBase"))
  local countDialog = confirmDialog(1)
  local shownCount = countDialog.message:match("Apply (%d+) change")
  check(shownCount == "3", "confirmation counts sclY + thing.speed + thing.count = 3: " .. tostring(countDialog.message))
  check(waitUntil(test, function()
    return consoleHas("Applied " .. shownCount .. " changes to nodes/part.lua") ~= nil
  end, 5), "console applied count matches confirmation count (" .. tostring(shownCount) .. ")")

  -- 12. Impact cache invalidates when a new node file instantiating part.lua appears
  saveAll()
  resetFiles(origStart, origPart, origOuter)
  putFile("nodes/extra_ref.lua", [[---@type onlr.NodeFile
return {
  format = 1,
  id = "ex7r00",
  name = "Extra",
  instance = {
    base = "nodes/part.lua",
  },
}
]])
  local function hasNodeFile(path)
    for _, p in ipairs(test.call("onlr.nodeFiles") or {}) do
      if p == path then
        return true
      end
    end
    return false
  end
  check(waitUntil(test, function()
    return hasNodeFile("nodes/extra_ref.lua")
  end, 10), "extra_ref.lua loads into project")
  test.call("onlr.setField", "nodes/start.lua", { "p4rt01" }, "sclX", 3)
  choose("nodes/start.lua", "p4rt01", "applyBase")
  test.click(inspected(test, "p4rt01:sclX:apply"))
  local impDialog = waitDialog()
  check(impDialog.message:find("2 other instances in 2 files", 1, true) ~= nil,
    "impact cache updates for newly added node file: " .. tostring(impDialog.message))
  local cancelRect2 = impDialog.rects and impDialog.rects[2]
  if cancelRect2 then
    test.click(cancelRect2.x + cancelRect2.width / 2, cancelRect2.y + cancelRect2.height / 2)
  else
    test.key("Escape")
  end
  check(waitUntil(test, function()
    return test.dialog() == nil
  end), "impact dialog closes")
  os.remove("nodes/extra_ref.lua")
  check(waitUntil(test, function()
    return not hasNodeFile("nodes/extra_ref.lua")
  end, 10), "extra_ref.lua removal reloads")

  -- 13. Refuse Apply to base when base is inside packages/, while keeping Open base and Reset working
  saveAll()
  resetFiles(origStart, origPart, origOuter)
  os.execute('mkdir -p "packages/demo/nodes"')
  local pkgNode = [[---@type onlr.NodeFile
return {
  format = 1,
  id = "pkgn00",
  name = "Widget",
  sclX = 1,
}
]]
  putFile("packages/demo/nodes/widget.lua", pkgNode)
  local startWithPkg = origStart:gsub('\n  %},\n}%s*$', [[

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
]])
  putFile("nodes/start.lua", startWithPkg)
  check(waitUntil(test, function()
    return test.call("onlr.text", "packages/demo/nodes/widget.lua") == pkgNode
      and test.call("onlr.text", "nodes/start.lua"):find("wdg001", 1, true) ~= nil
  end, 10), "package node file and instance load")
  choose("nodes/start.lua", "wdg001", "applyBase")
  check(rects()["wdg001:sclX:apply"] == nil, "per-row apply button is hidden for package base")
  check(rects()["wdg001:sclX:reset"] ~= nil, "per-row reset button stays visible for package base")
  check(rects()["openBase"] ~= nil, "Open base stays visible for package base")
  test.click(inspected(test, "applyBase"))
  test.wait(0.2)
  check(test.dialog() == nil, "package base Apply does not pop confirmation dialog")
  check(test.call("onlr.text", "packages/demo/nodes/widget.lua") == pkgNode, "package base file stays untouched")
  test.click(inspected(test, "wdg001:sclX:reset"))
  check(waitUntil(test, function()
    return not test.call("onlr.text", "nodes/start.lua"):find("sclX = 2", 1, true)
  end), "reset still works on an instance of a package base")
  saveAll()
  resetFiles(origStart, origPart, origOuter)
  os.execute('rm -rf "packages/demo"')
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    applyBaseTest(test)
    help.noFault(test)
  end,
}
