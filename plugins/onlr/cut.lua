-- The pictures of a sheet, as rectangles of its pixels (DESIGN 13.14): those that empty pixels keep apart, the cells of a grid, and a
-- rectangle whose edges are dragged. Plain data, without a panel: a rectangle has x, y, width and height in whole pixels, from 0 at the
-- image's top left.

local cut = {}

---@class onlr.editor.Cut a rectangle of an image's pixels
---@field x integer
---@field y integer
---@field width integer
---@field height integer

---@class onlr.editor.CutGrid the cells that the pictures stand in, from the image's top left, with a gap between them
---@field width integer
---@field height integer
---@field gap integer

-- A pixel, 0xAARRGGBB, that shows anything.
local SEEN = 0x1000000
-- The most pictures that are looked for, as an image of loose dots holds as many as it has pixels.
local MOST = 4096

local function rowShows(raw, width, y, x1, x2)
  for i = y * width + x1, y * width + x2 do
    if raw[i] >= SEEN then
      return true
    end
  end
  return false
end

local function columnShows(raw, width, x, y1, y2)
  for i = y1 * width + x, y2 * width + x, width do
    if raw[i] >= SEEN then
      return true
    end
  end
  return false
end

-- The least rectangle around a pixel whose neighbours outside it are all empty, so it holds the whole picture of the pixel, and another that
-- reaches into its rectangle.
local function around(raw, width, height, x, y)
  local x1, y1, x2, y2 = x, y, x, y
  local grew = true
  while grew do
    grew = false
    -- each line takes the corners too, as pixels that touch there are one picture
    while y1 > 0 and rowShows(raw, width, y1 - 1, math.max(0, x1 - 1), math.min(width - 1, x2 + 1)) do
      y1, grew = y1 - 1, true
    end
    while y2 < height - 1 and rowShows(raw, width, y2 + 1, math.max(0, x1 - 1), math.min(width - 1, x2 + 1)) do
      y2, grew = y2 + 1, true
    end
    while x1 > 0 and columnShows(raw, width, x1 - 1, math.max(0, y1 - 1), math.min(height - 1, y2 + 1)) do
      x1, grew = x1 - 1, true
    end
    while x2 < width - 1 and columnShows(raw, width, x2 + 1, math.max(0, y1 - 1), math.min(height - 1, y2 + 1)) do
      x2, grew = x2 + 1, true
    end
  end
  return { x = x1, y = y1, width = x2 - x1 + 1, height = y2 - y1 + 1 }
end

