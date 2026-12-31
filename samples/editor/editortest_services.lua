-- The editor's project services test (DESIGN 12.5, 13.1): checks plain-value calls, error handling, auto-added needs, static
-- warnings, preview checks, and single-step Ctrl+Z undo.

local help = dofile("editorhelp.lua")
local read, check = help.read, help.check

local function write(path, text)
  local file = assert(io.open(path, "wb"))
  file:write(text)
  file:close()
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    local function waitUntil(condition, seconds)
      for _ = 1, (seconds or 10) / 0.05 do
        if condition() then
          return true
        end
        test.wait(0.05)
      end
      return condition() and true or false
    end
    local function runCheck(file)
      local done = false
      local result
      test.call("onlr.check", file or "", function(res)
        result = res
        done = true
      end)
      check(waitUntil(function() return done end, 20), "onlr.check responds for " .. (file ~= "" and file or "all files"))
      return result
    end
    local function undo()
      test.key("Ctrl+Z")
      test.wait()
    end

    -- wait for the preview and its type answers so needs/conflicts are ready
    check(waitUntil(function()
      return test.call("onlr.previewReady") and test.call("onlr.typeAnswered", "onlr.shape") and test.call("onlr.typeAnswered", "thing")
    end, 20), "preview starts and answers types")

    local startText = read("nodes/start.lua")
    local rootId = "st4rt0"

    -- onlr.check: clean project (all files), single file, and missing file
    local clean = runCheck("")
    check(clean and clean.ok == true, "clean project passes onlr.check")
    check(#(clean.errors or {}) == 0, "clean project has no errors")
    check(type(clean.checked) == "table" and #clean.checked >= 4, "onlr.check lists checked node files")
    local single = runCheck("nodes/start.lua")
    check(single and single.ok == true and #single.checked == 1 and single.checked[1] == "nodes/start.lua", "single-file onlr.check")
    local missing = runCheck("nodes/does_not_exist.lua")
    check(missing and missing.ok == false and #(missing.errors or {}) == 1, "missing file fails onlr.check")

    -- onlr.addNode: root default, explicit parent, props, invalid parent/fields, and Ctrl+Z undo
    local badParent = help.act(test, "addNode", "nodes/start.lua", "zzzzzz", {})
    check(badParent and badParent.ok == false and type(badParent.error) == "string", "addNode refuses unknown parent")
    local badNodeField = help.act(test, "addNode", "nodes/start.lua", "", { posx = 5 })
    check(badNodeField and badNodeField.ok == false, "addNode refuses unknown prop field")
    local badNodeType = help.act(test, "addNode", "nodes/start.lua", "", { posX = "left" })
    check(badNodeType and badNodeType.ok == false, "addNode refuses wrong prop type")
    local function refuses(props, said, label)
      local answer = help.act(test, "addNode", "nodes/start.lua", "", props)
      check(answer and answer.ok == false and answer.error:find(said, 1, true) ~= nil, ("addNode refuses %s: %s"):format(label, tostring(answer and answer.error)))
    end
    refuses({ id = "mynode" }, "gets its id from the editor", "an id")
    refuses({ children = { { posX = "left" } } }, "children[1]: The field posX must be a number", "a child's wrong field")
    refuses({ children = { { children = { { foo = 1 } } } } }, "children[1]: children[1]: Unknown node field: foo", "a grandchild's unknown field")
    refuses({ children = { "Node" } }, "a list of nodes", "a child that is no table")
    refuses({ components = { nope = { a = 1 } } }, "Unknown component type: nope", "an unknown component")
    refuses({ components = { onlr = { shape = 5 } } }, "onlr.shape: it takes a table, not the number 5", "a component that is no table")
    refuses({ components = { thing = { speed = 500 } } }, "500 is not between 0 and 100", "a number past its most")
    refuses({ components = { thing = { speeed = 1 } } }, "did you mean speed?", "an unknown property")
    refuses({ components = { thing = { speed = "fast" } } }, 'thing: Property speed: it takes a number, not the text "fast"', "a property's wrong value")
    check(test.call("onlr.text", "nodes/start.lua") == startText, "refused addNode calls do not edit the file")
    local tree = help.act(test, "addNode", "nodes/start.lua", "", { name = "Tree", components = { thing = { speed = 3 } }, children = { { name = "Leaf" }, { children = { { name = "Bud" } } } } })
    check(tree and tree.ok == true, "addNode adds a node with a component and children: " .. tostring(tree and tree.error))
    local grown = runCheck("nodes/start.lua")
    check(grown and grown.ok == true, "the file with the added children loads, as each has an id")
    undo()
    check(test.call("onlr.text", "nodes/start.lua") == startText, "one Ctrl+Z undoes the node and its children")
    local addedRoot = help.act(test, "addNode", "nodes/start.lua", "", { name = "ServiceNode", posX = 12, posY = 34 })
    check(addedRoot and addedRoot.ok == true and type(addedRoot.id) == "string", "addNode adds child under root")
    local childId = addedRoot.id
    check(test.call("onlr.text", "nodes/start.lua"):find('name = "ServiceNode"', 1, true) ~= nil, "addNode writes props")
    local addedNested = help.act(test, "addNode", "nodes/start.lua", childId, { name = "Nested" })
    check(addedNested and addedNested.ok == true and type(addedNested.id) == "string", "addNode adds child under explicit parent")
    undo()
    check(not test.call("onlr.text", "nodes/start.lua"):find('name = "Nested"', 1, true), "Ctrl+Z undoes nested addNode")
    undo()
    check(test.call("onlr.text", "nodes/start.lua") == startText, "Ctrl+Z undoes root addNode")

    -- onlr.setField: valid field, invalid field/type, and Ctrl+Z undo
    local badField = help.act(test, "setField", "nodes/start.lua", "aaaaaa", "nope", 1)
    check(badField and badField.ok == false and type(badField.error) == "string", "setField refuses unknown field")
    check(help.act(test, "setField", "nodes/start.lua", "aaaaaa", "posX", "left").ok == false, "setField refuses non-numeric posX")
    check(help.act(test, "setField", "nodes/start.lua", "aaaaaa", "active", "yes").ok == false, "setField refuses non-boolean active")
    check(help.act(test, "setField", "nodes/start.lua", "aaaaaa", "tags", { 123 }).ok == false, "setField refuses non-string tag")
    check(help.act(test, "setField", "nodes/start.lua", "aaaaaa", "name", 42).ok == false, "setField refuses non-string name")
    check(test.call("onlr.text", "nodes/start.lua") == startText, "rejected setField calls do not edit the file")
    local setPos = help.act(test, "setField", "nodes/start.lua", "aaaaaa", "posX", 77)
    check(setPos and setPos.ok == true, "setField updates posX")
    check(test.call("onlr.text", "nodes/start.lua"):find("posX = 77,", 1, true) ~= nil, "setField writes posX = 77")
    undo()
    check(test.call("onlr.text", "nodes/start.lua") == startText, "Ctrl+Z undoes setField")

    -- onlr.setProperty: validation, set, reset with nil, missing component error, and Ctrl+Z undo
    local missingComp = help.act(test, "setProperty", "nodes/start.lua", "aaaaaa", "onlr.sprite", "image", "x.png")
    check(missingComp and missingComp.ok == false and type(missingComp.error) == "string", "setProperty refuses missing component")
    check(help.act(test, "setProperty", "nodes/start.lua", "aaaaaa", "thing", "speeed", 1).ok == false, "setProperty refuses unknown property")
    check(help.act(test, "setProperty", "nodes/start.lua", "aaaaaa", "thing", "speed", "fast").ok == false, "setProperty refuses non-numeric number")
    check(help.act(test, "setProperty", "nodes/start.lua", "aaaaaa", "thing", "count", 1.5).ok == false, "setProperty refuses fractional integer")
    check(help.act(test, "setProperty", "nodes/start.lua", "aaaaaa", "thing", "mode", "swim").ok == false, "setProperty refuses invalid choice")
    check(help.act(test, "setProperty", "nodes/start.lua", "aaaaaa", "thing", "enabled", "no").ok == false, "setProperty refuses non-boolean enabled")
    check(help.act(test, "setProperty", "nodes/start.lua", "aaaaaa", "thing", "box", { nope = 1 }).ok == false, "setProperty refuses unknown group field")
    check(test.call("onlr.text", "nodes/start.lua") == startText, "rejected setProperty calls do not edit the file")
    local setBox = help.act(test, "setProperty", "nodes/start.lua", "aaaaaa", "thing", "box", { width = 64 })
    check(setBox and setBox.ok == true, "setProperty accepts partial group")
    undo()
    local setSpeed = help.act(test, "setProperty", "nodes/start.lua", "aaaaaa", "thing", "speed", 99)
    check(setSpeed and setSpeed.ok == true, "setProperty updates speed")
    check(test.call("onlr.text", "nodes/start.lua"):find("speed = 99,", 1, true) ~= nil, "setProperty writes speed = 99")
    local resetSpeed = help.act(test, "setProperty", "nodes/start.lua", "aaaaaa", "thing", "speed", nil)
    check(resetSpeed and resetSpeed.ok == true, "setProperty resets speed with nil")
    check(not test.call("onlr.text", "nodes/start.lua"):find("speed = 99,", 1, true), "reset removes speed = 99")
    undo()
    undo()
    check(test.call("onlr.text", "nodes/start.lua") == startText, "Ctrl+Z undoes setProperty")

    -- Add bump and physics packages to test auto-added needs, refusal, conflicts, and check warnings
    check(test.call("onlr.addPackage", "bump"), "addPackage adds bump")
    check(test.call("onlr.addPackage", "physics"), "addPackage adds physics")
    check(waitUntil(function()
      return test.call("onlr.previewReady")
        and test.call("onlr.typeAnswered", "bump.body")
        and test.call("onlr.typeAnswered", "physics.body")
        and test.call("onlr.typeAnswered", "physics.collider")
    end, 20), "preview answers bump and physics types")

    local unknownType = help.act(test, "addComponent", "nodes/start.lua", rootId, "no.such.type")
    check(unknownType and unknownType.ok == false and type(unknownType.error) == "string", "addComponent refuses unknown type")

    local targetNode = help.act(test, "addNode", "nodes/start.lua", "", { name = "Actor" }).id
    local addBump = help.act(test, "addComponent", "nodes/start.lua", targetNode, "bump.body")
    check(addBump and addBump.ok == true, "addComponent adds bump.body")
    local addedSet = {}
    for _, name in ipairs(addBump.added or {}) do
      addedSet[name] = true
    end
    check(addedSet["onlr.shape"] and addedSet["bump.body"], "addComponent reports auto-added onlr.shape and bump.body")

    -- removeComponent refuses onlr.shape while bump.body needs it
    local blockedRemove = help.act(test, "removeComponent", "nodes/start.lua", targetNode, "onlr.shape")
    check(blockedRemove and blockedRemove.ok == false and tostring(blockedRemove.error):find("bump.body", 1, true) ~= nil,
      "removeComponent refuses component needed by another")

    -- add physics.body (does not auto-add physics.collider) to trigger conflict + missing-world warnings only
    local addPhys = help.act(test, "addComponent", "nodes/start.lua", targetNode, "physics.body")
    check(addPhys and addPhys.ok == true, "addComponent adds physics.body")
    local physAddedSet = {}
    for _, name in ipairs(addPhys.added or {}) do
      physAddedSet[name] = true
    end
    check(physAddedSet["physics.body"] and not physAddedSet["physics.collider"], "physics.body does not auto-add physics.collider")

    local warned = runCheck("nodes/start.lua")
    check(warned and warned.ok == false, "missing tree need on startNode fails onlr.check")
    local sawNeedErr, sawConflict, sawCollider = false, false, false
    for _, e in ipairs(warned.errors or {}) do
      if e.node == targetNode and e.kind == "need" and e.where == "tree" and e.component == "bump.body" then
        sawNeedErr = true
      end
    end
    for _, w in ipairs(warned.warnings or {}) do
      if w.node == targetNode and w.kind == "conflict" then
        sawConflict = true
      elseif w.node == targetNode and w.kind == "collider" and w.component == "physics.body" then
        sawCollider = true
      end
    end
    check(sawNeedErr, "onlr.check reports missing tree need on startNode as an error")
    check(sawConflict, "onlr.check reports bump.body / physics.body conflict")
    check(not sawCollider, "onlr.check does not emit hardcoded missing physics.collider warning")

    -- On a non-startNode file, missing tree need stays a warning (ok = true)
    test.call("onlr.newNodeFile", "nodes/other.lua", "")
    check(waitUntil(function()
      return test.call("onlr.text", "nodes/other.lua") ~= nil
    end, 10), "created nodes/other.lua")
    local otherTree = assert(load(test.call("onlr.text", "nodes/other.lua"), "nodes/other.lua", "t", {}))()
    check(help.act(test, "addComponent", "nodes/other.lua", otherTree.id, "bump.body").ok, "add bump.body to non-startNode")
    local otherCheck = runCheck("nodes/other.lua")
    local sawOtherWarn = false
    for _, w in ipairs(otherCheck.warnings or {}) do
      if w.node == otherTree.id and w.kind == "need" and w.where == "tree" and w.component == "bump.body" then
        sawOtherWarn = true
      end
    end
    check(otherCheck and otherCheck.ok == true and sawOtherWarn, "missing tree need on non-startNode is a warning")

    -- a layer that the manifest does not declare stops the game, so setProperty refuses it, and onlr.check reports one that a node file
    -- names, with the closest of the manifest's (DESIGN 3.2)
    test.call("onlr.setManifest", "layers", { "default", "player" })
    check(help.act(test, "addComponent", "nodes/other.lua", otherTree.id, "physics.collider").ok, "add physics.collider to a node")
    local badLayer = help.act(test, "setProperty", "nodes/other.lua", otherTree.id, "physics.collider", "layer", "playr")
    check(badLayer and badLayer.ok == false and badLayer.error:find("declares no layer named playr: did you mean player?", 1, true),
      "setProperty refuses a layer that the manifest does not declare: " .. tostring(badLayer and badLayer.error))
    check(help.act(test, "setProperty", "nodes/other.lua", otherTree.id, "physics.collider", "layer", "player").ok, "setProperty takes one of its layers")
    local function layerErrors()
      local found = {}
      for _, e in ipairs(runCheck("nodes/other.lua").errors or {}) do
        if e.kind == "layer" then
          found[#found + 1] = ("%s %s %s"):format(e.node, e.component, e.message)
        end
      end
      return table.concat(found, "; ")
    end
    test.match(layerErrors(), "", "a declared layer is no error")
    test.call("onlr.setManifest", "layers", { "default", "enemy" })
    test.match(layerErrors(), otherTree.id .. " physics.collider Property layer: manifest.lua declares no layer named player. It declares default and enemy.",
      "onlr.check reports a layer that the manifest does not declare")
    -- one that a property holds by its default is one too
    test.call("onlr.setManifest", "layers", { "player" })
    help.act(test, "setProperty", "nodes/other.lua", otherTree.id, "physics.collider", "layer", nil)
    check(layerErrors():find("declares no layer named default", 1, true), "also a property's default: " .. layerErrors())
    test.call("onlr.setManifest", "layers", nil)

    -- what a node itself lacks is told once, as an error
    write("nodes/lacking.lua", 'return { format = 1, id = "l4ck1n", name = "Lacking", components = { bump = { body = {} } } }\n')
    test.call("onlr.added", "nodes/lacking.lua")
    local lackingCheck = runCheck("nodes/lacking.lua")
    local told = { errors = 0, warnings = 0 }
    for list in pairs(told) do
      for _, issue in ipairs(lackingCheck[list] or {}) do
        told[list] = told[list] + (issue.message:find("onlr.shape", 1, true) and 1 or 0)
      end
    end
    check(told.errors == 1 and told.warnings == 0,
      ("a need that the node lacks is one error: %d errors, %d warnings"):format(told.errors, told.warnings))

    -- Parses a node file's current editor text and returns the node table with id, or nil.
    local function nodeIn(file, id)
      local data = assert(load(test.call("onlr.text", file), file, "t", {}))()
      local function find(n)
        if n.id == id then
          return n
        end
        for _, child in ipairs(n.children or {}) do
          local found = find(child)
          if found then
            return found
          end
        end
      end
      return find(data)
    end

    -- removeComponent succeeds once dependent is gone; undo restores it
    check(help.act(test, "removeComponent", "nodes/start.lua", targetNode, "bump.body").ok, "removeComponent removes bump.body")
    check(help.act(test, "removeComponent", "nodes/start.lua", targetNode, "onlr.shape").ok, "removeComponent removes onlr.shape once unused")
    undo()
    local restored = nodeIn("nodes/start.lua", targetNode)
    check(restored and restored.components and restored.components.onlr and restored.components.onlr.shape ~= nil,
      "Ctrl+Z undoes removeComponent")

    -- removeNode refuses root and succeeds on child; undo restores child
    local badRoot = help.act(test, "removeNode", "nodes/start.lua", rootId)
    check(badRoot and badRoot.ok == false and type(badRoot.error) == "string", "removeNode refuses root node")
    local remNode = help.act(test, "removeNode", "nodes/start.lua", targetNode)
    check(remNode and remNode.ok == true, "removeNode removes child node")
    check(nodeIn("nodes/start.lua", targetNode) == nil, "child node is gone after removeNode")
    undo()
    check(nodeIn("nodes/start.lua", targetNode) ~= nil, "Ctrl+Z undoes removeNode")

    -- onlr.check catches syntax / load errors in a node file and recovers when restored
    write("nodes/broken.lua", "return {\n  format = 1,\n  id = 'br0k3n',\n")
    test.call("onlr.added", "nodes/broken.lua")
    local broken = runCheck("nodes/broken.lua")
    check(broken and broken.ok == false and #(broken.errors or {}) >= 1, "onlr.check reports syntax error in broken node file")
    check(broken.errors[1].file == "nodes/broken.lua" and type(broken.errors[1].message) == "string", "error carries plain file and message")
    write("nodes/broken.lua", 'return { format = 1, id = "br0k3n", name = "Fixed" }\n')
    check(waitUntil(function()
      return test.call("onlr.text", "nodes/broken.lua"):find("Fixed", 1, true) ~= nil
    end, 5), "editor reads fixed nodes/broken.lua from disk")
    local fixed = runCheck("nodes/broken.lua")
    check(fixed and fixed.ok == true and #(fixed.errors or {}) == 0,
      "onlr.check passes once node file is fixed: " .. tostring(fixed and fixed.errors and fixed.errors[1] and fixed.errors[1].message))

    -- onlr.check catches invalid node field types and unknown field names without stopping the preview
    write("nodes/badfield.lua", 'return { format = 1, id = "b4dfld", name = "Bad", posX = "left" }\n')
    test.call("onlr.added", "nodes/badfield.lua")
    local badCheck = runCheck("nodes/badfield.lua")
    check(badCheck and badCheck.ok == false and #(badCheck.errors or {}) >= 1
      and badCheck.errors[1].message:find("posX", 1, true) ~= nil, "onlr.check reports invalid node field type")
    write("nodes/badfield.lua", 'return { format = 1, id = "b4dfld", name = "Bad", posx = 10 }\n')
    check(waitUntil(function()
      return test.call("onlr.text", "nodes/badfield.lua"):find("posx", 1, true) ~= nil
    end, 5), "editor reads misspelt field file from disk")
    local badNameCheck = runCheck("nodes/badfield.lua")
    check(badNameCheck and badNameCheck.ok == false and #(badNameCheck.errors or {}) >= 1
      and badNameCheck.errors[1].message:find("did you mean posX?", 1, true) ~= nil, "onlr.check reports unknown node field name")
  end,
}
