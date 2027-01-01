-- What a drag in the node view lines up with (DESIGN 13.3): the edges and the middles of the other nodes that show, and those of the game's
-- screen. A dragged edge or middle that comes near one goes onto it, and a thin line shows what is in line.

local project = require("project")
local screens = require("screens")

local lineup = {}

-- How near, in the panel's units, something comes before it goes onto a line.
local NEAR = 5
-- How far apart, in the world's units, two places are that still count as one.
local SAME = 0.01

---What a drag moves, and where that was at the press.
---@class onlr.editor.LineUp
---@field moving table<string, boolean> whether a node moves with the drag, by its path, so far as it was asked
---@field box number[] the rectangle in the world around what the drag moves: its left, top, right and bottom
---@field x "all"|"l"|"r"|nil what goes onto lines across: both edges and the middle, or the one edge that the drag moves; nil for nothing
---@field y "all"|"t"|"b"|nil and down
---@field around number[]? the rectangles that it can go onto lines with, four numbers for each, as it last looked for them
---@field of table? the view's list of nodes that they are of; each answer of the preview brings another

---The rectangle in the world around a node: its left, top, right and bottom, or its place for a node that shows nothing.
---@param placed table what the view has of it
---@return number left, number top, number right, number bottom
function lineup.around(placed)
  local p, r = placed.place, placed.rect
  if not r then
    return p[5], p[6], p[5], p[6]
  end
  local x, y = p[1] * r[1] + p[3] * r[2] + p[5], p[2] * r[1] + p[4] * r[2] + p[6]
  local ax, ay, bx, by = p[1] * r[3], p[2] * r[3], p[3] * r[4], p[4] * r[4]
  return x + math.min(ax, 0) + math.min(bx, 0), y + math.min(ay, 0) + math.min(by, 0),
    x + math.max(ax, 0) + math.max(bx, 0), y + math.max(ay, 0) + math.max(by, 0)
end

-- Whether a node is one of some, or under one of them.
---@param self onlr.editor.View
---@param of table<string, boolean> those, which keeps the answers
---@param path string
---@return boolean
local function isUnder(self, of, path)
  if of[path] == nil then
    local placed = self.byPath[path]
    of[path] = placed ~= nil and placed.parent ~= nil and isUnder(self, of, placed.parent)
  end
  return of[path]
end

---What a drag of some nodes lines up; nil while the setting is off.
---@param self onlr.editor.View
---@param paths string[] none for something new, which has no box yet
---@return onlr.editor.LineUp?
function lineup.start(self, paths)
  if project.setting("lines") == false then
    return nil
  end
  local moving, groups = {}, {}
  local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
  local function add(placed)
    local l, t, r, b = lineup.around(placed)
    x1, y1, x2, y2 = math.min(x1, l), math.min(y1, t), math.max(x2, r), math.max(y2, b)
  end
  for _, path in ipairs(paths) do
    local placed = self.byPath[path]
    moving[path] = true
    if placed and placed.rect then
      add(placed)
    elseif placed then
      groups[path] = true
    end
  end
  -- a node that shows nothing by itself is as large as what is under it
  local first = next(groups)
  for _, node in ipairs(first and self.nodes or {}) do
    if node.rect and isUnder(self, groups, node.path) then
      add(node)
    end
  end
  if first and x1 == math.huge then
    add(self.byPath[first])
  end
  return { moving = moving, box = { x1, y1, x2, y2 }, x = "all", y = "all" }
end

