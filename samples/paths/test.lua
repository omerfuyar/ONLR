-- Checks pathfinding (DESIGN 10, 11.18): onlr.grid's cells, which scripts read and set, and astar's finder, whose paths go round a
-- wall, round a swamp that costs more, or through it when going round costs more still, and cost what a search of every cell
-- finds; its mover walks a path and is told arrived; and the errors name what is wrong.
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

-- Whether a path of cells steps into a cell of a number.
local function stepsInto(grid, cells, value)
  for i = 1, #cells, 2 do
    if grid:get(cells[i], cells[i + 1]) == value then
      return true
    end
  end
  return false
end

check.run(function()
  check.frames(1)
  local level = assert(onlr.tree.find("Level"))
  local grid = level.components.onlr.grid --[[@as onlr.grid]]
  local finder = level.components.astar.finder --[[@as astar.finder]]

  -- The grid's cells, from its rows of text.
  check.equal(grid:get(4, 1), 1, "a cell is its row's number")
  check.equal(grid:get(6, 2), 2, "another")
  check.equal(grid:get(9, 1), nil, "a cell outside the grid is nil")
  local cx, cy = grid:toCell(25 + 20, 15 + 10)
  check.equal(cx * 10 + cy, 32, "toCell finds the cell of a place in the world, from the node's place")
  local mx, my = grid:toWorld(3, 2)
  check.equal(mx * 1000 + my, 45025, "toWorld is the middle of a cell in the world")

  -- Round the wall: the path steps into no wall, and costs the least.
  local cells, cost = finder:findCells(1, 1, 5, 1)
  check.ok(cells ~= nil, "a path goes round a wall")
  cells = assert(cells)
  check.ok(not stepsInto(grid, cells, 1), "and steps into none of it")
  check.equal(cells[#cells - 1] * 10 + cells[#cells], 51, "it ends at its end")
  check.ok(near(cost, cheapest(grid:getCells(), { [0] = 1, [2] = 3 }, true, 1, 1, 5, 1)), "and costs the least")

  -- Round a swamp that costs 3, then through it when it costs 1.1.
  cells = assert(finder:findCells(5, 3, 8, 3))
  check.ok(not stepsInto(grid, cells, 2), "a path goes round a swamp that costs more than going round")
  finder.costs[2].cost = 1.1
  cells = assert(finder:findCells(5, 3, 8, 3))
  check.ok(stepsInto(grid, cells, 2), "and through it when going round costs more, as a script changed its cost")
  finder.costs[2].cost = 3

  -- What cannot be reached.
  check.equal(finder:findCells(1, 1, 4, 1), nil, "a blocked end has no path")
  check.equal(finder:findCells(1, 1, 9, 1), nil, "nor one outside the grid")
  check.equal(finder:findCells(1, 1, 1, 1) and #finder:findCells(1, 1, 1, 1), 0, "a path to its own cell is empty")

  -- A cell that a script sets is in the next path, and in the grid's rows of text.
  grid:set(4, 4, 1)
  check.equal(grid.cells[4], "0 1 0 1 0 2 2 0", "set changes its row's text")
  cells = assert(finder:findCells(1, 1, 5, 1))
  check.ok(near(select(2, finder:findCells(1, 1, 5, 1)), cheapest(grid:getCells(), { [0] = 1, [2] = 3 }, true, 1, 1, 5, 1)),
    "the next path goes round the new wall, at the least cost")
  grid.cells[4] = "0 1 0 0 0 2 2 0"
  check.equal(grid:get(4, 4), 0, "a row's text that a script sets is read again")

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
  grid.columns, grid.rows, grid.cells = 2, 2, { "0 1", "1 0" }
  check.equal(finder:findCells(1, 1, 2, 2), nil, "a diagonal step does not pass between two walls")

  -- ONLR's copy of astar: every path costs what a search of every cell finds, on grids of walls, swamps and roads (library/ONLR.md).
  local random = love.math.newRandomGenerator(7)
  local costs = { [0] = 1, [2] = 3, [3] = 0.5, [4] = 7 }
  finder.costs = { { cell = 0, cost = 1 }, { cell = 2, cost = 3 }, { cell = 3, cost = 0.5 }, { cell = 4, cost = 7 } }
  local kinds = { 0, 0, 0, 1, 2, 3, 4 }
  local wrong = 0
  for _ = 1, 1500 do
    local rows = {}
    for r = 1, 12 do
      local words = {}
      for c = 1, 12 do
        words[c] = kinds[random:random(#kinds)]
      end
      rows[r] = table.concat(words, " ")
    end
    grid.columns, grid.rows, grid.cells = 12, 12, rows
    local fc, fr, tc, tr = random:random(12), random:random(12), random:random(12), random:random(12)
    local diagonal = true
    finder.diagonal = diagonal
    local _, found = finder:findCells(fc, fr, tc, tr)
    local least = cheapest(grid:getCells(), costs, diagonal, fc, fr, tc, tr)
    if not (found == least or near(found, least)) then
      wrong = wrong + 1
    end
  end
  check.equal(wrong, 0, "every path costs the least, on 1500 grids")

  -- Errors name what is wrong.
  grid.cells = { "0 x" }
  check.fails(function()
    grid:get(1, 1)
  end, "the cell 2 of the row 1 is \"x\"", "a cell that is no number is an error")
  check.fails(function()
    grid:set(20, 1, 0)
  end, "there is no cell at column 20", "set outside the grid is an error")
  check.equal(rawget(_G, "BinaryHeap"), nil, "the library sets no global")

  -- The mover walks a path, and is told arrived.
  grid.columns, grid.rows = 8, 6
  grid.cells = { "0 0 0 1 0 0 0 0", "0 1 0 1 0 0 0 0", "0 1 0 1 0 0 0 0", "0 1 0 0 0 0 0 0", "0 0 0 0 0 0 0 0", "0 0 0 0 0 0 0 0" }
  finder.diagonal = true
  local walker = assert(onlr.tree.find("Walker"))
  local mover = walker.components.astar.mover --[[@as astar.mover]]
  check.equal(mover:moveTo(grid:toWorld(4, 1)), false, "moveTo a wall finds no path")
  check.equal(mover:isMoving(), false, "and does not walk")
  local tx, ty = grid:toWorld(5, 1)
  check.equal(mover:moveTo(tx, ty), true, "moveTo finds a path round the wall")
  check.ok(mover:isMoving(), "and walks it")
  check.ok(#assert(mover:getPath()) >= 8, "getPath gives the points left")
  check.frames(120)
  check.equal(walker.components.walker.arrivals, 1, "it is told arrived once")
  local wx, wy = walker:toWorld(0, 0)
  check.ok(near(wx, tx) and near(wy, ty), "where its end is")
  check.equal(mover:isMoving(), false, "and stops")
end)
