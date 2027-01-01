-- Checks saving (DESIGN 7.3, 11.15): onlr.saved says what a save keeps, onlr.save takes a snapshot and puts it back, and the binser
-- package keeps it in the save folder. A changed place, tags, coins, a taken coin, a closed door, the top node's settings and a spawned
-- bullet come back; what is not saved does not; a save's values are set before the nodes start; and the errors name what is wrong.
local check = require("check")
local onlr = require("onlr")
local save = require("binser.save")
local binser = require("binser")

check.fixedTime(1 / 60)

-- Each run starts without the saves of the last.
for _, slot in ipairs({ "slot1", "slot2", "slot3", "slot_ext", "alpha", "beta" }) do
  save.remove(slot)
end

check.run(function()
  check.frames(1)
  local level = onlr.tree.root
  local player = assert(onlr.tree.find("Player"))
  local settings = assert(onlr.tree.find("Settings")).components.settings

  -- The game as it is saved: the player moved and took a coin, the door closed, the settings changed, a bullet and a spark flew.
  player.posX, player.rot = 50, 0.5
  player.components.player.coins = 3
  player.components.player.speed = 250
  assert(onlr.tree.find("Coin A")):destroy()
  assert(onlr.tree.find("Door")):setActive(false)
  settings.volume, settings.name, settings.tint = 0.3, "Ada", { 1, 0, 0, 1 }
  -- the player's onlr.saved keeps its tags, and the door's does not
  player:addTag("angry")
  player:removeTag("calm")
  assert(onlr.tree.find("Door")):addTag("angry")
  onlr.tree.spawn("nodes/bullet.lua", 70, 10, level)
  onlr.tree.spawn("nodes/spark.lua", 5, 5, level)
  check.frames(1)

  -- The snapshot is a plain table, which names the root's file.
  local snapshot = onlr.save.snapshot()
  check.equal(snapshot.root, "nodes/start.lua", "a snapshot names its root's node file")
  check.equal(snapshot.main.gone[1], "c01n0a", "and the coin that was taken")
  check.equal(#snapshot.main.spawned, 1, "and the spawned node that is saved, not the one that is not")

  save.write("slot1")
  check.ok(save.exists("slot1"), "binser.save.write keeps a save in the save folder")
  check.ok(love.filesystem.getInfo("slot1.sav", "file") ~= nil, "as slot1.sav")

  -- Everything changes: another root, and other settings.
  onlr.tree.loadRoot("nodes/other.lua")
  check.frames(1)
  check.equal(onlr.tree.root.name, "Other", "another root loaded")
  settings.volume, settings.name = 1, ""

  -- Reading the save loads its root back, and sets its saved nodes before they start.
  check.equal(save.read("slot1"), true, "binser.save.read reads a save that is there")
  check.frames(1)
  check.equal(onlr.tree.root.name, "Level", "the save's root loads again")
  player = assert(onlr.tree.find("Player"))
  check.equal(player.posX, 50, "a saved place comes back")
  check.equal(player.rot, 0.5, "and its turn")
  check.equal(player.components.player.coins, 3, "a saved property comes back")
  check.equal(player:getTags(), { "hero", "angry" }, "its tags come back as scripts left them")
  check.equal(onlr.tree.findAllByTag("angry"), { player }, "a node whose tags are not saved has its file's")
  check.equal(player.components.player.startCoins, 3, "before the component starts")
  check.equal(player.components.player.speed, 100, "a property that is not saved is the file's")
  check.equal(onlr.tree.find("Coin A"), nil, "a taken coin stays taken")
  check.ok(onlr.tree.find("Coin B") ~= nil, "the other coin is there")
  check.equal(assert(onlr.tree.find("Door")):isActive(), false, "a door saved off is off")
  check.equal(settings.volume, 0.3, "the top node's saved settings come back")
  check.equal(settings.name, "Ada", "a text too")
  check.equal(settings.tint[2], 0, "and a colour")
  local bullets = onlr.tree.findAll("Bullet")
  check.equal(#bullets, 1, "a saved spawned node is spawned again, once")
  check.equal(bullets[1] and bullets[1].posX, 70, "where it was")
  check.equal(#onlr.tree.findAll("Spark"), 0, "a spawned node without onlr.saved is not")

  -- a restore turns its saved nodes in the tree's order, Coin B before the door, at every read (DESIGN 7.3)
  local switch = require("components.switch")
  assert(onlr.tree.find("Coin B")):setActive(false)
  assert(onlr.tree.find("Door")):setActive(false)
  check.frames(1)
  save.write("slot3")
  for _ = 1, 3 do
    switch.turned = {}
    save.read("slot3")
    check.frames(1)
    check.equal(switch.turned, { "on Coin B", "on Door", "off Coin B", "off Door" }, "the root's file turns them on, the save off, in the tree's order")
  end

  -- a node that lost its last tag comes back with none, and a change after the read leaves the snapshot as it was
  player = assert(onlr.tree.find("Player"))
  player:removeTag("hero")
  player:removeTag("angry")
  local bare = onlr.save.snapshot()
  for _ = 1, 2 do
    onlr.save.restore(bare)
    check.frames(1)
    player = assert(onlr.tree.find("Player"))
    check.equal(player:getTags(), {}, "a node saved with no tag has none")
    player:addTag("late")
  end

  -- Saved again after it was read, the taken coin is still taken: the read noted it.
  save.write("slot2")
  save.read("slot2")
  check.frames(1)
  check.equal(onlr.tree.find("Coin A"), nil, "a coin taken before a read stays taken in the next save")
  check.equal(#onlr.tree.findAll("Bullet"), 1, "and the bullet is there once")

  -- a script that destroys a coin and saves at once, before the frame ends, finds it taken too, with the bullet that went with it
  assert(onlr.tree.find("Coin B")):destroy()
  assert(onlr.tree.find("Bullet")):destroy()
  save.write("slot2")
  save.read("slot2")
  check.frames(1)
  check.equal(onlr.tree.find("Coin B"), nil, "a coin destroyed in the frame of the save stays taken")
  check.equal(#onlr.tree.findAll("Bullet"), 0, "and a spawned node destroyed in it is not kept")

  check.equal(save.read("none"), false, "reading a save that is not there changes nothing")
  check.fails(function()
    save.write("a/b")
  end, "without slashes", "a save's name has no slash")

  -- What a save cannot keep is an error that names it.
  player = assert(onlr.tree.find("Player"))
  local saved = player.components.onlr.saved
  saved.properties = { "player.picture" }
  check.fails(onlr.save.snapshot, "player.picture of the node Player is of the kind image", "an image is not saved")
  saved.properties = { "enemy.health" }
  check.fails(onlr.save.snapshot, "has no component enemy", "a component that the node lacks")
  saved.properties = { "player.lives" }
  check.fails(onlr.save.snapshot, "player declares no property lives", "a property that the type lacks")
  saved.properties = { "player.coins" }
  check.fails(function()
    onlr.save.restore({})
  end, "takes what onlr.save.snapshot gave", "restore refuses what is no snapshot")

  -- ONLR's binser writes and reads its files in the save folder, through love.filesystem (packages/binser/library/ONLR.md).
  binser.writeFile("plain.bin", { a = 1 }, "two")
  check.ok(love.filesystem.getInfo("plain.bin", "file") ~= nil, "binser.writeFile writes in the save folder")
  local values, count = binser.readFile("plain.bin")
  check.equal(count, 2, "binser.readFile reads its values")
  check.equal(values[1].a, 1, "a table")
  check.equal(values[2], "two", "and a text")

  -- Curves, gradients, references (node/component/list/nil/unsaved) and runtime newNode nodes (DESIGN 7.3).
  onlr.tree.loadRoot("nodes/start.lua")
  check.frames(2)
  local root = onlr.tree.root
  player = assert(onlr.tree.find("Player"))
  local pcomp = player.components.player
  local door = assert(onlr.tree.find("Door"))
  local coinB = assert(onlr.tree.find("Coin B"))
  local bullet = onlr.tree.spawn("nodes/bullet.lua", 44, 55, root)
  onlr.tree.spawn("nodes/spark.lua", 1, 2, root)

  -- Build a runtime newNode tree with components, tags, a disabled component, a nested newNode, and a nested spawn.
  local beacon = onlr.tree.newNode("Beacon", root)
  beacon.posX, beacon.posY, beacon.rot, beacon.sclX, beacon.sclY = 95, 42, 0.25, 2, 2
  beacon:setZ(3)
  beacon:addTag("custom")
  beacon:addComponent("onlr.shape", { kind = "circle", radius = 9 })
  beacon:addComponent("onlr.paint", { color = { 0.2, 0.9, 0.4, 1 }, enabled = false })
  beacon:addComponent("onlr.text", { text = "Beacon", font = { size = 18 } })
  local beaconPlayer = beacon:addComponent("player", { coins = 7 })
  beacon:addComponent("onlr.saved", { place = true, active = true, tags = true, exists = true })
  local sub = onlr.tree.newNode("SubBeacon", beacon)
  sub.posX, sub.posY = 5, 6
  sub:addComponent("onlr.saved", { place = true, exists = true })
  onlr.tree.spawn("nodes/bullet.lua", 10, 20, beacon)
  -- Unsaved newNode must not come back on restore.
  local temp = onlr.tree.newNode("Temp", root)
  temp.posX = 123
  -- Saved newNode under tree.top must restore and not duplicate across reloads.
  local topNote = onlr.tree.newNode("TopNote", onlr.tree.top)
  topNote.posX = 77
  topNote:addComponent("onlr.saved", { place = true, exists = true })

  -- Set curves, gradients, and circular/cross-scope references.
  local customCurve = onlr.curve.new({ { x = 0, y = 0.2, blend = "steps" }, { x = 0.5, y = 0.8, slope = 1.5 }, { x = 1, y = 1 } })
  local expectedAt75 = customCurve:at(0.75)
  pcomp.ease = customCurve
  pcomp.ramp = onlr.gradient.new({ stops = { { position = 0, color = { 1, 0, 0, 1 } }, { position = 0.5, color = { 0, 1, 0, 1 } }, { position = 1, color = { 0, 0, 1, 1 } } }, blend = "steps" })
  pcomp.target = beacon
  pcomp.targetSwitch = door.components.switch
  pcomp.allies = { coinB, bullet, sub }
  beaconPlayer.target = player
  player.components.onlr.saved.properties = { "player.coins", "player.ease", "player.ramp", "player.target", "player.targetSwitch", "player.allies" }
  check.frames(1)

  save.write("slot_ext")
  onlr.tree.loadRoot("nodes/other.lua")
  check.frames(1)
  check.equal(save.read("slot_ext"), true, "reads extended save")
  check.frames(1)

  player = assert(onlr.tree.find("Player"))
  pcomp = player.components.player
  door = assert(onlr.tree.find("Door"))
  coinB = assert(onlr.tree.find("Coin B"))
  local restoredBeacon = assert(onlr.tree.find("Beacon"), "saved newNode is recreated")
  local restoredSub = assert(onlr.tree.find("SubBeacon"), "nested saved newNode is recreated")
  check.equal(onlr.tree.find("Temp"), nil, "unsaved newNode is not recreated")
  check.equal(#onlr.tree.findAll("TopNote"), 1, "top-node saved newNode is not duplicated")
  check.equal(assert(onlr.tree.find("TopNote")).posX, 77, "top-node saved newNode keeps its place")
  check.equal({ restoredBeacon.posX, restoredBeacon.posY, restoredBeacon.rot, restoredBeacon.sclX, restoredBeacon:getZ() }, { 95, 42, 0.25, 2, 3 },
    "newNode keeps its transform and z")
  check.equal(restoredBeacon:getTags(), { "custom" }, "newNode keeps its tags")
  check.equal(restoredBeacon.components.onlr.shape.kind, "circle", "newNode recreates its shape kind")
  check.equal(restoredBeacon.components.onlr.shape.radius, 9, "newNode recreates its shape radius")
  check.equal(restoredBeacon.components.onlr.paint:isEnabled(), false, "newNode keeps disabled component state")
  check.equal(restoredBeacon.components.onlr.text.text, "Beacon", "newNode keeps text component values")
  check.equal(restoredBeacon.components.onlr.text.font:getHeight(), love.graphics.newFont(18):getHeight(), "newNode restores font asset size via data.paths")
  check.equal(restoredBeacon.components.player.coins, 7, "newNode keeps script component values")
  check.equal(restoredBeacon.components.player.target, player, "newNode keeps reference back to file node")
  check.equal(restoredSub:getParent(), restoredBeacon, "nested newNode keeps its parent")
  check.equal(#onlr.tree.findAll("Bullet"), 2, "root spawn and spawn nested under newNode both restore")

  -- Curves & gradients restore with working metatables and exact values.
  check.ok(math.abs(pcomp.ease:at(0.25) - 0.2) < 1e-6, "saved curve restores steps segment")
  check.ok(pcomp.ease[2].y == 0.8 and pcomp.ease[2].slope == 1.5 and math.abs(pcomp.ease:at(0.75) - expectedAt75) < 1e-6,
    "saved curve restores point and slope")
  local rr, rg, rb = pcomp.ramp:at(0.75)
  check.equal({ rr, rg, rb }, { 0, 1, 0 }, "saved gradient restores stops and steps blend")

  -- References restore across file, spawned, and newNode scopes.
  check.equal(pcomp.target, restoredBeacon, "node reference restores across file -> newNode")
  check.equal(pcomp.targetSwitch, door.components.switch, "component reference restores")
  check.equal(#pcomp.allies, 3, "list of node references restores")
  check.equal(pcomp.allies[1], coinB, "list ref 1 points to file node")
  check.equal(pcomp.allies[3], restoredSub, "list ref 3 points to nested newNode")

  -- Reference pointing to an unsaved node warns and restores cleanly as nil without crashing.
  -- Clearing a file/nodeFile property to nil stays nil, missing list refs compact cleanly without holes,
  -- and runtime assets in a newNode list(image) do not crash restore.
  local ephemeral = onlr.tree.spawn("nodes/spark.lua", 3, 4, onlr.tree.root)
  pcomp.target = ephemeral
  pcomp.targetSwitch = nil
  pcomp.nextNode = nil
  pcomp.allies = { ephemeral, coinB }
  player.components.onlr.saved.properties = {
    "player.coins", "player.ease", "player.ramp", "player.target", "player.targetSwitch", "player.allies", "player.nextNode",
  }
  local runtimeImg = love.graphics.newImage(love.image.newImageData(2, 2))
  restoredBeacon.components.player.pictures = { runtimeImg }
  local snapWarn = onlr.save.snapshot()
  onlr.save.restore(snapWarn)
  check.frames(1)
  player = assert(onlr.tree.find("Player"))
  coinB = assert(onlr.tree.find("Coin B"))
  check.equal(player.components.player.target, nil, "unsaved node reference restores as nil")
  check.equal(player.components.player.targetSwitch, nil, "nil component reference stays nil")
  check.equal(player.components.player.nextNode, nil, "clearing a file/nodeFile property to nil stays nil on restore")
  check.equal(#player.components.player.allies, 1, "list of refs compacts missing/unsaved entries with no nil hole")
  check.equal(player.components.player.allies[1], coinB, "remaining ref after compacted hole is preserved")
  check.equal(#assert(onlr.tree.find("Beacon")).components.player.pictures, 0,
    "runtime image inside a newNode list(image) skips cleanly without crashing restore")
  -- Clean up top-node test node.
  assert(onlr.tree.find("TopNote")):destroy()
  check.frames(1)

  -- Lifecycle callback order on restore (DESIGN 6.3, 7.3):
  -- 1. Old tree.top dynamic nodes run disable/destroy BEFORE their replacements run load/enable.
  -- 2. Recreated newNode trees (nested newNode + nested spawned child) run ALL load() before ANY enable(),
  --    and load() sees Pass-2 resolved references.
  local Trace = require("components.trace")
  onlr.tree.loadRoot("nodes/start.lua")
  check.frames(1)
  local topDyn = onlr.tree.newNode("TopDyn", onlr.tree.top)
  topDyn:addComponent("trace", { tag = "top" })
  topDyn:addComponent("onlr.saved", { exists = true })
  local parentNew = onlr.tree.newNode("ParentNew", onlr.tree.root)
  local childNew = onlr.tree.newNode("ChildNew", parentNew)
  parentNew:addComponent("trace", { tag = "parent", ref = childNew })
  parentNew:addComponent("onlr.saved", { exists = true })
  childNew:addComponent("trace", { tag = "child", ref = parentNew })
  childNew:addComponent("onlr.saved", { exists = true })
  onlr.tree.spawn("nodes/bullet.lua", 1, 2, parentNew)
  check.frames(1)

  local orderSnap = onlr.save.snapshot()
  Trace.log = {}
  Trace.recording = true
  onlr.save.restore(orderSnap)
  check.frames(1)
  Trace.recording = false

  local idx = {}
  for i, entry in ipairs(Trace.log) do
    idx[entry] = idx[entry] or i
  end
  check.ok(idx["disable:top"] and idx["destroy:top"] and idx["load:top"] and idx["enable:top"],
    "top dynamic replacement records disable, destroy, load, enable: " .. table.concat(Trace.log, ", "))
  check.ok(idx["destroy:top"] < idx["load:top"],
    "old tree.top dynamic node destroys before replacement loads: " .. table.concat(Trace.log, ", "))
  check.ok(idx["load:parent:ref=ChildNew"] and idx["load:child:ref=ParentNew"] and idx["load:bullet"],
    "recreated newNode subtree loads parent, child, and nested spawn with resolved refs: " .. table.concat(Trace.log, ", "))
  check.ok(idx["enable:parent"] and idx["enable:child"] and idx["enable:bullet"],
    "recreated newNode subtree enables all nodes: " .. table.concat(Trace.log, ", "))
  local lastLoad = math.max(idx["load:parent:ref=ChildNew"], idx["load:child:ref=ParentNew"], idx["load:bullet"])
  local firstEnable = math.min(idx["enable:parent"], idx["enable:child"], idx["enable:bullet"])
  check.ok(lastLoad < firstEnable,
    "all load() in recreated newNode subtree run before any enable(): " .. table.concat(Trace.log, ", "))
  assert(onlr.tree.find("TopDyn")):destroy()
  check.frames(1)

  -- binser.save.list() and binser.save.info(slot) (DESIGN 11.15).
  for _, slot in ipairs({ "slot1", "slot2", "slot3", "slot_ext", "alpha", "beta" }) do
    save.remove(slot)
  end
  check.equal(#save.list(), 0, "save.list ignores non-.sav files like plain.bin")
  check.equal(save.info("alpha"), nil, "save.info returns nil for missing slot")
  save.write("beta")
  save.write("alpha")
  local info = save.info("alpha")
  check.ok(info ~= nil and info.slot == "alpha" and type(info.time) == "number" and info.time > 0, "save.info returns slot and Unix modtime")
  local list = save.list()
  check.equal(#list, 2, "save.list returns all .sav slots")
  check.ok(list[1].time >= list[2].time, "save.list is sorted newest first")
  check.ok((list[1].slot == "alpha" and list[2].slot == "beta") or (list[1].slot == "beta" and list[2].slot == "alpha"),
    "save.list names both saved slots")
  save.remove("alpha")
  save.remove("beta")
  love.filesystem.remove("plain.bin")
end)
