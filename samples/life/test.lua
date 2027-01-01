-- Checks the life of a component (DESIGN 6.4): the order of the calls, turning off, pausing, removing and destroying.
local check = require("check")
local onlr = require("onlr")
local log = require("shared.log")

check.equal(love.errorhandler, onlr.errors.handler, "the engine sets its error handler")

check.run(function()
  local tree = onlr.tree
  local root = tree.root
  local function find(name)
    return assert(tree.find(name))
  end
  local a, b, c = find("A"), find("B"), find("C")

  -- The top node loads first, then the root. All load before any enable, and start comes when both have loaded.
  check.equal(log.take(), {
    "Keeper.load", "Keeper.enable",
    "Root.load", "A.load", "A.needy load, log true", "A1.load", "B.load", "C.load",
    "Root.enable", "A.enable", "A1.enable",
    "Keeper.start", "Root.start", "A.start", "A1.start",
  }, "loading")
  -- Without a parent, a node has nowhere to go while the top node loads, and the error says why (DESIGN 9).
  local early = assert(log.early)
  for _, name in ipairs({ "spawn", "newNode" }) do
    check.fails(function()
      error(early[name], 0)
    end, "onlr.tree." .. name .. ": the root is not loaded yet", name .. " while the top node loads")
  end
  check.equal(tree.top.name, "Top", "the top node")
  check.equal(root:getParent(), tree.top, "the root is under the top node")
  check.equal(b:isActive(), false, "B is off")
  check.equal(c.components.log:isEnabled(), false, "C's log is off")

  -- A frame: each function for the whole tree before the next, in the tree's order.
  check.frames(1)
  local lines = log.take()
  local wanted = {}
  for _, name in ipairs({ "update", "lateUpdate", "draw" }) do
    for _, node in ipairs({ "Keeper", "Root", "A", "A1" }) do
      wanted[#wanted + 1] = node .. "." .. name
    end
  end
  local got = {}
  for _, line in ipairs(lines) do
    if not line:find("fixedUpdate") then
      got[#got + 1] = line
    end
  end
  check.equal(got, wanted, "one frame")

  -- Nodes that join run in the tree's order: one added last joins the lists' ends, one added in the middle builds them again,
  -- a lower z draws first, and a node turned off and on again runs where it was (DESIGN 8.2).
  local function calls(name)
    local out = {}
    for _, line in ipairs(log.take()) do
      local node = line:match("^(%w+)%." .. name .. "$")
      if node then
        out[#out + 1] = node
      end
    end
    return table.concat(out, " ")
  end
  local x = tree.newNode("X")
  x:addComponent("log")
  check.frames(1)
  local y = tree.newNode("Y", a)
  y:addComponent("log")
  check.frames(1)
  log.take()
  check.frames(1)
  check.equal(calls("update"), "Keeper Root A A1 Y X", "nodes that joined update in the tree's order")
  check.frames(1)
  check.equal(calls("draw"), "Keeper Root A A1 Y X", "and draw in it")
  x:setZ(-1)
  check.frames(1)
  check.equal(calls("draw"), "X Keeper Root A A1 Y", "a lower z draws first")
  a:setActive(false)
  a:setActive(true)
  check.frames(1)
  log.take()
  check.frames(1)
  check.equal(calls("update"), "Keeper Root A A1 Y X", "a node turned off and on runs where it was")
  x:destroy()
  y:destroy()
  check.frames(1)
  log.take()

  -- Turning a node off takes effect at once, children first; on again, parents first, with updates from the next frame.
  a:setActive(false)
  check.equal(log.take(), { "A1.disable", "A.disable" }, "setActive(false)")
  check.equal(find("A1"):isActive(), false, "a node under a node that is off")
  a:setActive(true)
  check.equal(log.take(), { "A.enable", "A1.enable" }, "setActive(true)")
  check.frames(1)
  lines = log.take()
  check.ok(not table.concat(lines, " "):find("A.update", 1, true), "no update in the frame it was turned on")
  check.ok(not table.concat(lines, " "):find("A.start", 1, true), "start is called once")
  check.frames(1)
  check.ok(table.concat(log.take(), " "):find("A.update", 1, true), "updates from the next frame on")

  -- A component is turned on and off the same way. C's log starts when it is first turned on.
  c.components.log:setEnabled(true)
  check.equal(log.take(), { "C.enable" }, "setEnabled(true)")
  check.frames(1)
  check.ok(table.concat(log.take(), " "):find("C.start", 1, true), "start at the end of the frame")
  c.components.log:setEnabled(false)
  check.equal(log.take(), { "C.disable" }, "setEnabled(false)")

  -- A paused node still draws, and gets no update or event. Pausing calls neither enable nor disable: each running component
  -- gets nodePaused at once, in the reverse of the tree's order, and nodeResumed in the tree's order (DESIGN 6.4).
  root:setPaused(true)
  check.equal(a:isPaused(), true, "a node under a paused node")
  local told = log.take()
  check.equal(told[1], "A1.nodePaused", "nodePaused, children first")
  check.equal(told[#told], "Root.nodePaused", "nodePaused, the paused node last")
  check.ok(not table.concat(told, " "):find("[BC]%.") and not table.concat(told, " "):find("Resumed"), "only running components are told: " .. table.concat(told, " "))
  root:setPaused(true)
  check.equal(log.take(), {}, "pausing twice tells nothing")
  -- one turned on under a paused node is told at once; one turned off while paused gets disable alone
  c.components.log:setEnabled(true)
  check.equal(log.take(), { "C.enable", "C.nodePaused" }, "turned on under a paused node")
  c.components.log:setEnabled(false)
  check.equal(log.take(), { "C.disable" }, "turned off while paused")
  love.event.push("keypressed", "x", "x", false)
  check.frames(2)
  lines = log.take()
  local text = table.concat(lines, " ")
  check.ok(text:find("Keeper.update", 1, true) and text:find("Keeper.keypressed", 1, true), "the top node's own nodes run on")
  check.ok(not text:find("Root.update", 1, true) and not text:find("A.keypressed", 1, true), "a paused node gets no update or event")
  check.ok(text:find("Root.draw", 1, true) and text:find("A1.draw", 1, true), "a paused node draws")
  check.ok(not text:find("able", 1, true), "pausing calls neither enable nor disable")
  root:setPaused(false)
  told = log.take()
  check.equal(told[1], "Root.nodeResumed", "nodeResumed, parents first")
  check.equal(told[#told], "A1.nodeResumed", "nodeResumed, children last")
  check.ok(not table.concat(told, " "):find("C.", 1, true), "one that was turned off while paused is not resumed")
  check.frames(2)
  check.ok(table.concat(log.take(), " "):find("Root.update", 1, true), "resumed")

  -- node:send calls a function of the components' own.
  a:send("ping", 7)
  check.equal(log.take(), { "A.ping 7" }, "node:send")

  -- components: a missing component is nil, a folder's table is always there, and a misspelt name is an error.
  check.equal(a.components.group.member, nil, "a type that the node lacks")
  check.equal(a.components.onlr.sprite, nil, "the engine's types")
  check.fails(function() return a.components.lgo end, "no component type lgo: did you mean log?", "a misspelt type")
  check.fails(function() return a.components.group.membre end, "no component type group.membre: did you mean group.member?", "a misspelt type in a folder")
  check.fails(function() return a.components["group.member"] end,
    "the component group.member is written by the parts of its name: components.group.member, or in a node file group = { member = { } }", "a type as one key")
  check.fails(function() return a.components.member end, "no component type member: did you mean group.member?", "a type without its folder")
  check.fails(function() a:addComponent("Log") end, "did you mean log?", "a type with a capital")
  check.fails(function() a:addComponent("gruop.member") end, "did you mean group.member?", "a misspelt folder")
  check.fails(function() a:addComponent("nopack.member") end, "the project has no package nopack, and no folder components/nopack", "a type's name in a package that the project lacks")
  check.fails(function() a:addComponent("nopack.thing") end, "the project has no package nopack, and no folder components/nopack", "a type of a package that the project lacks")
  check.fails(function() a.components.group.member = {} end, "cannot be changed", "an empty table of components cannot be changed")
  check.fails(function() a:addComponent("log") end, "already has", "a second component of a type")

  -- Types that the engine refuses.
  check.fails(function() a:addComponent("circle_a") end, "need each other in a circle", "types that need each other")
  check.fails(function() a:addComponent("both") end, "both both.lua and the folder both/", "a file and a folder of one name")
  check.fails(function() a:addComponent("both.inner") end, "both both.lua and the folder both/", "and the types in that folder")
  check.fails(function() a:addComponent("badname") end, "cannot be named node", "a property with a taken name")
  check.fails(function() a:addComponent("badwhen") end, "kidn has a value, which the type does not declare", "a when of no property")
  ---@diagnostic disable-next-line: assign-type-mismatch -- the wrong option is what the check gives
  check.fails(function() onlr.property.number(1, { when = "circle" }) end, "the option when of a number is a table", "a when that is no table")
  check.fails(function() a:addComponent("not-a-name") end, "each part of it is a name in Lua", "a name that is no name in Lua")
  check.fails(function() a:addComponent("nothing") end, "no component type nothing: there is no file components/nothing.lua", "a type without a file")
  check.fails(function() a:addComponent("noreturn") end, "components/noreturn.lua:7: the file does not return its component type: its last line returns the type's table, such as return Noreturn", "a script that forgets its return")

  -- A node file that lacks a need is an error when it loads, which names the file, the node and what it lacks: the game adds no
  -- need, so it fails where the file is wrong (DESIGN 6.6).
  check.fails(function() tree.spawn("nodes/lacking.lua") end, "nodes/lacking.lua, node Lacking: needy needs log, which the node lacks",
    "a node file that lacks a need")

  -- addComponent: needs are added with it, and load and enable are called before it returns.
  b:setActive(true)
  log.take()
  local node = tree.newNode("New")
  check.equal(node:getParent(), root, "a new node is under the root")
  local needy = node:addComponent("needy")
  check.equal(log.take(), { "New.load", "New.needy load, log true", "New.enable" }, "addComponent")
  check.equal(node.components.needy, needy, "the new component")
  check.fails(function() node:removeComponent("log") end, "needs its log", "removing what another needs")

  -- removeComponent: the component stays until the frame ends.
  node:removeComponent("needy")
  check.equal(node.components.needy, needy, "it stays until the frame ends")
  check.frames(1)
  check.equal(node.components.needy, nil, "then it is gone")
  check.ok(table.concat(log.take(), " "):find("New.needy destroy", 1, true), "its destroy was called")
  node:addComponent("needy")
  log.take()

  -- a need of one of two is met while the node keeps one of them: removing the first in a frame leaves the second, which the same
  -- frame cannot take too, as the first is gone when it ends (DESIGN 6.6)
  local two = tree.newNode("Two")
  two:addComponent("log")
  two:addComponent("later")
  two:addComponent("either")
  check.equal(two.components.log ~= nil and two.components.later ~= nil, true, "the node has both of either's needs")
  two:removeComponent("log")
  check.fails(function() two:removeComponent("later") end, "needs its later", "removing the other of one of two in the same frame")
  check.frames(1)
  check.equal({ two.components.log == nil, two.components.later ~= nil, two.components.either ~= nil }, { true, true, true },
    "the node keeps later and either")

  -- a need counts while its when holds, by the values given to addComponent and those that the component has now, and only on its own
  -- node: one of the tree is another node's to keep (DESIGN 6.6)
  local three = tree.newNode("Three")
  three:addComponent("later")
  local quiet = three:addComponent("whenever")
  check.equal(three.components.log, nil, "a quiet one adds no log")
  three:addComponent("log")
  quiet.loud = true
  check.fails(function() three:removeComponent("log") end, "needs its log", "a loud one needs its log")
  quiet.loud = false
  three:removeComponent("log")
  three:removeComponent("later")
  local four = tree.newNode("Four")
  four:addComponent("whenever", { loud = true })
  check.equal(four.components.log ~= nil, true, "a loud one brings a log")
  three:destroy()
  four:destroy()
  two:destroy()
  check.frames(1)
  log.take()

  -- a node with two components that draw it as a group draws through both, the first outermost, in the game and in the node view,
  -- which the runner's treeview.lua draws (DESIGN 6.5, 12.3)
  local function wraps()
    local out = {}
    for _, line in ipairs(log.take()) do
      if line:find("^[ab] ") then
        out[#out + 1] = line
      end
    end
    return out
  end
  local wrapped = tree.newNode("Wrapped")
  wrapped:addComponent("wrap_a")
  wrapped:addComponent("wrap_b")
  log.take()
  -- the components that a script adds draw from the frame after the next, once they have started
  check.frames(2)
  check.equal(wraps(), { "a tree", "b tree", "b tree end", "a tree end" }, "the game chains drawTree, the first outermost")
  local function part(name)
    return assert(loadfile(love.filesystem.getSource() .. "/../../plugins/onlr/runner/" .. name .. ".lua"))(part)
  end
  local treeview = part("treeview")
  local pixels = treeview.draw({ x = 0, y = 0, zoom = 1, width = 8, height = 8 }, wrapped, nil, function()
    return false
  end)
  if pixels then
    pixels:release()
  end
  check.equal(wraps(), { "a editor", "b editor", "b editor end", "a editor end" }, "the node view chains drawTreeEditor so too")
  wrapped:destroy()
  check.frames(1)
  log.take()

  -- a node's componentOrder sets the order that its components load in: log before later, though later's name comes first
  local ordered = tree.spawn("nodes/ordered.lua")
  check.equal(log.take(), { "Ordered.load", "Ordered.later load", "Ordered.enable" }, "componentOrder")
  ordered:destroy()
  check.frames(1)
  log.take()

  -- destroy: the node is marked at once, and ends when the frame ends, children first.
  a:destroy()
  check.equal(a:isDestroyed() and find("A1"):isDestroyed(), true, "marked at once")
  check.equal(tree.find("A"), a, "it stays in the tree until the frame ends")
  check.frames(1)
  lines = log.take()
  local ends = {}
  for _, line in ipairs(lines) do
    if line:find("disable") or line:find("destroy") then
      ends[#ends + 1] = line
    end
  end
  check.equal(ends, { "A1.disable", "A.disable", "A1.destroy", "A.needy destroy", "A.destroy" }, "destroying")
  check.equal(tree.find("A"), nil, "taken out of the tree")
  check.fails(function() root:destroy() end, "loadRoot", "the root is not destroyed")
  check.fails(function() root:setParent(node) end, "cannot be moved", "the root cannot be moved")

  -- a destroyed branch goes whole: a node cannot be taken out of it, nor can one join it
  local doomed = tree.newNode("Doomed")
  local inside = tree.newNode("Inside", doomed)
  doomed:destroy()
  check.fails(function() inside:setParent(tree.root) end, "the node was destroyed", "a node out of a destroyed branch")
  local late = tree.newNode("Late")
  check.fails(function() late:setParent(doomed) end, "not destroyed", "a node into a destroyed branch")
  check.frames(1)
  log.take()

  -- What fails to load or to enable, when a script catches the error, is gone when the frame ends, and runs nothing until then: a
  -- spawned node whole, and a component from its node, which can get it again.
  check.fails(function() tree.spawn("nodes/refusing.lua") end, "refusing fails in load", "a spawn whose load fails")
  local refused = find("Refusing")
  refused:setActive(false)
  refused:setActive(true)
  check.frames(1)
  check.equal(tree.find("Refusing"), nil, "a spawned node that failed to load is gone")
  check.equal(refused:isDestroyed(), true, "and says so")
  lines = log.take()
  text = table.concat(lines, " ")
  check.ok(text:find("Refusing.load refusing.load", 1, true) and text:find("Refusing.destroy", 1, true), "what loaded beside it is destroyed: " .. text)
  check.ok(not text:find("refusing.enable", 1, true) and not text:find("refusing.update", 1, true) and not text:find("refusing.destroy", 1, true),
    "and what failed gets no other call: " .. text)
  -- The error screen names the node (DESIGN 8.1). Once a script caught an error, the component that failed is not named for the next.
  local _, shown = xpcall(function() tree.newNode("Bat 3"):addComponent("refusing") end, onlr.errors.explain)
  check.ok(tostring(shown):find("^components/refusing%.lua:%d+: refusing fails in load\n%(refusing on the node Bat 3%)$"), "the error screen's text: " .. tostring(shown))
  _, shown = xpcall(function() error("main.lua's own", 0) end, onlr.errors.explain)
  check.equal(shown, "main.lua's own", "an error outside the components names no node")
  -- A warning names the component that the engine called, also after that one caught another's error, or drew its nodes (DESIGN 7.2).
  local warnings, printed = {}, print
  print = function(line)
    warnings[#warnings + 1] = line
  end
  local warner = tree.newNode("Warner")
  warner:addComponent("warner")
  check.frames(2)
  warner:send("tell")
  onlr.warn("main.lua warns")
  print = printed
  check.equal(warnings, {
    "Warning: warner on Warner: after a caught error",
    "Warning: warner on Warner: after its nodes were drawn",
    "Warning: warner on Warner: from a function of another's",
    "Warning: main.lua warns",
  }, "what each warning names")
  warner:destroy()
  tree.find("Bat 3"):destroy()
  check.frames(1)
  log.take()
  local function refusals()
    local own = {}
    for _, line in ipairs(log.take()) do
      own[#own + 1] = line:match("^refusing%.(.*)$")
    end
    return own
  end
  local holder = tree.newNode("Holder")
  check.fails(function() holder:addComponent("refusing", { at = "enable" }) end, "refusing fails in enable", "a component whose enable fails")
  check.frames(1)
  check.equal(holder.components.refusing, nil, "it is off the node when the frame ends")
  check.equal(refusals(), { "load", "enable", "destroy" }, "with a destroy, as it loaded, and no disable")
  local again = holder:addComponent("refusing", { at = "enable", enabled = false })
  check.fails(function() again:setEnabled(true) end, "refusing fails in enable", "a component whose enable fails later")
  check.frames(2)
  check.equal(again:isEnabled(), false, "it is off again when the frame ends")
  check.equal(refusals(), { "load", "enable" }, "and gets no start and no update")
  holder:destroy()
  check.frames(1)
  log.take()

  -- setParent: a node moved under the top node outlives the root.
  b:setParent(tree.top, 1)
  check.equal(tree.top:getChildren()[1], b, "moved to the first place")
  check.fails(function() b:setParent(b) end, "under itself", "a node under itself")
  local kept = tree.newNode("Kept")
  kept:setParent(tree.top)
  local children = tree.top:getChildren()
  check.equal({ children[#children - 1], children[#children] }, { kept, tree.root }, "a node kept without a place goes before the root")
  kept:destroy()

  -- getChildren: returns a copy so moving children during a loop visits all of them, and mutating the list does not change the node.
  local src = tree.newNode("Src")
  local dst = tree.newNode("Dst")
  for i = 1, 4 do
    tree.newNode("C" .. i, src)
  end
  for _, child in ipairs(src:getChildren()) do
    child:setParent(dst)
  end
  check.equal(#src:getChildren(), 0, "moving every child inside ipairs(getChildren()) leaves none behind")
  local movedNames = {}
  for i, child in ipairs(dst:getChildren()) do
    movedNames[i] = child.name
  end
  check.equal(movedNames, { "C1", "C2", "C3", "C4" }, "all four children moved in order")
  local dstCopy = dst:getChildren()
  dstCopy[1] = nil
  check.equal(#dst:getChildren(), 4, "changing the list that getChildren gives does not change the node")
  src:destroy()
  dst:destroy()

  -- tags: a node's own words, which a script asks for, changes and finds nodes by (DESIGN 5, 7.2)
  local function names(list)
    local out = {}
    for i, node in ipairs(list) do
      out[i] = node.name
    end
    return out
  end
  local cave = tree.spawn("nodes/cave.lua")
  local bat, boss, tame = cave:getChildren()[1], cave:getChildren()[2], cave:getChildren()[3]
  check.equal(bat:getTags(), { "enemy", "flying" }, "an instance has its base's tags")
  check.equal(boss:getTags(), { "boss", "enemy" }, "an instance's own list takes the place of its base's")
  check.equal(tame:getTags(), {}, "an instance's empty list takes them all off")
  check.equal(cave:getTags(), {}, "a node without tags")
  check.equal({ bat:hasTag("flying"), boss:hasTag("flying") }, { true, false }, "hasTag")
  check.equal(names(tree.findAllByTag("enemy")), { "Bat", "Boss" }, "findAllByTag, in the tree's order")
  check.equal(tree.findByTag("enemy"), bat, "findByTag gives the first")
  check.equal(tree.findByTag("enmy"), nil, "no node has the tag")
  check.equal(tree.findAllByTag("enmy"), {}, "an empty list when no node has the tag")
  bat:addTag("angry")
  bat:addTag("angry")
  bat:removeTag("flying")
  bat:removeTag("flying")
  check.equal(bat:getTags(), { "enemy", "angry" }, "a tag is there once, and taking off one that is not there does nothing")
  local list = bat:getTags()
  list[1] = "changed"
  check.ok(bat:hasTag("enemy"), "the list that getTags gives is the script's own")
  check.equal(tree.spawn("nodes/bat.lua", 0, 0, cave):getTags(), { "enemy", "flying" }, "a node's change of its tags reaches no other of its file")
  -- a tag property set to None gives an empty text, which no node has
  check.equal({ bat:hasTag(""), tree.findAllByTag("") }, { false, {} }, "no node has an empty tag")
  check.fails(function()
    bat:addTag("")
  end, 'node:addTag takes a tag, a text such as "enemy"', "an empty tag to add")
  check.fails(function()
    ---@diagnostic disable-next-line: param-type-mismatch
    bat:hasTag(nil)
  end, 'node:hasTag takes a tag, a text such as "enemy"', "no tag")
  check.fails(function()
    ---@diagnostic disable-next-line: param-type-mismatch
    tree.findAllByTag(nil)
  end, 'onlr.tree.findAllByTag takes a tag', "no tag to find")
  bat:destroy()
  check.frames(1)
  check.equal(names(tree.findAllByTag("angry")), {}, "a destroyed node is not found once the frame ends")
  cave:destroy()

  -- loadRoot: the old root ends when the frame ends, and the top node's own nodes stay.
  tree.loadRoot("nodes/second.lua")
  check.equal({ tree.root, tree.rootFile }, { root, "nodes/start.lua" }, "the root stays until the frame ends")
  check.equal({ root:isDestroyed(), late:isDestroyed() }, { false, false }, "the root's nodes are not destroyed until the frame ends")
  log.take()
  check.frames(1)
  lines = log.take()
  text = table.concat(lines, " ")
  check.equal({ tree.root.name, tree.rootFile }, { "Second", "nodes/second.lua" }, "the new root, and its file")
  check.equal({ root:isDestroyed(), late:isDestroyed() }, { true, true }, "what loadRoot ended says isDestroyed")
  check.ok(text:find("Root.destroy", 1, true) and text:find("New.destroy", 1, true), "the old root was destroyed")
  check.ok(text:find("Second.load Second.enable Second.start", 1, true), "the new root loaded and started")
  check.ok(not text:find("Keeper.destroy", 1, true) and not text:find("B.destroy", 1, true), "the top node's own nodes stay")
  check.equal(tree.top:getChildren()[#tree.top:getChildren()], tree.root, "the root is the top node's last child")
  check.equal(#tree.findAllComponents("log"), 3, "findAllComponents")
  check.equal(tree.findComponent("log"), b.components.log, "findComponent gives the first in the tree's order")
  check.fails(function() tree.findComponent("no_such") end, "no component type no_such", "findComponent rejects unknown type")
  check.fails(function() tree.findAllComponents("no_such") end, "no component type no_such", "findAllComponents rejects unknown type")
  ---@diagnostic disable-next-line: param-type-mismatch
  check.fails(function() tree.spawn("nodes/start.lua", tree.root) end, "x and y before the parent", "spawn with node as x")
  check.fails(function() tree.loadRoot("nodes/missing.lua") end, "onlr.tree.loadRoot: nodes/missing.lua: no such file", "loadRoot checks file existence immediately")

  -- the root's own file starts it again
  local second = tree.root
  tree.loadRoot(tree.rootFile)
  check.frames(1)
  check.ok(second:isDestroyed() and tree.root ~= second and tree.root.name == "Second", "loadRoot of rootFile starts the root again")
end)
