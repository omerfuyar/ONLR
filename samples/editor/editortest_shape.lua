-- The editor's test of the Shape tool (DESIGN 13.3, 16): handles that set the sizes of the engine's own components, and the box around
-- several nodes. Runs beside editortest.lua on a copy of the sample of its own. editortest_nodeview.lua tests a shape's edges, a node's
-- bounds and points.

local help = dofile("editorhelp.lua")
local read, check, panelOf, waitUntil = help.read, help.check, help.panelOf, help.waitUntil

local FILE = "nodes/shapes.lua"

-- a component of the project's own with a size that the tool does not know: its bounds are a rectangle to the right of its node
help.write("components/zone.lua", [[
local onlr = require("onlr")

local Zone = {}

Zone.wide = onlr.property.integer(40)

function Zone:bounds()
  return 0, 0, self.wide, 20
end

return Zone
]])
-- one that takes its node's onlr.shape for its size, so it has no bounds of its own while there is one
help.write("components/board.lua", [[
local Board = {}

function Board:bounds()
  if not self.node.components.onlr.shape then
    return 0, 0, 10, 10
  end
end

return Board
]])
help.write(FILE, [[
return {
  format = 1,
  id = "sh4pes",
  name = "Shapes",
  children = {
    { id = "l4bel0", name = "Label", posX = 40, posY = 120, components = { onlr = { text = { text = "one two" } } } },
    { id = "w1de00", name = "Wide", posX = 40, posY = 80, components = { onlr = { text = { text = "one two", width = 100 } } } },
    { id = "z0ne00", name = "Zone", posX = 240, posY = 60, components = { zone = {} } },
    {
      id = "c4mera",
      name = "Camera",
      posX = 10,
      components = { onlr = { camera = { view = {}, limits = { x = 20, y = 160, width = 80, height = 40 } } } },
    },
    { id = "c01n00", name = "Coin", posX = 120, posY = 200, rot = math.pi / 2, components = { onlr = { sprite = { image = "images/coin.png" } } } },
    { id = "sqr000", name = "Square", posX = 200, posY = 200, rot = math.pi / 2, components = { onlr = { shape = {}, paint = {} } } },
    { id = "m4rk00", name = "Mark", posX = 160, posY = 180 },
    { id = "b04rd0", name = "Board", posX = 160, posY = 60, components = { board = {}, onlr = { shape = { width = 40, height = 20 } } } },
    {
      id = "gu4rd0",
      name = "Guard",
      posX = 280,
      posY = 200,
      components = { onlr = { shape = { kind = "circle", radius = 30, origin = { x = 0, y = 10 } }, sprite = { image = "images/coin.png" } } },
    },
    {
      id = "b0x000",
      name = "Box",
      posX = 240,
      posY = 120,
      components = { onlr = { shape = { width = 40, height = 10, origin = { x = 20, y = 5 } }, sprite = { image = "images/coin.png" } } },
    },
    {
      id = "p4th00",
      name = "Path",
      posX = 20,
      posY = 20,
      components = { onlr = { shape = { kind = "line", points = { { x = 0, y = 0 }, { x = 40, y = 0 } } }, sprite = { image = "images/coin.png" } } },
    },
  },
}
]])

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    local viewId = panelOf(test, "onlr.view")
    local view = test.rect(viewId)
    local file = "nodes/start.lua"

    local function nodeOf(id)
      local function find(node)
        if node.id == id then
          return node
        end
        for _, child in ipairs(node.children or {}) do
          local found = find(child)
          if found then
            return found
          end
        end
      end
      return assert(find(assert(load(test.call("onlr.text", file)))()), "no node " .. id)
    end
    local function near(a, b)
      return math.abs((a or 0) - b) < 0.01
    end
    local function handles()
      return test.panel(viewId).test.handles or {}
    end
    local function names()
      local list = {}
      for name in pairs(handles()) do
        list[#list + 1] = name
      end
      table.sort(list)
      return table.concat(list, " ")
    end
    -- chooses nodes, and waits until the tool shows the handles that they have
    local function choose(paths, wanted)
      test.call("onlr.choose", file, paths)
      check(waitUntil(test, function() return names() == wanted end, 4), "the handles of " .. table.concat(paths, ", ") .. ": " .. names())
    end
    -- drags a handle by a distance, and waits until the file has the change
    local function drag(name, dx, dy, keys)
      local before, h = test.call("onlr.text", file), handles()[name]
      check(h ~= nil, "the Shape tool shows " .. name .. ": " .. names())
      test.drag(view.x + h.x, view.y + h.y, view.x + h.x + dx, view.y + h.y + dy, keys)
      check(waitUntil(test, function() return test.call("onlr.text", file) ~= before end, 4), "the drag of " .. name .. " changes the file")
      return before
    end
    local function text()
      return "\n" .. test.call("onlr.text", file)
    end
    -- one undo takes a drag back whole
    local function undo(before)
      test.key("Ctrl+Z")
      check(waitUntil(test, function() return test.call("onlr.text", file) == before end, 4), "one undo takes the drag back:" .. text())
      -- until the preview has the values of before, a handle is where the drag left it
      test.wait(0.3)
    end

    help.ready(test)
    test.call("onlr.toolShape")

    -- several nodes have one box around them, whose handles size them together and keep their places to each other: A's square of 32 at
    -- 40, 40 and B's at 120, 40 grow from the corner across to twice as large, by their shapes' own sizes
    local BOX = "box:b box:l box:lb box:lt box:r box:rb box:rt box:t"
    choose({ "aaaaaa", "bbbbbb" }, BOX)
    local before = drag("box:rb", 112, 32)
    local a, b = nodeOf("aaaaaa"), nodeOf("bbbbbb")
    check(near(a.posX, 40) and near(a.posY, 40) and near(b.posX, 200) and near(b.posY, 40), "the nodes keep their places in the box:" .. text())
    for _, node in ipairs({ a, b }) do
      local shape = node.components.onlr.shape
      check(near(shape.width, 64) and near(shape.height, 64) and node.sclX == nil and node.sclY == nil, "each shape grows by its size:" .. text())
    end
    undo(before)
    -- the left edge, 56 to the left: half as wide again, and the right edge stays
    before = drag("box:l", -56, 20)
    a, b = nodeOf("aaaaaa"), nodeOf("bbbbbb")
    check(near(a.posX, -16) and near(b.posX, 104) and near(a.posY, 40), "the left edge moves both from the right one:" .. text())
    check(near(a.components.onlr.shape.width, 48) and a.components.onlr.shape.height == nil, "and widens them alone:" .. text())
    undo(before)
    -- Shift on a corner keeps the box's proportions
    before = drag("box:rb", 112, 4, "Shift")
    a, b = nodeOf("aaaaaa"), nodeOf("bbbbbb")
    check(near(b.posX, 200) and near(a.components.onlr.shape.width, 64) and near(a.components.onlr.shape.height, 64), "Shift grows both sides:" .. text())
    undo(before)

    -- a node and one that it holds, both chosen: Part's square of 32 at 200, 40 and Tip's of 16, 64 below it. Their sizes and Tip's place
    -- grow, as changes of the instance
    choose({ "p4rt01", "p4rt01/t1p000" }, BOX)
    before = drag("box:b", 0, 80)
    local changes = nodeOf("p4rt01").instance.changes
    check(near(changes["t1p000"].posY, 128) and near(changes["t1p000"].components.onlr.shape.height, 32), "Tip grows, and goes down with the box:" .. text())
    check(near(changes["p4rt00"].components.onlr.shape.height, 64) and near(changes["p4rt00"].posY, 40), "Part grows from the top:" .. text())
    undo(before)

    -- sizes of a component's own, in another node file, which opens in a node view of its own
    test.call("onlr.openFile", FILE)
    file = FILE
    check(waitUntil(test, function()
      for _, panel in ipairs(test.panels()) do
        if panel.type == "onlr.view" and (test.panel(panel.id).test or {}).file == FILE then
          viewId = panel.id
          return test.panel(viewId).test.drawn
        end
      end
      return false
    end, 10), "a view shows " .. FILE)
    view = test.rect(viewId)
    help.waitTypes(test, { "zone", "board", "onlr.text", "onlr.shape", "onlr.sprite", "onlr.camera.view", "onlr.camera.limits" })

    -- a text has its sides, which set Width: from the width of its letters when it had none, and the left one moves the node
    choose({ "l4bel0" }, "onlr.text:l onlr.text:r")
    local right = handles()["onlr.text:r"].x
    before = drag("onlr.text:r", 40, 0)
    local letters = right - handles()["onlr.text:l"].x
    check(near(nodeOf("l4bel0").components.onlr.text.width, letters + 40) and letters > 10, "Width starts from the letters' width:" .. text())
    check(nodeOf("l4bel0").sclX == nil and near(nodeOf("l4bel0").posX, 40), "a text is not scaled:" .. text())
    undo(before)
    choose({ "w1de00" }, "onlr.text:l onlr.text:r")
    before = drag("onlr.text:l", 20, 0)
    check(near(nodeOf("w1de00").components.onlr.text.width, 80) and near(nodeOf("w1de00").posX, 60), "the left side moves the text:" .. text())
    undo(before)

    -- a component of the project's own marks no size: its node, which has no shape, is scaled by its bounds
    local BOUNDS = "bounds:b bounds:l bounds:lb bounds:lt bounds:r bounds:rb bounds:rt bounds:t"
    choose({ "z0ne00" }, BOUNDS)
    before = drag("bounds:r", 40, 0)
    check(nodeOf("z0ne00").components.zone.wide == nil and near(nodeOf("z0ne00").sclX, 2) and near(nodeOf("z0ne00").posX, 240), "the bounds scale it:" .. text())
    undo(before)

    -- a camera's limits set where they are too, and the node, whose camera has bounds without a size, stays
    choose({ "c4mera" }, "onlr.camera.limits:b onlr.camera.limits:l onlr.camera.limits:lb onlr.camera.limits:lt onlr.camera.limits:r "
      .. "onlr.camera.limits:rb onlr.camera.limits:rt onlr.camera.limits:t")
    before = drag("onlr.camera.limits:lt", 10, 15)
    local limits = nodeOf("c4mera").components.onlr.camera.limits
    check(near(limits.x, 30) and near(limits.y, 175) and near(limits.width, 70) and near(limits.height, 25), "the limits' corner:" .. text())
    check(near(nodeOf("c4mera").posX, 10) and nodeOf("c4mera").posY == nil, "the camera's node stays:" .. text())
    undo(before)

    -- a turned shape: its right edge is its lowest one in the world
    local SHAPE = "onlr.shape:b onlr.shape:l onlr.shape:lb onlr.shape:lt onlr.shape:r onlr.shape:rb onlr.shape:rt onlr.shape:t"
    choose({ "sqr000" }, SHAPE)
    before = drag("onlr.shape:r", 0, 16)
    check(near(nodeOf("sqr000").components.onlr.shape.width, 48) and near(nodeOf("sqr000").posX, 200), "a turned shape widens along its own side:" .. text())
    undo(before)

    -- a size is at least one pixel, and the edge across stays
    before = drag("onlr.shape:l", 0, 60)
    check(near(nodeOf("sqr000").components.onlr.shape.width, 1) and near(nodeOf("sqr000").components.onlr.shape.origin.x, -31), "at least a pixel:" .. text())
    undo(before)

    -- a sprite beside a shape: the node has the shape's handles alone, on the shape's own rectangle, not on the bounds of both
    choose({ "b0x000" }, SHAPE)
    check(near(handles()["onlr.shape:r"].x - handles()["onlr.shape:l"].x, 40) and near(handles()["onlr.shape:b"].y - handles()["onlr.shape:t"].y, 10),
      "the handles are on the shape")
    before = drag("onlr.shape:r", 10, 0)
    check(near(nodeOf("b0x000").components.onlr.shape.width, 50) and nodeOf("b0x000").sclX == nil, "and size it:" .. text())
    undo(before)
    -- a circle's edge sets its radius, by its distance from the circle's middle, which its origin moves
    choose({ "gu4rd0" }, "onlr.shape:radius")
    before = drag("onlr.shape:radius", 15, 0)
    test.match(nodeOf("gu4rd0").components.onlr.shape, { radius = 45, origin = { x = 0, y = 10 } }, "the circle's edge sets the radius alone:" .. text())
    check(nodeOf("gu4rd0").sclX == nil and near(nodeOf("gu4rd0").posX, 280), "and the node stays:" .. text())
    undo(before)
    before = drag("onlr.shape:radius", -30, 0)
    check(near(nodeOf("gu4rd0").components.onlr.shape.radius, 1), "at least a pixel:" .. text())
    undo(before)
    -- Escape ends a drag, of a handle or of the node, and puts back what it changed, in the preview too; the release after it does nothing
    local function shownNow()
      for _, node in ipairs(test.call("onlr.view", file).nodes) do
        if node.path == "gu4rd0" then
          return ("%g %g"):format(node.place[5], node.rect[3])
        end
      end
    end
    local whole, edge = test.call("onlr.text", file), handles()["onlr.shape:radius"]
    local shown = shownNow()
    for _, across in ipairs({ 0, -20 }) do
      local x, y = view.x + edge.x + across, view.y + edge.y
      test.press(x, y)
      test.move(x + 10, y)
      test.move(x + 20, y)
      check(waitUntil(test, function() return shownNow() ~= shown end, 4), "the preview follows the drag")
      test.key("Escape")
      check(waitUntil(test, function() return shownNow() == shown end, 4), "Escape puts the node back: " .. shownNow())
      test.move(x + 30, y)
      test.release(x + 30, y)
      test.wait(0.3)
      check(test.call("onlr.text", file) == whole and shownNow() == shown, "and the release changes nothing:" .. text())
      check(names() == "onlr.shape:radius" and near(handles()["onlr.shape:radius"].x, edge.x), "the node stays chosen: " .. names())
    end
    -- a click on empty space waits for a double click's second press before it clears the choice, and leaves what is chosen elsewhere meanwhile
    test.click(view.x + 5, view.y + view.height - 5)
    choose({ "b0x000" }, SHAPE)
    test.wait(0.8)
    check(names() == SHAPE, "a node chosen during the wait stays chosen: " .. names())
    test.click(view.x + 5, view.y + view.height - 5)
    check(waitUntil(test, function() return names() == "" end, 4), "and a click on empty space alone clears the choice: " .. names())
    -- a line's points, beside a sprite
    choose({ "p4th00" }, "onlr.shape:points:1 onlr.shape:points:2")
    before = drag("onlr.shape:points:2", 10, 20)
    test.match(nodeOf("p4th00").components.onlr.shape.points, { { x = 0, y = 0 }, { x = 50, y = 20 } }, "a point moves alone:" .. text())
    undo(before)

    -- in the box, a component that takes its node's shape grows with it, and one that shows more than the shape, as a sprite, is scaled
    choose({ "b04rd0", "gu4rd0" }, BOX)
    before = drag("box:r", handles()["box:r"].x - handles()["box:l"].x, 0)
    local board, guard = nodeOf("b04rd0"), nodeOf("gu4rd0")
    check(near(board.components.onlr.shape.width, 80) and near(board.components.onlr.shape.height or 20, 20) and board.sclX == nil,
      "a script's component grows by its node's shape:" .. text())
    check(near(guard.components.onlr.shape.radius, 30) and near(guard.sclX, 2), "a sprite and its shape stay together:" .. text())
    undo(before)

    -- a sprite has no size of its own, so in the box it is scaled, along its own axes: turned a quarter, it is wider across by its Y. The
    -- square's height is what is across, and a node that shows nothing only moves
    choose({ "c01n00", "sqr000", "m4rk00" }, BOX)
    local w = handles()["box:r"].x - handles()["box:l"].x
    before = drag("box:r", w, 0)
    local coin, square, mark = nodeOf("c01n00"), nodeOf("sqr000"), nodeOf("m4rk00")
    check(coin.sclX == nil and near(coin.sclY, 2), "a turned sprite grows across by its own y:" .. text())
    check(square.sclY == nil and near(square.components.onlr.shape.height, 64) and square.components.onlr.shape.width == nil, "and a turned shape:" .. text())
    check(mark.sclX == nil and mark.sclY == nil and near(mark.posY, 180) and mark.posX > 160, "a node that shows nothing only moves:" .. text())
    undo(before)

    check(read(FILE) ~= "", "the file is there")
    help.noFault(test)
  end,
}
