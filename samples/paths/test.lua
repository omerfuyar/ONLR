-- Checks pathfinding (DESIGN 11.18): astar's finder reads the grids under its node, where a collidable tile is a wall and a tile's cost
-- is what a step into it costs, the topmost grid's that names one; its paths go round a wall, round a swamp that costs more, or
-- through it when going round costs more still, and cost what a search of every cell finds; a cell that a script sets is in the next
-- path; its mover walks a path and is told arrived; and the errors name what is wrong.
local check = require("check")
local onlr = require("onlr")

check.fixedTime(1 / 60)

local SQRT2 = math.sqrt(2)

-- The cheapest cost between two cells, by Dijkstra's search of every cell, with the finder's rules: a step into a cell costs its
-- tile's cost, a diagonal one times the square root of 2, and never past a blocked cell's corner.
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

-- The tile of each cell of the level, by row and column, as cheapest takes them: the walls' tile, 2, or the ground's.
local function kinds(ground, walls)
  local out = {}
  local g, w = ground:getTiles(), walls:getTiles()
  for r = 1, ground.rows do
    out[r] = {}
    for c = 1, ground.columns do
      out[r][c] = w[r][c] > 0 and w[r][c] or g[r][c]
    end
  end
  return out
end

-- Whether a path of cells steps into a cell of a tile, 2 a wall and 3 the swamp.
local function stepsInto(ground, walls, cells, tile)
  local k = kinds(ground, walls)
  for i = 1, #cells, 2 do
    if k[cells[i + 1]][cells[i]] == tile then
      return true
    end
  end
  return false
end

