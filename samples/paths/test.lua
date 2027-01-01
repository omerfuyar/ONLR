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

  -- Rectangular and square unit clearance (DESIGN 11.18).
  -- Cell (1, 1) with size 2x2 covers (1..2, 1..2) -> world center at (20 + 10, 10 + 10) = (30, 20).
  local cx2, cy2 = finder:toWorld(1, 1, 2, 2)
  check.ok(near(cx2, 30) and near(cy2, 20), "toWorld returns the center of a 2x2 footprint")
  local tc2, tr2 = finder:toTile(cx2, cy2, 2, 2)
  check.equal(tc2 * 10 + tr2, 11, "toTile round-trips a 2x2 footprint center")
  -- Cell (5, 1) with size 2x1 covers (5..6, 1) -> world center at (20 + 50, 10 + 5) = (70, 15).
  local cx21, cy21 = finder:toWorld(5, 1, 2, 1)
  check.ok(near(cx21, 70) and near(cy21, 15), "toWorld returns the center of a 2x1 footprint")
  local tc21, tr21 = finder:toTile(cx21, cy21, 2, 1)
  check.equal(tc21 * 10 + tr21, 51, "toTile round-trips a 2x1 footprint center")
  -- (1, 1) 2x2 overlaps wall at (2, 2), so blocked; (1, 1) 2x1 covers (1,1),(2,1) which are both open.
  check.equal(finder:isOpen(1, 1, 2, 2), false, "2x2 is blocked when a cell in its footprint is a wall")
  check.equal(finder:isOpen(1, 1, 2, 1), true, "2x1 fits when both cells of its footprint are open")
  check.equal(finder:isOpen(8, 1, 2, 1), false, "2x1 extending past the right edge is blocked")
  check.equal(finder:isOpen(1, 5, 2, 2), true, "2x2 fits in open rows 5..6")
  -- Narrow 1-tile corridor at col 3 (between walls at col 2 and col 4) blocks a 2x2 unit, so it routes below row 4.
  local bigCells = assert(finder:findCells(1, 5, 6, 5, 2, 2), "2x2 unit finds a path across open rows 5..6")
  check.equal(bigCells[#bigCells - 1] * 10 + bigCells[#bigCells], 65, "2x2 path reaches its goal anchor")
  -- Put a wall at (4, 5) so only a 1-tile gap at (4, 6) remains: 1x1 fits through, 2x2 and 1x2 cannot.
  walls:set(4, 5, 2)
  check.ok(finder:findCells(1, 5, 6, 5, 1, 1) ~= nil, "1x1 unit squeezes through a 1-tile gap")
  check.equal(finder:findCells(1, 5, 6, 5, 2, 2), nil, "2x2 unit cannot squeeze through a 1-tile gap")
  check.equal(finder:findCells(1, 5, 6, 5, 1, 2), nil, "1x2 tall unit cannot squeeze through a 1-tile tall gap")
  check.ok(finder:findCells(1, 6, 6, 6, 2, 1) ~= nil, "2x1 wide unit fits through a 1-tile tall horizontal gap")
  walls:set(4, 5, 0)
  -- Strict world-space find: clicking where a 2x2 footprint overlaps the wall at (4, 1) returns nil.
  local wallEdgeX, wallEdgeY = finder:toWorld(3, 1, 2, 2)
  local start2X, start2Y = finder:toWorld(1, 5, 2, 2)
  check.equal(finder:find(start2X, start2Y, wallEdgeX, wallEdgeY, 2, 2), nil, "strict find refuses a 2x2 goal overlapping a wall")
  -- Diagonal corner check for 2x2: wall at (5, 5) blocks diagonal move from (4, 5) -> wait (3, 4) to (4, 5), check (5, 4)->(6, 5) with wall at (7, 4).
  walls:set(7, 4, 2)
  local diagCells = assert(finder:findCells(5, 4, 6, 5, 2, 2))
  check.ok(#diagCells >= 4, "2x2 diagonal step does not clip a wall corner")
  walls:set(7, 4, 0)
  -- Footprint cost uses the highest cell cost in the footprint: a 2x2 unit overlapping swamp (cost 3) at (6, 4) pays 3.
  local _, swampStepCost = finder:findCells(4, 4, 5, 4, 2, 2)
  check.ok(near(swampStepCost, 3), "2x2 step touching swamp pays the highest covered tile cost")
  -- Invalid footprint size raises a clear error.
  check.fails(function()
    finder:isOpen(1, 1, 0, 1)
  end, "whole numbers of 1 or more", "footprint size below 1 is an error")

  -- Grid version tracking and automatic repathing on tile change (DESIGN 11.18).
  local verBefore = walls:getVersion()
  walls:set(8, 6, 2)
  check.ok(walls:getVersion() > verBefore, "grid:getVersion increments on grid:set")
  walls:set(8, 6, 0)

  -- Place walker at (1, 6) and walk right along row 6 to (8, 6). Drop a wall at (4, 6) mid-walk: it repaths round it and arrives.
  walker:setWorldPosition(finder:toWorld(1, 6))
  local goalX, goalY = finder:toWorld(8, 6)
  local arrivalsBefore = walker.components.walker.arrivals or 0
  mover.width, mover.height, mover.repath = 1, 1, true
  check.equal(mover:moveTo(goalX, goalY), true, "mover starts along row 6")
  check.frames(6)
  walls:set(4, 6, 2)
  check.frames(120)
  check.equal(walker.components.walker.arrivals, arrivalsBefore + 1, "mover repaths round the new wall and arrives")
  local ax, ay = walker:toWorld(0, 0)
  check.ok(near(ax, goalX) and near(ay, goalY), "repathed mover lands on the original goal")
  walls:set(4, 6, 0)

  -- Opening a shortcut off the current path: walk from (1, 1) to (5, 1) with wall at (4, 1..3). Open (4, 1) mid-walk -> takes shortcut.
  walker:setWorldPosition(finder:toWorld(1, 1))
  local shortX, shortY = finder:toWorld(5, 1)
  check.equal(mover:moveTo(shortX, shortY), true, "mover starts round the wall at col 4")
  local initialLen = #assert(mover:getPath())
  check.frames(2)
  walls:set(4, 1, 0)
  check.frames(1)
  local shortcutLen = #assert(mover:getPath())
  check.ok(shortcutLen < initialLen, "opening a wall off the path triggers immediate shorter repath")
  walls:set(4, 1, 2)
  mover:stop()

  -- Trapping the destination sends pathBlocked() and stops moving.
  walker:setWorldPosition(finder:toWorld(1, 6))
  local blockedBefore = walker.components.walker.blocked or 0
  check.equal(mover:moveTo(finder:toWorld(8, 6)), true, "mover starts toward (8, 6)")
  check.frames(3)
  walls:set(8, 6, 2)
  check.frames(1)
  check.equal(mover:isMoving(), false, "mover stops when its destination becomes unreachable")
  check.equal(walker.components.walker.blocked, blockedBefore + 1, "and sends pathBlocked() once")
  walls:set(8, 6, 0)

  -- With repath = false, placing a wall mid-walk does not stop or repath the mover.
  walker:setWorldPosition(finder:toWorld(1, 6))
  mover.repath = false
  local blockedStill = walker.components.walker.blocked or 0
  check.equal(mover:moveTo(finder:toWorld(8, 6)), true, "mover starts with repath disabled")
  check.frames(3)
  walls:set(8, 6, 2)
  check.frames(1)
  check.equal(mover:isMoving(), true, "repath = false ignores tile changes while walking")
  check.equal(walker.components.walker.blocked, blockedStill, "and sends no pathBlocked")
  walls:set(8, 6, 0)
  mover:stop()
  mover.repath = true

  -- A 2x2 mover walks between 2x2 footprint centers and arrives accurately.
  mover.width, mover.height = 2, 2
  walker:setWorldPosition(finder:toWorld(1, 5, 2, 2))
  local bigGoalX, bigGoalY = finder:toWorld(6, 5, 2, 2)
  arrivalsBefore = walker.components.walker.arrivals or 0
  check.equal(mover:moveTo(bigGoalX, bigGoalY), true, "2x2 mover finds a path")
  check.frames(120)
  check.equal(walker.components.walker.arrivals, arrivalsBefore + 1, "2x2 mover arrives")
  local bx, by = walker:toWorld(0, 0)
  check.ok(near(bx, bigGoalX) and near(by, bigGoalY), "2x2 mover stops at its 2x2 footprint center")

  -- Jump Point Search on uniform-cost diagonal grids (DESIGN 11.18): verify every path matches Dijkstra's
  -- exact cost, steps cell-by-cell without cutting blocked corners, and works for larger unit footprints.
  local savedCosts = {}
  for tile, entry in pairs(open.tileset.tiles) do
    if entry.properties and entry.properties.cost ~= nil then
      savedCosts[tile] = entry.properties.cost
      entry.properties.cost = nil
    end
  end

  local function cheapestFootprint(gridCells, uw, uh, fc, fr, tc, tr)
    local rows, cols = #gridCells, #gridCells[1]
    local function openRect(c, r)
      if c < 1 or r < 1 or c + uw - 1 > cols or r + uh - 1 > rows then
        return false
      end
      for rr = r, r + uh - 1 do
        for cc = c, c + uw - 1 do
          if gridCells[rr][cc] == 2 then
            return false
          end
        end
      end
      return true
    end
    if fc < 1 or fr < 1 or fc + uw - 1 > cols or fr + uh - 1 > rows or not openRect(tc, tr) then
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
          if dc ~= 0 or dr ~= 0 then
            local diag = dc ~= 0 and dr ~= 0
            if openRect(c + dc, r + dr) and (not diag or (openRect(c + dc, r) and openRect(c, r + dr))) then
              local k, v = (r + dr) * 1000 + c + dc, low + (diag and SQRT2 or 1)
              if not best[k] or v < best[k] then
                best[k] = v
              end
            end
          end
        end
      end
    end
  end

  local function validSteps(gridCells, uw, uh, fc, fr, tc, tr, pathCells)
    local rows, cols = #gridCells, #gridCells[1]
    local function openRect(c, r)
      if c < 1 or r < 1 or c + uw - 1 > cols or r + uh - 1 > rows then
        return false
      end
      for rr = r, r + uh - 1 do
        for cc = c, c + uw - 1 do
          if gridCells[rr][cc] == 2 then
            return false
          end
        end
      end
      return true
    end
    local pc, pr = fc, fr
    local measured = 0
    for i = 1, #pathCells, 2 do
      local nc, nr = pathCells[i], pathCells[i + 1]
      local dc, dr = nc - pc, nr - pr
      if math.abs(dc) > 1 or math.abs(dr) > 1 or (dc == 0 and dr == 0) then
        return false, -1
      end
      if not openRect(nc, nr) then
        return false, -1
      end
      if dc ~= 0 and dr ~= 0 and (not openRect(pc + dc, pr) or not openRect(pc, pr + dr)) then
        return false, -1
      end
      measured = measured + ((dc ~= 0 and dr ~= 0) and SQRT2 or 1)
      pc, pr = nc, nr
    end
    return pc == tc and pr == tr, measured
  end

  local jpsRandom = love.math.newRandomGenerator(19)
  local uniformTiles = { 1, 1, 1, 2 }
  local jpsWrong, jpsInvalid = 0, 0
  for _ = 1, 1500 do
    local grid = {}
    for r = 1, 12 do
      grid[r] = {}
      for c = 1, 12 do
        grid[r][c] = uniformTiles[jpsRandom:random(#uniformTiles)]
      end
      open.cells[r] = table.concat(grid[r], " ")
    end
    local fc, fr, tc, tr = jpsRandom:random(12), jpsRandom:random(12), jpsRandom:random(12), jpsRandom:random(12)
    local pathCells, found = openFinder:findCells(fc, fr, tc, tr)
    local least = cheapestFootprint(grid, 1, 1, fc, fr, tc, tr)
    if not (found == least or near(found, least)) then
      jpsWrong = jpsWrong + 1
    elseif pathCells then
      local okSteps, measured = validSteps(grid, 1, 1, fc, fr, tc, tr, pathCells)
      if not okSteps or not near(measured, found) then
        jpsInvalid = jpsInvalid + 1
      end
    end
  end
  check.equal(jpsWrong, 0, "JPS finds optimal cost on 1500 random uniform 12x12 grids (1x1)")
  check.equal(jpsInvalid, 0, "JPS returns valid contiguous no-corner-cutting steps on all 1500 grids (1x1)")

  -- Multi-tile footprints (2x2 and 2x1) on random uniform-cost grids.
  local bigWrong, bigInvalid = 0, 0
  local sparseTiles = { 1, 1, 1, 1, 1, 2 }
  for i = 1, 500 do
    local uw, uh = (i % 2 == 0) and 2 or 2, (i % 2 == 0) and 2 or 1
    local grid = {}
    for r = 1, 12 do
      grid[r] = {}
      for c = 1, 12 do
        grid[r][c] = sparseTiles[jpsRandom:random(#sparseTiles)]
      end
      open.cells[r] = table.concat(grid[r], " ")
    end
    local fc, fr = jpsRandom:random(13 - uw), jpsRandom:random(13 - uh)
    local tc, tr = jpsRandom:random(13 - uw), jpsRandom:random(13 - uh)
    local pathCells, found = openFinder:findCells(fc, fr, tc, tr, uw, uh)
    local least = cheapestFootprint(grid, uw, uh, fc, fr, tc, tr)
    if not (found == least or near(found, least)) then
      bigWrong = bigWrong + 1
    elseif pathCells then
      local okSteps, measured = validSteps(grid, uw, uh, fc, fr, tc, tr, pathCells)
      if not okSteps or not near(measured, found) then
        bigInvalid = bigInvalid + 1
      end
    end
  end
  check.equal(bigWrong, 0, "JPS finds optimal cost on 500 random uniform grids for 2x2 and 2x1 footprints")
  check.equal(bigInvalid, 0, "JPS returns valid contiguous no-corner-cutting steps for 2x2 and 2x1 footprints")

  -- Multi-grid uniform JPS (Ground + Walls) and clean fallback to weighted A* once a custom cost is restored.
  check.equal(finder:findCells(1, 1, 4, 1), nil, "JPS on multi-grid sees collidable tile on upper grid")
  local uCells, uCost = finder:findCells(1, 1, 5, 1)
  check.ok(uCells ~= nil and near(uCost, cheapest(kinds(ground, walls), { [0] = 1, [1] = 1, [3] = 1, [4] = 1, [5] = 1 }, true, 1, 1, 5, 1)),
    "JPS routes cleanly across layered uniform grids")

  -- Restore custom tile costs and verify weighted A* kicks back in.
  for tile, cost in pairs(savedCosts) do
    open.tileset.tiles[tile].properties.cost = cost
  end
  local weightedCells = assert(finder:findCells(5, 3, 8, 3))
  check.ok(not stepsInto(ground, walls, weightedCells, 3), "restoring a custom tile cost falls back to weighted A* and avoids swamp")

  -- astar.mover reuses its live activeFinder without walking the tree every frame when mover.finder is unset.
  mover.width, mover.height = 1, 1
  walker:setWorldPosition(finder:toWorld(1, 1))
  mover.finder = nil
  check.equal(mover:moveTo(finder:toWorld(5, 1)), true, "mover starts path with unset finder")
  local origFindComp = onlr.tree.findComponent
  local findCalls = 0
  onlr.tree.findComponent = function(name)
    findCalls = findCalls + 1
    return origFindComp(name)
  end
  check.frames(10)
  onlr.tree.findComponent = origFindComp
  check.equal(findCalls, 0, "astar.mover reuses activeFinder while moving without calling findComponent every frame")
  mover:stop()
end)
