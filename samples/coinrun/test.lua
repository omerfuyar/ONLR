-- Plays the game and checks it: the player falls onto the ground, runs, takes both coins, and the last coin loads the next root.
local check = require("check")
local onlr = require("onlr")
local score = require("shared.score")

-- Every frame lasts a sixtieth of a second, so the player moves the same way on every computer.
check.fixedTime(1 / 60)

-- The keys that the test holds down, in place of the keyboard's.
local held = {}
function love.keyboard.isDown(key)
  return held[key] == true
end

local function press(key)
  love.event.push("keypressed", key, key, false)
end

check.run(function()
  local tree = onlr.tree
  local function find(name)
    return assert(tree.find(name), name)
  end
  local player = find("Player")
  local music = find("Music").components.music

  -- The top node holds the music and the pause text, and the level runs under it as the root.
  check.equal({ tree.top.name, tree.root.name }, { "Game", "Level" }, "the top node and the root")
  check.equal(music.track:isPlaying(), true, "the music plays")
  check.equal(find("Pause").components.onlr.text:isEnabled(), false, "the pause text is off")
  check.equal(tree.root.components.bump.world.cellSize, 32, "the root has the world that its bodies collide in")

  -- The level's instances of the coin: one changed, with a script and a flag of its own, and its glint off.
  local big = find("Big coin")
  check.equal({ big.components.coin.worth, big.sclX, big.components.spin.speed }, { 5, 2, 2 }, "the changed coin")
  check.equal({ find("Flag"):getParent(), big:getChildren()[1]:isActive() }, { big, false }, "its flag, and its glint turned off")
  check.equal(find("Coin").components.spin, nil, "the other coin does not spin")

  -- The player falls onto the ground and stays there.
  check.frames(60)
  check.equal(player.posY, 552, "the player stands on the ground")
  check.ok(big.rot > 0, "the big coin spins")
  check.equal(find("Score").components.onlr.text.text, "Coins: 0", "the score's text")

  -- Space jumps.
  press("space")
  check.frames(5)
  check.ok(player.posY < 552, "the player jumps")
  check.frames(90)
  check.equal(player.posY, 552, "and lands")

  -- Escape pauses the root: it still draws, and nothing in it updates. The pause's own node hears the key again.
  held.right = true
  check.frames(10)
  check.ok(player.posX > 100, "the player runs to the right")
  press("escape")
  check.frames(2)
  local x = player.posX
  check.frames(10)
  check.equal(tree.root:isPaused(), true, "paused")
  check.equal(find("Pause").components.onlr.text:isEnabled(), true, "the pause text shows")
  check.equal(player.posX, x, "the player does not move")
  press("escape")
  check.frames(2)
  check.equal(tree.root:isPaused(), false, "resumed")

  -- The player takes the first coin: it is a sensor, so the player runs through it.
  local frames = 0
  while score.coins == 0 and frames < 300 do
    check.frames(1)
    frames = frames + 1
  end
  check.equal(score.coins, 1, "the first coin")
  check.frames(2)
  check.equal(tree.find("Coin"), nil, "the coin was destroyed")
  check.equal(find("Score").components.onlr.text.text, "Coins: 1", "the score counts it")
  check.equal(tree.root.name, "Level", "a coin is left, so the level goes on")

  -- The last coin loads the next node file as the root. The top node stays, and the score lives in a module.
  frames = 0
  while tree.root.name == "Level" and frames < 300 do
    check.frames(1)
    frames = frames + 1
  end
  held.right = false
  check.equal({ score.coins, tree.root.name }, { 6, "Win" }, "the last coin, worth 5, ends the level")
  check.equal(tree.find("Player"), nil, "the level's nodes are gone")
  check.equal(find("Music").components.music, music, "the top node's own nodes stay")
  check.equal(music.track:isPlaying(), true, "and its music plays on")
  check.frames(2)
  check.equal(tree.root.components.onlr.text.text, "You win! Coins: 6", "the new root shows the score")

  -- A variant, spawned while the game runs: the coin, worth 5. The Win root has no world, and the game adds none: its body says so,
  -- and once the root has one, it is spawned (DESIGN 6.6, 11.3).
  check.fails(function() tree.spawn("nodes/bigcoin.lua", 10, 10) end,
    "bump.body on Big coin finds no bump.world: add one to a node, such as the root node", "a body without a world")
  check.frames(1)
  check.equal(tree.find("Big coin"), nil, "and the coin that failed is gone when the frame ends (DESIGN 6.4)")
  tree.root:addComponent("bump.world")
  local spawned = tree.spawn("nodes/bigcoin.lua", 10, 10)
  check.equal({ spawned.name, spawned.components.coin.worth }, { "Big coin", 5 }, "a spawned variant")

  -- The node's scale sizes the box. A turned node collides as the straight rectangle around its turned shape, and the
  -- game is told so once, by onlr.warn, which an exported game prints (DESIGN 7.2, 11.3).
  local world = tree.root.components.bump.world:get()
  local big = tree.newNode("Big")
  big.posX, big.posY, big.sclX, big.sclY = 100, 100, 2, 3
  big:addComponent("onlr.shape", { width = 10, height = 10 })
  local bigBody = big:addComponent("bump.body")
  local bx, by = big:toWorld(0, 0)
  check.equal({ world:getRect(bigBody) }, { bx, by, 20, 30 }, "a scaled node's box is scaled")
  local said = {}
  local print0 = print
  print = function(text)
    said[#said + 1] = text
    print0(text)
  end
  local turned = tree.newNode("Turned")
  turned.posX, turned.posY, turned.rot = 300, 100, math.pi / 4
  turned:addComponent("onlr.shape", { width = 10, height = 10 })
  local turnedBody = turned:addComponent("bump.body")
  check.frames(2)
  print = print0
  local _, _, w, h = world:getRect(turnedBody)
  check.ok(math.abs(w - 10 * math.sqrt(2)) < 0.01 and math.abs(h - w) < 0.01, ("a turned node's box is the rectangle around it: %.2f"):format(w))
  check.equal(#said, 1, "the game is told once")
  check.ok(said[1] and said[1]:find("Warning: bump.body on Turned: The node is rotated", 1, true), "naming the node: " .. tostring(said[1]))
  local tx, ty = turned:toWorld(0, 0)
  turnedBody:move(tx + 20, ty)
  local x = select(1, world:getRect(turnedBody))
  local nx = turned:toWorld(0, 0)
  check.ok(math.abs(nx - (tx + 20)) < 0.01 and math.abs(x - (tx + 20 - 5 * math.sqrt(2))) < 0.01, "and moves with its node: " .. nx)
  big:destroy()
  turned:destroy()

  -- A body's box is its node's shape, a rectangle: bump has no other.
  local round = tree.newNode("Round")
  round:addComponent("onlr.shape", { kind = "circle" })
  check.fails(function() round:addComponent("bump.body") end, "takes a rectangle, and its onlr.shape is a circle", "a body of a circle")

  round:destroy()
  check.frames(1)

  -- A static bump.body registers in bump's world and blocks moving bodies, ignores node moves on update, and refuses move().
  local wall = tree.newNode("StaticWall")
  wall.posX, wall.posY = 200, 100
  wall:addComponent("onlr.shape", { width = 20, height = 20 })
  local wallBody = wall:addComponent("bump.body", { static = true })
  local mover = tree.newNode("Mover")
  mover.posX, mover.posY = 170, 100
  mover:addComponent("onlr.shape", { width = 10, height = 10 })
  local moverBody = mover:addComponent("bump.body")
  local wx, wy = wall:toWorld(0, 0)
  check.equal({ world:getRect(wallBody) }, { wx, wy, 20, 20 }, "a static body registers its box in bump's world")
  moverBody:move(wx + 20, wy)
  local mx = mover:toWorld(0, 0)
  check.equal(mx, wx - 10, "moving body stops against a static body")
  wall.posX = 400
  check.frames(1)
  check.equal({ world:getRect(wallBody) }, { wx, wy, 20, 20 }, "static body does not track node moves on update")
  check.fails(function() wallBody:move(0, 0) end, "is static and cannot move", "static body refuses move()")
  mover:destroy()
  wall:destroy()
  check.frames(1)

  -- bump.body sensor symmetry and collision layers (DESIGN 3.2, 11.3):
  -- A sensor mover crosses a non-sensor wall (with contact), and non-colliding layers pass through with zero contacts.
  local pWall = tree.newNode("PlayerWall")
  pWall.posX, pWall.posY = 200, 200
  pWall:addComponent("onlr.shape", { width = 20, height = 20 })
  pWall:addComponent("bump.body", { layer = "player", static = true })
  local eWall = tree.newNode("EnemyWall")
  eWall.posX, eWall.posY = 250, 200
  eWall:addComponent("onlr.shape", { width = 20, height = 20 })
  eWall:addComponent("bump.body", { layer = "enemy", static = true })
  local bullet = tree.newNode("Bullet")
  bullet.posX, bullet.posY = 170, 200
  bullet:addComponent("onlr.shape", { width = 10, height = 10 })
  local bulletBody = bullet:addComponent("bump.body", { layer = "bullet" })
  local bulletContacts, playerContacts = 0, 0
  local send0 = bullet.send
  function bullet:send(msg, other, ...)
    if msg == "contact" then
      bulletContacts = bulletContacts + 1
      if other == pWall then
        playerContacts = playerContacts + 1
      end
    end
    return send0(self, msg, other, ...)
  end
  -- Bullet passes straight through PlayerWall (collisions.player.bullet = false) with zero contacts and stops on EnemyWall.
  local bx, by = bullet:toWorld(0, 0)
  local px = pWall:toWorld(0, 0)
  local ex = eWall:toWorld(0, 0)
  bulletBody:move(ex + 30, by)
  check.equal(bullet:toWorld(0, 0), ex - 10, "bullet passes through player layer and stops on enemy layer")
  check.equal({ playerContacts, bulletContacts }, { 0, 1 }, "non-colliding layer sends no contact, colliding layer sends contact")
  -- Sensor mover crosses non-sensor EnemyWall while still sending contact.
  bulletBody.sensor = true
  bulletContacts = 0
  bulletBody:move(ex + 30, by)
  check.equal(bullet:toWorld(0, 0), ex + 30, "sensor mover crosses non-sensor wall")
  check.equal(bulletContacts, 1, "sensor mover still sends contact")
  -- Runtime onlr.layers.set makes bullet stop on player immediately.
  bulletBody.sensor = false
  bullet:setWorldPosition(bx, by)
  check.frames(1)
  onlr.layers.set("collisions", "player", "bullet", true)
  bulletBody:move(ex + 30, by)
  check.equal(bullet:toWorld(0, 0), px - 10, "onlr.layers.set enables bump player/bullet collision live")
  onlr.layers.set("collisions", "player", "bullet", false)
  -- Unknown layer fails cleanly.
  local badBump = tree.newNode("BadBump")
  badBump:addComponent("onlr.shape", { width = 10, height = 10 })
  check.fails(function()
    badBump:addComponent("bump.body", { layer = "ghost" })
  end, "bump.body on BadBump: unknown layer \"ghost\"", "unknown layer on bump.body fails clearly")
  badBump:destroy()
  bullet:destroy()
  pWall:destroy()
  eWall:destroy()
  check.frames(1)

  -- A game of no graphs never requires the graph compiler, which its export leaves out (DESIGN 14.1).
  check.equal({ package.loaded["onlr.library.graph"], package.loaded["onlr.library.wires"] }, {},
    "a game of no graphs runs without the graph compiler")
end)
