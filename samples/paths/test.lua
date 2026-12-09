-- Checks pathfinding (DESIGN 11.18): astar's finder reads its node's Tiled map, where a collidable tile is a wall and a tile's or a
-- layer's cost is what a step into it costs; its paths go round a wall, round a swamp that costs more, or through it when going
-- round costs more still, and cost what a search of every tile finds; a tile that a script sets is in the next path; its mover walks
-- a path and is told arrived; and the errors name what is wrong.
local check = require("check")
local onlr = require("onlr")

check.fixedTime(1 / 60)

local SQRT2 = math.sqrt(2)

-- The cheapest cost between two cells, by Dijkstra's search of every cell, with the finder's rules: a step into a cell costs its
-- number's cost, a diagonal one times the square root of 2, and never past a blocked cell's corner.
local function cheapest(cells, costs, diagonal, fc, fr, tc, tr)
  local function cost(c, r)
    return cells[r] and cells[r][c] and costs[cells[r][c]]
  end
  if not cost(tc, tr) then
    return nil
  end
  local best, done = { [fr * 1000 + fc] = 0 }, {}
  while true do
    local key, low
    for k, v in pairs(best) do
      if not done[k] and (not low or v < low) then
        key, low = k, v
      end
    end
    if not key then
      return nil
    end
    local c, r = key % 1000, math.floor(key / 1000)
    if c == tc and r == tr then
      return low
    end
    done[key] = true
    for dr = -1, 1 do
      for dc = -1, 1 do
        local diag = dc ~= 0 and dr ~= 0
        if (dc ~= 0 or dr ~= 0) and (diagonal or not diag) then
          local step = cost(c + dc, r + dr)
          if step and (not diag or (cost(c + dc, r) and cost(c, r + dr))) then
            local k, v = (r + dr) * 1000 + c + dc, low + (diag and step * SQRT2 or step)
            if not best[k] or v < best[k] then
              best[k] = v
            end
          end
        end
      end
    end
  end
end

local function near(a, b)
  return a and b and math.abs(a - b) < 1e-9
end

-- The kind of each tile of a map, by row and column, as cheapest takes them: the ground layer's tile, or 1 under a wall.
local function kinds(map)
  local out = {}
  for r = 1, map.height do
    out[r] = {}
    for c = 1, map.width do
      local wall = map.layers.walls.data[r] and map.layers.walls.data[r][c]
      local ground = map.layers.ground.data[r][c]
      out[r][c] = wall and 1 or (ground and ground.id) or 0
    end
  end
  return out
end

-- Whether a path of tiles steps into a ground tile of an id, 2 the swamp.
local function stepsInto(map, cells, id)
  local k = kinds(map)
  for i = 1, #cells, 2 do
    if k[cells[i + 1]][cells[i]] == id then
      return true
    end
  end
  return false
end

