-- The icons of a node view (DESIGN 13.3), for the nodes that have nothing to see there, such as a sound, a timer or the place where
-- enemies start: each says at its node's place what the node is, as large at every zoom, and a click, a drag and a right click reach the
-- node by it. A node that has no bounds, but holds nodes that do, or draws something all the same, keeps a small square there.

local ecs = require("ecs")
local draw = require("draw")
local gpu = require("gpu")
local ui = require("ui")
local project = require("project")
local runners = require("runners")
local format = require("format")
local cache = require("projectfiles")
local fields = require("fields")
local shared = require("shared")

local viewicons = {}

-- Half the sides of an icon's box, of its picture and of a square, in layout units, and how far around a square a click still takes it.
local BOX, PICTURE, SQUARE, AROUND = 10, 8, 4, 3
-- How many names show under the pointer, where more icons lie at one place.
local NAMES = 8
local NONE = {}

---A node without bounds, as a view shows it.
---@class onlr.editor.Marker
---@field path string
---@field name string
---@field icon string? the name of its icon, or nil for a square
---@field usual string? the picture of where its first component comes from, for an icon that nothing registered

-- The running game's nodes by their numbers as text, as the views know them, of the tree that it sent last.
local running = { tree = nil, byPath = {} } ---@type { tree: table?, byPath: table<string, table> }

local function runningNode(path)
  local tree = runners.running.tree
  if running.tree ~= tree then
    running.tree, running.byPath = tree, {}
    for _, node in ipairs(tree or NONE) do
      running.byPath[tostring(node.n)] = node
    end
  end
  return running.byPath[path]
end

-- The SVG files that types name as their icons, by path: each the name under which ui has it, or false for one that is no picture.
local pictures = {} ---@type table<string, string|false>
for _, name in ipairs({ "onlr.opened", "onlr.closed" }) do
  ecs.event.subscribe(name, function()
    pictures = {}
  end)
end

---Reads the picture of a file again, which changed, before the markers are made anew.
---@param path string
function viewicons.forgetPicture(path)
  pictures[path] = nil
end

-- The icon that a type names: one of ui's or of ONLR's own, or an SVG file of the project, as images/spawner.svg; nil for a file that is
-- no picture.
---@param icon string
---@return string?
local function pictureOf(icon)
  if not icon:find("%.svg$") then
    return icon
  end
  if pictures[icon] == nil then
    local svg, name = format.readFile(cache.absolute(icon)), "onlr.file." .. icon
    pictures[icon] = svg and pcall(ui.registerIcon, name, svg) and name or false
  end
  return pictures[icon] or nil
end

-- A node's icon by its components' types, in the node's order: the one that a type names as its editorIcon (DESIGN 6.5), the first of
-- them, or else the picture of where its first component comes from, which the inspector shows before that one's name (13.4); a cross
-- for a node without components.
---@param types string[]
---@return string icon, string? usual
local function iconOf(types)
  if not types[1] then
    return "onlr.empty"
  end
  local source = shared.typeSource(types[1])
  local usual = source and source.icon or "fileCode"
  for _, name in ipairs(types) do
    local info = project.typeInfo(name)
    if info and info.icon then
      return pictureOf(info.icon) or usual, usual
    end
  end
  return usual, usual
end

