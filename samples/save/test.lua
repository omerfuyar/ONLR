-- Checks saving (DESIGN 7.3, 11.15): onlr.saved says what a save keeps, onlr.save takes a snapshot and puts it back, and the binser
-- package keeps it in the save folder. A changed place, tags, coins, a taken coin, a closed door, the top node's settings and a spawned
-- bullet come back; what is not saved does not; a save's values are set before the nodes start; and the errors name what is wrong.
local check = require("check")
local onlr = require("onlr")
local save = require("binser.save")
local binser = require("binser")

check.fixedTime(1 / 60)

-- Each run starts without the saves of the last.
for _, slot in ipairs({ "slot1", "slot2", "slot3" }) do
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
  love.filesystem.remove("plain.bin")
end)
