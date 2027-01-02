-- Checks both runners through the link: every message of DESIGN 12.2's tables.
local check = require("check")
local editor = require("editor")
local socket = require("socket")

-- A frame's pixel, as OpenECS's images hold it: blue, green, red and alpha.
local function pixel(block, width, x, y)
  local i = (y * width + x) * 4
  return ("%d %d %d %d"):format(block:byte(i + 1, i + 4))
end

-- A node's bounds in a bounds message: in all of them, or in those that a change moved (DESIGN 12.3).
local function nodeOf(bounds, path)
  for _, node in ipairs(bounds.nodes or bounds.changed) do
    if node.path == path then
      return node
    end
  end
end

local function preview()
  local runner = editor.start("coinrun", "preview")
  -- The link's first message gives the token that the editor gave the runner, and its process, whose memory the frames name.
  local token = runner.receive()
  check.equal({ token and token.type, token and token.token }, { "token", runner.token }, "the link's first message is the runner's token")
  check.ok(token and type(token.pid) == "number", "the token names the runner's process")
  local hello = runner.expect("hello")
  check.equal(hello and hello.mode, "preview", "the preview says hello")

  -- A view: which node file to draw, from where, and at what size. The preview answers with a frame, then all the bounds (DESIGN 12.4).
  runner.send({ type = "view", id = 1, path = "nodes/level.lua", x = 0, y = 500, zoom = 1, width = 320, height = 180 })
  local frame, block = runner.expect("frame")
  local bounds = assert(runner.expect("bounds"), "no bounds")
  check.ok(bounds.nodes and not bounds.changed, "a view of a file that loads gets all the bounds")
  check.equal({ frame.view, frame.width, frame.height, #block }, { 1, 320, 180, 320 * 180 * 4 }, "a frame of the view's size")
  check.equal(pixel(block, 320, 10, 150), "76 153 51 255", "the ground, with red and blue swapped")
  check.equal(pixel(block, 320, 110, 10), "230 128 77 255", "the player's sprite")
  check.equal(pixel(block, 320, 10, 10), "0 0 0 0", "the view is clear where nothing draws")

  -- Bounds: each node's rectangle in its own space, with its place in the world, by its path of ids.
  local playerNode = assert(nodeOf(bounds, "k3f9pl"), "the player's bounds")
  check.equal({ playerNode.name, playerNode.parent, playerNode.rect, playerNode.place[5], playerNode.place[6] },
    { "Player", "w0r1dn", { 0, 0, 32, 48 }, 100, 500 }, "a node's bounds and place")
  local bigCoin = assert(nodeOf(bounds, "t1r6bz"), "an instance's first node is named by the instance's id")
  check.equal({ bigCoin.name, bigCoin.place[1], bigCoin.file }, { "Big coin", 2, "nodes/coin.lua" }, "an instance's node, from its base")
  check.equal(assert(nodeOf(bounds, "t1r6bz/g1nt4k")).active, false, "a node inside an instance, turned off")
  check.equal(assert(nodeOf(bounds, "f7ag2e")).file, "nodes/level.lua", "a node that the instance adds is the level's")
  check.equal(assert(nodeOf(bounds, "s9c0re")).rect ~= nil, true, "a text has bounds")
  check.equal(assert(nodeOf(bounds, "l3v1q0")).rect, nil, "a node that shows nothing has none")

  -- The frames' pixels lie in memory that the preview shares (DESIGN 12.4).
  check.ok(frame.memory and runner.memoryFrames == 1, "the frame came through memory")
  -- The preview draws the next frame while the editor shows the last, and no more: two are on their way at most.
  runner.send({ type = "view", id = 1, x = 5 })
  frame = runner.expect("frame")
  check.equal({ frame and frame.x, frame and frame.slot }, { 5, 1 }, "a second frame, in memory's second slot, before the first was shown")
  runner.send({ type = "view", id = 1, x = 10 })
  check.equal(runner.expect("frame", 0.3), nil, "no third frame before the first was shown")
  runner.send({ type = "shown", id = 1 })
  frame, block = runner.expect("frame")
  check.equal({ frame.x, frame.slot }, { 10, 0 }, "the third goes in the first's slot, when the first was shown")
  check.equal(pixel(block, 320, 100, 10), "230 128 77 255", "the view moved")
  runner.send({ type = "shown", id = 1 })

  -- A change: one edit of a node, such as a move. The bounds of the node and of those under it follow the frame (DESIGN 12.3).
  runner.send({ type = "change", path = "nodes/level.lua", node = "k3f9pl", fields = { posX = 200, name = "Hero" } })
  runner.send({ type = "shown", id = 1 })
  frame, block = runner.expect("frame")
  bounds = assert(runner.expect("bounds"), "no bounds after a change")
  check.ok(bounds.changed and not bounds.nodes, "a change sends only the bounds that it changed")
  check.equal(nodeOf(bounds, "s9c0re"), nil, "a node that the change did not move is not sent")
  playerNode = assert(nodeOf(bounds, "k3f9pl"))
  check.equal({ playerNode.name, playerNode.place[5] }, { "Hero", 200 }, "the changed node")
  check.equal({ pixel(block, 320, 200, 10), pixel(block, 320, 100, 10) }, { "230 128 77 255", "0 0 0 0" }, "the node moved in the frame")
  -- The shadow is the player's child, so it moved with it.
  check.equal(assert(nodeOf(bounds, "p7c2sh")).place[5], 200, "a child moves with its parent")

  -- A file: a node file as the editor holds it, saved or not, read in place of the project's file.
  runner.send({ type = "file", path = "nodes/unsaved.lua" }, [[
    return {
      format = 1,
      id = "uns4v3",
      name = "Unsaved",
      components = { onlr = { paint = { color = { 1, 0, 0, 1 } }, shape = { height = 20, width = 20 } } },
    }
  ]])
  runner.send({ type = "view", id = 2, path = "nodes/unsaved.lua", x = 0, y = 0, zoom = 2, width = 64, height = 64 })
  local second
  repeat
    second, block = runner.expect("frame")
  until not second or second.view == 2
  check.equal({ pixel(block, 64, 30, 30), pixel(block, 64, 50, 50) }, { "0 0 255 255", "0 0 0 0" }, "an unsaved file, zoomed")
  runner.send({ type = "shown", id = 2 })

  -- A file that does not load: the view's error names it, and the preview goes on.
  runner.send({ type = "file", path = "nodes/unsaved.lua" }, "return {")
  local err = assert(runner.expect("error"), "no error")
  check.equal({ err.view, err.file }, { 2, "nodes/unsaved.lua" }, "the error of a file that does not load")

  -- A draw error in one view reports to that view without ending the preview for other views.
  runner.send({ type = "file", path = "nodes/unsaved.lua" }, [[
    return {
      format = 1,
      id = "uns4v3",
      name = "Unsaved",
      components = { onlr = { paint = { color = { 1, 0, 0, 1 } }, shape = { height = 20, width = 20 } } },
    }
  ]])
  repeat
    second = runner.expect("frame")
  until not second or second.view == 2
  runner.send({ type = "shown", id = 2 })
  runner.send({ type = "change", path = "nodes/unsaved.lua", node = "uns4v3", fields = { posX = "bad" } })
  local drawErr = assert(runner.expect("error"), "no error from bad view transform")
  check.equal({ drawErr.view, drawErr.file }, { 2, "nodes/unsaved.lua" }, "the view error names the failing view")
  runner.send({ type = "view", id = 2, closed = true })
  runner.send({ type = "view", id = 1, x = 10 })
  local alive = assert(runner.expect("frame"), "preview stayed alive for other view")
  check.equal(alive.view, 1, "view 1 still receives frames")
  runner.send({ type = "shown", id = 1 })

  -- A question: what a component type declares, in its order, and the types that it needs.
  runner.send({ type = "question", name = "player" })
  local answer = assert(runner.expect("answer"), "no answer")
  local names, kinds = {}, {}
  for i, p in ipairs(answer.properties) do
    names[i], kinds[i] = p.name, p.kind
  end
  check.equal(names, { "speed", "jumpSound", "startFacing", "jump", "footsteps" }, "the properties, in their order")
  check.equal(kinds, { "number", "sound", "choice", "group", "list" }, "their kinds")
  check.equal({ answer.properties[1].default, answer.properties[1].options.min, answer.properties[3].options.choices },
    { 200, 0, { "left", "right" } }, "defaults and options")
  check.equal({ answer.properties[4].fields[1].name, answer.properties[5].item.kind }, { "height", "sound" }, "a group's fields and a list's kind")
  check.equal({ answer.needs, answer.file }, { { { types = { "bump.body" }, where = "node" } }, "components/player.lua" }, "the types that it needs")
  check.equal(answer.description, "The playable character.", "the type description")
  runner.send({ type = "question", name = "nothing" })
  answer = assert(runner.expect("answer"))
  check.ok(answer.error and answer.error:find("no component type nothing", 1, true), "why a type does not load")

  -- The types of blocks, and a graph's built code from the text that the editor holds, with each line's block (DESIGN 6.8).
  runner.send({ type = "question", blocks = true })
  local blocks = assert(runner.expect("blocksAnswer"), "no types of blocks")
  check.equal(blocks.types["math.add"] and blocks.types["math.add"].label, "Add", "the types of blocks, by their full names")
  local function graphText(second)
    return ([[return { format = 1, blocks = {
      { id = "aaaaaa", type = "math.add", x = 0, y = 0, values = { a = 1, b = 2 } },
      { id = "bbbbbb", type = "%s", x = 0, y = 0, inputs = { %s = "aaaaaa.result" } } } }]]):format(second[1], second[2])
  end
  runner.send({ type = "question", build = "ira-scripts/sum.lua", kind = "script" }, graphText({ "math.multiply", "a" }))
  local built = assert(runner.expect("buildAnswer"), "no built code")
  check.equal({ built.path, built.code, built.lines, built.error },
    { "ira-scripts/sum.lua", "local add = 1 + 2\nlocal multiply = add * 1", { "aaaaaa", "bbbbbb" }, nil }, "a graph's built code")
  -- a number into not, which takes a toggle
  runner.send({ type = "question", build = "ira-scripts/sum.lua", kind = "script" }, graphText({ "math.not", "value" }))
  built = assert(runner.expect("buildAnswer"))
  check.equal(built.error and built.error.block, "bbbbbb", "a graph that cannot be built names its block")
  runner.send({ type = "question", build = "ira-scripts/gone.lua" })
  built = assert(runner.expect("buildAnswer"))
  check.ok(built.error and built.error.message:find("no such file", 1, true), "a graph's file that is not there")

  -- Reload: a file that is not Lua changed, so the views are made and drawn again.
  runner.send({ type = "shown", id = 1 })
  runner.send({ type = "reload", path = "images/player.png" })
  frame, block = runner.expect("frame")
  check.equal(pixel(block, 320, 100, 10), "230 128 77 255", "after a reload, the view shows the file again")

  -- Stop ends the preview.
  runner.send({ type = "stop" })
  check.equal(runner.stopped(), true, "the preview ends")
end

-- A drawEditor that fails marks its node, and the rest draws on (DESIGN 6.5).
local function brokenView()
  local runner = editor.start("drawing", "preview")
  runner.send({ type = "view", id = 1, path = "nodes/broken.lua", x = 0, y = 0, zoom = 1, width = 32, height = 32 })
  local frame, block = runner.expect("frame")
  check.equal(frame and pixel(block, 32, 20, 20), "0 255 0 255", "the rest draws on")
  check.equal(pixel(block, 32, 2, 2), "0 0 0 0", "a colour that a drawEditor sets does not reach the next")
  local bounds = assert(runner.expect("bounds", 1) or (function()
    runner.send({ type = "change", path = "nodes/broken.lua", node = "br0k3n", fields = {} })
    return runner.expect("bounds")
  end)(), "no bounds")
  local node = assert(nodeOf(bounds, "br0k3n"))
  check.ok(node.errors and node.errors[1]:find("it fails", 1, true), "the node is marked with the error")
  local second = assert(nodeOf(bounds, "br0k32")).errors
  check.ok(second and second[1]:find("changes nothing in the node view", 1, true),
    "the engine's functions that change the tree change nothing there")
  runner.send({ type = "stop" })
  runner.stopped()
end

-- A view draws only the nodes whose bounds are in it; a chosen node, and a node with no bounds, always draw (DESIGN 12.4).
local function outOfView()
  local runner = editor.start("drawing", "preview")
  runner.send({ type = "view", id = 1, path = "nodes/elsewhere.lua", x = 0, y = 0, zoom = 1, width = 32, height = 32 })
  local frame, block = runner.expect("frame")
  check.equal(frame and pixel(block, 32, 1, 1), "0 0 0 0", "a node whose bounds are out of the view does not draw")
  check.equal(pixel(block, 32, 17, 17), "255 0 0 255", "a node with no bounds draws")
  runner.send({ type = "shown", id = 1 })
  runner.send({ type = "view", id = 1, chosen = { "e1sewh" } })
  frame, block = runner.expect("frame")
  check.equal(frame and pixel(block, 32, 1, 1), "255 0 0 255", "a chosen node draws")
  runner.send({ type = "stop" })
  runner.stopped()
end

-- Unchosen emitters' particles that fly past their node's shape stay visible when the shape leaves the view, while selection bounds stay
-- tight on the shape and emitters far outside particle reach are still culled (DESIGN 6.5, 12.4).
local function particleCullingView()
  local runner = editor.start("particles", "preview")
  runner.send({ type = "file", path = "nodes/fly.lua" }, [[
    return {
      format = 1,
      id = "f1y000",
      name = "Fly",
      children = {
        {
          id = "em1t00",
          name = "Jet",
          components = {
            onlr = { shape = { width = 16, height = 16 } },
            particles = {
              emitter = {
                area = "uniform",
                emission = { rate = 200, particleLifetime = { min = 1, max = 1 } },
                motion = { direction = 0, spread = 0, speed = { min = 250, max = 250 } },
              },
            },
          },
        },
      },
    }
  ]])
  -- View starts at x = 150 (134 px past the 16x16 shape, well beyond the 64 px margin), with Jet unchosen
  runner.send({ type = "view", id = 1, path = "nodes/fly.lua", x = 150, y = -20, zoom = 1, width = 80, height = 60 })
  local frame, block = runner.expect("frame", 10)
  local bounds = assert(runner.expect("bounds", 10), "no bounds for particle culling test")
  check.equal(assert(nodeOf(bounds, "em1t00")).rect, { 0, 0, 16, 16 }, "selection bounds stay tight on the emitter's shape")
  local lit = 0
  if frame and block then
    for i = 4, #block, 4 do
      if block:byte(i) > 0 then
        lit = lit + 1
      end
    end
  end
  check.ok(lit > 20, "unchosen emitter's particles draw past its off-screen shape: lit pixels = " .. lit)
  runner.send({ type = "shown", id = 1 })
  -- Panning far past particle reach (x = 500 > 250 + 64) still culls the emitter cleanly
  runner.send({ type = "view", id = 1, x = 500 })
  frame, block = runner.expect("frame", 10)
  local farLit = 0
  if frame and block then
    for i = 4, #block, 4 do
      if block:byte(i) > 0 then
        farLit = farLit + 1
      end
    end
  end
  check.equal(farLit, 0, "emitter far beyond particle reach is still culled")
  runner.send({ type = "stop" })
  runner.stopped()
end

-- An editor that stops reading, here during a frame larger than the system holds of a connection, breaks nothing: the runner
-- keeps the rest and sends it at its next frames, and the link goes on (DESIGN 12.2).
local function slowEditor()
  local runner = editor.start("coinrun", "preview")
  assert(runner.expect("hello"), "no hello")
  -- an editor that cannot open the memory turns it off, and the frames come through the link (DESIGN 12.4)
  runner.send({ type = "memory", ok = false })
  runner.send({ type = "view", id = 1, path = "nodes/level.lua", x = 0, y = 0, zoom = 1, width = 2000, height = 2000 })
  -- longer than a send could wait before
  socket.sleep(6)
  local frame, block = runner.expect("frame", 10)
  check.equal(frame and #block, 2000 * 2000 * 4, "the whole frame arrives after the editor read nothing for six seconds")
  check.equal(frame.memory, nil, "through the link, as the editor turned memory off")
  runner.send({ type = "shown", id = 1 })
  runner.send({ type = "view", id = 1, width = 32, height = 32 })
  frame, block = runner.expect("frame")
  check.equal(frame and #block, 32 * 32 * 4, "and the link goes on")
  runner.send({ type = "stop" })
  runner.stopped()
end

-- A view made again forgets its old nodes and their components (DESIGN 12.3): samples/life's alive counts, in each loadEditor,
-- the components of its type that are still alive, and says it as its node's error.
local function keptView()
  local runner = editor.start("life", "preview")
  local text = [[return { format = 1, id = "al1ve0", name = "Alive", components = { alive = {} } }]]
  runner.send({ type = "view", id = 1, path = "nodes/alive.lua", x = 0, y = 0, zoom = 1, width = 16, height = 16 })
  local said = {}
  for i = 1, 4 do
    runner.expect("frame")
    local bounds = assert(runner.expect("bounds"), "no bounds")
    said[i] = assert(nodeOf(bounds, "al1ve0")).errors[1]
    runner.send({ type = "shown", id = 1 })
    runner.send({ type = "file", path = "nodes/alive.lua" }, text)
  end
  check.equal(said, { "0 alive", "0 alive", "0 alive", "0 alive" }, "a view made again keeps none of its old components")
  runner.send({ type = "stop" })
  runner.stopped()
end

-- loadEditor: the preview calls it once a node's components are made, and after each change of their values (DESIGN 6.5).
-- onlr.animation's sets the sprite's quad to the first frame of the animation that plays first, so the view shows that frame.
local function animationView()
  local runner = editor.start("animation", "preview")
  runner.send({ type = "view", id = 1, path = "nodes/start.lua", x = 0, y = 0, zoom = 1, width = 160, height = 120 })
  runner.expect("frame")
  local bounds = assert(runner.expect("bounds"), "no bounds")
  check.equal(assert(nodeOf(bounds, "r0ller")).rect, { -8, -8, 16, 16 }, "the roller shows one frame, not the whole sheet")
  runner.send({ type = "shown", id = 1 })
  runner.send({ type = "change", path = "nodes/start.lua", node = "r0ller", values = { ["onlr.animation"] = { grid = { frameWidth = 8 } } } })
  runner.expect("frame")
  bounds = assert(runner.expect("bounds"), "no bounds after a change")
  check.equal(assert(nodeOf(bounds, "r0ller")).rect, { -8, -8, 8, 16 }, "a changed value makes the frames again")

  -- updateEditor: a chosen node moves, so frames come without a change, and stop when it is not chosen (DESIGN 6.5)
  runner.send({ type = "shown", id = 1 })
  runner.send({ type = "view", id = 1, chosen = { "r0ller" } })
  local frames, pictures = 0, {}
  local started = love.timer.getTime()
  while love.timer.getTime() - started < 1 do
    local _, block = runner.expect("frame", 0.5)
    if block then
      frames = frames + 1
      pictures[block] = true
      runner.send({ type = "shown", id = 1 })
    end
  end
  local different = 0
  for _ in pairs(pictures) do
    different = different + 1
  end
  check.ok(frames >= 10, "a chosen animation moves: " .. frames .. " frames in a second")
  check.ok(different >= 4, "through its frames: " .. different .. " pictures")
  check.ok(frames <= 32, "at most 30 frames a second: " .. frames)
  runner.send({ type = "view", id = 1, chosen = {} })
  -- the frames on their way when the choice changed come still
  local late = 0
  while runner.expect("frame", 0.3) and late < 5 do
    late = late + 1
    runner.send({ type = "shown", id = 1 })
  end
  check.ok(late < 5, "and stops when it is not chosen")
  runner.send({ type = "stop" })
  runner.stopped()
end

-- resetEditor: what updateEditor moved is back at its place once its node is not chosen (DESIGN 6.5), as the next bounds say. The preview calls
-- it only after an updateEditor, so samples/life's sway, which would fail without one, leaves a node that was never chosen alone.
local function swayView()
  local runner = editor.start("life", "preview")
  runner.send({ type = "file", path = "nodes/sway.lua" }, [[return { format = 1, id = "sway00", name = "Sway", children = {
    { id = "moves0", name = "Moves", posX = 10, components = { sway = {} } },
    { id = "fails0", name = "Fails", posX = 20, components = { sway = { fails = true } } },
  } }]])
  runner.send({ type = "view", id = 1, path = "nodes/sway.lua", x = 0, y = 0, zoom = 1, width = 16, height = 16 })
  runner.expect("frame")
  local bounds = assert(runner.expect("bounds"), "no bounds")
  check.equal(assert(nodeOf(bounds, "moves0")).place[5], 10, "the node is at its place")
  runner.send({ type = "shown", id = 1 })
  runner.send({ type = "view", id = 1, chosen = { "moves0", "fails0" } })
  local frames = 0
  while frames < 5 and runner.expect("frame", 1) do
    frames = frames + 1
    runner.send({ type = "shown", id = 1 })
  end
  check.equal(frames, 5, "a chosen node moves")
  runner.send({ type = "view", id = 1, chosen = {} })
  while runner.expect("frame", 0.3) do
    runner.send({ type = "shown", id = 1 })
  end
  runner.send({ type = "view", id = 1, fresh = true })
  bounds = assert(runner.expect("bounds"), "no bounds after the choice went")
  while bounds.changed do
    bounds = assert(runner.expect("bounds"), "no bounds of every node")
  end
  check.equal(assert(nodeOf(bounds, "moves0")).place[5], 10, "resetEditor puts it back")
  check.equal(assert(nodeOf(bounds, "moves0")).errors, nil, "and says nothing")
  check.equal(assert(nodeOf(bounds, "fails0")).errors, { "sway cannot put it back" }, "one that fails marks its node")
  runner.send({ type = "stop" })
  runner.stopped()
end

local function game()
  -- Play this node: the node file runs as the root, under the top node.
  local runner = editor.start("coinrun", "game", "--onlr-start=nodes/win.lua")
  local hello = runner.expect("hello")
  check.equal(hello and hello.mode, "game", "the game says hello")

  -- Stats: twice a second, the frames a second and the time of update and draw in a frame, in milliseconds.
  local stats = assert(runner.expect("stats", 2), "no stats")
  check.equal({ type(stats.fps), type(stats.update), type(stats.draw) }, { "number", "number", "number" }, "the stats are numbers")
  check.equal(stats.update >= 0 and stats.draw >= 0, true, "the times are not negative")

  -- Watch: the running tree, each node with a number.
  runner.send({ type = "watch", tree = true })
  local tree = assert(runner.expect("tree"), "no tree")
  local byName = {}
  for _, node in ipairs(tree.nodes) do
    byName[node.name] = node
  end
  check.equal({ tree.nodes[1].name, byName.Win.root, byName.Win.parent, byName.Music.components },
    { "Game", true, tree.nodes[1].n, { "music" } }, "the running tree")

  -- Values: the watched nodes' places and their components' values, a reference as what it names.
  runner.send({ type = "watch", tree = true, nodes = { byName.Win.n, byName.Music.n } })
  local values = assert(runner.expect("values"), "no values")
  local win, music = values.nodes[1], values.nodes[2]
  check.equal({ win.posX, win.components.counter.prefix, win.components["onlr.text"].text },
    { 560, "You win! Coins: ", "You win! Coins: 0" }, "a running node's values")
  check.equal({ win.components["onlr.text"].font, music.components.music.track }, { { size = 24 }, "sounds/theme.wav" },
    "a font and a sound, as what they name")
  check.equal(win.order, { "onlr.text", "counter" }, "its components' types, in the order that they run in")

  -- A running change: a new value for a running node.
  runner.send({ type = "set", node = byName.Win.n, field = "posX", value = 5 })
  runner.send({ type = "set", node = byName.Win.n, component = "counter", path = { "prefix" }, value = "X" })
  local changed
  for _ = 1, 10 do
    values = assert(runner.expect("values"))
    changed = values.nodes[1]
    if changed.components["onlr.text"].text == "X0" then
      break
    end
  end
  check.equal({ changed.posX, changed.components["onlr.text"].text }, { 5, "X0" }, "the game runs on with the new values")
  runner.send({ type = "set", node = byName.Win.n, component = "onlr.text", path = { "enabled" }, value = false })

  -- Pause stops the game: the counter no longer writes the text. Step runs one frame.
  runner.send({ type = "pause" })
  runner.send({ type = "set", node = byName.Win.n, component = "counter", path = { "prefix" }, value = "Y" })
  local text
  for _ = 1, 5 do
    values = assert(runner.expect("values"))
    text = values.nodes[1].components["onlr.text"].text
  end
  check.equal({ text, values.nodes[1].components["onlr.text"].enabled }, { "X0", false }, "paused: nothing updates")
  runner.send({ type = "step" })
  for _ = 1, 10 do
    values = assert(runner.expect("values"))
    text = values.nodes[1].components["onlr.text"].text
    if text == "Y0" then
      break
    end
  end
  check.equal(text, "Y0", "a step runs one frame")
  runner.send({ type = "resume" })

  -- The tree is sent again when it changes: turning a node off changes it.
  runner.expect("tree", 0.5)
  runner.send({ type = "set", node = byName.Win.n, field = "active", value = false })
  tree = assert(runner.expect("tree", 2), "the tree after a change")
  check.equal(runner.expect("tree", 0.6), nil, "a tree that did not change is not sent again")
  -- A name is a field, which a script sets: the tree is sent again with it.
  runner.send({ type = "set", node = byName.Win.n, field = "name", value = "Won" })
  tree = assert(runner.expect("tree", 2), "the tree after a rename")
  local named = false
  for _, node in ipairs(tree.nodes) do
    named = named or (node.n == byName.Win.n and node.name == "Won")
  end
  check.ok(named, "the tree holds the new name")
  runner.send({ type = "watch" })

  -- A view of the running game sends the bounds of the nodes in it, and of the nodes above them, not of the others (DESIGN 12.6):
  -- all of them with its first frame, as nodes, and then those that changed, as changed, with the order of all, as order, when it
  -- changed.
  local function has(list, n, key)
    for _, item in ipairs(list or {}) do
      if (key and item[key] or item) == tostring(n) then
        return true
      end
    end
    return false
  end
  local function sent(bounds, n)
    return has(bounds.nodes, n, "path") or has(bounds.order, n)
  end
  runner.send({ type = "view", id = 1, x = -1000, y = -1000, zoom = 1, width = 50, height = 50, chosen = {} })
  runner.expect("frame")
  local far = assert(runner.expect("bounds"), "no bounds of a view of the running game")
  check.equal(sent(far, byName.Win.n), false, "a node out of the view is not sent")
  -- Win, which the test moved to 5, 340 above; a frame drawn before the view moved may still come
  runner.send({ type = "view", id = 1, x = 0, y = 300, width = 200, height = 100 })
  local near
  repeat
    runner.send({ type = "shown", id = 1 })
    local frame = assert(runner.expect("frame"), "no frame of the moved view")
    near = assert(runner.expect("bounds"), "no bounds of the moved view")
  until frame.y == 300
  check.equal({ sent(near, byName.Win.n), sent(near, tree.nodes[1].n) }, { true, true }, "a node in the view is sent, and the node above it")
  check.equal({ near.nodes, has(near.changed, byName.Win.n, "path") }, { nil, true }, "the node that came into the view is sent as changed")
  -- each as a record of numbers in the message's block, which the editor reads back
  local win
  for _, node in ipairs(near.changed) do
    win = node.path == tostring(byName.Win.n) and node or win
  end
  check.equal({ win.place[5], win.place[6], win.rect, win.posX, win.parent ~= nil }, { 5, 340, { 0, 0, 30, 28 }, 5, true },
    "a record holds the node's place, its bounds, its fields and its parent")
  runner.send({ type = "shown", id = 1 })
  runner.expect("frame")
  local again = assert(runner.expect("bounds"))
  check.equal({ again.nodes, again.order, has(again.changed, tree.nodes[1].n, "path") }, { nil, nil, false },
    "a node that did not move is not sent again, nor the order that did not change")
  -- an editor that lacks some asks them all again
  runner.send({ type = "view", id = 1, fresh = true })
  repeat
    runner.send({ type = "shown", id = 1 })
    runner.expect("frame")
    again = assert(runner.expect("bounds"))
  until again.nodes
  check.ok(has(again.nodes, tree.nodes[1].n, "path"), "fresh: all the bounds again")
  -- a view that grows a little keeps its memory, which has room to grow, as at each step of a divider's drag; one that outgrows it gets
  -- new memory (DESIGN 12.4)
  -- its frames take the memory's two slots in turn, and how many it draws before it reads the new size is chance, so it is asked until
  -- one of that size is in the slot
  local function frameOf(width, height, slot)
    runner.send({ type = "view", id = 1, width = width, height = height })
    local frame
    repeat
      runner.send({ type = "shown", id = 1 })
      frame = assert(runner.expect("frame"), "no frame of the resized view")
    until frame.width == width and frame.height == height and frame.slot == slot
    return frame
  end
  local first = frameOf(200, 100, 0)
  -- each slot starts at a fixed place of the memory, whatever the frame's size, so a smaller frame in the second slot never writes over
  -- a larger one in the first, still on its way (DESIGN 12.4)
  local grown = frameOf(210, 110, 1)
  local outgrown = frameOf(400, 300, 0)
  check.equal({ grown.memory == first.memory, outgrown.memory ~= first.memory, first.memorySize >= 200 * 100 * 4 * 2 * 1.5 },
    { true, true, true }, "memory kept while the frames fit, and made again when they outgrow it")
  check.equal(grown.memorySize, first.memorySize, "the grown frame, in the second slot, is in a memory of the same size")
  runner.send({ type = "view", id = 1, closed = true })

  -- Stop ends the game.
  runner.send({ type = "stop" })
  check.equal(runner.stopped(), true, "the game ends")
  check.ok(not runner.printed():find("Error", 1, true), "it printed no error")
end

-- An error goes to the editor with its file, line and stack, and the component and node that raised it; the game stops there,
-- and still answers the link.
local function errors()
  local runner = editor.start("life", "game", "--onlr-start=nodes/failing.lua")
  local err = assert(runner.expect("error", 10), "no error")
  check.equal({ err.file, err.line, err.message }, { "components/failing.lua", 6, "this component fails in load" }, "an error's file, line and message")
  check.ok(err.stack and err.stack:find("components/failing.lua:6", 1, true), "its stack")
  check.equal(err.source, { type = "failing", name = "Failing", file = "nodes/failing.lua", id = "f411ng" },
    "the component that raised it, and its node")

  -- The game stops at its error, and still answers: its running tree is as the error left it, until Stop.
  assert(runner.expect("halted", 5), "the game says that it stopped at the error:\n" .. runner.printed())
  runner.send({ type = "watch", tree = true })
  local tree = assert(runner.expect("tree", 5), "the tree after the error")
  local names = {}
  for _, node in ipairs(tree.nodes) do
    names[#names + 1] = node.name
  end
  check.ok(table.concat(names, ","):find("Failing", 1, true), "the tree holds the node that failed: " .. table.concat(names, ","))
  -- the game answers once LÖVE's handler has printed the error too
  local printed = runner.printed()
  check.ok(not printed:gsub("\27onlr mute.-\27onlr unmute", ""):find("this component fails in load", 1, true),
    "the link told the error, so what is printed of it is marked for the editor to leave out:\n" .. printed)
  runner.send({ type = "stop" })
  check.equal(runner.stopped(), true, "Stop ends the game at its error")

  -- A game's own love.errorhandler shows the error in place of LÖVE's, and the editor still hears of it, and of the stop. It may call the
  -- handler that it replaced, the runner's, which gives LÖVE's screen then, and prints nothing that the editor shows (DESIGN 12.6).
  runner = editor.start("life", "game", "--onlr-start=nodes/ownhandler.lua")
  err = assert(runner.expect("error", 10), "no error from a game with a handler of its own")
  check.equal(err.message, "this component fails with a handler", "the error, though the game has a handler of its own")
  assert(runner.expect("halted", 5), "the game with its own handler says that it stopped:\n" .. runner.printed())
  runner.send({ type = "watch", tree = true })
  assert(runner.expect("tree", 5), "the tree after its error")
  local shown = runner.printed():gsub("\27onlr mute.-\27onlr unmute", "")
  local _, times = shown:gsub("this component fails with a handler", "")
  check.ok(times == 1 and shown:find("the game's own handler: ", 1, true), "its handler ran, and nothing else prints the error:\n" .. runner.printed())
  check.ok(shown:find("a library's handler, before the game's own", 1, true), "so did the one that a library set over it:\n" .. runner.printed())
  check.ok(runner.printed():find("(ownhandler on the node Handler)", 1, true), "LÖVE's screen, after both, names the node, as an exported game's:\n" .. runner.printed())
  runner.send({ type = "stop" })
  check.equal(runner.stopped(), true, "Stop ends it")

  -- A node file that lacks what one of its components needs is an error when it loads, which the editor shows as any other:
  -- the game adds no need (DESIGN 6.6).
  runner = editor.start("life", "game", "--onlr-start=nodes/lacking.lua")
  err = assert(runner.expect("error", 10), "no error for a missing need")
  check.ok(err.message and err.message:find("nodes/lacking.lua, node Lacking: needy needs log, which the node lacks", 1, true),
    "a missing need's error: " .. tostring(err.message))
  runner.send({ type = "stop" })
  check.equal(runner.stopped(), true, "Stop ends the game at a missing need")
end

-- The Game bar's Touch (DESIGN 14.3): runner/touch.lua gives the left button's press, drag and release as a finger's, before the
-- mouse's own, whose istouch it makes true; love.touch tells of the finger while it is down. Checked on LÖVE's own events here.
local function touch()
  local poll, getTouches = love.event.poll, love.touch and love.touch.getTouches
  assert(loadfile(editor.root .. "/plugins/onlr/runner/touch.lua"))(function() end)()
  local function events()
    local list = {}
    for name, a, b, c, d, e in love.event.poll() do
      list[#list + 1] = { name, a, b, c, d, e }
    end
    return list
  end
  love.event.push("mousepressed", 10, 20, 1, false, 1)
  local pressed = events()
  check.equal({ pressed[1][1], pressed[1][3], pressed[1][4], pressed[2][1], pressed[2][5] }, { "touchpressed", 10, 20, "mousepressed", true },
    "a press of the left button is a finger's, then the mouse's with istouch")
  local finger = pressed[1][2]
  if love.touch then
    check.equal(love.touch.getTouches()[1], finger, "love.touch has the finger while it is down")
  end
  love.event.push("mousemoved", 15, 25, 5, 5, false)
  local moved = events()
  check.equal({ moved[1][1], moved[1][2] == finger, moved[1][5], moved[2][1], moved[2][6] }, { "touchmoved", true, 5, "mousemoved", true },
    "a drag moves the finger")
  love.event.push("mousereleased", 15, 25, 1, false, 1)
  local released = events()
  check.equal({ released[1][1], released[2][1], released[2][5] }, { "touchreleased", "mousereleased", true }, "the release lifts it")
  love.event.push("mousemoved", 16, 26, 1, 1, false)
  check.equal(#events(), 1, "a move with no button down moves no finger")
  love.event.push("mousepressed", 10, 20, 2, false, 1)
  check.equal(events()[1][1], "mousepressed", "the right button is no finger")
  events()
  love.event.poll = poll
  if love.touch then
    love.touch.getTouches = getTouches
  end
end

-- A message's text is read as data and never run: what is not a table as wire.write writes it gives nil (DESIGN 12.2).
local function reading()
  local wire = editor.wire
  local message = { type = "x", list = { 1, -2.5, 1e300, "a\n\"\\", true }, [3] = false, ["a key"] = { inf = math.huge }, deep = { { {} } } }
  check.equal(wire.read(wire.write(message)), message, "a message reads back as it was written")
  local nan = wire.read(wire.write({ 0 / 0 }))[1]
  check.ok(nan ~= nan, "a number that is no number reads back")
  for _, text in ipairs({ "", "{", "{}{}", "{1,}", "{(function() while true do end end)()}", "{os.exit()}", "{x=\"\\q\"}",
    "{[nil]=1}", ("{"):rep(200) .. ("}"):rep(200), "{\"\\999\"}", "return {}" }) do
    check.equal(wire.read(text), nil, "not a message: " .. text:sub(1, 30))
  end
  check.equal({ wire.header("12 0\n"), wire.header("12 "), wire.header("x"), wire.header(("1"):rep(48)) }, { 12, nil, false, false },
    "a first line, one on its way, and what is never one")
end

-- Top node loadEditor (DESIGN 12.3): the preview loads manifest.topNode and runs its components' loadEditor callbacks before
-- building views, so custom rich-text marks registered there ([ghost]) parse in every node view, and drop when removed from topNode.
local function topNodeEffectsView()
  local runner = editor.start("gallery", "preview")
  runner.send({ type = "view", id = 1, path = "nodes/rooms/20_text.lua", x = 0, y = 0, zoom = 1, width = 320, height = 180 })
  runner.expect("frame", 10)
  local bounds = assert(runner.expect("bounds", 10), "no bounds for gallery text room")
  local withGhost = assert(nodeOf(bounds, "0wn020"), "Own marks node bounds").rect[3]
  runner.send({ type = "shown", id = 1 })
  -- sending an edited topNode without text_effects clears custom marks so [ghost] becomes wider raw text
  runner.send({ type = "file", path = "nodes/top.lua" }, [[return { format = 1, id = "t0p000", name = "Top" }]])
  runner.expect("frame", 10)
  bounds = assert(runner.expect("bounds", 10), "no bounds after topNode edit")
  local withoutGhost = assert(nodeOf(bounds, "0wn020"), "Own marks node bounds after edit").rect[3]
  check.ok(withGhost < withoutGhost - 100,
    ("topNode loadEditor parsed [ghost] in preview (width %.0f vs raw %.0f)"):format(withGhost, withoutGhost))
  runner.send({ type = "stop" })
  runner.stopped()
end

-- Preview translator edge cases (DESIGN 12.2, 12.3): topNode's smiti18n.language translates views; removing it from topNode clears
-- the translator without restarting the preview; and incremental change messages re-translate translate = true fields.
local function previewTranslatorView()
  local runner = editor.start("language", "preview")
  runner.send({ type = "view", id = 1, path = "nodes/start.lua", x = 0, y = 0, zoom = 1, width = 320, height = 180 })
  runner.expect("frame", 10)
  local bounds = assert(runner.expect("bounds", 10), "no bounds for language sample")
  local wStart = assert(nodeOf(bounds, "st4rt0"), "Start bounds").rect[3]
  local wOnly = assert(nodeOf(bounds, "0n1y00"), "Only bounds").rect[3]
  check.ok(wStart < wOnly - 30, ("Start (%.0f) is narrower than Only in English (%.0f)"):format(wStart, wOnly))
  runner.send({ type = "shown", id = 1 })

  -- Incremental change on a translate = true field translates the new key immediately
  runner.send({ type = "change", path = "nodes/start.lua", node = "st4rt0", values = { ["onlr.text"] = { text = "menu.onlyEnglish" } } })
  runner.expect("frame", 10)
  bounds = assert(runner.expect("bounds", 10), "no bounds after change to menu.onlyEnglish")
  local wChanged = assert(nodeOf(bounds, "st4rt0"), "Start bounds after change").rect[3]
  check.equal(wChanged, wOnly, "incremental change translates menu.onlyEnglish to Only in English")
  runner.send({ type = "shown", id = 1 })

  runner.send({ type = "change", path = "nodes/start.lua", node = "st4rt0", values = { ["onlr.text"] = { text = "menu.start" } } })
  runner.expect("frame", 10)
  bounds = assert(runner.expect("bounds", 10), "no bounds after change back to menu.start")
  local wBack = assert(nodeOf(bounds, "st4rt0"), "Start bounds after change back").rect[3]
  check.equal(wBack, wStart, "incremental change translates menu.start back to Start")
  runner.send({ type = "shown", id = 1 })

  -- Removing smiti18n.language from topNode clears the translator immediately without restarting the preview
  runner.send({ type = "file", path = "nodes/top.lua" }, [[return { format = 1, id = "t0p000", name = "Top" }]])
  runner.expect("frame", 10)
  bounds = assert(runner.expect("bounds", 10), "no bounds after removing smiti18n.language from topNode")
  local wRaw = assert(nodeOf(bounds, "st4rt0"), "Start bounds without translator").rect[3]
  check.ok(wRaw > wStart + 20, ("removing smiti18n.language clears translation (raw %.0f vs translated %.0f)"):format(wRaw, wStart))
  runner.send({ type = "shown", id = 1 })

  -- Restoring smiti18n.language on topNode translates Start again
  runner.send({ type = "file", path = "nodes/top.lua" },
    [[return { format = 1, id = "t0p000", name = "Top", components = { smiti18n = { language = {} } } }]])
  runner.expect("frame", 10)
  bounds = assert(runner.expect("bounds", 10), "no bounds after restoring smiti18n.language")
  local wRestored = assert(nodeOf(bounds, "st4rt0"), "Start bounds restored").rect[3]
  check.equal(wRestored, wStart, "restoring smiti18n.language on topNode translates views again")

  runner.send({ type = "stop" })
  runner.stopped()
end

-- The picture of the game's screen beside a view whose chosen nodes have a camera (DESIGN 12.3, 13.3): what a game that starts with the
-- file shows first. The camera is on its follow's target and inside its limits, a parallax shifts its nodes, the score that no camera
-- holds stands on the screen, and the top node's bar over them all, at the size of its onlr.screen.
local function tweenPreviewView()
  -- Declarative flux.tweens preview in the node view (DESIGN 11.8): selecting a node with declarative tweens animates frames
  -- along its path and draws motion marks; deselecting or turning off Motion resets the node back to its saved pose cleanly.
  local runner = editor.start("tweens", "preview")
  runner.expect("hello")
  runner.send({ type = "view", id = 1, path = "nodes/start.lua", x = 0, y = 20, zoom = 1, width = 120, height = 60, chosen = {} })
  local _, home = runner.expect("frame")
  assert(home, "initial unchosen frame")
  runner.expect("bounds")
  runner.send({ type = "shown", id = 1 })

  -- Choosing Declared animates across multiple distinct frames and draws motion path marks.
  runner.send({ type = "view", id = 1, chosen = { "d3cl00" } })
  local pictures, frames = {}, 0
  local start = love.timer.getTime()
  while love.timer.getTime() - start < 0.7 do
    local msg, block = runner.expect("frame", 0.25)
    if msg then
      frames = frames + 1
      pictures[block] = true
      runner.send({ type = "shown", id = 1 })
    end
  end
  local different = 0
  for _ in pairs(pictures) do
    different = different + 1
  end
  check.ok(different >= 3, "a chosen declarative flux.tweens node animates in the preview: " .. different .. " distinct frames")

  -- Deselecting restores the node cleanly back to its exact saved frame.
  runner.send({ type = "view", id = 1, chosen = {} })
  local restored
  for _ = 1, 8 do
    local msg, block = runner.expect("frame", 0.3)
    if not msg then
      break
    end
    restored = block
    runner.send({ type = "shown", id = 1 })
  end
  check.equal(restored == home, true, "deselecting a flux.tweens node restores its exact saved pose")

  -- Selecting with Motion overlay off keeps the node at its saved home pose (marks still show, no motion frames).
  runner.send({ type = "view", id = 1, chosen = { "d3cl00" }, overlays = { motion = false, marks = false } })
  local still
  for _ = 1, 5 do
    local msg, block = runner.expect("frame", 0.25)
    if not msg then
      break
    end
    still = block
    runner.send({ type = "shown", id = 1 })
  end
  check.equal(still == home, true, "with Motion and Marks off, the chosen tween node stays at its saved pose")

  runner.send({ type = "stop" })
  runner.stopped()
end

local function screenPicture()
  local runner = editor.start("coinrun", "preview")
  runner.expect("hello")
  runner.send({ type = "file", path = "nodes/bar.lua" }, [[
    return {
      format = 1,
      id = "b4r000",
      name = "Top",
      components = { onlr = { screen = { width = 100, height = 50 } } },
      children = {
        { id = "b4r001", name = "Bar", z = 10, components = { onlr = { shape = { width = 100, height = 5 }, paint = { color = { 0, 0, 1, 1 } } } } },
      },
    }
  ]])
  runner.send({ type = "file", path = "manifest.lua" },
    [[return { format = 1, name = "Picture", id = "org.onlr.picture", startNode = "nodes/level.lua", topNode = "nodes/bar.lua" }]])
  -- the file's own place of the camera, which its follow and its limits take over: the target's x, and the middle of a level of 50
  local function level(more)
    return [[
      return {
        format = 1,
        id = "l3v000",
        name = "Level",
        children = {
          {
            id = "w0r000",
            name = "World",
            components = { onlr = { camera = {
              view = { posX = 1000, posY = 1000 ]] .. more .. [[ },
              follow = { target = "p1a000" },
              limits = { width = 400, height = 50 },
            } } },
            children = {
              { id = "p1a000", name = "Player", posX = 300, posY = 40,
                components = { onlr = { shape = { width = 10, height = 10 }, paint = { color = { 1, 0, 0, 1 } } } } },
              { id = "f4r000", name = "Far", posX = 120, posY = 20,
                components = { onlr = { parallax = { factor = { x = 0.5, y = 1 } }, shape = { width = 10, height = 10 },
                  paint = { color = { 0, 1, 0, 1 } } } } },
            },
          },
          { id = "sc0000", name = "Score", posY = 10, components = { onlr = { shape = { width = 10, height = 10 }, paint = { color = { 1, 1, 1, 1 } } } } },
        },
      }
    ]]
  end
  runner.send({ type = "file", path = "nodes/screen.lua" }, level(""))
  -- a view that shows none of the nodes, and hides one: the picture is the game's, whatever the view shows
  runner.send({ type = "view", id = 1, path = "nodes/screen.lua", x = 5000, y = 0, zoom = 1, width = 64, height = 64, chosen = { "w0r000" },
    hidden = { "p1a000" }, camera = { width = 200, height = 200 } })
  runner.expect("frame")
  runner.send({ type = "shown", id = 1 })
  local picture, block = runner.expect("camera")
  assert(picture and block, "no picture of the game's screen")
  runner.send({ type = "shown", id = 1, camera = true })
  check.equal({ picture.view, picture.path, picture.width, picture.height, #block }, { 1, "nodes/screen.lua", 200, 100, 200 * 100 * 4 },
    "the game's screen, as large as the room lets it be")
  local red, green, blue, white, black = "0 0 255 255", "0 255 0 255", "255 0 0 255", "255 255 255 255", "0 0 0 255"
  check.equal({ pixel(block, 200, 110, 90), pixel(block, 200, 90, 90) }, { red, black }, "the target at the middle, though the view hides it")
  check.equal({ pixel(block, 200, 50, 50), pixel(block, 200, 70, 50) }, { green, black }, "a parallax shifted by half of the camera's way")
  check.equal(pixel(block, 200, 10, 30), white, "the score, which the camera does not move")
  check.equal({ pixel(block, 200, 10, 5), pixel(block, 200, 190, 5) }, { blue, blue }, "the top node's bar above them")
  check.equal({ pixel(block, 200, 199, 60), pixel(block, 200, 60, 99) }, { black, black }, "no frame of the camera, over the game's background")

  -- a change of the nodes draws it again, a pan does not
  runner.send({ type = "view", id = 1, x = 5010 })
  runner.expect("frame")
  runner.send({ type = "shown", id = 1 })
  check.equal(runner.expect("camera", 0.3), nil, "no picture for a pan")
  runner.send({ type = "change", path = "nodes/screen.lua", node = "sc0000", fields = { posX = 20 } })
  picture, block = runner.expect("camera")
  check.equal(picture and { pixel(block, 200, 10, 30), pixel(block, 200, 50, 30) }, { black, white }, "a node that moved")
  runner.send({ type = "shown", id = 1, camera = true })
  runner.send({ type = "shown", id = 1 })

  -- another choice, or a camera that is off, takes the picture away
  runner.send({ type = "view", id = 1, chosen = { "sc0000" } })
  picture = runner.expect("camera")
  check.equal(picture and { picture.view, picture.width }, { 1, nil }, "none for a node without a camera")
  runner.send({ type = "shown", id = 1 })
  runner.send({ type = "view", id = 1, chosen = { "w0r000", "sc0000" } })
  picture = runner.expect("camera")
  check.equal(picture and picture.width, 200, "one for a choice that holds a camera")
  runner.send({ type = "shown", id = 1 })
  runner.send({ type = "shown", id = 1, camera = true })
  runner.send({ type = "file", path = "nodes/screen.lua" }, level(", enabled = false"))
  picture = runner.expect("camera")
  check.equal(picture and picture.width, nil, "none for a camera that is off")
  runner.send({ type = "stop" })
  check.equal(runner.stopped(), true, "the preview ends")
end

check.run(function()
  reading()
  touch()
  require("swapping")()
  preview()
  outOfView()
  particleCullingView()
  brokenView()
  keptView()
  slowEditor()
  animationView()
  swayView()
  tweenPreviewView()
  topNodeEffectsView()
  previewTranslatorView()
  screenPicture()
  game()
  errors()
end)