check.run(function()
  check.frames(1)
  local level = assert(onlr.tree.find("Level"))
  local ground = assert(onlr.tree.find("Ground")).components.onlr.grid --[[@as onlr.grid]]
  local walls = assert(onlr.tree.find("Walls")).components.onlr.grid --[[@as onlr.grid]]
  local finder = level.components.astar.finder --[[@as astar.finder]]
  local swamp = ground.tileset:getProperties(3) -- the tileset's third tile, whose cost is 3
  local costs = { [0] = 1, [1] = 1, [3] = 3, [4] = 0.5, [5] = 7 }

  -- Places, by the grids' cells.
  local cx, cy = finder:toTile(20 + 25, 10 + 15)
  check.equal(cx * 10 + cy, 32, "toTile finds the cell of a place in the world, from the grids' place")
  local mx, my = finder:toWorld(3, 2)
  check.equal(mx * 1000 + my, 45025, "toWorld is the middle of a cell in the world")
  check.equal(finder:isOpen(4, 1), false, "a collidable tile of the walls' grid is blocked")
  check.equal(finder:isOpen(1, 1), true, "ground is open")
  check.equal(finder:isOpen(9, 1), false, "and outside the grids is blocked")

  -- Round the wall: the path steps into no wall, and costs the least.
  local cells, cost = finder:findCells(1, 1, 5, 1)
  check.ok(cells ~= nil, "a path goes round a wall")
  cells = assert(cells)
  check.ok(not stepsInto(ground, walls, cells, 2), "and steps into none of it")
  check.equal(cells[#cells - 1] * 10 + cells[#cells], 51, "it ends at its end")
  check.ok(near(cost, cheapest(kinds(ground, walls), costs, true, 1, 1, 5, 1)), "and costs the least")

  -- Round a swamp that costs 3, then through it when its tile costs 1.1.
  cells = assert(finder:findCells(5, 3, 8, 3))
  check.ok(not stepsInto(ground, walls, cells, 3), "a path goes round a swamp that costs more than going round")
  swamp.cost = 1.1
  cells = assert(finder:findCells(5, 3, 8, 3))
  check.ok(stepsInto(ground, walls, cells, 3), "and through it when going round costs more, as a script changed its tile's cost")
  swamp.cost = 3
  -- The topmost grid's tile that names a cost wins: a road on the walls' grid over the swamp costs the road's.
  walls:set(6, 3, 4)
  check.ok(near(select(2, finder:findCells(5, 3, 6, 3)), 0.5), "the topmost tile's cost wins over the one under it")
  walls:set(6, 3, 0)

  -- What cannot be reached.
  check.equal(finder:findCells(1, 1, 4, 1), nil, "a blocked end has no path")
  check.equal(finder:findCells(1, 1, 9, 1), nil, "nor one outside the grids")
  check.equal(finder:findCells(1, 1, 1, 1) and #finder:findCells(1, 1, 1, 1), 0, "a path to its own cell is empty")

  -- A cell that a script sets is in the next path; an empty place is open, and costs 1.
  walls:set(4, 4, 2)
  check.equal(finder:isOpen(4, 4), false, "a wall that a script puts blocks")
  check.ok(near(select(2, finder:findCells(1, 1, 5, 1)), cheapest(kinds(ground, walls), costs, true, 1, 1, 5, 1)),
    "the next path goes round the new wall, at the least cost")
  walls:set(4, 4, 0)
  ground:set(4, 4, 0)
  check.equal(finder:isOpen(4, 4), true, "a place that holds no tile is open")
  ground:set(4, 4, 1)

  -- Without diagonals, every step is to a cell beside.
  finder.diagonal = false
  cells = assert(finder:findCells(1, 1, 5, 1))
  local straight = true
  local pc, pr = 1, 1
  for i = 1, #cells, 2 do
    straight = straight and math.abs(cells[i] - pc) + math.abs(cells[i + 1] - pr) == 1
    pc, pr = cells[i], cells[i + 1]
  end
  check.ok(straight, "without diagonals a path steps only to the cells beside")
  finder.diagonal = true

  -- A diagonal step never cuts a blocked corner.
  walls:set(6, 5, 2)
  check.equal(#assert(finder:findCells(5, 5, 6, 6)), 4, "a diagonal step does not pass a wall's corner")
  walls:set(6, 5, 0)

  -- grids: a grid that the finder does not read blocks nothing; a node without a grid is an error, and so are grids that do not lie on
  -- one another.
  finder.grids = { ground.node }
  check.equal(finder:isOpen(4, 1), true, "a wall on a grid that it does not read blocks nothing")
  finder.grids = { ground.node, assert(onlr.tree.find("Walker")) }
  check.fails(function()
    finder:isOpen(1, 1)
  end, "Walker, has no onlr.grid", "a node without a grid is an error")
  finder.grids = {}
  walls.node.posX = 5
  check.fails(function()
    finder:isOpen(1, 1)
  end, "the cells of the grid Ground are not where those of Walls are", "grids that do not lie on one another")
  walls.node.posX = 0

  -- A cost that is no number more than 0 is an error that names the tile.
  swamp.cost = 0
  check.fails(function()
    finder:isOpen(1, 1)
  end, "the cost of the tile 3 of the tileset tilesets/terrain.lua is 0", "a cost of 0 is an error")
  swamp.cost = 3

  -- ONLR's copy of astar: every path costs what a search of every cell finds, on grids of walls, swamps, roads and thorns
  -- (library/ONLR.md). The test writes the open grid's rows, as a script may.
  local open = assert(onlr.tree.find("Open ground")).components.onlr.grid --[[@as onlr.grid]]
  local openFinder = assert(onlr.tree.find("Open")).components.astar.finder --[[@as astar.finder]]
  local random = love.math.newRandomGenerator(7)
  local tiles = { 1, 1, 1, 2, 3, 4, 5 }
  local blocked = { [0] = 1, [1] = 1, [3] = 3, [4] = 0.5, [5] = 7 }
  local wrong = 0
  for _ = 1, 1500 do
    local grid = {}
    for r = 1, 12 do
      grid[r] = {}
      for c = 1, 12 do
        grid[r][c] = tiles[random:random(#tiles)]
      end
      open.cells[r] = table.concat(grid[r], " ")
    end
    local fc, fr, tc, tr = random:random(12), random:random(12), random:random(12), random:random(12)
    local _, found = openFinder:findCells(fc, fr, tc, tr)
    local least = cheapest(grid, blocked, true, fc, fr, tc, tr)
    if not (found == least or near(found, least)) then
      wrong = wrong + 1
    end
  end
  check.equal(wrong, 0, "every path costs the least, on 1500 grids")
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
