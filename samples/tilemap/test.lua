-- Checks the sti package (DESIGN 11.7): a map of Tiled loads, draws its layers where its node draws, animates its
-- tiles, keeps a layer that is not visible from drawing, draws only the layers that it names, and turns places of the
-- world into tiles and back; the library sets no global, and makes no canvas that the map does not draw through.
local check = require("check")
local onlr = require("onlr")

check.fixedTime(1 / 60)

-- Draws the component into a canvas of the map's size, at the canvas's corner, and gives the colour of a pixel.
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

check.run(function()
  local node = assert(onlr.tree.find("Map"))
  local component = node.components.sti.map
  local map = assert(component:get(), "the map is loaded")
  -- ONLR's copy makes STI's canvas only for STI's own draw, which the component does not call (library/ONLR.md)
  check.equal(map.canvas, nil, "a map makes no canvas that it does not draw through")
  love.graphics.push("all")
  map:draw()
  love.graphics.pop()
  check.ok(map.canvas ~= nil, "STI's own draw makes it when it draws")

  check.equal(map.width, 4, "the map is 4 tiles wide")
  local x, y, w, h = component:bounds()
  check.equal(("%d %d %d %d"):format(x, y, w, h), "0 0 64 48", "its bounds are its tiles, from its corner")

  -- Tiles and places of the world: the node is at 16, 8.
  local column, row = component:toTile(16 + 20, 8 + 4)
  check.equal(column * 10 + row, 21, "a place of the world is in a tile")
  check.equal(map:getTileProperties("ground", 1, 1).solid, true, "a tile's properties from Tiled")
  local wx, wy = component:toWorld(2, 2)
  check.equal(wx * 1000 + wy, 32024, "a tile's corner in the world")

  -- Layers by name, with the objects of an object layer, which STI sorts by their y.
  local function object(objects, name)
    for _, o in ipairs(objects) do
      if o.name == name then
        return o
      end
    end
  end
  local spawn = assert(object(map.layers.spawns.objects, "player"), "an object layer's objects")
  check.equal(spawn.x * 100 + spawn.y, 824, "with their places in the map")

  -- Drawing: red at the top, the blue tile in the middle row, nothing where there is no tile, and the hidden object
  -- layer draws nothing.
  check.equal(pixel(component, 8, 8), "1 0 0 1", "a red tile at the map's corner")
  check.equal(pixel(component, 24, 24), "0 0 1 1", "the blue tile")
  check.equal(pixel(component, 8, 24), "0 0 0 0", "no tile, nothing drawn")

  check.equal(pixel(component, 56, 24), "1 0 0 1", "every visible layer draws: the top's tile")

  -- layers: a node draws only the layers that it names.
  local back = assert(onlr.tree.find("Back")).components.sti.map
  local front = assert(onlr.tree.find("Front")).components.sti.map
  check.equal(pixel(back, 56, 24), "0 0 0 0", "the ground's node draws no top")
  check.equal(pixel(back, 8, 8), "1 0 0 1", "and draws the ground")
  check.equal(pixel(front, 56, 24), "1 0 0 1", "the top's node draws the top")
  check.equal(pixel(front, 8, 8), "0 0 0 0", "and no ground")
  front.layers = { "sky" }
  check.fails(function()
    pixel(front, 0, 0)
  end, "no layer sky", "a layer that the map lacks is an error")
  front.layers = { "top" }

  -- The blue tile is animated: after a tenth of a second it is red.
  check.frames(7)
  check.equal(pixel(component, 24, 24), "1 0 0 1", "an animated tile changes")

  -- sti.bump: the ground's tiles are boxes of bump, at the node's place: 4 on the top row, the middle one, and 4 at the bottom.
  -- A box that moves down stops on the top row, whose top is at 8, and the contact names the map's node.
  local boxes = node.components.sti.bump:getBoxes()
  check.equal(#boxes, 9, "a box for each tile of the layer that Tiled makes collidable")
  local world = onlr.tree.findComponent("bump.world"):get() --[[@as bump.World]]
  check.equal({ world:getRect(boxes[1]) }, { 16, 8, 16, 16 }, "at the map's node's place")
  local box = assert(onlr.tree.find("Box"))
  box.components.bump.body:move(66, 20)
  check.equal(box.posY, 0, "a bump.body stops on the tiles")
  local others = world:queryRect(66, 8, 8, 1)
  check.equal(others[1] and others[1].node, node, "and the tile's box names the map's node")
  -- solid, that a script changes, holds at once: the box falls through the tiles, and is still told of them.
  node.components.sti.bump.solid = false
  box.components.bump.body:move(66, 30)
  check.equal(box.posY, 30, "a bump.body passes tiles that are not solid")
  node.components.sti.bump.solid = true

  -- sti.physics: one static body with a fixture for each tile, on which a ball of Box2D falls and rests.
  local body = assert(node.components.sti.physics:getBody(), "the map's static body")
  check.equal(#body:getFixtures(), 9, "a fixture for each tile")
  check.equal(body:getFixtures()[1]:getUserData().owner.node, node, "whose contacts name the map's node")
  node.components.sti.physics.friction = 0.7
  check.frames(1)
  check.ok(math.abs(body:getFixtures()[1]:getFriction() - 0.7) < 1e-6, "a friction that a script changes")
  local ball = assert(onlr.tree.find("Ball"))
  check.frames(120)
  check.ok(math.abs(ball.posY - 4) < 0.5, "a physics.body rests on the tiles: " .. ball.posY)

  -- A tile that a script puts or takes with STI's setLayerTile collides at once, in bump and in Box2D, where it is: the cell
  -- at column 3, row 2 is empty, at 48, 24 in the world (ONLR's copy of STI, library/ONLR.md).
  map:setLayerTile("ground", 3, 2, 1)
  check.equal(#node.components.sti.bump:getBoxes(), 10, "a tile that a script puts is a box")
  local put = world:queryRect(50, 26, 4, 4)
  check.equal(put[1] and put[1].tile.column * 10 + put[1].tile.row, 32, "in the same frame, where it is, with its column and row")
  check.equal(#body:getFixtures(), 10, "and a fixture")
  map:setLayerTile("ground", 3, 2, 0)
  check.equal(#node.components.sti.bump:getBoxes(), 9, "a tile that a script takes is no box")
  check.equal(#world:queryRect(50, 26, 4, 4), 0, "and nothing is there")
  check.equal(#body:getFixtures(), 9, "nor a fixture")
  map:setLayerTile("ground", 1, 1, 2)
  check.equal(#node.components.sti.bump:getBoxes(), 9, "a tile that a script swaps is one box still")
  map:setLayerTile("ground", 1, 1, 1)

  -- sti.objects: the object that names a node file is an instance under the map, at its place, turned and named as it.
  local flag = assert(onlr.tree.find("Goal"), "the object Goal is a node")
  check.equal(flag:getParent(), node, "under the map's node")
  check.equal({ flag.posX, flag.posY }, { 40, 24 }, "at the object's place in the map")
  check.ok(math.abs(flag.rot - math.pi / 2) < 1e-9, "turned as the object")
  check.equal(#node.components.sti.objects:getNodes(), 2, "an object that names no node file stays an object")

  -- A rectangle sizes the instance's rectangle shape, and the object's properties set its components' properties.
  local door = assert(onlr.tree.find("Door"), "the object Door is a node")
  local shape, zone = assert(door.components.onlr.shape), door.components.zone
  check.equal({ door.posX, door.posY, shape.width, shape.height }, { 8, 0, 24, 8 }, "the rectangle's place and size")
  check.equal({ zone.worth, zone.open, zone.offset.x, zone.offset.y }, { 5, true, 3, 0 }, "a number, a boolean and a vector's x")
  check.equal(zone.tint, { 1, 0, 0, 128 / 255 }, "a colour, as Tiled writes it with its alpha first")
  check.equal(zone.label, "door", "a class of Tiled names its members' properties")
  check.equal(zone.worthAtStart, 5, "start finds the object's values")

  -- A property that names nothing of the instance, or of another kind, is an error that names the object.
  local function wrong(name, value, text, what)
    local other = onlr.tree.newNode("Wrong", node)
    other:addComponent("sti.map", { map = "maps/level.lua" })
    object(other.components.sti.map:get().layers.spawns.objects, "Door").properties[name] = value
    check.fails(function()
      other:addComponent("sti.objects")
    end, text, what)
    other:destroy()
  end
  wrong("coin.worth", 1, "the object Door's property coin.worth names no component of Door", "a component that the instance lacks")
  wrong("zone.speed", 1, "the object Door's property zone.speed names no property", "a property that the type lacks")
  wrong("zone.worth", "many", "zone.worth is a string, and the property a number", "a value of another kind")

  -- The library sets no global (DESIGN 11.2, rule 4): ONLR's copy makes the tiles of an image collection, each with its
  -- terrain, without the global terrain that STI set (packages/sti/library/ONLR.md).
  local image = { getWidth = function() return 16 end, getHeight = function() return 16 end }
  local tiles = { { id = 0, width = 16, height = 16, terrain = { 0, 0, 0, 0 } }, { id = 1, width = 16, height = 16 } }
  map:setAtlasTiles(1, { image = image, firstgid = 1000, tiles = tiles, terrains = { { name = "grass" } } },
    { { x = 0, y = 0 }, { x = 0, y = 0 } }, 1000)
  check.equal(rawget(_G, "terrain"), nil, "the library sets no global")
  check.equal(map.tiles[1000].terrain[1].name, "grass", "a tile keeps its terrain")
  check.equal(map.tiles[1001].terrain, nil, "and a tile without one takes none of the tile before it")
  map.tiles[1000], map.tiles[1001] = nil, nil

  -- The node view draws the map that the component loaded, and loads none again.
  love.graphics.push("all")
  component:drawEditor(true)
  love.graphics.pop()
  check.ok(component:get() == map, "the node view draws the map that the component loaded")

  -- While the top node loads, there is no root to add a world to: a map's tiles that find none say so (DESIGN 11.7).
  for _, type in ipairs({ "bump", "physics" }) do
    local early = onlr.tree.newNode("Early", onlr.tree.top)
    early:addComponent("sti.map", { map = "maps/level.lua" })
    check.fails(function()
      check.whileTopLoads(function() early:addComponent("sti." .. type) end)
    end, "while the top node loads: put a " .. type .. ".world on the top node", "sti." .. type .. " on the top node without a world")
    early:destroy()
  end
  check.frames(1)

  -- A script that changes map loads the other map, and its tiles and objects are made again from it.
  local boxes = #node.components.sti.bump:getBoxes()
  component.map = "maps/small.lua"
  check.frames(1)
  check.equal(component:get().width, 2, "the other map is loaded")
  check.ok(#node.components.sti.bump:getBoxes() < boxes, "its boxes are bump's: " .. #node.components.sti.bump:getBoxes())
  local body = assert(node.components.sti.physics:getBody())
  check.equal(#body:getFixtures(), #node.components.sti.bump:getBoxes(), "and its fixtures are Box2D's")
  check.equal(onlr.tree.find("Goal"), nil, "the old map's objects go")
  check.equal(onlr.tree.find("Door"), nil, "all of them")
  local pole = assert(onlr.tree.find("Pole"), "and the new map's objects are nodes")
  check.equal({ pole.posX, pole.posY }, { 4, 0 }, "at their places")
  check.equal(#node.components.sti.objects:getNodes(), 1, "which the objects give")
end)
