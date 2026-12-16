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
  check.equal(grid:getProperties(1, 1).collidable, true, "a tile's properties from its tileset")
  check.equal(grid:getProperties(1, 2).collidable, nil, "and none for no tile")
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

  -- bump.body on the grid's node: a box for each collidable cell, 4 on the top row and 4 at the bottom, at the node's place. A box
  -- that moves down stops on the top row, whose top is at 8, and the contact names the grid's node.
  local body = node.components.bump.body --[[@as bump.body]]
  check.equal(count(body:getBoxes()), 8, "a box for each cell whose tile is collidable")
  local world = onlr.tree.findComponent("bump.world"):get() --[[@as bump.World]]
  check.equal({ world:getRect(body:getBoxes()[1 * 65536 + 1]) }, { 16, 8, 16, 16 }, "at the grid's node's place")
  local box = assert(onlr.tree.find("Box"))
  box.components.bump.body:move(66, 20)
  check.equal(box.posY, 0, "a bump.body stops on the tiles")
  local others = world:queryRect(66, 8, 8, 1)
  check.equal(others[1] and others[1].node, node, "and the cell's box names the grid's node")
  check.fails(function()
    body:move(0, 0)
  end, "a grid's", "a grid's body does not move by move")
  -- solid, that a script changes, holds at once: the box falls through the tiles, and is still told of them.
  body.solid = false
  box.components.bump.body:move(66, 30)
  check.equal(box.posY, 30, "a bump.body passes tiles that are not solid")
  body.solid = true

  -- physics.collider on the grid's node: a fixture for each collidable cell of its static body, on which a ball of Box2D falls and rests.
  local collider = node.components.physics.collider --[[@as physics.collider]]
  local b = assert(node.components.physics.body:get(), "the grid's static body")
  check.equal(#b:getFixtures(), 8, "a fixture for each collidable cell")
  check.equal(b:getFixtures()[1]:getUserData().owner.node, node, "whose contacts name the grid's node")
  check.ok(collider:get(1, 1) ~= nil and collider:get(1, 2) == nil, "a cell's fixture, by its column and row")
  collider.friction = 0.7
  check.frames(1)
  check.ok(math.abs(collider:get(1, 1):getFriction() - 0.7) < 1e-6, "a friction that a script changes")
  local ball = assert(onlr.tree.find("Ball"))
  check.frames(120)
  check.ok(math.abs(ball.posY - 4) < 0.5, "a physics.body rests on the tiles: " .. ball.posY)

  -- A tile that a script sets collides at once, in bump and in Box2D, where it is: the cell at column 3, row 2 is empty, at 48, 24 in
  -- the world.
  grid:set(3, 2, 1)
  check.equal(grid.cells[2], "0 2 1 0", "set writes the row's text, which a save keeps")
  check.equal(count(body:getBoxes()), 9, "a tile that a script puts is a box")
  local put = world:queryRect(50, 26, 4, 4)
  check.equal(put[1] and put[1].column * 10 + put[1].row, 32, "in the same frame, where it is, with its column and row")
  check.equal(#b:getFixtures(), 9, "and a fixture")
  grid:set(3, 2, 0)
  check.equal(count(body:getBoxes()), 8, "a tile that a script takes is no box")
  check.equal(#world:queryRect(50, 26, 4, 4), 0, "and nothing is there")
  check.equal(#b:getFixtures(), 8, "nor a fixture")
  -- A row that a script writes is read at the grid's next update, which tells the node of each cell that changed.
  grid.cells[2] = "1 2 0 0"
  check.frames(1)
  check.equal(count(body:getBoxes()), 9, "a row that a script writes collides at the next frame")
  check.equal(#b:getFixtures(), 9, "in Box2D too")
  grid.cells[2] = "0 2 0 0"
  check.frames(1)
  check.equal(count(body:getBoxes()), 8, "and its tile taken is no box")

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
  check.equal(grid:getProperties(3, 3).collidable, nil, "and has no properties")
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
  check.equal(#liftBody:getFixtures(), 2, "a lift of two tiles")
  lift.posX = 110
  check.frames(2)
  check.ok(math.abs(liftBody:getX() - 110) < 0.5, "a kinematic body moves its grid with its node: " .. liftBody:getX())

  -- A script gives a tileset by its path, as a node file does.
  local made = onlr.tree.newNode("Made", node)
  made:addComponent("onlr.grid", { tileset = "tilesets/tiles.lua", columns = 2, rows = 1, cells = { "2 1" } })
  check.equal(made.components.onlr.grid.tileset, grid.tileset, "a tileset that a script names is the one loaded")
  made:destroy()

  -- The objects are nodes: the flag is a child instance of the ground's Objects node.
  local flag = assert(onlr.tree.find("Goal"), "the flag is a node")
  check.equal(flag:getParent():getParent(), node, "under the ground's Objects")
  check.equal({ flag.posX, flag.posY }, { 40, 24 }, "at its place")
end)
