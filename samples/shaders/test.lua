-- Checks shaders (DESIGN 6.7, 10): onlr.shader draws each draw of its nodes through its shader, or its nodes as one picture,
-- with the values that the node file and a script give; components that name one file share its shader; the engine's time;
-- a draw that leaves its shader set is set back; a pass's blend and the picture of the nodes; an image among the values; the error of a shader that does not compile; and an
-- ira-shader, which gives the pixels of the GLSL file that does the same, and whose error names its block.
-- The test draws the tree into a canvas and reads its pixels.
local check = require("check")
local onlr = require("onlr")
local shaders = require("onlr.library.shader")
local graph = require("onlr.library.graph")

check.fixedTime(1 / 60)

local canvas

-- Draws the tree as a frame does, and gives a function that reads a pixel as a text, such as "255 0 0".
local function draw()
  canvas = canvas or love.graphics.newCanvas(320, 240)
  love.graphics.setCanvas(canvas)
  love.graphics.clear(0, 0, 0, 1)
  love.graphics.origin()
  onlr.loop.draw()
  love.graphics.setCanvas()
  local pixels = canvas:newImageData()
  return function(x, y)
    local r, g, b = pixels:getPixel(x, y)
    return ("%d %d %d"):format(r * 255 + 0.5, g * 255 + 0.5, b * 255 + 0.5)
  end
end

