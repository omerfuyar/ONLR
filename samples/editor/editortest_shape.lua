-- The editor's test of the Shape tool (DESIGN 13.3, 16): handles that set a component's own sizes, and the box around several nodes.
-- Runs beside editortest.lua on a copy of the sample of its own. editortest_nodeview.lua tests a shape's edges, a node's bounds and points.

local help = dofile("editorhelp.lua")
local read, check, panelOf, waitUntil = help.read, help.check, help.panelOf, help.waitUntil

local FILE = "nodes/shapes.lua"

-- a component of the project's own with sizes: its bounds are around its node, with a border of 2 that no size counts
help.write("components/zone.lua", [[
local onlr = require("onlr")

local Zone = {}

Zone.wide = onlr.property.integer(40, { handles = "width", min = 16, max = 100 })
Zone.tall = onlr.property.number(20, { handles = "height" })
Zone.reach = onlr.property.number(30, { handles = "radius" })

function Zone:bounds()
  return -self.wide / 2 - 2, -self.tall / 2 - 2, self.wide + 4, self.tall + 4
end

return Zone
]])
-- a component that draws nothing, whose reach is a circle around its node
help.write("components/reach.lua", [[
local onlr = require("onlr")

local Reach = {}

Reach.reach = onlr.property.number(30, { handles = "radius" })

return Reach
]])
-- sizes inside groups: an area by its halves, turned by its angle, which hides while on is false
help.write("components/spot.lua", [[
local onlr = require("onlr")

local Spot = {}

Spot.area = onlr.property.group({
  on = onlr.property.bool(true),
  round = onlr.property.group({
    dx = onlr.property.number(20, { handles = "radiusX" }),
    dy = onlr.property.integer(10, { handles = "radiusY", max = 30 }),
    turn = onlr.property.number(0, { angle = true, handles = "angle" }),
    speed = onlr.property.number(5),
  }, { when = { on = true } }),
})

function Spot:bounds()
  return -8, -8, 16, 16
end

return Spot
]])
-- two circles of one component, and a point on another node
help.write("components/voice.lua", [[
local onlr = require("onlr")

local Voice = {}

Voice.heard = onlr.property.group({
  near = onlr.property.number(30, { handles = "radius" }),
  far = onlr.property.number(60, { handles = "radius" }),
})
Voice.other = onlr.property.node()
Voice.tie = onlr.property.vector(0, 0, { handles = { on = "other" } })

return Voice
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
    { id = "sp0t00", name = "Spot", posX = 160, posY = 60, components = { spot = {} } },
    { id = "v01ce0", name = "Voice", posX = 160, posY = 120, components = { voice = { other = "sqr000" } } },
    { id = "b0th00", name = "Both", posX = 240, posY = 120, components = { spot = {}, voice = {}, onlr = { sprite = { image = "images/coin.png" } } } },
    {
      id = "gu4rd0",
      name = "Guard",
      posX = 280,
      posY = 200,
      components = { reach = {}, onlr = { sprite = { image = "images/coin.png" } } },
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
    help.waitTypes(test, { "zone", "reach", "spot", "voice", "onlr.text", "onlr.shape", "onlr.sprite", "onlr.camera.view", "onlr.camera.limits" })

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

    -- a component of the project's own: its bounds are around the node, so the node's place moves by half; a whole number stays whole; and
    -- a size stays between its min and its max
    choose({ "z0ne00" }, "zone:b zone:l zone:lb zone:lt zone:r zone:rb zone:reach zone:rt zone:t")
    before = drag("zone:r", 11, 0)
    check(nodeOf("z0ne00").components.zone.wide == 51 and near(nodeOf("z0ne00").posX, 245.5), "the right edge widens it, and the left one stays:" .. text())
    undo(before)
    before = drag("zone:r", 180, 0)
    check(nodeOf("z0ne00").components.zone.wide == 100 and near(nodeOf("z0ne00").posX, 270), "at most its max:" .. text())
    undo(before)
    before = drag("zone:l", 100, 0)
    check(nodeOf("z0ne00").components.zone.wide == 16 and near(nodeOf("z0ne00").posX, 252), "at least its min, and the right edge stays:" .. text())
    undo(before)
    before = drag("zone:reach", 0, 40)
    check(near(nodeOf("z0ne00").components.zone.reach, 50), "the handle of a radius sets it by its distance from the middle:" .. text())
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
    choose({ "sqr000" }, "onlr.shape:b onlr.shape:l onlr.shape:lb onlr.shape:lt onlr.shape:r onlr.shape:rb onlr.shape:rt onlr.shape:t")
    before = drag("onlr.shape:r", 0, 16)
    check(near(nodeOf("sqr000").components.onlr.shape.width, 48) and near(nodeOf("sqr000").posX, 200), "a turned shape widens along its own side:" .. text())
    undo(before)

    -- a sprite is scaled by its bounds, and a circle of a script beside it, which draws nothing, has its handle too
    choose({ "gu4rd0" }, "bounds:b bounds:l bounds:lb bounds:lt bounds:r bounds:rb bounds:rt bounds:t reach:reach")
    before = drag("reach:reach", 15, 0)
    check(near(nodeOf("gu4rd0").components.reach.reach, 45) and nodeOf("gu4rd0").sclX == nil, "the circle's edge sets the reach:" .. text())
    undo(before)
    before = drag("bounds:r", 16, 0)
    check(nodeOf("gu4rd0").components.reach.reach == nil and near(nodeOf("gu4rd0").sclX, 2), "and the bounds scale the node:" .. text())
    undo(before)

    -- the halves of an area inside a group: the edges across move together, as the node stays, and the file holds the changed fields alone
    local AREA = "spot:area.round:b spot:area.round:l spot:area.round:lb spot:area.round:lt spot:area.round:r spot:area.round:rb spot:area.round:rt "
      .. "spot:area.round:t"
    local function round()
      local area = nodeOf("sp0t00").components.spot.area
      return area and area.round
    end
    local function area(wanted, what)
      test.match(round(), wanted, what .. ":" .. text())
      check(near(nodeOf("sp0t00").posX, 160) and nodeOf("sp0t00").sclX == nil, "the area's node stays as it is:" .. text())
    end
    choose({ "sp0t00" }, AREA)
    before = drag("spot:area.round:r", 10, 40)
    area({ dx = 30 }, "an edge sets its half alone")
    undo(before)
    before = drag("spot:area.round:lb", -10, 5)
    area({ dx = 30, dy = 15 }, "a corner sets both")
    undo(before)
    before = drag("spot:area.round:rb", 40, 5, "Shift")
    area({ dx = 60, dy = 30 }, "Shift keeps the proportions, up to the max")
    undo(before)
    before = drag("spot:area.round:t", 0, 10)
    area({ dy = 0 }, "an area may be flat")
    undo(before)
    -- turned a quarter, its right edge is its lowest one, and in a box twice as wide it is dy that lies across
    local function set(node, component, name, value)
      before = test.call("onlr.text", file)
      test.call("onlr.setProperty", file, { node }, component, name, value)
      check(waitUntil(test, function() return test.call("onlr.text", file) ~= before end, 4), "the file has the new value of " .. name)
      test.wait(0.3)
    end
    set("sp0t00", "spot", "area", { round = { turn = math.pi / 2 } })
    before = drag("spot:area.round:r", 0, 10)
    check(near(round().dx, 30) and round().dy == nil and near(round().turn, math.pi / 2), "a turned area's edge:" .. text())
    undo(before)
    choose({ "m4rk00", "sp0t00" }, BOX)
    local across = handles()["box:r"].x - handles()["box:l"].x
    before = drag("box:r", across, 0)
    check(round().dx == nil and round().dy == 20 and nodeOf("sp0t00").sclX == nil, "in a box, a turned area grows along its own sides:" .. text())
    undo(before)
    -- one of no size has a corner alone, which opens it; one that hides leaves its node to be scaled
    set("sp0t00", "spot", "area", { round = { dx = 0, dy = 0 } })
    choose({ "sp0t00" }, "spot:area.round:rb")
    drag("spot:area.round:rb", -12, 9)
    area({ dx = 12, dy = 9 }, "a drag to any side opens an area")
    set("sp0t00", "spot", "area", { on = false })
    choose({ "sp0t00" }, "bounds:b bounds:l bounds:lb bounds:lt bounds:r bounds:rb bounds:rt bounds:t")

    -- two circles of one component each have their handle; a point on another node lies in that node's space, which is turned a quarter
    choose({ "v01ce0" }, "voice:heard.far voice:heard.near voice:tie")
    before = drag("voice:heard.far", 20, 0)
    test.match(nodeOf("v01ce0").components.voice.heard, { far = 80 }, "the farther circle's edge sets it alone:" .. text())
    undo(before)
    check(near(handles()["voice:tie"].x - handles()["voice:heard.near"].x, 200 - 190) and near(handles()["voice:tie"].y - handles()["voice:heard.near"].y, 80),
      "the point is on the other node")
    before = drag("voice:tie", 0, 10)
    local tie = nodeOf("v01ce0").components.voice.tie
    check(near(tie.x, 10) and near(tie.y, 0) and near(nodeOf("sqr000").posY, 200), "and is moved in its space:" .. text())
    undo(before)
    set("v01ce0", "voice", "other", "")
    choose({ "v01ce0" }, "voice:heard.far voice:heard.near")
    -- beside a sprite, an area is around the middle of its own component's bounds, here the node's place, where the circles are too
    choose({ "b0th00" }, AREA .. " voice:heard.far voice:heard.near")
    local edge, circle = handles()["spot:area.round:r"], handles()["voice:heard.near"]
    check(near(edge.x - circle.x, 20 - 30) and near(edge.y, circle.y), "an area has its place beside a sprite")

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