-- Takes the pictures out that stand in another's rectangle.
local function without(list, rect)
  local kept = {}
  for _, each in ipairs(list) do
    if each.x < rect.x or each.y < rect.y or each.x + each.width > rect.x + rect.width or each.y + each.height > rect.y + rect.height then
      kept[#kept + 1] = each
    end
  end
  return kept
end

---The pictures of an image, from its top, each with empty pixels around it. What stands in another's rectangle belongs to it, as an eye to a
---face.
---@param raw ffi.cdata* its pixels, each 0xAARRGGBB
---@param width integer
---@param height integer
---@return onlr.editor.Cut[]
function cut.pictures(raw, width, height)
  local list, near = {}, {}
  for y = 0, height - 1 do
    -- the pictures that reach this row
    local reach = {}
    for _, each in ipairs(near) do
      if each.y + each.height > y then
        reach[#reach + 1] = each
      end
    end
    near = reach
    local x = 0
    while x < width do
      if raw[y * width + x] >= SEEN then
        local inside
        for _, each in ipairs(near) do
          if x >= each.x and x < each.x + each.width then
            inside = math.max(inside or 0, each.x + each.width)
          end
        end
        if not inside then
          if #list == MOST then
            return list
          end
          local found = around(raw, width, height, x, y)
          if found.y < y then
            -- it reaches up into the rectangle of one found before
            list, near = without(list, found), without(near, found)
          end
          list[#list + 1], near[#near + 1] = found, found
          inside = found.x + found.width
        end
        x = inside
      else
        x = x + 1
      end
    end
  end
  return list
end

---The smallest of some rectangles that holds a point.
---@param list onlr.editor.Cut[]
---@param x number
---@param y number
---@return onlr.editor.Cut?
function cut.at(list, x, y)
  local best
  for _, each in ipairs(list) do
    if x >= each.x and y >= each.y and x < each.x + each.width and y < each.y + each.height
      and (not best or each.width * each.height < best.width * best.height) then
      best = each
    end
  end
  return best
end

---A rectangle with some pixels more at each side, up to the image's edges.
---@param rect onlr.editor.Cut
---@param space integer
---@param width integer the image's
---@param height integer
---@return onlr.editor.Cut
function cut.spaced(rect, space, width, height)
  local x1, y1 = math.max(0, rect.x - space), math.max(0, rect.y - space)
  local x2, y2 = math.min(width, rect.x + rect.width + space), math.min(height, rect.y + rect.height + space)
  return { x = x1, y = y1, width = x2 - x1, height = y2 - y1 }
end

---How many whole cells an image has.
---@param grid onlr.editor.CutGrid
---@param width integer the image's
---@param height integer
---@return integer columns
---@return integer rows
function cut.cells(grid, width, height)
  return math.max(0, math.floor((width + grid.gap) / (grid.width + grid.gap))), math.max(0, math.floor((height + grid.gap) / (grid.height + grid.gap)))
end

---A cell, by its column and its row from 0.
---@param grid onlr.editor.CutGrid
---@param column integer
---@param row integer
---@return onlr.editor.Cut
function cut.cell(grid, column, row)
  return { x = column * (grid.width + grid.gap), y = row * (grid.height + grid.gap), width = grid.width, height = grid.height }
end

---The cell that holds a point, or the gap after it; nil outside the cells.
---@param grid onlr.editor.CutGrid
---@param x number
---@param y number
---@param width integer the image's
---@param height integer
---@return onlr.editor.Cut?
function cut.cellAt(grid, x, y, width, height)
  local columns, rows = cut.cells(grid, width, height)
  local column, row = math.floor(x / (grid.width + grid.gap)), math.floor(y / (grid.height + grid.gap))
  if column < 0 or row < 0 or column >= columns or row >= rows then
    return nil
  end
  return cut.cell(grid, column, row)
end

---The rectangle around two others.
---@param a onlr.editor.Cut
---@param b onlr.editor.Cut
---@return onlr.editor.Cut
function cut.joined(a, b)
  local x1, y1 = math.min(a.x, b.x), math.min(a.y, b.y)
  return { x = x1, y = y1, width = math.max(a.x + a.width, b.x + b.width) - x1, height = math.max(a.y + a.height, b.y + b.height) - y1 }
end

---The pixels between two points, with those that hold the points.
---@param ax number
---@param ay number
---@param bx number
---@param by number
---@param width integer the image's
---@param height integer
---@return onlr.editor.Cut
function cut.between(ax, ay, bx, by, width, height)
  local function pixel(at, size)
    return math.max(0, math.min(size - 1, math.floor(at)))
  end
  return cut.joined({ x = pixel(ax, width), y = pixel(ay, height), width = 1, height = 1 }, { x = pixel(bx, width), y = pixel(by, height), width = 1, height = 1 })
end

---Whether any pixel of a rectangle shows.
---@param raw ffi.cdata*
---@param width integer the image's
---@param rect onlr.editor.Cut
---@return boolean
function cut.shows(raw, width, rect)
  for y = rect.y, rect.y + rect.height - 1 do
    if rowShows(raw, width, y, rect.x, rect.x + rect.width - 1) then
      return true
    end
  end
  return false
end

---Whether a rectangle is the whole image.
---@param rect onlr.editor.Cut
---@param width integer
---@param height integer
---@return boolean
function cut.isWhole(rect, width, height)
  return rect.x == 0 and rect.y == 0 and rect.width == width and rect.height == height
end

---The edges of a rectangle that a point is at: one, or two at a corner; nil away from them.
---@param rect onlr.editor.Cut
---@param x number
---@param y number
---@param reach number how near an edge is
---@return { x: "left"|"right"|nil, y: "top"|"bottom"|nil }?
function cut.edgesAt(rect, x, y, reach)
  local right, bottom = rect.x + rect.width, rect.y + rect.height
  if x < rect.x - reach or x > right + reach or y < rect.y - reach or y > bottom + reach then
    return nil
  end
  -- of a rectangle that is smaller than the reach, the nearer edge
  local function of(at, low, high, first, second)
    local a, b = math.abs(at - low), math.abs(at - high)
    return a <= reach and a <= b and first or b <= reach and second or nil
  end
  local edges = { x = of(x, rect.x, right, "left", "right"), y = of(y, rect.y, bottom, "top", "bottom") }
  return (edges.x or edges.y) and edges or nil
end

---A rectangle with some of its edges at a point: on whole pixels, or on the edges of a grid's cells; at least a pixel or a cell stays.
---@param rect onlr.editor.Cut
---@param edges { x: "left"|"right"|nil, y: "top"|"bottom"|nil }
---@param x number
---@param y number
---@param width integer the image's
---@param height integer
---@param grid onlr.editor.CutGrid?
---@return onlr.editor.Cut
function cut.stretched(rect, edges, x, y, width, height, grid)
  local gap = grid and grid.gap or 0
  -- without a grid, the cells are the pixels; a first edge is at a cell's start, and a last one at a cell's end, before the gap
  local function edge(at, size, cell, last, other)
    local from = last and cell or 0
    at = math.floor((at - from) / (cell + gap) + 0.5) * (cell + gap) + from
    return last and math.max(other + 1, math.min(size, at)) or math.max(0, math.min(other - 1, at))
  end
  local x1, y1, x2, y2 = rect.x, rect.y, rect.x + rect.width, rect.y + rect.height
  local across, down = grid and grid.width or 1, grid and grid.height or 1
  if edges.x == "left" then
    x1 = edge(x, width, across, false, x2)
  elseif edges.x == "right" then
    x2 = edge(x, width, across, true, x1)
  end
  if edges.y == "top" then
    y1 = edge(y, height, down, false, y2)
  elseif edges.y == "bottom" then
    y2 = edge(y, height, down, true, y1)
  end
  return { x = x1, y = y1, width = x2 - x1, height = y2 - y1 }
end

return cut