---The markers of a view, in the order of drawing, and by their nodes' paths as of. They are kept until the view's nodes, the node file
---or what the preview answered of its types change.
---@param view onlr.editor.View
---@return { of: table<string, onlr.editor.Marker>, [integer]: onlr.editor.Marker }
function viewicons.markers(view)
  local tree = view.live and runners.running.tree or not view.live and view.file and project.tree(view.file) or NONE
  local kept = view.markers
  if kept and kept.tree == tree and kept.byPath == view.byPath then
    return kept
  end
  -- which nodes hold one to see, which has bounds, or draws something without them, as its own holds says: the walk up from each ends at a
  -- node that another marked already. A view of the running game has only the nodes in it, so the game says it of each (DESIGN 12.6)
  local holds = {}
  for _, node in ipairs(view.nodes) do
    holds[node.path] = holds[node.path] or node.holds
    local above = (node.rect or node.holds) and view.byPath[node.parent]
    while above and not holds[above.path] do
      holds[above.path] = true
      above = view.byPath[above.parent]
    end
  end
  local markers = { of = {}, tree = tree, byPath = view.byPath }
  for _, node in ipairs(view.nodes) do
    if not node.rect then
      local known = view.live and runningNode(node.path) or not view.live and tree.index and tree.index[node.path] or NONE
      local marker = { path = node.path, name = known.name or node.name or node.path }
      if not holds[node.path] then
        local types = known.components or NONE
        if not view.live then
          types = project.ordered(types, known.componentOrder)
        end
        marker.icon, marker.usual = iconOf(types)
      end
      markers[#markers + 1], markers.of[node.path] = marker, marker
    end
  end
  view.markers = markers
  return markers
end

---Whether a view shows a node without bounds: every one while the Icons overlay is on, but none that the user hid; without the overlay,
---one that failed, and a chosen one with the Gizmos, whose outline it is.
---@param view onlr.editor.View
---@param node table the view's
---@return boolean
function viewicons.isShown(view, node)
  if not view:isSeen(node) then
    return false
  end
  return view:shows("icons") or node.errors ~= nil or view:shows("gizmos") and view:isChosen(node.path)
end

---Whether a marker that the view shows is at a point of the panel, and its node is not locked, so a click there takes it.
---@param view onlr.editor.View
---@param marker onlr.editor.Marker
---@return boolean
function viewicons.isAt(view, marker, sx, sy)
  local node = view.byPath[marker.path]
  if not node then
    return false
  end
  local x, y = view:toScreen(node.place[5], node.place[6])
  local reach = marker.icon and BOX or SQUARE + AROUND
  return math.abs(sx - x) <= reach and math.abs(sy - y) <= reach and viewicons.isShown(view, node) and not view:isMarked("locked", node.path)
end

---The nodes whose icons are at a point of the panel, the one that draws last first. They show above every node, so they take a click
---before them.
---@param view onlr.editor.View
---@return string[] paths
function viewicons.iconsAt(view, sx, sy)
  local markers, paths = viewicons.markers(view), {}
  for i = #markers, 1, -1 do
    if markers[i].icon and viewicons.isAt(view, markers[i], sx, sy) then
      paths[#paths + 1] = markers[i].path
    end
  end
  return paths
end

-- The markers at a point of the panel, the icons first, as a click chooses them.
---@return onlr.editor.Marker[]
local function pointedAt(view, sx, sy)
  local markers, icons, squares = viewicons.markers(view), {}, {}
  for i = #markers, 1, -1 do
    if viewicons.isAt(view, markers[i], sx, sy) then
      local list = markers[i].icon and icons or squares
      list[#list + 1] = markers[i]
    end
  end
  for _, marker in ipairs(squares) do
    icons[#icons + 1] = marker
  end
  return icons
end

-- The names under the pointer: of the nodes whose icons and squares are there, while nothing is dragged.
---@param view onlr.editor.View
---@return string[] names, onlr.editor.Marker? first
local function namesOf(view)
  if not view.pointerX or view.drag then
    return NONE
  end
  local names, found = {}, pointedAt(view, view.pointerX, view.pointerY)
  for i, marker in ipairs(found) do
    names[i] = marker.name
  end
  if #names > NAMES then
    names[NAMES] = ("and %d more"):format(#names - NAMES + 1)
    for i = #names, NAMES + 1, -1 do
      names[i] = nil
    end
  end
  return names, found[1]
end

---Keeps where the pointer is over a view, or that it left with no place, and draws the view again when the names under it change.
---@param view onlr.editor.View
---@param x number?
---@param y number?
function viewicons.follow(view, x, y)
  view.pointerX, view.pointerY = x, y
  if not format.same(namesOf(view), view.pointed or NONE) then
    view.panel:redraw()
  end
end

---Draws a view's markers above its nodes, the squares under the icons.
---@param view onlr.editor.View
---@param w number the view's size
---@param h number
function viewicons.draw(view, surface, w, h)
  local gizmos, markers = view:shows("gizmos"), viewicons.markers(view)
  local function place(at)
    -- on a whole pixel, so an icon and its box stay together while the view moves
    return math.floor(at * surface.scale + 0.5) / surface.scale
  end
  for _, icons in ipairs({ false, true }) do
    for _, marker in ipairs(markers) do
      local node = view.byPath[marker.path]
      if node and (marker.icon ~= nil) == icons then
        local x, y = view:toScreen(node.place[5], node.place[6])
        if x > -BOX and y > -BOX and x < w + BOX and y < h + BOX and viewicons.isShown(view, node) then
          x, y = place(x), place(y)
          local color = node.errors and "error" or gizmos and view:isChosen(marker.path) and "accent" or "textDim"
          if icons then
            gpu.rounded(surface, x - BOX, y - BOX, BOX * 2, BOX * 2, 4, "panel")
            if color ~= "textDim" then
              gpu.roundedOutline(surface, x - BOX, y - BOX, BOX * 2, BOX * 2, 4, 1, color)
            end
            if not ui.drawIcon(surface, marker.icon, x - PICTURE, y - PICTURE, PICTURE * 2, color) and marker.usual then
              ui.drawIcon(surface, marker.usual, x - PICTURE, y - PICTURE, PICTURE * 2, color)
            end
          else
            gpu.outline(surface, x - SQUARE, y - SQUARE, SQUARE * 2, SQUARE * 2, 1, color)
          end
        end
      end
    end
  end
end

---Draws the names of the nodes whose icons and squares are under the pointer, the one that a click chooses first, below the place, or
---above it where there is no room below: one on each line, as several nodes may lie at one place. It looks as a tooltip does.
---@param view onlr.editor.View
---@param w number the view's size
---@param h number
function viewicons.drawNames(view, surface, w, h)
  local names, first = namesOf(view)
  view.pointed = names
  local node = first and view.byPath[first.path]
  if not node then
    return
  end
  local text, size, font = table.concat(names, "\n"), (fields.textSizes()), draw.font("ui")
  local width, line = font:measure(text, size, surface.scale)
  width = width + 16
  local height = line * #names + 8
  local x, y = view:toScreen(node.place[5], node.place[6])
  x = math.max(4, math.min(x - width / 2, w - width - 4))
  y = y + BOX + 4 + height > h and y - BOX - 4 - height or y + BOX + 4
  gpu.rounded(surface, x, y, width, height, 4, "overlay")
  gpu.roundedOutline(surface, x, y, width, height, 4, 1, "frame")
  gpu.text(surface, font, text, x + 8, y + 4, size, "text")
end

---What a test reads of a view's markers that show: each one's node, icon and place in the panel, and the names under the pointer.
---@param view onlr.editor.View
---@return { path: string, icon: string?, x: number, y: number, failed: boolean? }[] shown, string[] names
function viewicons.testState(view)
  local shown = {}
  for _, marker in ipairs(viewicons.markers(view)) do
    local node = view.byPath[marker.path]
    if node and viewicons.isShown(view, node) then
      local x, y = view:toScreen(node.place[5], node.place[6])
      shown[#shown + 1] = { path = marker.path, icon = marker.icon, x = x, y = y, failed = node.errors ~= nil or nil }
    end
  end
  return shown, (namesOf(view))
end

return viewicons
