-- Checks the physics package (DESIGN 11.4): bodies fall and land, a body of two fixtures on nodes of their own, contacts
-- told to both nodes, a polygon, the four joints, a node that a script moves, and a node that is turned off leaving the
-- world.
local check = require("check")
local onlr = require("onlr")

-- a frame of the fixed rate's step, 50 a second, so each frame steps the world once and a script's change reaches Box2D in it
check.fixedTime(1 / 50)

local function near(actual, expected, what)
  check.ok(math.abs(actual - expected) < 1, ("%s: %s, not about %s"):format(what, tostring(actual), tostring(expected)))
end

check.run(function()
  local tree = onlr.tree
  local ground, ball, crate = assert(tree.find("Ground")), assert(tree.find("Ball")), assert(tree.find("Crate"))
  check.equal(tree.root.components.physics.world.meter, 64, "the root has the world")
  check.equal(#crate.components.physics.body.colliders, 2, "the crate's body holds the colliders of the nodes under it")
  check.equal(ground.components.physics.body:get():getType(), "static", "the ground's body is static")

  -- Both fall onto the ground, whose top is at 210: the ball's middle rests at 200, and so does the crate's.
  check.frames(120)
  near(ball.posY, 200, "the ball rests on the ground")
  near(crate.posY, 200, "the crate rests on the ground")
  check.equal(crate.rot, 0, "the crate does not turn: its rotation is fixed")
  local hit = ball.components.probe.hits[1]
  check.equal(hit and hit[1], "Ground", "the ball is told that it touched the ground")
  near(hit[2], 0, "the normal points up")
  near(hit[3], -1, "the normal points up")
  check.equal(ground.components.probe, nil, "the ground has no probe, and is told all the same")

  -- A polygon: the triangle's base, 10 below its node, rests on the ground.
  local triangle = assert(tree.find("Triangle"))
  near(triangle.posY, 200, "the triangle rests on the ground")

  -- Joints: each holds two bodies as its kind does, after two seconds of falling and swinging.
  local function apart(a, b)
    local ax, ay = a:toWorld(0, 0)
    local bx, by = b:toWorld(0, 0)
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
  end
  local nail, bob = assert(tree.find("Nail")), assert(tree.find("Bob"))
  near(apart(nail, bob), 40, "the hinge keeps the pendulum on its nail")
  check.ok(bob.posY > 20, "and it swung down: " .. bob.posY)
  local hook, weight = assert(tree.find("Hook")), assert(tree.find("Weight"))
  near(weight.posY, 50, "the rope lets the weight fall to its length, 30 below the hook")
  local post, swing = assert(tree.find("Post")), assert(tree.find("Swing"))
  near(apart(post, swing), 30, "the stick keeps its distance")
  local lid = assert(tree.find("Lid"))
  near(lid.posY, crate.posY - 15, "the welded lid stays on the crate")
  near(lid.posX, crate.posX, "and above it")
  check.ok(assert(hook.components.physics.joint:get()):getMaxLength() > 29, "rope:get() gives LÖVE's joint")

  -- A joint ends with either body: the weight turned off frees the hook's rope.
  weight:setActive(false)
  check.frames(1)
  check.equal(hook.components.physics.joint:get(), nil, "the rope is gone with the weight")
  weight:setActive(true)
  check.frames(1)
  check.ok(hook.components.physics.joint:get() ~= nil, "and comes back with it")

  -- A paused node holds its body where it is, through nodePaused, and it goes on with its speed when resumed (DESIGN 6.4).
  local drop = tree.newNode("Paused ball")
  drop.posX, drop.posY = 3000, 0
  drop:addComponent("onlr.shape", { kind = "circle", radius = 4 })
  drop:addComponent("physics.body", { type = "dynamic" })
  drop:addComponent("physics.collider")
  check.frames(10)
  local falling = assert(drop.components.physics.body:get())
  local _, speed = falling:getLinearVelocity()
  check.ok(speed > 0, "the ball falls: " .. speed)
  drop:setPaused(true)
  local heldAt = drop.posY
  check.frames(10)
  check.equal(drop.posY, heldAt, "a paused node's body stays where it is")
  check.equal(falling:isActive(), false, "Box2D leaves it out")
  drop:setPaused(false)
  local _, kept = falling:getLinearVelocity()
  check.equal(kept, speed, "and keeps its speed")
  check.frames(2)
  check.ok(drop.posY > heldAt, "resumed, it falls on")
  drop:destroy()

  -- A collider takes its node's onlr.shape: a line of two points is an edge, and of more a chain, both of which collide.
  local function lineOf(name, points)
    local node = tree.newNode(name)
    -- far beside the level, where nothing falls on it
    node.posX = 2000
    node:addComponent("onlr.shape", { kind = "line", points = points })
    node:addComponent("physics.body", { type = "static" })
    node:addComponent("physics.collider")
    return assert(node.components.physics.collider:get()):getShape():getType()
  end
  check.equal(lineOf("Edge", { { x = 0, y = 0 }, { x = 40, y = 0 } }), "edge", "a line of two points is an edge")
  check.equal(lineOf("Chain", { { x = 0, y = 0 }, { x = 40, y = 0 }, { x = 80, y = 20 } }), "chain", "a line of three is a chain")
  check.equal(ground.components.physics.collider:get():getShape():getType(), "polygon", "a rectangle is a box, Box2D's polygon")

  -- A script moves a node: the body goes there, and falls from there.
  ball.posY = 0
  check.frames(1)
  check.ok(ball.posY > 0 and ball.posY < 10, "the ball falls from where the script put it: " .. ball.posY)
  check.frames(120)
  near(ball.posY, 200, "and lands again")

  -- The ground turned off leaves the world: the bodies on it are told that the contact ended, and fall.
  local ends = #ball.components.probe.ends
  ground:setActive(false)
  check.frames(30)
  check.ok(#ball.components.probe.ends > ends, "the ball is told that the contact ended")
  check.ok(ball.posY > 220 and crate.posY > 220, "nothing stands on a ground that is turned off")
  check.equal(ground.components.physics.body:get(), nil, "the ground's body is gone")

  -- What a script changes after the start reaches Box2D before the next step (DESIGN 11.4). Far beside the level, without
  -- gravity's help: a static body with a collider on a node under it.
  local holder = tree.newNode("Holder")
  holder.posX = 3000
  holder:addComponent("physics.body", { type = "static" })
  local part = tree.newNode("Part", holder)
  part:addComponent("onlr.shape", { width = 10, height = 10 })
  local collider = part:addComponent("physics.collider")
  check.frames(1)
  local x1 = assert(collider:get()):getBoundingBox()
  part.posX = 50
  check.frames(1)
  near(assert(collider:get()):getBoundingBox() - x1, 50, "a collider's node that moves under its body moves the fixture")
  local function width()
    local left, _, right = assert(collider:get()):getBoundingBox()
    return right - left
  end
  local before = width()
  part.components.onlr.shape.width = 30
  check.frames(1)
  near(width() - before, 20, "a shape that a script resizes collides at its new size")
  collider.friction = 0.9
  check.frames(1)
  near(assert(collider:get()):getFriction(), 0.9, "a collider's property that a script changes is set")
  local body = holder.components.physics.body
  body.gravityScale = 0
  body.type = "kinematic"
  check.frames(1)
  check.equal({ body:get():getGravityScale(), body:get():getType() }, { 0, "kinematic" }, "and a body's")
  local world = assert(tree.findComponent("physics.world"))
  local gravity = world.gravity
  world.gravity = { x = 10, y = 20 }
  check.frames(1)
  check.equal({ world:get():getGravity() }, { 10, 20 }, "a gravity that a script changes")
  world.gravity = gravity

  -- A chain may close into a loop: a line of three points is two edges open, and three as a loop.
  local function chainOf(loop)
    local node = tree.newNode("Chain", holder)
    node:addComponent("onlr.shape", { kind = "line", points = { { x = 0, y = 0 }, { x = 40, y = 0 }, { x = 20, y = 30 } } })
    local f = node:addComponent("physics.collider", { loop = loop })
    return assert(f:get()):getShape():getChildCount()
  end
  check.equal({ chainOf(false), chainOf(true) }, { 2, 3 }, "a chain's loop joins its last point to its first")

  -- Box2D's other joints, each between two bodies; a value that tunes one is set without making it again.
  local placed = 0
  local function jointOf(kind, values)
    -- each pair apart from the others, so they do not collide
    placed = placed + 1
    local a = tree.newNode("A" .. kind)
    a.posX, a.posY = 5000 + placed * 200, 0
    a:addComponent("physics.body", { type = "static" })
    local b = tree.newNode("B" .. kind)
    b.posX, b.posY = a.posX, 50
    b:addComponent("onlr.shape", { kind = "circle", radius = 5 })
    local other = b:addComponent("physics.body", { gravityScale = 0 })
    b:addComponent("physics.collider")
    values = values or {}
    values.kind, values.other = kind, other
    return a:addComponent("physics.joint", values)
  end
  for _, kind in ipairs({ "prismatic", "wheel", "friction", "motor", "pulley" }) do
    local joint = jointOf(kind)
    check.frames(1)
    check.equal(joint:get() and joint:get():getType(), kind, "a joint of kind " .. kind)
  end
  local slider = jointOf("prismatic", { motor = true, motorSpeed = 0, axis = { x = 0, y = 1 } })
  check.frames(1)
  local made = slider:get()
  slider.motorSpeed = 40
  check.frames(30)
  check.equal(slider:get(), made, "a tuned joint is not made again")
  near(assert(slider:get() --[[@as love.PrismaticJoint]]):getMotorSpeed(), 40, "its motor's new speed is set")
  check.ok(slider.other.node.posY > 55, "and slides the other body along the axis: " .. slider.other.node.posY)

  -- A mouse joint: its node needs no body, and pulls the other body, by where it grabbed it, towards where its node is.
  local dragged = tree.newNode("Dragged")
  dragged.posX, dragged.posY = 7000, 0
  dragged:addComponent("onlr.shape", { kind = "circle", radius = 5 })
  local draggedBody = dragged:addComponent("physics.body", { gravityScale = 0 })
  dragged:addComponent("physics.collider")
  local hand = tree.newNode("Hand")
  hand.posX, hand.posY = 7000, 0
  local grab = hand:addComponent("physics.joint", { kind = "mouse", other = draggedBody, maxForce = 100000 })
  check.frames(1)
  check.equal(grab:get() and grab:get():getType(), "mouse", "a mouse joint, on a node with no body")
  hand.posX, hand.posY = 7100, 40
  check.frames(90)
  near(dragged.posX, 7100, "the other body is pulled to where its node is")
  near(dragged.posY, 40, "on both axes")
  hand:destroy()
  check.frames(1)
  check.equal(#draggedBody.joints, 0, "a mouse joint that ends lets the body go")

  -- A kinematic body follows its node, which a script or a tween moves, and carries what stands on it.
  local platform = tree.newNode("Platform")
  platform.posX, platform.posY = 9000, 100
  platform:addComponent("onlr.shape", { width = 120, height = 10 })
  platform:addComponent("physics.body", { type = "kinematic" })
  platform:addComponent("physics.collider", { friction = 1 })
  local rider = tree.newNode("Rider")
  rider.posX, rider.posY = 9050, 85
  rider:addComponent("onlr.shape", { width = 10, height = 10 })
  rider:addComponent("physics.body")
  rider:addComponent("physics.collider", { friction = 1 })
  check.frames(60)
  local riderX, riderY = rider.posX, rider.posY
  for _ = 1, 60 do
    platform.posX = platform.posX + 1
    check.frames(1)
  end
  check.equal(platform.posX, 9060, "a kinematic body's node stays where it is moved")
  near(platform.components.physics.body:get():getX(), 9060, "and the body follows it")
  check.ok(rider.posX - riderX > 50, "and carries what stands on it: " .. (rider.posX - riderX))
  near(rider.posY, riderY, "which stays on it")

  -- A joint's node that moves under its body makes the joint again, at its new place.
  local pin = tree.newNode("Pin", holder)
  local swing = tree.newNode("Swinging")
  swing.posX, swing.posY = 3000, 40
  local swingBody = swing:addComponent("physics.body", { gravityScale = 0 })
  local hinge = pin:addComponent("physics.joint", { kind = "hinge", other = swingBody })
  check.frames(1)
  pin.posY = 20
  check.frames(1)
  local _, ay = assert(hinge:get()):getAnchors()
  near(ay, 20, "a joint's node that moves under its body moves the joint")

  -- Gear joint (DESIGN 11.4): couples two hinge or prismatic joints, with negative ratio reversing direction and live ratio tuning.
  local gearBase = tree.newNode("GearBase")
  gearBase.posX, gearBase.posY = 11000, 0
  gearBase:addComponent("physics.body", { type = "static" })
  local gearA = tree.newNode("GearA")
  gearA.posX, gearA.posY = 11000, 0
  gearA:addComponent("onlr.shape", { kind = "circle", radius = 20 })
  local bodyA = gearA:addComponent("physics.body", { gravityScale = 0 })
  gearA:addComponent("physics.collider")
  local gearB = tree.newNode("GearB")
  gearB.posX, gearB.posY = 11080, 0
  gearB:addComponent("onlr.shape", { kind = "circle", radius = 20 })
  local bodyB = gearB:addComponent("physics.body", { gravityScale = 0 })
  gearB:addComponent("physics.collider")
  local axleA = tree.newNode("AxleA", gearBase)
  local jointA = axleA:addComponent("physics.joint", { kind = "hinge", other = bodyA, motor = true, motorSpeed = 2, motorTorque = 50000 })
  local axleB = tree.newNode("AxleB", gearBase)
  axleB.posX = 80
  local jointB = axleB:addComponent("physics.joint", { kind = "hinge", other = bodyB })
  local gearNode = tree.newNode("GearLink")
  local gear = gearNode:addComponent("physics.joint", { kind = "gear", joint1 = jointA, joint2 = jointB, gearRatio = 2 })
  check.frames(1)
  check.equal(gear:get() and gear:get():getType(), "gear", "a gear joint runs on a node with no body")
  check.frames(30)
  -- Box2D gear constraint: angle1 + gearRatio * angle2 = const, so positive ratio turns B opposite to A at half speed.
  check.ok(gearA.rot > 0.5, "driven gear A turns clockwise: " .. gearA.rot)
  check.ok(gearB.rot < -0.2, "positive ratio turns coupled gear B counter-clockwise: " .. gearB.rot)
  near(gearA.rot + 2 * gearB.rot, 0, "ratio 2 keeps angleA + 2 * angleB near 0")
  -- Live gearRatio update via setRatio without recreating the joint, flipping direction with negative ratio.
  local beforeGearObj = gear:get()
  gear.gearRatio = -1
  check.frames(1)
  check.equal(gear:get(), beforeGearObj, "changing gear ratio tunes live without recreating the joint")
  check.equal((gear:get() --[[@as love.GearJoint]]):getRatio(), -1, "setRatio updates the gear ratio")
  local rotBStart = gearB.rot
  check.frames(25)
  check.ok(gearB.rot > rotBStart + 0.3, "negative ratio turns coupled gear B in the same direction as A")
  -- Disabling and re-enabling a target body destroys and recreates the gear joint cleanly.
  gearB:setActive(false)
  check.frames(1)
  check.equal(gear:get(), nil, "gear joint unjoins when a target body stops")
  gearB:setActive(true)
  check.frames(1)
  check.ok(gear:get() ~= nil and gear:get():getType() == "gear", "and rejoins when the target body returns")
  -- Gear joint linking a hinge and a prismatic joint (rack and pinion).
  local rack = tree.newNode("Rack")
  rack.posX, rack.posY = 11160, 0
  rack:addComponent("onlr.shape", { width = 20, height = 20 })
  local rackBody = rack:addComponent("physics.body", { gravityScale = 0 })
  rack:addComponent("physics.collider")
  local rail = tree.newNode("Rail", gearBase)
  rail.posX = 160
  local slideJoint = rail:addComponent("physics.joint", { kind = "prismatic", other = rackBody, axis = { x = 0, y = 1 } })
  local rackGearNode = tree.newNode("RackGear")
  local rackGear = rackGearNode:addComponent("physics.joint", { kind = "gear", joint1 = jointA, joint2 = slideJoint, gearRatio = 1 })
  check.frames(20)
  check.ok(rackGear:get() ~= nil and math.abs(rack.posY) > 10, "gear joint drives a prismatic slider from a hinge: " .. rack.posY)
  -- Invalid gear joint errors: missing target, non-hinge/prismatic target, and gearRatio 0.
  local badGear = tree.newNode("BadGear")
  check.fails(function()
    badGear:addComponent("physics.joint", { kind = "gear", joint1 = jointA })
  end, "needs two distinct hinge or prismatic joints", "gear joint without two targets fails clearly")
  local badGear2 = tree.newNode("BadGear2")
  local weldTarget = tree.newNode("WeldTarget", gearBase)
  local weldJ = weldTarget:addComponent("physics.joint", { kind = "weld", other = bodyA })
  check.fails(function()
    badGear2:addComponent("physics.joint", { kind = "gear", joint1 = jointA, joint2 = weldJ })
  end, "connects only hinge or prismatic joints", "gear joint on a weld joint fails clearly")
  local badGear3 = tree.newNode("BadGear3")
  check.fails(function()
    badGear3:addComponent("physics.joint", { kind = "gear", joint1 = jointA, joint2 = jointB, gearRatio = 0 })
  end, "gearRatio cannot be 0", "gear joint with gearRatio 0 fails clearly")
  -- Pulley ratio declares min = 0.01 (so Inspector and services keep it above 0) and fails clearly at runtime if set to 0.
  local ratioDecl
  for _, prop in ipairs(require("onlr.library.component").type("physics.joint").properties) do
    if prop.name == "ratio" then
      ratioDecl = prop.decl
    end
  end
  check.equal(ratioDecl and ratioDecl.options.min, 0.01, "pulley ratio declares min = 0.01")
  local badPulley = tree.newNode("BadPulley", gearBase)
  check.fails(function()
    badPulley:addComponent("physics.joint", { kind = "pulley", other = bodyA, ratio = 0 })
  end, "ratio must be above 0", "pulley joint rejects ratio 0 at runtime")
  badPulley:destroy()
  gearNode:destroy()
  rackGearNode:destroy()
  badGear:destroy()
  badGear2:destroy()
  badGear3:destroy()
  gearBase:destroy()
  gearA:destroy()
  gearB:destroy()
  rack:destroy()
  check.frames(1)

  -- Collision layers and the manifest's matrix collisions (DESIGN 3.2, 7.2, 11.4):
  -- player ignores bullet (symmetric), coin collides only with player (not enemy or bullet), and live changes apply before the next step.
  check.equal(onlr.layers.list(), { "default", "player", "enemy", "bullet", "coin" }, "layers.list returns manifest layers")
  check.equal({ onlr.layers.has("player"), onlr.layers.has("missing") }, { true, false }, "layers.has checks declared layers")
  check.equal({ onlr.layers.index("default"), onlr.layers.index("bullet") }, { 1, 4 }, "layers.index returns 1-based layer indices")
  check.equal({ onlr.layers.bit("default"), onlr.layers.bit("bullet") }, { 1, 8 }, "layers.bit returns single-bit category masks")
  check.equal({
    onlr.layers.get("collisions", "player", "bullet"),
    onlr.layers.get("collisions", "bullet", "player"),
    onlr.layers.get("collisions", "enemy", "bullet"),
  }, { false, false, true }, "collisions matrix is symmetric and defaults omitted pairs to true")
  -- a matrix of the game's own stays out of LÖVE's settings (DESIGN 3.1)
  local manifest = require("onlr.library.data").manifest() ---@type table
  manifest.sight = { player = { enemy = false } }
  local settings = { window = {}, console = false }
  onlr.conf(settings)
  manifest.sight = nil
  check.equal({ settings.sight == nil, settings.version }, { true, manifest.loveVersion }, "love.conf gets LÖVE's settings alone")

  local function makeLayerBox(name, x, y, layer, bodyType, sensor)
    local n = tree.newNode(name)
    n.posX, n.posY = x, y
    n:addComponent("onlr.shape", { width = 20, height = 20, origin = { x = 10, y = 10 } })
    n:addComponent("physics.body", { type = bodyType or "dynamic", gravityScale = 0 })
    n:addComponent("physics.collider", { layer = layer, sensor = sensor or false })
    n:addComponent("probe")
    return n
  end
  -- Bullet passes straight through Player (no blocking, no contact), while colliding with Enemy behind Player.
  local hero = makeLayerBox("LayerPlayer", 13000, 0, "player", "static")
  local foe = makeLayerBox("LayerEnemy", 13060, 0, "enemy", "static")
  local shot = makeLayerBox("LayerBullet", 12960, 0, "bullet", "dynamic")
  check.frames(1)
  local shotCat, shotMask, shotGroup = assert(shot.components.physics.collider:get()):getFilterData()
  check.equal({ shotCat, shotMask, shotGroup }, { onlr.layers.bit("bullet"), onlr.layers.mask("collisions", "bullet"), 0 },
    "physics.collider sets Box2D filter data from layer and collisions matrix")
  shot.components.physics.body:get():setLinearVelocity(300, 0)
  check.frames(25)
  check.equal(#hero.components.probe.hits, 0, "player and bullet do not collide or report contacts")
  check.ok(#foe.components.probe.hits > 0, "bullet collides with enemy behind player")
  check.ok(shot.posX > 13020 and shot.posX < 13050, "bullet passed through player and stopped at enemy: " .. shot.posX)

  -- Live layer change on a collider and live onlr.layers.set take effect before the next physics step.
  local coin = makeLayerBox("LayerCoin", 13200, 0, "coin", "static", true)
  local walker = makeLayerBox("LayerWalker", 13160, 0, "enemy", "dynamic")
  check.frames(1)
  walker.components.physics.body:get():setLinearVelocity(300, 0)
  check.frames(20)
  check.equal(#coin.components.probe.hits, 0, "enemy passes through coin with no contact")
  -- Switch walker to player layer and send it back through coin: now coin triggers contact without blocking.
  walker.components.physics.collider.layer = "player"
  walker.components.physics.body:get():setLinearVelocity(-300, 0)
  check.frames(25)
  check.ok(#coin.components.probe.hits > 0, "switching collider.layer to player triggers contact with coin")

  -- Runtime matrix toggle via onlr.layers.set updates existing fixtures live.
  onlr.layers.set("collisions", "player", "bullet", true)
  shot.posX, shot.posY = 12960, 0
  shot.components.physics.body:get():setLinearVelocity(300, 0)
  check.frames(20)
  check.ok(#hero.components.probe.hits > 0, "onlr.layers.set enables player/bullet collision live")
  onlr.layers.set("collisions", "player", "bullet", false)
  check.frames(1)

  -- Invalid layer name errors cleanly naming the component and node.
  local badLayer = tree.newNode("BadLayer")
  badLayer:addComponent("onlr.shape", { width = 10, height = 10 })
  badLayer:addComponent("physics.body", { type = "static" })
  check.fails(function()
    badLayer:addComponent("physics.collider", { layer = "nope" })
  end, "physics.collider on BadLayer: unknown layer \"nope\"", "unknown layer on physics.collider fails clearly")
  badLayer:destroy()
  hero:destroy()
  foe:destroy()
  shot:destroy()
  coin:destroy()
  walker:destroy()
  check.frames(1)

  -- Manifest validation for layers and matrices (temporarily overrides manifest.lua via data.texts, then restores).
  local data = require("onlr.library.data")
  local function checkBadManifest(lua, expected, label)
    data.texts["manifest.lua"] = lua
    data.forget("manifest.lua")
    local ok, err = pcall(onlr.layers.list)
    -- A second call before fixing the manifest must also fail (no partial state committed).
    local ok2, err2 = pcall(onlr.layers.list)
    data.texts["manifest.lua"] = nil
    data.forget("manifest.lua")
    check.ok(not ok and tostring(err):find(expected, 1, true) ~= nil, label .. ": " .. tostring(err))
    check.ok(not ok2 and tostring(err2):find(expected, 1, true) ~= nil, label .. " (second call): " .. tostring(err2))
  end
  checkBadManifest('return { format = 1, layers = {} }', "at least 1 layer", "empty layers fails")
  checkBadManifest(
    'return { format = 1, layers = { "a","b","c","d","e","f","g","h","i","j","k","l","m","n","o","p","q" } }',
    "at most 16 layers", "more than 16 layers fails")
  checkBadManifest('return { format = 1, layers = { "a", "a" } }', 'duplicate layer "a"', "duplicate layer fails")
  checkBadManifest('return { format = 1, layers = { "a" }, matrices = { collisions = { b = { a = false } } } }',
    'unknown layer "b"', "unknown layer in collisions fails")
  checkBadManifest(
    'return { format = 1, layers = { "a", "b" }, matrices = { collisions = { a = { b = false }, b = { a = true } } } }',
    "disagrees with", "contradicting symmetric collisions entries fail")
  checkBadManifest('return { format = 1, layers = { "a" }, matrices = { collisions = { a = { a = 1 } } } }',
    "must be true or false", "non-boolean matrix entry fails")
  checkBadManifest('return { format = 1, layers = { "a" }, matrices = { sight = { b = { a = false } } } }',
    'matrices.sight names unknown layer "b"', "a matrix that no package declares is checked too")
  checkBadManifest('return { format = 1, matrices = "collisions" }', "matrices must be a table", "matrices that are no table fail")

  -- Custom layer matrix registration (DESIGN 7.2): register sets symmetry once, errors on conflict, and errors name caller file/line.
  onlr.layers.register("customSym", { symmetric = true })
  onlr.layers.register("customSym", { symmetric = true }) -- idempotent re-register
  onlr.layers.set("customSym", "player", "enemy", false)
  check.equal({
    onlr.layers.get("customSym", "player", "enemy"),
    onlr.layers.get("customSym", "enemy", "player"),
  }, { false, false }, "registered symmetric custom matrix updates both directions")
  onlr.layers.set("customSym", "player", "enemy", true)
  onlr.layers.register("customDir", { symmetric = false })
  onlr.layers.set("customDir", "player", "enemy", false)
  check.equal({
    onlr.layers.get("customDir", "player", "enemy"),
    onlr.layers.get("customDir", "enemy", "player"),
  }, { false, true }, "registered directed custom matrix updates one direction")
  onlr.layers.set("customDir", "player", "enemy", true)
  check.fails(function()
    onlr.layers.register("customSym", { symmetric = false })
  end, "already registered as symmetric", "conflicting register symmetry fails")
  check.fails(function()
    onlr.layers.register("collisions", { symmetric = false })
  end, "already registered as symmetric", "a script cannot register a package's matrix as another kind")
  check.fails(function()
    onlr.layers.register("badOpts", { nope = true } --[[@as any]])
  end, 'unknown option "nope"', "unknown option in register fails")
  -- A matrix that nothing declares is a wrong name, and one that only the manifest names is directed until a script registers it.
  check.fails(function()
    onlr.layers.set("colisions", "player", "enemy", false)
  end, 'unknown layer matrix "colisions" (known: collisions, customDir, customSym)', "a matrix's wrong name is an error")
  data.forget("manifest.lua")
  data.texts["manifest.lua"] = 'return { format = 1, layers = { "player", "enemy" }, matrices = { sight = { player = { enemy = false } } } }'
  check.equal({ onlr.layers.get("sight", "player", "enemy"), onlr.layers.get("sight", "enemy", "player") }, { false, true },
    "a matrix of the manifest's alone is directed")
  check.fails(function()
    onlr.layers.register("sight", { symmetric = true })
  end, "already loaded as directed", "registering symmetric after directed load fails")
  data.texts["manifest.lua"] = nil
  data.forget("manifest.lua")
  -- Runtime errors report the caller's file and line instead of stripping location (error level 2/3).
  local function checkCallerLine(fn, label)
    local ok, err = pcall(fn)
    check.ok(not ok and tostring(err):find("test.lua:", 1, true) ~= nil, label .. ": " .. tostring(err))
  end
  checkCallerLine(function() onlr.layers.index("missingLayer") end, "layers.index reports caller file/line")
  checkCallerLine(function() onlr.layers.bit("missingLayer") end, "layers.bit reports caller file/line")
  checkCallerLine(function() onlr.layers.mask("", "player") end, "layers.mask reports caller file/line")
  checkCallerLine(function() onlr.layers.get("collisions", "missingLayer", "player") end, "layers.get reports caller file/line")
  checkCallerLine(function()
    local bad ---@type any
    bad = "yes"
    onlr.layers.set("collisions", "player", "enemy", bad)
  end, "layers.set reports caller file/line")
  checkCallerLine(function() onlr.layers.version("") end, "layers.version reports caller file/line")

  -- Gear joint syncs via physics.world even when held1's body is paused, and drawMarks handles joint1 == nil cleanly.
  local gAnc = tree.newNode("GearAnchorP2")
  gAnc:addComponent("physics.body", { type = "static" })
  local gA = tree.newNode("GearAP2")
  gA:addComponent("onlr.shape", { kind = "circle", radius = 8 })
  local gBodyA = gA:addComponent("physics.body", { type = "dynamic" })
  gA:addComponent("physics.collider")
  local pinA = tree.newNode("PinAP2", gAnc)
  local jA = pinA:addComponent("physics.joint", { kind = "hinge", other = gBodyA })
  local gB = tree.newNode("GearBP2")
  gB:addComponent("onlr.shape", { kind = "circle", radius = 8 })
  local gBodyB = gB:addComponent("physics.body", { type = "dynamic" })
  gB:addComponent("physics.collider")
  local pinB = tree.newNode("PinBP2", gAnc)
  local jB = pinB:addComponent("physics.joint", { kind = "hinge", other = gBodyB })
  local gNode = tree.newNode("GearP2")
  local gear = gNode:addComponent("physics.joint", { kind = "gear", joint1 = jA, joint2 = jB, gearRatio = 1 })
  check.frames(2)
  check.ok(gear:get() ~= nil, "gear joint created")
  gAnc:setPaused(true)
  gear.gearRatio = -2
  check.frames(2)
  check.equal((gear:get() --[[@as love.GearJoint]]):getRatio(), -2,
    "gear joint syncs ratio via physics.world even while target joint's body is paused")
  gAnc:setPaused(false)
  -- drawMarks with joint1 == nil and joint2 ~= nil must not skip joint2 or error.
  local savedJ1 = gear.joint1
  gear.joint1 = nil
  local drawnLines = 0
  local origLine = love.graphics.line
  love.graphics.line = function(...)
    drawnLines = drawnLines + 1
  end
  gear:drawMarks(true)
  love.graphics.line = origLine
  gear.joint1 = savedJ1
  check.equal(drawnLines, 1, "gear drawMarks draws joint2 even when joint1 is nil")
  gNode:destroy()
  gB:destroy()
  gA:destroy()
  gAnc:destroy()
  check.frames(1)

  -- A joint created while a kinematic body is moving anchors at the body's local node position, not one step behind.
  local kin = tree.newNode("MovingKin")
  kin.posX, kin.posY = 12000, 100
  local kinBody = kin:addComponent("physics.body", { type = "kinematic" })
  local hang = tree.newNode("MovingHang")
  hang.posX, hang.posY = 12050, 100
  hang:addComponent("onlr.shape", { kind = "circle", radius = 6 })
  local hangBody = hang:addComponent("physics.body", { type = "dynamic", gravityScale = 0 })
  hang:addComponent("physics.collider")
  check.frames(1)
  -- Move the kinematic node before Box2D steps, then attach a hinge joint at the kinematic node's origin.
  kin.posX = 12050
  local kinJoint = kin:addComponent("physics.joint", { kind = "hinge", other = hangBody })
  check.frames(2)
  local ax1, ay1 = assert(kinJoint:get()):getAnchors()
  check.ok(math.abs(ax1 - 12050) < 0.5 and math.abs(ay1 - 100) < 0.5,
    ("joint on moving kinematic body keeps exact anchor (got %.2f, %.2f)"):format(ax1, ay1))
  kin:destroy()
  hang:destroy()
  check.frames(1)

  -- A body in a tree without a physics.world is an error that names it, as a missing need is: the game adds none (DESIGN 6.6,
  -- 11.4). The tree here finds none for a moment, as a tree without one would.
  local findComponent = tree.findComponent
  tree.findComponent = function() end
  local loose = tree.newNode("Loose")
  local ok, err = pcall(loose.addComponent, loose, "physics.body")
  tree.findComponent = findComponent
  check.ok(not ok and tostring(err):find("physics.body on Loose finds no physics.world: add one to a node, such as the root node", 1, true),
    "a body without a world: " .. tostring(err))
  loose:destroy()
  check.frames(1)
end)