-- The rectangles in the world that a drag can go onto lines with, four numbers for each: the nodes that show in the panel and do not move, and
-- the game's screen, with the part of it that a phone leaves free, while the view shows its frame. The view stays where it is while a drag goes
-- on, so they are looked for again only as the nodes change.
---@param self onlr.editor.View
---@param of onlr.editor.LineUp
---@return number[]
local function aroundOf(self, of)
  if of.around and of.of == self.nodes then
    return of.around
  end
  local list, n = {}, 0
  local function add(x1, y1, x2, y2)
    list[n + 1], list[n + 2], list[n + 3], list[n + 4] = x1, y1, x2, y2
    n = n + 4
  end
  local left, top = self:toWorld(0, 0)
  local right, bottom = self:toWorld(self.width, self.height)
  for _, node in ipairs(self.nodes) do
    if node.rect then
      local x1, y1, x2, y2 = lineup.around(node)
      if x2 >= left and x1 <= right and y2 >= top and y1 <= bottom and not isUnder(self, of.moving, node.path)
        and not self:isMarked("hidden", node.path) then
        add(x1, y1, x2, y2)
      end
    end
  end
  local screen = self:shows("frame") and self.screen
  if screen then
    add(0, 0, screen.width, screen.height)
    if screen.phone then
      local free = screens.free(screen)
      add(free[1], free[2], free[1] + free[3], free[2] + free[4])
    end
  end
  of.around, of.of = list, self.nodes
  return list
end

-- The nearer of two moves: the one so far, or the one that takes a place to another.
local function nearer(best, from, to)
  local move = to - from
  return math.abs(move) < math.abs(best) and move or best
end

---How much farther a drag goes to have something in line, across and down: 0 where nothing is near.
---@param self onlr.editor.View
---@param of onlr.editor.LineUp
---@param l number where the dragged rectangle is in the world, or the one point that the dragged edges are at
---@param t number
---@param r number
---@param b number
---@return number x
---@return number y
function lineup.pull(self, of, l, t, r, b)
  local reach = NEAR / self.zoom
  local x, y = math.huge, math.huge
  local list = aroundOf(self, of)
  for i = 1, #list, 4 do
    local x1, y1, x2, y2 = list[i], list[i + 1], list[i + 2], list[i + 3]
    if of.x then
      x = nearer(nearer(nearer(nearer(x, l, x1), l, x2), r, x1), r, x2)
      x = of.x == "all" and nearer(x, (l + r) / 2, (x1 + x2) / 2) or x
    end
    if of.y then
      y = nearer(nearer(nearer(nearer(y, t, y1), t, y2), b, y1), b, y2)
      y = of.y == "all" and nearer(y, (t + b) / 2, (y1 + y2) / 2) or y
    end
  end
  return math.abs(x) <= reach and x or 0, math.abs(y) <= reach and y or 0
end

---The lines of what a dragged rectangle is in line with, each from one end to the other, in the world: x1, y1, x2, y2.
---@param self onlr.editor.View
---@param of onlr.editor.LineUp
---@param l number where the rectangle is
---@param t number
---@param r number
---@param b number
---@return number[][]
function lineup.lines(self, of, l, t, r, b)
  -- the line at each edge and at the middle that goes onto lines, which grows to what is in line with it
  local function line(wanted, place, low, high, isMiddle)
    return wanted and { place = place, low = low, high = high, isMiddle = isMiddle } or nil
  end
  local allX, allY = of.x == "all", of.y == "all"
  local across = { line(allX or of.x == "l", l, t, b), line(allX or of.x == "r", r, t, b), line(allX, (l + r) / 2, t, b, true) }
  local down = { line(allY or of.y == "t", t, l, r), line(allY or of.y == "b", b, l, r), line(allY, (t + b) / 2, l, r, true) }
  local function match(places, from, to, low, high)
    for i = 1, 3 do
      local one = places[i]
      local there = one and (one.isMiddle and math.abs((from + to) / 2 - one.place)
        or math.min(math.abs(from - one.place), math.abs(to - one.place)))
      if there and there < SAME then
        one.low, one.high, one.found = math.min(one.low, low), math.max(one.high, high), true
      end
    end
  end
  local list = aroundOf(self, of)
  for i = 1, #list, 4 do
    local x1, y1, x2, y2 = list[i], list[i + 1], list[i + 2], list[i + 3]
    match(across, x1, x2, y1, y2)
    match(down, y1, y2, x1, x2)
  end
  local lines = {}
  for i = 1, 3 do
    local one, other = across[i], down[i]
    lines[#lines + 1] = one and one.found and { one.place, one.low, one.place, one.high } or nil
    lines[#lines + 1] = other and other.found and { other.low, other.place, other.high, other.place } or nil
  end
  return lines
end

return lineup