check.run(function()
  check.frames(1)
  local level = assert(onlr.tree.find("Level"))
  local tiles = level.components.sti.map --[[@as sti.map]]
  local map = assert(tiles:get())
  local finder = level.components.astar.finder --[[@as astar.finder]]
  local swamp = map.tiles[3] -- the tileset's third tile, whose cost is 3
  local costs = { [0] = 1, [2] = 3, [3] = 0.5, [4] = 7 }

  -- Places, by the map's tiles.
  local cx, cy = finder:toTile(20 + 25, 10 + 15)
  check.equal(cx * 10 + cy, 32, "toTile finds the tile of a place in the world, from the node's place")
  local mx, my = finder:toWorld(3, 2)
  check.equal(mx * 1000 + my, 45025, "toWorld is the middle of a tile in the world")
  check.equal(finder:isOpen(4, 1), false, "a collidable tile of the walls layer is blocked")
  check.equal(finder:isOpen(1, 1), true, "ground is open")
  check.equal(finder:isOpen(9, 1), false, "and outside the map is blocked")

  -- Round the wall: the path steps into no wall, and costs the least.
  local cells, cost = finder:findCells(1, 1, 5, 1)
  check.ok(cells ~= nil, "a path goes round a wall")
  cells = assert(cells)
  check.ok(not stepsInto(map, cells, 1), "and steps into none of it")
  check.equal(cells[#cells - 1] * 10 + cells[#cells], 51, "it ends at its end")
  check.ok(near(cost, cheapest(kinds(map), costs, true, 1, 1, 5, 1)), "and costs the least")

  -- Round a swamp that costs 3, then through it when its tile costs 1.1, and when its layer does.
  cells = assert(finder:findCells(5, 3, 8, 3))
  check.ok(not stepsInto(map, cells, 2), "a path goes round a swamp that costs more than going round")
  swamp.properties.cost = 1.1
  cells = assert(finder:findCells(5, 3, 8, 3))
  check.ok(stepsInto(map, cells, 2), "and through it when going round costs more, as a script changed its tile's cost")
  swamp.properties.cost = nil
  map.layers.ground.properties.cost = 1.1
  cells, cost = assert(finder:findCells(5, 3, 8, 3))
  check.ok(stepsInto(map, cells, 2) and near(cost, 1.1 * 3), "a layer's cost is that of its tiles that name none: " .. tostring(cost))
  swamp.properties.cost = 2
  check.ok(near(select(2, finder:findCells(5, 3, 6, 3)), 2), "and a tile's own cost wins over its layer's")
  map.layers.ground.properties.cost = nil
  swamp.properties.cost = 3

  -- What cannot be reached.
  check.equal(finder:findCells(1, 1, 4, 1), nil, "a blocked end has no path")
  check.equal(finder:findCells(1, 1, 9, 1), nil, "nor one outside the map")
  check.equal(finder:findCells(1, 1, 1, 1) and #finder:findCells(1, 1, 1, 1), 0, "a path to its own tile is empty")

  -- A tile that a script sets with STI's setLayerTile is in the next path; an empty place is open, and costs 1.
  map:setLayerTile("walls", 4, 4, 2)
  check.equal(finder:isOpen(4, 4), false, "a wall that a script puts blocks")
  check.ok(near(select(2, finder:findCells(1, 1, 5, 1)), cheapest(kinds(map), costs, true, 1, 1, 5, 1)),
    "the next path goes round the new wall, at the least cost")
  map:setLayerTile("walls", 4, 4, 0)
  map:setLayerTile("ground", 4, 4, 0)
  check.equal(finder:isOpen(4, 4), true, "a place that holds no tile is open")
  map:setLayerTile("ground", 4, 4, 1)

  -- Without diagonals, every step is to a tile beside.
  finder.diagonal = false
  cells = assert(finder:findCells(1, 1, 5, 1))
  local straight = true
  local pc, pr = 1, 1
  for i = 1, #cells, 2 do
    straight = straight and math.abs(cells[i] - pc) + math.abs(cells[i + 1] - pr) == 1
    pc, pr = cells[i], cells[i + 1]
  end
  check.ok(straight, "without diagonals a path steps only to the tiles beside")
  finder.diagonal = true

  -- A diagonal step never cuts a blocked corner.
  map:setLayerTile("walls", 6, 5, 2)
  check.equal(#assert(finder:findCells(5, 5, 6, 6)), 4, "a diagonal step does not pass a wall's corner")
  map:setLayerTile("walls", 6, 5, 0)

  -- Layers: a layer that the finder does not read blocks nothing, and a layer that the map lacks is an error.
  finder.layers = { "ground" }
  check.equal(finder:isOpen(4, 1), true, "a wall on a layer that it does not read blocks nothing")
  finder.layers = { "ground", "nothing" }
  check.fails(function()
    finder:isOpen(1, 1)
  end, "the map has no layer nothing", "a layer that the map lacks is an error")
  finder.layers = {}

  -- A cost that is no number more than 0 is an error that names the tile.
  swamp.properties.cost = 0
  check.fails(function()
    finder:isOpen(1, 1)
  end, "the cost of the tile 2 of the tileset terrain is 0", "a cost of 0 is an error")
  swamp.properties.cost = 3

  -- ONLR's copy of astar: every path costs what a search of every tile finds, on maps of walls, swamps, roads and thorns
  -- (library/ONLR.md). The test writes the ground layer's tiles itself, as setLayerTile would, without its sprites.
  local open = assert(onlr.tree.find("Open"))
  local openMap = assert(open.components.sti.map:get())
  local openFinder = open.components.astar.finder --[[@as astar.finder]]
  local random = love.math.newRandomGenerator(7)
  local ids = { 0, 0, 0, 1, 2, 3, 4 }
  local wrong = 0
  for _ = 1, 1500 do
    local grid = {}
    for r = 1, 12 do
      grid[r] = {}
      for c = 1, 12 do
        local id = ids[random:random(#ids)]
        grid[r][c] = id
        openMap.layers.ground.data[r][c] = openMap.tiles[id + 1]
      end
    end
    local fc, fr, tc, tr = random:random(12), random:random(12), random:random(12), random:random(12)
    local _, found = openFinder:findCells(fc, fr, tc, tr)
    local least = cheapest(grid, costs, true, fc, fr, tc, tr)
    if not (found == least or near(found, least)) then
      wrong = wrong + 1
    end
  end
  check.equal(wrong, 0, "every path costs the least, on 1500 maps")
  check.equal(rawget(_G, "BinaryHeap"), nil, "the library sets no global")

  -- The mover walks a path, and is told arrived.
  local walker = assert(onlr.tree.find("Walker"))
  local mover = walker.components.astar.mover --[[@as astar.mover]]
  check.equal(mover:moveTo(finder:toWorld(4, 1)), false, "moveTo a wall finds no path")
  check.equal(mover:isMoving(), false, "and does not walk")
  local tx, ty = finder:toWorld(5, 1)
  check.equal(mover:moveTo(tx, ty), true, "moveTo finds a path round the wall")
  check.ok(mover:isMoving(), "and walks it")
  check.ok(#assert(mover:getPath()) >= 8, "getPath gives the points left")
  check.frames(120)
  check.equal(walker.components.walker.arrivals, 1, "it is told arrived once")
  local wx, wy = walker:toWorld(0, 0)
  check.ok(near(wx, tx) and near(wy, ty), "where its end is")
  check.equal(mover:isMoving(), false, "and stops")
end)
