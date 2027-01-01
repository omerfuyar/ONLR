-- Checks onlr.grid (DESIGN 11.7): a layer of tiles draws its cells from its tileset where its node draws, flipped as a cell says,
-- animates its tiles, turns places of the world into cells and back, and tells its node of a changed cell; bump.body and
-- physics.collider on a grid's node make its collidable cells collide, again at once when a cell changes; and a kinematic body
-- moves a grid of tiles (11.3, 11.4).
local check = require("check")
local onlr = require("onlr")

check.fixedTime(1 / 60)

-- Draws the component into a canvas of the grid's size, at the canvas's corner, and gives the colour of a pixel.
local canvas
local function pixel(component, x, y)
  canvas = canvas or love.graphics.newCanvas(64, 48)
  love.graphics.push("all")
  love.graphics.setCanvas(canvas)
  love.graphics.clear(0, 0, 0, 0)
  love.graphics.origin()
  local ok, err = pcall(component.draw, component)
  love.graphics.pop()
  if not ok then
    error(err, 0)
  end
  local r, g, b, a = canvas:newImageData():getPixel(x, y)
  return ("%d %d %d %d"):format(r, g, b, a)
end

local function count(t)
  local n = 0
  for _ in pairs(t) do
    n = n + 1
  end
  return n
end

-- The box of a grid's bump.body whose top left cell is there.
local function boxAt(body, column, row)
  for _, box in ipairs(body:getBoxes()) do
    if box.column == column and box.row == row then
      return box
    end
  end
end

-- A grid's collision shapes as texts, in order, to compare two grids'.
local function shapeTexts(grid)
  local out = {}
  for i, s in ipairs(grid:getCollisionShapes()) do
    local points = {}
    for k, p in ipairs(s.points or {}) do
      points[k] = p.x .. "," .. p.y
    end
    out[i] = ("%s at %g, %g of %g, %g, %g over %d, %d by %d, %d %s"):format(s.kind, s.x or 0, s.y or 0, s.width or 0, s.height or 0,
      s.radius or 0, s.column, s.row, s.columns, s.rows, table.concat(points, " "))
  end
  table.sort(out)
  return out
end