check.run(function()
  local tree = onlr.tree
  check.frames(1)

  -- draws: the white squares take each node's tint; both name tint.glsl and share one shader, so each sends its own values
  local at = draw()
  check.equal(at(18, 18), "255 0 0", "a shader's values from the node file tint its square")
  check.equal(at(48, 18), "0 255 0", "another node of the same file draws with its own values")
  check.equal(at(5, 5), "0 0 0", "nothing beside the squares")
  local tinted = assert(tree.find("Tinted")).components.onlr.shader.passes[1]
  local again = assert(tree.find("Tinted again")).components.onlr.shader.passes[1]
  check.equal(tinted.shader, again.shader, "two components that name one file share its shader")

  -- a node of the same file that sets no values gets what the file's notes start them with, half of blue, and not the
  -- values of the node drawn before it, which shares its shader
  local defaulted = at(78, 18)
  check.ok(defaulted == "128 128 255" or defaulted == "127 127 255", "values that a node does not set start as the notes say: " .. defaulted)

  -- passes: draws tints the square red, and the second pass moves the picture; three passes move it twice
  check.equal(at(23, 53), "255 0 0", "a second pass shades what the first drew")
  check.equal(at(12, 53), "0 0 0", "and moves it from where it was")
  check.equal(at(123, 53), "0 255 0", "three passes, each on the picture of the one before")
  check.equal(at(113, 53), "0 0 0", "the third moved it again")

  -- picture: the nodes draw into one picture, which the shader moves to the right as a whole; draws could not move a shape
  check.equal(at(113, 14), "255 255 255", "picture moves what its nodes drew")
  check.equal(at(102, 14), "0 0 0", "and leaves where they were")

  -- a pass's blend mixes its result with the picture before it, and a shader's extern Image nodes gets the picture of the nodes
  -- as they drew: the square, moved by the first pass, and as it was, added back by the second (DESIGN 10)
  local glowing = tree.newNode("Glowing")
  glowing:addComponent("onlr.shader", {
    covers = "picture",
    passes = {
      { shader = shaders.load("effects/shift.glsl"), values = { shift = 10 } },
      { shader = shaders.load("effects/nodes.glsl"), blend = "add" },
    },
  })
  local lit = tree.newNode("Lit square", glowing)
  lit.posX, lit.posY = 200, 100
  lit:addComponent("onlr.shape", { width = 8, height = 8 })
  lit:addComponent("onlr.paint")
  check.frames(2)
  at = draw()
  check.equal({ at(203, 103), at(213, 103), at(222, 103) }, { "255 255 255", "255 255 255", "0 0 0" },
    "the moved square, and the nodes added back where they were")
  local kept = {}
  for name in pairs(glowing.components.onlr.shader._canvases) do
    kept[#kept + 1] = name
  end
  table.sort(kept)
  check.equal(kept, { "mixed", "nodes", "one", "read", "two" }, "the picture of the nodes stays while two others take the passes")
  -- multiply: the moved picture times the nodes as they were leaves only where both are
  glowing.components.onlr.shader.passes[2].blend = "multiply"
  at = draw()
  check.equal({ at(203, 103), at(209, 103), at(213, 103) }, { "0 0 0", "0 0 0", "0 0 0" }, "multiply keeps only where both drew")
  glowing:destroy()

  -- a pass reads a picture's colours as the nodes drew them, not multiplied by their alpha, so what is half transparent stays as
  -- bright as without a shader, a colour that a shader gives to transparent pixels shows nowhere, and an edge read between two
  -- pixels does not darken (DESIGN 10)
  local ground = tree.newNode("White ground")
  ground.posX, ground.posY = 190, 90
  ground:addComponent("onlr.shape", { width = 40, height = 30 })
  ground:addComponent("onlr.paint")
  local glass = tree.newNode("Glass")
  local pane = tree.newNode("Pane", glass)
  pane.posX, pane.posY = 200, 100
  pane:addComponent("onlr.shape", { width = 8, height = 8 })
  pane:addComponent("onlr.paint", { color = { 1, 0, 0, 0.5 } })
  check.frames(2)
  at = draw()
  local bare = at(203, 103)
  check.ok(bare:find("^255 12[78] 12[78]$"), "half a red on white: " .. bare)
  local function passes(list)
    if glass.components.onlr and glass.components.onlr.shader then
      glass:removeComponent("onlr.shader")
      check.frames(1)
    end
    glass:addComponent("onlr.shader", { covers = "picture", passes = list })
    check.frames(2)
    at = draw()
  end
  local same = { shader = love.graphics.newShader("vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) { return Texel(t, uv) * c; }") }
  local function near(x, y, r, g, b, text)
    local ar, ag, ab = at(x, y):match("(%d+) (%d+) (%d+)")
    check.ok(math.abs(ar - r) <= 2 and math.abs(ag - g) <= 2 and math.abs(ab - b) <= 2, text .. ": " .. at(x, y))
  end
  passes({ same })
  near(203, 103, 255, 128, 128, "a shader that changes nothing changes nothing")
  passes({ same, same, same })
  near(203, 103, 255, 128, 128, "nor do three")
  passes({ { shader = love.graphics.newShader("vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) { return vec4(0.0, 0.0, 1.0, Texel(t, uv).a); }") } })
  near(203, 103, 128, 128, 255, "a shader's own colour takes the picture's alpha")
  near(195, 95, 255, 255, 255, "and shows nowhere that is transparent")
  passes({ same, { shader = same.shader, blend = "multiply" } })
  near(203, 103, 255, 191, 191, "multiply with itself: a red of a quarter's alpha")
  pane.components.onlr.paint.color = { 1, 0, 0, 1 }
  passes({ { shader = love.graphics.newShader("vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) { return Texel(t, uv + vec2(0.5, 0.0) / love_ScreenSize.xy) * c; }") } })
  near(199, 103, 255, 128, 128, "an edge read between two pixels is half as strong, and no darker")
  glass:destroy()
  ground:destroy()
  check.frames(1)

  -- a pass that declares extern Image nodes automatically draws into a picture even when covers is draws, with no warning (DESIGN 10)
  local said = {}
  local print0 = print
  print = function(text)
    said[#said + 1] = text
  end
  local early = tree.newNode("Early")
  early:addComponent("onlr.shader", { passes = { { shader = shaders.load("effects/nodes.glsl") } } })
  local earlyBox = tree.newNode("Early box", early)
  earlyBox.posX, earlyBox.posY = 200, 100
  earlyBox:addComponent("onlr.shape", { width = 8, height = 8 })
  earlyBox:addComponent("onlr.paint")
  check.frames(2)
  at = draw()
  draw()
  print = print0
  check.equal(said, {}, "a first pass reading nodes warns nothing")
  check.equal(at(203, 103), "255 255 255", "and automatically renders the nodes into a picture")
  early:destroy()
  check.frames(1)

  -- the pictures go with their component: a destroyed node's are released, not left to the garbage collector (DESIGN 10)
  local moved = assert(onlr.tree.find("Moved")).components.onlr.shader
  local canvases = moved._canvases
  check.ok(canvases and canvases.one, "a picture's passes keep a canvas")
  moved.node:destroy()
  check.frames(1)
  check.fails(function()
    canvases.one:getWidth()
  end, "released", "the destroyed node's canvas is released")

  -- a shape's UV goes from 0 to 1 across its bounds, as a sprite's does, so a shader by uv looks the same on both (DESIGN 10):
  -- uv.glsl's red is uv's x, and its green uv's y
  local function uvAt(x, y)
    local r, g = at(x, y):match("^(%d+) (%d+)")
    return tonumber(r) / 255, tonumber(g) / 255
  end
  local function uvNear(x, y, u, v, what)
    local r, g = uvAt(x, y)
    check.ok(math.abs(r - u) < 0.02 and math.abs(g - v) < 0.02, ("%s: uv %.2f %.2f, not %.2f %.2f"):format(what, r, g, u, v))
  end
  -- a pixel's uv is its middle's place across the bounds, left, top, width and height
  local function across(x, y, left, top, width, height, what)
    uvNear(x, y, (x + 0.5 - left) / width, (y + 0.5 - top) / height, what)
  end
  across(231, 151, 230, 150, 40, 40, "a square's uv starts at 0 0 at its top left")
  across(268, 151, 230, 150, 40, 40, "and goes to 1 across")
  across(250, 188, 230, 150, 40, 40, "and down")
  across(271, 200, 270, 180, 40, 40, "a circle's uv goes across its bounds")
  across(308, 200, 270, 180, 40, 40, "to its right")
  across(290, 181, 270, 180, 40, 40, "and down from its top")
  across(231, 201, 230, 200, 40, 30, "a polygon's uv goes across its bounds")
  across(260, 201, 230, 200, 40, 30, "to its right")
  across(231, 226, 230, 200, 40, 30, "and down")

  -- a draw that sets a shader and does not set it back shades nothing after it
  check.equal(at(193, 14), "0 0 255", "a script draws through its own shader")
  check.equal(at(212, 18), "255 255 255", "the node drawn after it is not shaded: the engine set the shader back")

  -- a text among the values is an image of the project
  local masked = assert(tree.find("Masked")).components.onlr.shader.passes[1]
  check.equal(masked.values.pattern and masked.values.pattern:type(), "Image", "an image's path in values gives an image")
  check.equal(at(238, 18), "0 0 255", "which the shader draws with")

  -- a script sets a value, and the shader gets it before the next draw
  tinted.values.amount = 0
  at = draw()
  check.equal(at(18, 18), "255 255 255", "a value that a script sets reaches the shader")
  check.equal(at(48, 18), "0 255 0", "and only its own component's draw")
  tinted.values.amount = 1

  -- time is the sum of the frames' dt, which the loop sends before each frame draws
  local before = shaders.time
  check.frames(30)
  check.ok(math.abs(shaders.time - before - 0.5) < 1e-6, "30 frames of 1/60 move time by half a second: " .. shaders.time - before)
  local red = tonumber(draw()(158, 18):match("^(%d+)"))
  local wanted = (shaders.time % 1) * 255
  check.ok(math.abs(red - wanted) <= 2, ("a shader's time is the engine's: red %d, wanted %.1f"):format(red, wanted))

  -- a timed shader that the game drops is released by LÖVE when it is collected, while the weak table of timed shaders may still
  -- hold it until the next collection: sending time skips it, and forgets it (DESIGN 10)
  shaders.load("effects/clock.glsl")
  collectgarbage("collect")
  shaders.fillAll()
  check.ok(true, "time is sent after a timed shader was collected")

  -- the values that a GLSL file declares, read from its text: time is the engine's, and not among them
  local listed = {}
  for _, value in ipairs(shaders.values(assert(love.filesystem.read("effects/tint.glsl")))) do
    listed[#listed + 1] = value.name .. ":" .. value.type
  end
  check.equal(table.concat(listed, " "), "amount:number tint:vec4", "a GLSL file's values")
  -- the notes at the ends of their lines
  local notes = shaders.values(table.concat({
    "extern number amount; // 0 to 1, default 0.5: how much of the colour",
    "extern vec4 tint;     // color, default 0 0 1 1",
    "extern vec3 glow;     // color",
    "extern int steps;     // 1 to 8, default 4",
    "extern bool on;       // default true",
    "extern number speed;  // how fast it moves",
    "extern vec2 wind;     // default 1 2 3",
    "extern number width;  // 0 or more, default 2: in pixels",
    "extern int rows;      // 8 or less",
  }, "\n"))
  local a, t, g, st, on, sp, w, wide, rows = unpack(notes)
  check.ok(a.min == 0 and a.max == 1 and a.default == 0.5 and a.description == "how much of the colour", "a range, a default and a description")
  check.ok(t.color and t.default[3] == 1 and t.description == nil, "a colour and its default")
  check.equal(table.concat(shaders.start(g), " "), "1 1 1", "a colour without a default starts white")
  check.ok(st.min == 1 and st.max == 8 and st.default == 4, "an int's range")
  check.equal(on.default, true, "a bool's default")
  check.ok(sp.description == "how fast it moves" and sp.min == nil, "a note of no word of its own is a description")
  check.ok(w.default == nil and table.concat(shaders.start(w), " ") == "0 0", "a default of the wrong size is passed over")
  check.ok(wide.min == 0 and wide.max == nil and wide.default == 2 and wide.description == "in pixels", "a range with a least value only")
  check.ok(rows.min == nil and rows.max == 8, "and one with a most value only")
  check.equal(#shaders.values(assert(love.filesystem.read("effects/clock.glsl"))), 0, "time is not a value of the user's")

  -- an ira-shader (DESIGN 6.8): the graph of tint.glsl, drawn on the same square with the same values, gives its pixels, to a
  -- 255th, as GLSL's mix of a colour and the file's mix of its rgb may round apart
  local function rgb(read, x, y)
    local r, g, b = read(x, y):match("^(%d+) (%d+) (%d+)$")
    return { tonumber(r), tonumber(g), tonumber(b) }
  end
  local function near(a, b, what)
    check.ok(math.abs(a[1] - b[1]) <= 1 and math.abs(a[2] - b[2]) <= 1 and math.abs(a[3] - b[3]) <= 1,
      ("%s: %s against %s"):format(what, table.concat(a, " "), table.concat(b, " ")))
  end
  at = draw()
  near(rgb(at, 18, 98), { 255, 223, 191 }, "the GLSL file mixes a quarter of the colour")
  near(rgb(at, 48, 98), rgb(at, 18, 98), "the ira-shader gives the GLSL file's pixels")
  near(rgb(at, 78, 98), { 128, 128, 255 }, "an ira-shader's values that a node does not set start at its properties' defaults")
  local graphed = assert(tree.find("Graph tint")).components.onlr.shader.passes[1]
  check.equal(graphed.shader, assert(tree.find("Graph defaulted")).components.onlr.shader.passes[1].shader,
    "two components that name one ira-shader share its shader")
  graphed.values.amount = 1
  near(rgb(draw(), 48, 98), { 255, 128, 0 }, "a value that a script sets reaches the ira-shader")
  graphed.values.amount = 0.25

  -- its values are its properties, with their options, as a GLSL file's are its externs with their notes
  local read = shaders.read("ira-shaders/tint.lua")
  check.equal(read.error, nil, "the ira-shader builds")
  local amount, tint = unpack(read.values)
  check.ok(amount and amount.name == "amount" and amount.type == "number" and amount.min == 0 and amount.max == 1
    and amount.default == 0.5 and amount.description == "how much of the colour", "a number property is a value with its options")
  check.ok(tint and tint.type == "vec4" and tint.color and table.concat(tint.default, " ") == "0 0 1 1", "a colour property is a colour")
  check.equal(#read.values, 2, "and nothing else: time is the engine's")

  -- a gradient property is an array of vec4s that gradient.uniform fills (DESIGN 6.7): the node's ramp, red then blue in steps
  at = draw()
  near(rgb(at, 144, 98), { 255, 0, 0 }, "a gradient's first stop holds until the next, in steps")
  near(rgb(at, 168, 98), { 0, 0, 255 }, "and the next from its place on")
  local ramp = shaders.read("ira-shaders/ramp.lua").values[1]
  check.ok(ramp and ramp.type == "gradient" and #ramp.default.stops == 2 and ramp.default.blend == "smooth",
    "a gradient property is a value with its default ramp")
  local declared = shaders.values("extern vec4 colors[11];\nextern vec4 heat[11]; // gradient, steps, default 0 1 0 0 1 1 0 0 1 1: how hot\n")
  check.equal(#declared, 1, "an array that its note does not name a gradient is a script's to send")
  check.ok(declared[1].name == "heat" and declared[1].default.blend == "steps" and declared[1].description == "how hot"
    and table.concat(declared[1].default.stops[2].color, " ") == "0 0 1 1", "a GLSL file's gradient, read from its note")

  -- a curve property is an array of vec4s that curve.uniform fills, and a Curve block's own curve is built into the code (DESIGN
  -- 6.7, 6.8): red is the node's curve, 1 held in a step to the middle, then straight from 0 to 1; green the block's own, which
  -- the game's onlr.Curve computes the same
  local curves = require("onlr.library.curve")
  local own = curves.new({ { x = 0, y = 0.2, blend = "steps" }, { x = 0.5, y = 0.8, slope = 0 }, { x = 1, y = 1 } })
  at = draw()
  for _, x in ipairs({ 14, 30, 41, 50, 60, 70 }) do
    local u = (x + 0.5 - 10) / 64
    local wanted = { (u < 0.5 and 1 or (u - 0.5) / 0.5) * 255, own:at(u) * 255 }
    local got = rgb(at, x, 138)
    check.ok(math.abs(got[1] - wanted[1]) <= 2 and math.abs(got[2] - wanted[2]) <= 2,
      ("a curve in a shader, at %.2f: %d %d against %.1f %.1f"):format(u, got[1], got[2], wanted[1], wanted[2]))
  end
  local bend = shaders.read("ira-shaders/curved.lua").values[1]
  check.ok(bend and bend.type == "curve" and #bend.default == 2 and bend.default[2].y == 1, "a curve property is a value with its default")
  declared = shaders.values("extern vec4 sizes[9];\nextern vec4 fade[9]; // curve, default 0 1 steps auto 0.5 0.5 1 0: how it fades\n")
  check.equal(#declared, 1, "an array that its note does not name a curve is a script's to send")
  check.ok(declared[1].name == "fade" and declared[1].default[1].blend == "steps" and declared[1].default[2].slope == nil
    and #declared[1].default == 3 and declared[1].description == "how it fades", "a GLSL file's curve, read from its note")

  -- the vector blocks and the toggles, the same blocks as an ira-script's (DESIGN 6.8): a vector's length at length 1, the angle
  -- of a quarter turn, and Not of And of 1 and 0
  local vectorCode = assert(graph.glsl(graph.read("ira-shaders/vectors.lua")))
  local vectorCanvas = love.graphics.newCanvas(1, 1)
  love.graphics.push("all")
  love.graphics.setCanvas(vectorCanvas)
  love.graphics.setShader(love.graphics.newShader(vectorCode))
  love.graphics.rectangle("fill", 0, 0, 1, 1)
  love.graphics.pop()
  local vr, vg, vb = vectorCanvas:newImageData():getPixel(0, 0)
  near({ vr * 255, vg * 255, vb * 255 }, { 255, 127.5, 255 }, "Normalize, Length, Rotate, Angle, And and Not in an ira-shader")

  -- time: the graph of clock.glsl is as red as the part of a second that the game has run
  local timedRed = rgb(draw(), 108, 98)[1]
  local timedWanted = (shaders.time % 1) * 255
  check.ok(math.abs(timedRed - timedWanted) <= 2, ("an ira-shader's time is the engine's: red %d, wanted %.1f"):format(timedRed, timedWanted))

  -- an error of LÖVE's in an ira-shader's GLSL names the block of its line
  check.equal({ shaders.message("ira-shaders/wave.lua", "Line 5: ERROR: 'x' : undeclared identifier", { [5] = "s1n000" }) },
    { "ira-shaders/wave.lua: block s1n000: undeclared identifier", "s1n000" }, "a line of an ira-shader names its block")
  check.equal(shaders.read("ira-scripts/door.lua").error, "ira-scripts/door.lua: an ira-script is a component type, not a shader",
    "an ira-script is no shader")

  -- an ira-shader that cannot be built is an error that names its file and its block, and the node and the property
  check.fails(function()
    tree.spawn("nodes/brokengraph.lua")
  end, "nodes/brokengraph.lua, node Broken graph, component onlr.shader, property passes[1].shader: ira-shaders/broken.lua: block g0n300: the graph has no property gone",
    "an ira-shader that cannot be built")

  -- a shader that does not compile is an error that names its file and line, and the node and the property that name it
  check.fails(function()
    tree.spawn("nodes/broken.lua")
  end, "nodes/broken.lua, node Broken, component onlr.shader, property passes[1].shader: effects/broken.glsl:4: ", "a shader that does not compile")
end)
