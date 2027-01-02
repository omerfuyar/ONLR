-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
local help = dofile("editorhelp.lua")
local read, check, panelOf = help.read, help.check, help.panelOf

-- What Add component does (DESIGN 11.2, 13.4): its menu and its search, the types that a type needs, New Lua script, a package's type
-- that the project lacks, the notices of a needed body or world, a dropped script, and a script's folder that goes and comes back.
local function componentsTest(test)
  local start = read("nodes/start.lua")
  local function save()
    help.save(test)
  end
  local function waitUntil(condition, seconds)
    return help.waitUntil(test, condition, seconds)
  end
  -- Lets the editor read a change on disk that nothing shows, such as a file put back as the editor holds it (DESIGN 13.6)
  local function settle()
    test.wait(0.5)
  end
  local function inspected(id, across, down)
    return help.inspected(test, id, across, down)
  end
  local function fold(id)
    help.fold(test, id)
  end
  -- the place of a row of the node hierarchy, whose rows are Start, A, B and Part
  local tree = test.rect(panelOf(test, "onlr.hierarchy"))
  local function row(i)
    return tree.x + 60, tree.y + 71 + 21 * (i - 1)
  end
  -- the inspector gets the whole column when the asset viewer under it closes; A is chosen, its paint and its shape folded
  local viewer = test.rect(panelOf(test, "viewer.file"))
  test.click(viewer.x + viewer.width / 2, viewer.y + viewer.height / 2)
  test.call("ecs.layout.close")
  test.wait(0.2)
  test.click(row(2))
  check(waitUntil(function()
    return (test.panel(panelOf(test, "onlr.inspector")).test.rects or {})["aaaaaa:thing:heading"] ~= nil
  end), "the inspector shows A")
  fold("aaaaaa:onlr.paint")
  fold("aaaaaa:onlr.shape")

  -- Add component, at the inspector's end, opens a core menu of the types, by where each comes from: My components, the project's
  -- marker, and Engine, onlr's, with a submenu for camera. Typing searches every submenu, Return adds the first match, and Escape
  -- clears the search, then closes the menu (DESIGN 13.4).
  do
    -- Thing.box is a 2-field plain numeric group: it renders inline on one row without a fold header (DESIGN 13.4)
    local r = test.panel(panelOf(test, "onlr.inspector")).test.rects or {}
    check(r["aaaaaa:thing:box.width"] and r["aaaaaa:thing:box.height"]
      and math.abs(r["aaaaaa:thing:box.width"].y - r["aaaaaa:thing:box.height"].y) <= 2,
      "Thing.box width and height render on one compact inline row")
  end
  fold("aaaaaa:thing")
  local function labels(entries)
    local out = {}
    for _, entry in ipairs(entries or {}) do
      out[#out + 1] = entry.label .. (entry.place and (" @ " .. entry.place) or "")
    end
    return table.concat(out, ", ")
  end
  test.click(inspected("aaaaaa:addComponent"))
  local top = labels(test.menu())
  check(top:find("My components", 1, true) and top:find("Engine", 1, true), "Add component opens a menu by where types come from: " .. top)
  test.choose("Engine")
  local engine = labels(test.menu())
  check(engine:find("camera", 1, true) and engine:find("sprite", 1, true), "Engine holds camera's submenu and sprite: " .. engine)
  -- each entry says at its end, dimmed where keys show, where its type comes from: engine, or script for the project's marker
  local function keysOf(label)
    for _, entry in ipairs(test.menu() or {}) do
      if entry.label == label then
        return entry.keys
      end
    end
  end
  test.match(keysOf("sprite"), "engine", "Engine's sprite says engine at its end")
  test.key("Escape")
  test.choose("My components")
  test.match(keysOf("marker"), "script", "the project's marker says script at its end")
  test.key("Escape")
  test.key("Escape")
  test.click(inspected("aaaaaa:addComponent"))
  test.text("view")
  local found = labels(test.menu())
  check(found:find("view @ Engine › camera", 1, true) and not found:find("marker", 1, true), "the search finds camera's view, with its place: " .. found)
  test.key("Escape")
  check(test.menu() ~= nil, "Escape clears the search first")
  test.key("Escape")
  check(test.menu() == nil, "then closes the menu")
  test.click(inspected("aaaaaa:addComponent"))
  test.text("mark")
  test.key("Return")
  test.wait(0.2)
  save()
  check(read("nodes/start.lua"):find("marker = {"), "Add component adds marker:\n" .. read("nodes/start.lua"))
  check(test.menu() == nil, "and closes its menu")
  test.key("Ctrl+Z")
  save()
  check(read("nodes/start.lua") == start, "the added component is undone")
  -- a component brings the types that it needs: follow needs view, so Add component adds both, as one change; each card says what
  -- it needs and what needs it, and view's Remove component is dimmed, as follow needs it (DESIGN 6.6, 13.4)
  test.click(inspected("aaaaaa:addComponent"))
  test.text("follow")
  test.key("Return")
  test.wait(0.3)
  save()
  local added = read("nodes/start.lua")
  -- a saved node file nests a type's dotted name, onlr = { camera = { follow = {}, view = {} } }
  check(added:find("camera = {%s*follow = {},%s*view = {}") ~= nil,
    "Add component adds follow and the view that it needs:\n" .. added)
  -- and says so in the console, as the editor says everything it adds on its own (DESIGN 13.6)
  check(help.said(test, "Added onlr.camera.view with onlr.camera.follow, which needs it.")[1], "the console says that view came with follow")
  local rects = test.panel(panelOf(test, "onlr.inspector")).test.rects
  check(rects["aaaaaa:onlr.camera.follow:needs"] and rects["aaaaaa:onlr.camera.view:neededBy"],
    "follow's card says what it needs, and view's what needs it")
  -- Needs, Needed by, and Enabled all sit on the component's heading row (DESIGN 13.4)
  local followHead = rects["aaaaaa:onlr.camera.follow:heading"]
  local viewHead = rects["aaaaaa:onlr.camera.view:heading"]
  check(math.abs(rects["aaaaaa:onlr.camera.follow:needs"].y - followHead.y) <= 8
    and math.abs(rects["aaaaaa:onlr.camera.view:neededBy"].y - viewHead.y) <= 8
    and math.abs(rects["aaaaaa:onlr.camera.view:enabled"].y - viewHead.y) <= 8,
    "header Needs, Needed by, and Enabled sit in the component header row")
  test.move(inspected("aaaaaa:onlr.camera.follow:needs"))
  check(waitUntil(function()
    local tip = test.tooltip()
    return tip and tip.text:find("onlr.camera.view", 1, true) ~= nil
  end, 4), "follow's Needs header icon tooltip names view")
  -- view is above follow, though its name comes later, as the game runs a component after those that it needs; so follow's Move up is
  -- dimmed, and says why (DESIGN 5, 13.4)
  check(viewHead.y < followHead.y, "view is above follow, which needs it")
  local fx, fy = inspected("aaaaaa:onlr.camera.follow:heading", 0.2)
  test.click(fx, fy, 3)
  local up = (test.menu() or {})[1]
  check(up and up.label == "Move up" and up.enabled == false, "follow cannot move above the view that it needs")
  test.key("Escape")
  test.move(inspected("aaaaaa:onlr.camera.view:neededBy"))
  check(waitUntil(function()
    local tip = test.tooltip()
    return tip and tip.text:find("onlr.camera.follow", 1, true) ~= nil
  end, 4), "view's Needed by header icon tooltip names follow")
  local vx, vy = inspected("aaaaaa:onlr.camera.view:heading", 0.2)
  test.click(vx, vy, 3)
  local removing
  for _, entry in ipairs(test.menu() or {}) do
    if entry.label == "Remove component" then
      removing = entry
    end
  end
  check(removing and removing.enabled == false, "view's Remove component is dimmed while follow needs it")
  test.key("Escape")
  -- and view stays on: its Enabled is dimmed, and its tooltip names follow (DESIGN 6.6, 13.4)
  test.click(inspected("aaaaaa:onlr.camera.view:enabled"))
  save()
  check(read("nodes/start.lua") == added, "a press on view's Enabled leaves it on while follow needs it")
  test.move(inspected("aaaaaa:onlr.camera.view:enabled"))
  check(waitUntil(function()
    local tip = test.tooltip()
    return tip and tip.text == "onlr.camera.follow needs it"
  end, 4), "view's Enabled tooltip names follow: " .. tostring(test.tooltip() and test.tooltip().text))
  test.key("Ctrl+Z")
  save()
  check(read("nodes/start.lua") == start, "the added component is undone")
  do
    -- a node that lacks a needed type, as when the type's needs grew after its component was added, warns on the card, and Add
    -- adds what it lacks; nothing is added by itself (DESIGN 6.6, 13.4)
    local lacking = added:gsub(",?%s*view = {}", "", 1)
    local written = assert(io.open("nodes/start.lua", "wb"))
    written:write(lacking)
    written:close()
    local addNeeds
    waitUntil(function()
      local shown = test.panel(panelOf(test, "onlr.inspector")).test.rects or {}
      addNeeds = shown["aaaaaa:onlr.camera.follow:addNeeds:onlr.camera.view"]
      return addNeeds
    end, 4)
    check(addNeeds ~= nil, "follow's card warns that the node lacks view:\n" .. lacking)
    check(read("nodes/start.lua") == lacking, "the warning adds nothing by itself")
    if addNeeds then
      test.click(inspected("aaaaaa:onlr.camera.follow:addNeeds:onlr.camera.view"))
      test.wait(0.2)
      save()
      check(read("nodes/start.lua"):find("view = {}", 1, true), "Add adds the view that follow needs:\n" .. read("nodes/start.lua"))
    end
    written = assert(io.open("nodes/start.lua", "wb"))
    written:write(start)
    written:close()
    settle()
  end
  -- an ira-script's Open button opens its blocks in the Script workspace's graph panel, not its code (DESIGN 13.4)
  test.call("onlr.newGraph", "ira-scripts/sum.lua")
  -- the new ira-script is a type once the preview has read it
  for _ = 1, 40 do
    if table.concat(test.call("onlr.typeNames") or {}, ","):find("%f[%w]sum%f[^%w]") then
      break
    end
    test.wait(0.1)
  end
  test.click(inspected("aaaaaa:addComponent"))
  test.text("sum")
  test.key("Return")
  test.wait(0.3)
  test.click(inspected("aaaaaa:sum:open"))
  test.wait(0.5)
  test.match(test.panel(panelOf(test, "onlr.graph", 2)).test.file, "ira-scripts/sum.lua", "an ira-script's Open opens its graph")
  test.call("ecs.workspace.switch1")
  test.wait(0.3)
  test.key("Ctrl+Z")
  save()
  check(read("nodes/start.lua") == start, "the added ira-script is undone")
  os.remove("ira-scripts/sum.lua")
  os.remove("ira-scripts")
  test.wait(0.3)
  fold("aaaaaa:thing")
  fold("aaaaaa:onlr.shape")
  fold("aaaaaa:onlr.paint")

  do
    -- New Lua script, at the top of Add component, makes a script named by what is typed into the search, in components/, adds it
    -- and opens it with the code editor; the console says nothing is wrong (DESIGN 13.4)
    test.setSetting("console.editor", "touch {file}.opened")
    test.click(inspected("aaaaaa:addComponent"))
    test.text("Enemy AI")
    local making
    for _, entry in ipairs(test.menu() or {}) do
      making = entry.label == "New Lua script" and entry or making
    end
    test.match(making, { place = "\u{201C}Enemy AI\u{201D}" }, "the search offers New Lua script, with the search after it")
    test.choose("New Lua script")
    check(waitUntil(function()
      return help.exists("components/enemy_ai.lua.opened")
    end, 4), "New Lua script makes components/enemy_ai.lua and opens it")
    save()
    check(read("nodes/start.lua"):find("enemy_ai = {}", 1, true), "and adds it:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the added script is undone")
    check(not help.exists("components/enemy_ai.lua"), "and its file goes, as the same change made it (DESIGN 13.6)")
    test.key("Ctrl+Y")
    check(help.exists("components/enemy_ai.lua"), "a redo makes it again")
    -- a second with the same name takes a number, so it never writes over a script
    test.click(inspected("aaaaaa:addComponent"))
    test.text("enemy ai")
    test.choose("New Lua script")
    check(waitUntil(function()
      return help.exists("components/enemy_ai_2.lua")
    end, 4), "a second Enemy AI is components/enemy_ai_2.lua")
    -- a script that something was written in since stays at an undo, as it is its author's, and a redo writes nothing over it
    local written = "-- mine\n" .. read("components/enemy_ai_2.lua")
    help.write("components/enemy_ai_2.lua", written)
    test.key("Ctrl+Z")
    save()
    check(not read("nodes/start.lua"):find("enemy_ai_2", 1, true), "an undo takes the second off the node:\n" .. read("nodes/start.lua"))
    check(read("components/enemy_ai_2.lua") == written, "and leaves its script, which has a new line")
    check(waitUntil(function()
      return help.said(test, "components/enemy_ai_2.lua stays")[1]
    end, 2), "which the console says")
    test.key("Ctrl+Y")
    check(read("components/enemy_ai_2.lua") == written, "a redo keeps the new line")
    test.key("Ctrl+Z")
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start and not help.exists("components/enemy_ai.lua"), "another undo takes the first back, with its file")
    os.remove("components/enemy_ai.lua.opened")
    os.remove("components/enemy_ai_2.lua")
    os.remove("components/enemy_ai_2.lua.opened")
    test.setSetting("console.editor", nil)
    settle()

    -- Open opens a file with the program that the user chose for its ending, as its tooltip says, in place of the asset viewer
    -- (DESIGN 13.7)
    test.setSetting("process.programs", { png = "touch {file}.opened" })
    help.act(test, "setProperty", "nodes/start.lua", { "aaaaaa" }, "thing", "picture", "images/coin.png")
    settle()
    test.move(inspected("aaaaaa:thing:picture:open", 0.5))
    check(waitUntil(function()
      local tip = test.tooltip()
      return tip ~= nil and tip.text == "Open in touch"
    end, 4), "Open names the user's program: " .. tostring(test.tooltip() and test.tooltip().text))
    test.click(inspected("aaaaaa:thing:picture:open", 0.5))
    check(waitUntil(function()
      return help.exists("images/coin.png.opened")
    end, 4), "and opens the image with it")
    os.remove("images/coin.png.opened")
    -- a script is no exception: a program for .lua opens it too, not the code editor
    test.setSetting("process.programs", { lua = "touch {file}.opened" })
    settle()
    test.move(inspected("aaaaaa:thing:open"))
    check(waitUntil(function()
      local tip = test.tooltip()
      return tip ~= nil and tip.text == "Open in touch"
    end, 4), "Open names the program for scripts: " .. tostring(test.tooltip() and test.tooltip().text))
    test.click(inspected("aaaaaa:thing:open"))
    check(waitUntil(function()
      return help.exists("components/thing.lua.opened")
    end, 4), "and opens the script with it")
    os.remove("components/thing.lua.opened")
    test.setSetting("process.programs", nil)
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the picture is undone")

    -- a component of a package, beside which one of another package's goes that the project lacks, is dimmed in Add component and says why, without an
    -- error in the console; one that takes either of two needs only the one that is there (DESIGN 6.6, 13.4)
    help.makeFolder(test, "packages/needy/components")
    help.write("packages/needy/manifest.lua", 'return { name = "needy", version = "0.1.0" }\n')
    help.write("packages/needy/components/lost.lua", 'local Lost = {}\nLost.needs = { "bump.body" }\nreturn Lost\n')
    help.write("packages/needy/components/either.lua", 'local Either = {}\nEither.needs = { { "bump.body", "onlr.sprite" } }\nreturn Either\n')
    -- the entries of needy's submenu of Add component, by their labels, each with its place
    local function needy()
      local entries = {}
      test.click(inspected("aaaaaa:addComponent"))
      test.choose("Packages")
      for _, entry in ipairs(test.menu() or {}) do
        entries[entry.label] = entry
      end
      if entries.needy then
        test.choose("needy")
        entries = {}
        for _, entry in ipairs(test.menu() or {}) do
          entries[entry.label] = entry
        end
      end
      test.key("Escape")
      test.key("Escape")
      test.key("Escape")
      return entries
    end
    check(waitUntil(function()
      local lost, either = test.call("onlr.typeInfo", "needy.lost"), test.call("onlr.typeInfo", "needy.either")
      return lost ~= nil and lost.lacks ~= nil and either ~= nil
    end, 10), "the preview answers the new package's types")
    check(needy().lost.enabled == false, "the component whose needed package the project lacks is dimmed")
    check(needy().either.enabled ~= false, "the one that may have onlr.sprite instead is not")
    test.match(help.said(test, "bump.body"), {}, "the console says nothing of it")
    local refused = help.act(test, "addComponent", "nodes/start.lua", "aaaaaa", "needy.lost")
    check(not refused.ok and refused.error:find("of the package bump, which the project lacks", 1, true) ~= nil, "an agent is told why: " .. tostring(refused.error))

    -- a type of a package that the project lacks is under Packages, marked so; choosing it copies the package in and says so,
    -- then adds the component and what it needs, once the preview has read the package (DESIGN 11.2, 13.4)
    local manifest = read("manifest.lua")
    test.click(inspected("aaaaaa:addComponent"))
    test.choose("Packages")
    test.choose("flux")
    local tween
    for _, entry in ipairs(test.menu() or {}) do
      tween = entry.label == "tweens" and entry or tween
    end
    test.match(tween, { keys = "flux \u{B7} not in project" }, "flux's tweens is offered, marked as not in the project")
    test.key("Escape")
    test.key("Escape")
    test.key("Escape")
    test.click(inspected("aaaaaa:addComponent"))
    test.text("bump body")
    test.key("Return")
    check(waitUntil(function()
      save()
      return read("nodes/start.lua"):find("bump = {%s*body = {}") ~= nil and help.exists("packages/bump/components/body.lua")
    end, 10), "bump.body copies bump in and is added:\n" .. read("nodes/start.lua"))
    check(help.said(test, "Added ONLR's bump package to the project, in packages/bump, for bump.body.")[1], "the console says that bump came with bump.body")
    check(waitUntil(function()
      return test.call("onlr.typeInfo", "needy.lost").lacks == nil
    end, 10), "with bump there, needy's component can be added")
    help.remove(test, "packages/needy")

    -- bump.body needs a bump.world on some node, which the game does not add: its card says so, and Add puts one on the file's
    -- first node (DESIGN 6.6, 13.4)
    local inTree
    waitUntil(function()
      inTree = (test.panel(panelOf(test, "onlr.inspector")).test.rects or {})["aaaaaa:bump.body:addTree:bump.world"]
      return inTree
    end, 10)
    check(inTree ~= nil, "bump.body's card says no node has a bump.world")
    if inTree then
      test.click(inspected("aaaaaa:bump.body:addTree:bump.world"))
      test.wait(0.2)
      save()
      check(read("nodes/start.lua"):find("world = {}", 1, true), "its Add on root adds bump.world:\n" .. read("nodes/start.lua"))
      check(waitUntil(function()
        return (test.panel(panelOf(test, "onlr.inspector")).test.rects or {})["aaaaaa:bump.body:addTree:bump.world"] == nil
      end, 4), "and the notice goes")
    end
    local written = assert(io.open("nodes/start.lua", "wb"))
    written:write(start)
    written:close()
    help.remove(test, "packages/bump")
    written = assert(io.open("manifest.lua", "wb"))
    written:write(manifest)
    written:close()
    settle()

    -- shadows.light needs a shadows.world on its node or a node above it, as the game finds it there: its card says so while no node
    -- above has one, a world on a node beside it does not count, and one on the root does (DESIGN 6.6, 11.14, 13.4)
    test.click(inspected("aaaaaa:addComponent"))
    test.text("shadows light")
    test.key("Return")
    check(waitUntil(function()
      save()
      return read("nodes/start.lua"):find("light = {", 1, true) ~= nil and help.exists("packages/shadows/components/light.lua")
    end, 10), "shadows.light copies shadows in and is added:\n" .. read("nodes/start.lua"))
    local function above()
      return (test.panel(panelOf(test, "onlr.inspector")).test.rects or {})["aaaaaa:shadows.light:addRoot:shadows.world"]
    end
    check(waitUntil(above, 10), "shadows.light's card says no node above has a shadows.world")
    local function rewrite(text)
      local file = assert(io.open("nodes/start.lua", "wb"))
      file:write(text)
      file:close()
      settle()
    end
    local lit = read("nodes/start.lua")
    local beside, count = lit:gsub("\n        thing = {},\n", "\n        thing = {},\n        shadows = { world = {} },\n")
    check(count == 1, "B holds a thing alone:\n" .. lit)
    rewrite(beside)
    test.wait(0.5)
    check(above() ~= nil, "a shadows.world on B, beside A, does not count")
    local onRoot
    onRoot, count = lit:gsub("\n    marker = {},\n", "\n    marker = {},\n    shadows = { world = {} },\n")
    check(count == 1, "the root holds a marker:\n" .. lit)
    rewrite(onRoot)
    check(waitUntil(function()
      return above() == nil
    end, 4), "a shadows.world on the root, above A, does")
    rewrite(start)
    help.remove(test, "packages/shadows")
    written = assert(io.open("manifest.lua", "wb"))
    written:write(manifest)
    written:close()
    settle()

    -- a collider needs a physics.body on its node or above it, and its Add puts the body on the collider's own node; a joint needs
    -- one too, but a mouse joint, which holds the other body alone (DESIGN 6.6, 11.4, 13.4)
    local function bodyNotice(id, type)
      local r = test.panel(panelOf(test, "onlr.inspector")).test.rects or {}
      return r[id .. ":" .. type .. ":addHere:physics.body"]
    end
    local function bodyRootNotice(id, type)
      local r = test.panel(panelOf(test, "onlr.inspector")).test.rects or {}
      return r[id .. ":" .. type .. ":addRoot:physics.body"]
    end
    test.click(inspected("aaaaaa:addComponent"))
    test.text("physics collider")
    test.key("Return")
    check(waitUntil(function()
      save()
      return read("nodes/start.lua"):find("collider = {", 1, true) ~= nil and help.exists("packages/physics/components/collider.lua")
    end, 10), "physics.collider copies physics in and is added:\n" .. read("nodes/start.lua"))
    check(waitUntil(function()
      return bodyNotice("aaaaaa", "physics.collider") and bodyRootNotice("aaaaaa", "physics.collider")
    end, 10), "physics.collider's card offers Add here and Add on root for physics.body")
    test.click(inspected("aaaaaa:physics.collider:addHere:physics.body"))
    test.wait(0.2)
    save()
    local bodied = read("nodes/start.lua")
    check(bodied:match('id = "aaaaaa".-physics = {%s*body = {') and not bodied:match('id = "st4rt0",%s*name = "Start",%s*components = {[^}]*physics'),
      "its Add puts physics.body on A itself:\n" .. bodied)
    check(waitUntil(function()
      return bodyNotice("aaaaaa", "physics.collider") == nil
    end, 4), "and the notice goes")
    check(waitUntil(function()
      local r = test.panel(panelOf(test, "onlr.inspector")).test.rects or {}
      return r["aaaaaa:physics.body:neededBy"] ~= nil
    end, 4), "physics.body shows Needed by when only this node supplies physics.collider's body")
    test.move(inspected("aaaaaa:physics.body:enabled"))
    check(waitUntil(function()
      local tip = test.tooltip()
      return tip and tip.text == "physics.collider needs it"
    end, 4), "physics.body's Enabled tooltip names physics.collider")
    -- on the root node itself, a where = "above" need shows a single Add button (DESIGN 13.4)
    local rootCollider, rCount = start:gsub("\n    marker = {},\n", "\n    marker = {},\n    physics = { collider = {} },\n")
    check(rCount == 1, "the root holds a marker for root collider test")
    rewrite(rootCollider)
    test.call("onlr.choose", "nodes/start.lua", { "st4rt0" })
    check(waitUntil(function()
      local r = test.panel(panelOf(test, "onlr.inspector")).test.rects or {}
      return r["st4rt0:physics.collider:addHere:physics.body"] ~= nil
        and r["st4rt0:physics.collider:addRoot:physics.body"] == nil
    end, 6), "on the root node, physics.collider shows only Add (not Add on root)")
    test.call("onlr.choose", "nodes/start.lua", { "aaaaaa" })
    local joined, count = start:gsub("\n        thing = {},\n", "\n        thing = {},\n        physics = { joint = { other = \"aaaaaa\" } },\n")
    check(count == 1, "B holds a thing alone:\n" .. start)
    rewrite(joined)
    test.call("onlr.choose", "nodes/start.lua", { "bbbbbb" })
    check(waitUntil(function()
      return bodyNotice("bbbbbb", "physics.joint")
    end, 10), "a hinge joint without a body above it warns")
    rewrite((joined:gsub('joint = { other = "aaaaaa" }', 'joint = { kind = "mouse", other = "aaaaaa" }')))
    check(waitUntil(function()
      return bodyNotice("bbbbbb", "physics.joint") == nil
    end, 4), "a mouse joint needs no body")
    test.call("onlr.choose", "nodes/start.lua", { "aaaaaa" })
    rewrite(start)
    help.remove(test, "packages/physics")
    written = assert(io.open("manifest.lua", "wb"))
    written:write(manifest)
    written:close()
    settle()

    -- a script dropped on the inspector becomes a component of its nodes, as Add component makes it (DESIGN 13.4)
    local ix, iy = inspected("aaaaaa:addComponent")
    test.dropFiles(ix, iy - 40, { help.here(test) .. "components/marker.lua" })
    test.wait(0.3)
    save()
    check(read("nodes/start.lua") ~= start and read("nodes/start.lua"):find("marker = {", 1, true),
      "a script dropped on the inspector is added:\n" .. read("nodes/start.lua"))
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the dropped script is undone")
    -- and one dropped on a node of the hierarchy becomes a component of that node, not a child of it
    local ax, ay = row(2)
    test.dropFiles(ax, ay, { help.here(test) .. "components/marker.lua" })
    test.wait(0.3)
    save()
    local onA = read("nodes/start.lua")
    check(onA ~= start and onA:find("marker = {", 1, true) and select(2, onA:gsub('id = "', "")) == select(2, start:gsub('id = "', "")),
      "a script dropped on A in the hierarchy is added to A:\n" .. onA)
    test.key("Ctrl+Z")
    save()
    check(read("nodes/start.lua") == start, "the script dropped on the hierarchy is undone")
    waitUntil(function()
      return (test.panel(panelOf(test, "onlr.inspector")).test.rects or {})["aaaaaa:addComponent"] ~= nil
    end, 10)
  end

  -- a folder that goes and comes back, as git does when it changes branches, is watched again: a script written into it
  -- afterwards is a type that Add component offers (DESIGN 13.6)
  local function addLabels()
    test.click(inspected("aaaaaa:addComponent"))
    test.choose("My components")
    local shown = labels(test.menu())
    test.key("Escape")
    test.key("Escape")
    return shown
  end
  local function offered()
    return addLabels():find("extra", 1, true) ~= nil
  end
  local function notOffered()
    return not offered()
  end
  -- while the preview starts again for the new script, each card keeps its type's last answer, so the inspector's rows stay
  -- where they are (DESIGN 12.5)
  local inspector = panelOf(test, "onlr.inspector")
  local still = test.panel(inspector).test.rects["aaaaaa:addComponent"].y
  help.makeFolder(test, "components/extra")
  help.write("components/extra/one.lua", "return {}\n")
  for _ = 1, 30 do
    test.wait(0.03)
    local now = test.panel(inspector).test.rects["aaaaaa:addComponent"].y
    check(now == still, ("the inspector's rows stay while the preview starts again: Add component at %s, then %s"):format(still, now))
  end
  check(waitUntil(offered), "a new folder's script is offered: " .. addLabels())
  help.remove(test, "components/extra")
  check(waitUntil(notOffered), "a removed folder's script is not: " .. addLabels())
  help.makeFolder(test, "components/extra")
  settle()
  help.write("components/extra/two.lua", "return {}\n")
  check(waitUntil(offered), "a script in a folder that came back is offered: " .. addLabels())
  help.remove(test, "components/extra")
  check(waitUntil(notOffered), "and not once it is removed again: " .. addLabels())
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    componentsTest(test)
    help.noFault(test)
  end,
}