check.run(function()
  local node = assert(onlr.tree.find("Ground"))
  local grid = node.components.onlr.grid --[[@as onlr.grid]]
  check.equal(grid.tileset.path, "tilesets/tiles.lua", "the grid gets its tileset, loaded")
  check.equal(grid.tileset.count, 2, "cut into its tiles")
  check.equal({ grid:getCellSize() }, { 16, 16 }, "whose size is the cells'")
  local x, y, w, h = grid:bounds()
  check.equal(("%d %d %d %d"):format(x, y, w, h), "0 0 64 48", "its bounds are its cells, from its corner")

  -- Cells and places of the world: the node is at 16, 8.
  local column, row = grid:toTile(16 + 20, 8 + 4)
  check.equal(column * 10 + row, 21, "a place of the world is in a cell")
  check.equal(grid:getTileProperties(1, 1).collidable, true, "a tile's properties from its tileset")
  check.equal(grid:getTileProperties(1, 2).collidable, nil, "and none for no tile")
  -- Grid-level custom properties (DESIGN 11.7): read whole table, read one, update/add/remove, and reject bad types.
  check.equal(grid:getProperties(), { zone = "cave", damage = 10, slippery = true }, "whole-grid properties table")
  check.equal(grid:getProperty("zone"), "cave", "getProperty reads a string grid property")
  check.equal(grid:getProperty("damage"), 10, "getProperty reads a number grid property")
  check.equal(grid:getProperty("slippery"), true, "getProperty reads a bool grid property")
  check.equal(grid:getProperty("missing"), nil, "getProperty returns nil when absent")
  grid:setProperty("damage", 25)
  grid:setProperty("boss", true)
  check.equal(grid:getProperty("damage"), 25, "setProperty updates an existing grid property")
  check.equal(grid:getProperty("boss"), true, "setProperty adds a new grid property")
  grid:setProperty("boss", nil)
  check.equal(grid:getProperty("boss"), nil, "setProperty(name, nil) removes a grid property")
  grid:setProperty("damage", 10)
  check.fails(function()
    grid:setProperty("", "x")
  end, "non-empty string", "setProperty rejects an empty name")
  check.fails(function()
    grid:setProperty("bad", {} --[[@as any]])
  end, "string, number, boolean, or nil", "setProperty rejects unsupported value types")
  check.equal({ grid:get(2, 2) }, { 2, "" }, "a cell's tile")
  check.equal(grid:get(5, 1), nil, "and none outside the grid")
  local wx, wy = grid:toWorld(2, 2)
  check.equal(wx * 1000 + wy, 32024, "a cell's corner in the world")
  local top = assert(onlr.tree.find("Top")).components.onlr.grid --[[@as onlr.grid]]
  check.equal({ top:get(4, 2) }, { 1, "h" }, "a cell's flips")
  check.equal({ top:get(4, 3) }, { 0, "" }, "a row that cells lacks is empty")

  -- Drawing: red at the corner, the blue tile in the middle row, nothing where there is no tile; the top's flipped tile.
  check.equal(pixel(grid, 8, 8), "1 0 0 1", "a red tile at the grid's corner")
  check.equal(pixel(grid, 24, 24), "0 0 1 1", "the blue tile")
  check.equal(pixel(grid, 8, 24), "0 0 0 0", "no tile, nothing drawn")
  check.equal(pixel(top, 56, 24), "1 0 0 1", "a flipped tile draws in its cell")
  check.equal(pixel(top, 8, 8), "0 0 0 0", "and the top draws only its own")

  -- The blue tile is animated: after a tenth of a second it is red.
  check.frames(7)
  check.equal(pixel(grid, 24, 24), "1 0 0 1", "an animated tile changes")

  -- Partial SpriteBatch cell updates (DESIGN 11.7): set, clear, refill, flip, and animated <-> static transitions update in place.
  local builds0 = rawget(grid, "_buildCount")
  grid:set(1, 2, 1)
  check.equal(pixel(grid, 8, 24), "1 0 0 1", "setting an empty cell draws the new tile")
  check.equal(rawget(grid, "_buildCount"), builds0, "single-cell set updates in place without full SpriteBatch rebuild")
  grid:set(1, 2, 0)
  check.equal(pixel(grid, 8, 24), "0 0 0 0", "clearing a cell hides its SpriteBatch slot")
  -- Repeated clear/refill reuses freed slots without exceeding capacity
  for k = 1, 10 do
    grid:set(1, 2, (k % 2) + 1)
    pixel(grid, 8, 24)
    grid:set(1, 2, 0)
    pixel(grid, 8, 24)
  end
  check.equal(pixel(grid, 8, 24), "0 0 0 0", "repeated clear/refill leaves cleared cell empty")
  -- Replacing an animated tile with a static tile stops animating that cell, and restoring it resumes animation.
  grid:set(2, 2, 1)
  check.equal(pixel(grid, 24, 24), "1 0 0 1", "replacing animated tile 2 with static tile 1 draws red")
  check.frames(7)
  check.equal(pixel(grid, 24, 24), "1 0 0 1", "static replacement stays red after animation interval")
  grid:set(2, 2, 2)
  local beforeAnim = pixel(grid, 24, 24)
  check.frames(7)
  local afterAnim = pixel(grid, 24, 24)
  check.ok(beforeAnim ~= afterAnim, ("restoring animated tile 2 animates again (%s -> %s)"):format(beforeAnim, afterAnim))
  -- Direct grid.cells row edit also updates only changed cells cleanly.
  local row2Saved = grid.cells[2]
  grid.cells[2] = "1 2 0 0"
  check.equal(pixel(grid, 8, 24), "1 0 0 1", "direct row assignment updates newly filled cell")
  grid.cells[2] = row2Saved
  check.equal(pixel(grid, 8, 24), "0 0 0 0", "restoring row assignment clears cell again")
  check.equal(rawget(grid, "_buildCount"), builds0, "row edits update in place without rebuilding the SpriteBatch")

  -- bump.body on its own grid node (GroundBump): neighbouring collidable cells merge into boxes (1 per row of 4 here).
  -- A box that moves down stops on the top row, whose top is at 8, and the contact names GroundBump.
  local bumpGround = assert(onlr.tree.find("GroundBump"), "the bump ground node")
  local bumpGrid = bumpGround.components.onlr.grid --[[@as onlr.grid]]
  local body = bumpGround.components.bump.body --[[@as bump.body]]
  check.equal(count(body:getBoxes()), 2, "neighbouring collidable cells merge into one box per run")
  local world = onlr.tree.findComponent("bump.world"):get() --[[@as bump.World]]
  check.equal({ world:getRect(boxAt(body, 1, 1)) }, { 16, 8, 64, 16 }, "at the grid's node's place, merged across the row")
  local box = assert(onlr.tree.find("Box"))
  box.components.bump.body:move(66, 20)
  check.equal(box.posY, 0, "a bump.body stops on the tiles")
  local others = world:queryRect(66, 8, 8, 1)
  check.equal(others[1] and others[1].node, bumpGround, "and the cell's box names the grid's node")
  check.fails(function()
    body:move(0, 0)
  end, "a grid's", "a grid's body does not move by move")
  -- sensor, that a script changes, holds at once: the box falls through the tiles, and is still told of them.
  body.sensor = true
  box.components.bump.body:move(66, 30)
  check.equal(box.posY, 30, "a bump.body passes tiles when sensor is true")
  body.sensor = false

  -- physics.collider on the grid's node: neighbouring collidable cells merge into one fixture per rectangle on its static body.
  local collider = node.components.physics.collider --[[@as physics.collider]]
  local b = assert(node.components.physics.body:get(), "the grid's static body")
  check.equal(#b:getFixtures(), 2, "neighbouring collidable cells merge into one fixture per run")
  check.equal(b:getFixtures()[1]:getUserData().owner.node, node, "whose contacts name the grid's node")
  check.ok(collider:get(1, 1) ~= nil and collider:get(1, 1) == collider:get(4, 1) and collider:get(1, 2) == nil,
    "every cell in a merged run returns its fixture, and empty cells return nil")
  collider.friction = 0.7
  check.frames(1)
  check.ok(math.abs(collider:get(1, 1):getFriction() - 0.7) < 1e-6, "a friction that a script changes")
  local ball = assert(onlr.tree.find("Ball"))
  check.frames(120)
  check.ok(math.abs(ball.posY - 4) < 0.5, "a physics.body rests on the tiles: " .. ball.posY)

  -- Seam-free sliding: move Ball aside, settle a dynamic box on row 1, then slide it horizontally across all 4 merged tiles.
  ball:setActive(false)
  local slider = onlr.tree.newNode("Slider", onlr.tree.root)
  slider.posX, slider.posY = 22, 3
  slider:addComponent("onlr.shape", { kind = "rectangle", width = 8, height = 8, origin = { x = 4, y = 4 } })
  slider:addComponent("physics.body", { type = "dynamic", fixedRotation = true })
  slider:addComponent("physics.collider", { friction = 0 })
  check.frames(6)
  local settledY = slider.posY
  slider.components.physics.body:get():setLinearVelocity(120, 0)
  check.frames(25)
  check.ok(slider.posX > 65 and math.abs(slider.posY - settledY) < 0.05,
    ("a sliding box glides across merged tiles without catching: x=%.2f, y=%.2f (from %.2f)"):format(slider.posX, slider.posY, settledY))
  slider:destroy()
  ball:setActive(true)
  check.frames(1)

  -- A tile that a script sets collides at once, in bump and in Box2D, where it is: the cell at column 3, row 2 is empty, at 48, 24 in
  -- the world.
  grid:set(3, 2, 1)
  bumpGrid:set(3, 2, 1)
  check.equal(grid.cells[2], "0 2 1 0", "set writes the row's text, which a save keeps")
  check.equal(count(body:getBoxes()), 3, "a tile that a script puts adds a box")
  local put = world:queryRect(50, 26, 4, 4)
  check.equal(put[1] and put[1].column * 10 + put[1].row, 32, "in the same frame, where it is, with its column and row")
  check.equal(#b:getFixtures(), 3, "and a fixture")
  grid:set(3, 2, 0)
  bumpGrid:set(3, 2, 0)
  check.equal(count(body:getBoxes()), 2, "a tile that a script takes removes its box")
  check.equal(#world:queryRect(50, 26, 4, 4), 0, "and nothing is there")
  check.equal(#b:getFixtures(), 2, "nor a fixture")
  -- A row that a script writes is read at the grid's next update, which tells the node of each cell that changed.
  grid.cells[2] = "1 2 0 0"
  bumpGrid.cells[2] = "1 2 0 0"
  check.frames(1)
  check.equal(count(body:getBoxes()), 3, "a row that a script writes collides at the next frame")
  check.equal(#b:getFixtures(), 3, "in Box2D too")
  grid.cells[2] = "0 2 0 0"
  bumpGrid.cells[2] = "0 2 0 0"
  check.frames(1)
  check.equal(count(body:getBoxes()), 2, "and its tile taken removes its box")

  -- Duplicate flip letters in Grid:set OR cleanly instead of overflowing, and Grid:setProperty rejects NaN/Inf.
  grid:set(3, 2, 1, "hh")
  check.equal({ grid:get(3, 2) }, { 1, "h" }, "Grid:set ORs duplicate flip letter 'hh' to 'h'")
  grid:set(3, 2, 1, "dd")
  check.equal({ grid:get(3, 2) }, { 1, "d" }, "Grid:set ORs duplicate flip letter 'dd' to 'd' without crashing")
  grid:set(3, 2, 0)
  check.fails(function() grid:setProperty("bad", 0 / 0) end, "finite number", "Grid:setProperty rejects NaN")
  check.fails(function() grid:setProperty("bad", math.huge) end, "finite number", "Grid:setProperty rejects +Inf")
  check.fails(function() grid:setProperty("bad", -math.huge) end, "finite number", "Grid:setProperty rejects -Inf")

  -- What is wrong is an error that names it.
  check.fails(function()
    grid:set(9, 1, 1)
  end, "outside its 4 columns and 3 rows", "a cell outside the grid")
  check.fails(function()
    grid:set(1, 1, 1, "x")
  end, "flips are h, v and d", "a flip that Tiled does not have")
  local good = grid.cells[3]
  grid.cells[3] = "1 1 one 1"
  check.fails(function()
    grid:get(1, 3)
  end, "the cell 3 of the row 3 is \"one\"", "a cell that is no tile's number")
  grid.cells[3] = "1 1 9 1"
  check.equal(pixel(grid, 40, 40), "0 0 0 0", "a tile that the tileset lacks draws empty without error")
  check.equal(grid:getTileProperties(3, 3).collidable, nil, "and has no properties")
  local skipped = require("onlr.library.tileset").new({
    format = 1, image = grid.tileset.path, tileWidth = 16, tileHeight = 16,
    tiles = { { tile = 9, properties = { collidable = true }, animation = { { tile = 9, duration = 0.1 } } } },
  }, "tilesets/resized.lua", grid.tileset.image)
  check.equal(skipped:getProperties(9).collidable, nil, "a resized tileset skips out-of-range tile entries cleanly")
  grid.cells[3] = good
  check.frames(1)

  -- A kinematic body moves the grid with its node, as a platform of tiles.
  local lift = assert(onlr.tree.find("Lift"))
  local liftBody = assert(lift.components.physics.body:get())
  check.equal(#liftBody:getFixtures(), 1, "a lift of two adjacent tiles merges into one fixture")
  lift.posX = 110
  check.frames(2)
  check.ok(math.abs(liftBody:getX() - 110) < 0.5, "a kinematic body moves its grid with its node: " .. liftBody:getX())

  -- Per-tile collision shapes: half-tiles merge in physics and bump, slopes roll balls in physics, flips mirror slopes,
  -- circle/line shapes build fixtures, and bump warns once and uses bounding boxes for non-rectangles.
  local tilesetMod = require("onlr.library.tileset")
  local shapedTs = tilesetMod.new({
    format = 1, image = grid.tileset.path, tileWidth = 16, tileHeight = 16,
    tiles = {
      { tile = 1, shapes = { { kind = "rectangle", x = 0, y = 0, width = 16, height = 8 } } },
      { tile = 2, shapes = { { kind = "polygon", points = { { x = 0, y = 16 }, { x = 16, y = 16 }, { x = 16, y = 0 } } } } },
    },
  }, "tilesets/shaped.lua", grid.tileset.image)
  check.equal(shapedTs:isCollidable(1), true, "a tile with shapes counts as collidable without properties.collidable")
  check.equal(shapedTs:isCollidable(2), true, "a slope tile counts as collidable")
  check.fails(function()
    tilesetMod.new({
      format = 1, image = grid.tileset.path, tileWidth = 16, tileHeight = 16,
      tiles = { { tile = 1, shapes = { { kind = "oval", x = 0, y = 0 } --[[@as any]] } } },
    }, "tilesets/bad.lua", grid.tileset.image)
  end, "unknown kind", "invalid tile shape kind fails cleanly")

  local shapedNode = onlr.tree.newNode("Shaped", onlr.tree.root)
  shapedNode.posX, shapedNode.posY = 200, 100
  local sg = shapedNode:addComponent("onlr.grid", { columns = 5, rows = 1, cells = { "1 1 0 2 2h" } })
  sg.tileset = shapedTs
  -- Check flip transform on tile 2h (col 5, offset 64: slope mirrored left-to-right)
  local flipped = sg:getShapes(5, 1)
  check.equal(#flipped, 1, "flipped slope returns one shape")
  check.equal(flipped[1].points[1].x, 80, "h-flip mirrors x=0 to x=16 (+64 cell offset = 80)")
  check.equal(flipped[1].points[3].x, 64, "h-flip mirrors x=16 to x=0 (+64 cell offset = 64)")
  shapedNode:addComponent("physics.body", { type = "static" })
  local sc = shapedNode:addComponent("physics.collider", {})
  local shapedBump = onlr.tree.newNode("ShapedBump", onlr.tree.root)
  shapedBump.posX, shapedBump.posY = 200, 100
  local sbg = shapedBump:addComponent("onlr.grid", { columns = 5, rows = 1, cells = { "1 1 0 2 2h" } })
  sbg.tileset = shapedTs
  local sb = shapedBump:addComponent("bump.body", {})
  check.frames(1)
  -- Two adjacent top-half tiles merge into one 32x8 rectangle + 2 individual slope polygons = 3 fixtures & 3 bump boxes
  check.equal(#shapedNode.components.physics.body:get():getFixtures(), 3, "half-tiles merge and slopes stay polygons in Box2D")
  check.equal(count(sb:getBoxes()), 3, "half-tiles merge and non-box shapes get bounding boxes in bump")
  check.equal({ world:getRect(boxAt(sb, 1, 1)) }, { 200, 100, 32, 8 }, "merged half-tile box has exact 32x8 size in bump")
  check.ok(sc:get(1, 1) == sc:get(2, 1), "both half-tile cells share the merged Box2D fixture")

  -- A ball dropped on slope tile 2 (col 4: x=248..264, ascending right) rolls left into empty col 3, and on 2h (col 5: x=264..280) rolls right.
  local rollLeft = onlr.tree.newNode("RollLeft", onlr.tree.root)
  rollLeft.posX, rollLeft.posY = 256, 92
  rollLeft:addComponent("onlr.shape", { kind = "circle", radius = 4 })
  rollLeft:addComponent("physics.body", { type = "dynamic" })
  rollLeft:addComponent("physics.collider", { friction = 0 })
  local rollRight = onlr.tree.newNode("RollRight", onlr.tree.root)
  rollRight.posX, rollRight.posY = 272, 92
  rollRight:addComponent("onlr.shape", { kind = "circle", radius = 4 })
  rollRight:addComponent("physics.body", { type = "dynamic" })
  rollRight:addComponent("physics.collider", { friction = 0 })
  check.frames(45)
  check.ok(rollLeft.posX < 246, "ball rolls left down ascending slope: " .. rollLeft.posX)
  check.ok(rollRight.posX > 282, "ball rolls right down h-flipped slope: " .. rollRight.posX)
  rollLeft:destroy()
  rollRight:destroy()
  shapedBump:destroy()
  shapedNode:destroy()
  check.frames(1)

  -- Circle and line tile shapes in physics.collider.
  local miscTs = tilesetMod.new({
    format = 1, image = grid.tileset.path, tileWidth = 16, tileHeight = 16,
    tiles = {
      { tile = 1, shapes = { { kind = "circle", x = 8, y = 8, radius = 6 } } },
      { tile = 2, shapes = { { kind = "line", points = { { x = 0, y = 16 }, { x = 8, y = 8 }, { x = 16, y = 16 } } } } },
    },
  }, "tilesets/misc.lua", grid.tileset.image)
  local miscNode = onlr.tree.newNode("MiscShapes", onlr.tree.root)
  local mg = miscNode:addComponent("onlr.grid", { columns = 2, rows = 1, cells = { "1 2" } })
  mg.tileset = miscTs
  miscNode:addComponent("physics.body", { type = "static" })
  local mc = miscNode:addComponent("physics.collider", {})
  check.frames(1)
  check.equal(mc:get(1, 1):getShape():getType(), "circle", "circle tile shape makes a Box2D circle fixture")
  check.equal(mc:get(2, 1):getShape():getType(), "chain", "multi-point line tile shape makes a Box2D chain fixture")
  miscNode:destroy()
  check.frames(1)

  -- The collision shapes are kept between changes: after any changes, by set, by a row's text and by a size, they are those of a grid
  -- that is made anew, and so are bump's boxes and Box2D's fixtures. What no change touches stays the same fixture.
  local mixedTs = tilesetMod.new({
    format = 1, image = grid.tileset.path, tileWidth = 8, tileHeight = 8,
    tiles = {
      { tile = 1, properties = { collidable = true } },
      { tile = 2, shapes = { { kind = "rectangle", x = 0, y = 0, width = 8, height = 4 } } },
      { tile = 3, shapes = { { kind = "polygon", points = { { x = 0, y = 8 }, { x = 8, y = 8 }, { x = 8, y = 0 } } } } },
      { tile = 4, shapes = { { kind = "rectangle", x = 0, y = 4, width = 8, height = 4 }, { kind = "circle", x = 4, y = 2, radius = 2 } } },
    },
  }, "tilesets/mixed.lua", grid.tileset.image)
  local rows = {}
  for r = 1, 10 do
    rows[r] = "1 1 1 1 1 1 1 1 1 1 1 1"
  end
  local bumpNode, solidNode = onlr.tree.newNode("Mixed", onlr.tree.root), onlr.tree.newNode("MixedSolid", onlr.tree.root)
  local random = love.math.newRandomGenerator(7)
  local grids = {}
  for i, holder in ipairs({ bumpNode, solidNode }) do
    holder.posY = 400
    grids[i] = holder:addComponent("onlr.grid", { columns = 12, rows = 10, cells = { unpack(rows) } })
    grids[i].tileset = mixedTs
  end
  local mixedBody = bumpNode:addComponent("bump.body", { static = true })
  solidNode:addComponent("physics.body", { type = "static" })
  local mixedCollider = solidNode:addComponent("physics.collider", {})
  check.frames(1)
  local solid = assert(solidNode.components.physics.body:get())
  check.equal(#mixedBody:getBoxes(), 1, "a full grid is one box")
  local wrong
  for step = 1, 60 do
    if step == 40 then
      grids[1].rows, grids[2].rows = 9, 9
    end
    for _ = 1, 4 do
      local c, r = random:random(12), random:random(9)
      local tile = random:random() < 0.5 and 1 or random:random(0, 4)
      local flips = ({ "", "h", "v", "hv", "d" })[random:random(5)]
      grids[1]:set(c, r, tile, flips)
      grids[2]:set(c, r, tile, flips)
    end
    local r = random:random(9)
    grids[1].cells[r] = "1 0 1 1 3 1 2 2 0 4 4 1"
    grids[2].cells[r] = grids[1].cells[r]
    check.frames(1)
    local anew = onlr.tree.newNode("Anew", onlr.tree.root)
    local other = anew:addComponent("onlr.grid", { columns = 12, rows = grids[1].rows, cells = { unpack(grids[1].cells) } })
    other.tileset = mixedTs
    local want = table.concat(shapeTexts(other), "\n")
    if table.concat(shapeTexts(grids[1]), "\n") ~= want or table.concat(shapeTexts(grids[2]), "\n") ~= want
      or #mixedBody:getBoxes() ~= #other:getCollisionShapes() or #solid:getFixtures() ~= #other:getCollisionShapes() then
      wrong = wrong or step
    end
    anew:destroy()
  end
  check.equal(wrong, nil, "the shapes kept between changes are those of a grid made anew")
  for r = 1, 9 do
    grids[2].cells[r] = r % 2 == 1 and rows[r] or ""
  end
  check.frames(1)
  local far, near = assert(mixedCollider:get(5, 9)), assert(mixedCollider:get(5, 1))
  grids[2]:set(5, 1, 0)
  check.ok(mixedCollider:get(5, 9) == far and not far:isDestroyed(), "a changed tile leaves the fixtures that it does not touch")
  check.ok(near:isDestroyed() and mixedCollider:get(5, 1) == nil and mixedCollider:get(4, 1) ~= mixedCollider:get(6, 1),
    "and parts the one that it was in")
  bumpNode:destroy()
  solidNode:destroy()

  -- A tile that changes while a kinematic body moves its grid is where the grid is.
  local liftGrid = assert(lift.components.onlr.grid)
  lift.posX = lift.posX + 6
  liftGrid:set(1, 1, 0)
  local left = math.huge
  for _, fixture in ipairs(liftBody:getFixtures()) do
    local points = { (fixture:getShape() --[[@as love.PolygonShape]]):getPoints() }
    for i = 1, #points, 2 do
      left = math.min(left, points[i])
    end
  end
  check.ok(math.abs(left - 16) < 0.1, "the tile left on a moving lift stays at its place on it: " .. left)
  check.frames(1)

  -- onlr.parallax: shifts its subtree by a fraction of camera movement relative to origin, and stacks multiplicatively.
  node:setActive(false)
  bumpGround:setActive(false)
  assert(onlr.tree.find("Top")):setActive(false)
  local camNode = onlr.tree.newNode("ParallaxCam", onlr.tree.root)
  local cam = camNode:addComponent("onlr.camera.view", { posX = 100, posY = 40, width = 64, height = 48 })
  local parNode = onlr.tree.newNode("ParallaxLayer", camNode)
  parNode:addComponent("onlr.parallax", { factor = { x = 0.5, y = 0 }, origin = { x = 0, y = 0 } })
  local dot = onlr.tree.newNode("Dot", parNode)
  dot.posX, dot.posY = 50, 0
  dot:addComponent("onlr.shape", { kind = "rectangle", width = 4, height = 4 })
  dot:addComponent("onlr.paint", { color = { 0, 1, 0, 1 } })
  -- Nested parallax (0.5 * 0.5 = 0.25 on x)
  local innerPar = onlr.tree.newNode("InnerParallax", parNode)
  innerPar:addComponent("onlr.parallax", { factor = { x = 0.5, y = 1 }, origin = { x = 0, y = 0 } })
  local dot2 = onlr.tree.newNode("Dot2", innerPar)
  dot2.posX, dot2.posY = 25, 0
  dot2:addComponent("onlr.shape", { kind = "rectangle", width = 4, height = 4 })
  dot2:addComponent("onlr.paint", { color = { 0, 0, 1, 1 } })
  check.frames(2)
  -- At cam (100, 40) on 64x48 screen (center 32, 24):
  -- dot (50, 0) + shift (100*0.5, 40*1) = (100, 40) -> screen center (32, 24)
  -- dot2 (25, 0) + shift (100*(1-0.25), 40*1) = (100, 40) -> also screen center (32, 24) (drawn after dot, so blue)
  local pCanvas = love.graphics.newCanvas(64, 48)
  love.graphics.push("all")
  love.graphics.setCanvas(pCanvas)
  love.graphics.clear(0, 0, 0, 0)
  love.graphics.origin()
  require("onlr.library.life").draw()
  love.graphics.pop()
  local img = pCanvas:newImageData()
  local r1, g1, b1 = img:getPixel(33, 25)
  check.ok(b1 > 0.9 and r1 < 0.1 and g1 < 0.1, ("nested parallax places dot2 at screen center: %.1f %.1f %.1f"):format(r1, g1, b1))
  -- Move camera +20 on x: dot shifts +10 (net -10 on screen -> x=22), dot2 shifts +15 (net -5 on screen -> x=27).
  cam.posX = 120
  love.graphics.push("all")
  love.graphics.setCanvas(pCanvas)
  love.graphics.clear(0, 0, 0, 0)
  love.graphics.origin()
  require("onlr.library.life").draw()
  love.graphics.pop()
  img = pCanvas:newImageData()
  local dr, dg, db = img:getPixel(23, 25)
  local nr, ng, nb = img:getPixel(28, 25)
  check.ok(dg > 0.9 and dr < 0.1 and db < 0.1, ("parallax factor 0.5 scrolls dot at half camera speed: %.1f %.1f %.1f"):format(dr, dg, db))
  check.ok(nb > 0.9 and nr < 0.1 and ng < 0.1, ("nested parallax factor 0.25 scrolls dot2 at quarter speed: %.1f %.1f %.1f"):format(nr, ng, nb))
  camNode:destroy()
  node:setActive(true)
  bumpGround:setActive(true)
  assert(onlr.tree.find("Top")):setActive(true)
  check.frames(1)

  -- A script gives a tileset by its path, as a node file does.
  local made = onlr.tree.newNode("Made", node)
  made:addComponent("onlr.grid", { tileset = "tilesets/tiles.lua", columns = 2, rows = 1, cells = { "2 1" } })
  check.equal(made.components.onlr.grid.tileset, grid.tileset, "a tileset that a script names is the one loaded")
  made:destroy()

  -- The objects are nodes: the flag is a child instance of the ground's Objects node.
  local flag = assert(onlr.tree.find("Goal"), "the flag is a node")
  check.equal(flag:getParent():getParent(), node, "under the ground's Objects")
  check.equal({ flag.posX, flag.posY }, { 40, 24 }, "at its place")

  -- Regression checks (grid._fresh pending tileChanged, getVersion freshness, and _animate tileset swap):
  -- 1. Mutating grid.cells and calling get()/getVersion() before Grid:update() must increment getVersion immediately
  --    AND still deliver tileChanged to bump.body and physics.collider on the next frame (tile 1 is collidable).
  local vBefore = grid:getVersion()
  local curBody = node.components.physics.body:get()
  local boxesBefore = count(body:getBoxes())
  local fixBefore = #curBody:getFixtures()
  grid.cells[2] = "0 2 0 1"
  bumpGrid.cells[2] = "0 2 0 1"
  check.ok(grid:getVersion() > vBefore, "getVersion refreshes and increments immediately after a grid.cells edit")
  check.equal(grid:get(4, 2), 1, "get reads the edited cell before Grid:update()")
  check.equal(bumpGrid:get(4, 2), 1, "bumpGrid reads the edited cell before Grid:update()")
  check.frames(1)
  check.ok(count(body:getBoxes()) ~= boxesBefore and boxAt(body, 4, 2) ~= nil,
    "bump.body receives tileChanged even when get()/getVersion() ran before Grid:update()")
  check.ok(#curBody:getFixtures() ~= fixBefore and node.components.physics.collider:get(4, 2) ~= nil,
    "physics.collider receives tileChanged even when get()/getVersion() ran before Grid:update()")
  grid.cells[2] = "0 2 0 0"
  bumpGrid.cells[2] = "0 2 0 0"
  check.frames(1)

  -- 2. Swapping grid.tileset (with or without dirtying a cell) must not animate against the stale SpriteBatch/tileset.
  local swapNode = onlr.tree.newNode("SwapTileset", onlr.tree.root)
  local smallImg = love.graphics.newImage(love.image.newImageData(16, 16))
  local animTsA = tilesetMod.new({
    format = 1, image = grid.tileset.path, tileWidth = 16, tileHeight = 16,
    tiles = { { tile = 1, animation = { { tile = 1, duration = 0.01 }, { tile = 2, duration = 0.01 } } } },
  }, "tilesets/swap_a.lua", grid.tileset.image)
  local animTsB = tilesetMod.new({
    format = 1, image = "images/swap_b.png", tileWidth = 16, tileHeight = 16,
    tiles = { { tile = 1, animation = { { tile = 1, duration = 0.01 } } } },
  }, "tilesets/swap_b.lua", smallImg)
  local swapGrid = swapNode:addComponent("onlr.grid", { columns = 2, rows = 1, cells = { "1 0" } })
  swapGrid.tileset = animTsA
  check.frames(2)
  -- Swap with no dirty cell first (exercises _animate's tileset mismatch guard), then swap back with a dirty cell.
  swapGrid.tileset = animTsB
  check.frames(2)
  check.equal(rawget(swapGrid, "_batchOf"), animTsB, "grid swaps tileset without dirty cells and animates cleanly")
  swapGrid.tileset = animTsA
  swapGrid:set(2, 1, 1)
  check.frames(2)
  check.equal(rawget(swapGrid, "_batchOf"), animTsA, "grid swaps tileset with dirty cell in the same frame and animates cleanly")
  swapNode:destroy()
  check.frames(1)

  -- 3. onlr.parallax finds onlr.camera.view on its own node (where = "above") and multiplies an ancestor parallax sharing
  --    a node with camera.view before breaking.
  local pHost = onlr.tree.newNode("ParallaxCamHost", onlr.tree.root)
  local pCam = pHost:addComponent("onlr.camera.view", { posX = 100, posY = 40 })
  local pOwn = pHost:addComponent("onlr.parallax", { factor = { x = 0.5, y = 0.5 } })
  local pChild = onlr.tree.newNode("ParallaxChild", pHost)
  local pChildPar = pChild:addComponent("onlr.parallax", { factor = { x = 0.5, y = 0.5 } })
  check.frames(1)
  local function captureDxDy(comp)
    local tx, ty
    love.graphics.push()
    love.graphics.origin()
    comp:drawTree(function()
      tx, ty = love.graphics.transformPoint(0, 0)
    end)
    love.graphics.pop()
    return tx, ty
  end
  local ownDx, ownDy = captureDxDy(pOwn)
  check.equal({ ownDx, ownDy }, { 50, 20 }, "parallax finds camera.view on its own node")
  local childDx, childDy = captureDxDy(pChildPar)
  check.equal({ childDx, childDy }, { 25, 10 }, "child parallax multiplies ancestor parallax sharing node with camera.view")
  pHost:destroy()
  check.frames(1)

  -- 4. bump.body on a rotated grid warns once via onlr.warn (matching rotated shapes).
  local warnings = {}
  local oldWarn = onlr.warn
  onlr.warn = function(msg)
    warnings[#warnings + 1] = msg
  end
  local rotGridNode = onlr.tree.newNode("RotBumpGrid", onlr.tree.root)
  rotGridNode.rot = 0.5
  rotGridNode:addComponent("onlr.grid", { tileset = "tilesets/tiles.lua", columns = 2, rows = 1, cells = { "1 0" } })
  rotGridNode:addComponent("bump.body")
  check.frames(1)
  onlr.warn = oldWarn
  check.ok(#warnings > 0 and warnings[1]:find("rotated", 1, true) ~= nil,
    "bump.body warns on a rotated grid: " .. tostring(warnings[1]))
  rotGridNode:destroy()
  check.frames(1)
end)
