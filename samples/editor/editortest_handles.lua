-- The editor's test of the Shape tool in a view of the running game (DESIGN 12.6, 13.3, 16): its handles change the running node alone, which
-- the game's scripts see at once, and the inspector's Keep writes that into the node file. Runs beside editortest.lua on a copy of the sample
-- of its own. editortest_shape.lua tests the tool in a node file's view.

local help = dofile("editorhelp.lua")
local check, panelOf, waitUntil = help.check, help.panelOf, help.waitUntil
help.playInWindow()

local FILE = "nodes/live.lua"

-- tells what a script reads of its node's shape, whose points it holds since the load; and moves its node once the radius changes, or
-- changes the radius as time goes
help.write("components/teller.lua", [[
local onlr = require("onlr")
local Teller = {}

Teller.told = onlr.property.string("")
Teller.steps = onlr.property.number(0)
Teller.pulses = onlr.property.bool(false)

function Teller:load()
  self.shape = self.node.components.onlr.shape
  self.points, self.radius, self.time = self.shape.points, self.shape.radius, 0
end

function Teller:update(dt)
  self.told = ("%d %d"):format(self.shape.radius, #self.points)
  self.time = self.time + dt
  if self.pulses then
    self.shape.radius = 10 + self.time * 10 % 20
  elseif self.shape.radius ~= self.radius then
    self.radius, self.node.posX, self.steps = self.shape.radius, self.node.posX + self.steps, 0
  end
end

return Teller
]])
help.write(FILE, [[
return {
  format = 1,
  id = "l1ve00",
  name = "Live",
  children = {
    { id = "c4mera", name = "Camera", components = { onlr = { camera = { view = {}, limits = { width = 320, height = 240 } } } } },
    {
      id = "r1ng00",
      name = "Ring",
      posX = 60,
      posY = 60,
      components = { onlr = { shape = { kind = "circle", radius = 30 }, sprite = { image = "images/coin.png" } }, teller = {} },
    },
    {
      id = "l1ne00",
      name = "Line",
      posX = 40,
      posY = 140,
      components = { onlr = { shape = { kind = "line", points = { { x = 0, y = 0 }, { x = 40, y = 0 }, { x = 80, y = 40 } } } }, teller = {} },
    },
    { id = "c01n00", name = "Coin", posX = 200, posY = 60, components = { onlr = { sprite = { image = "images/coin.png" } } } },
    {
      id = "w4lk00",
      name = "Walker",
      posX = 160,
      posY = 180,
      components = { onlr = { shape = { kind = "circle", radius = 20 } }, teller = { steps = 40 } },
    },
    {
      id = "pu1s00",
      name = "Pulse",
      posX = 260,
      posY = 180,
      components = { onlr = { shape = { kind = "circle", radius = 20 } }, teller = { pulses = true } },
    },
  },
}
]])

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    local inspector = panelOf(test, "onlr.inspector")
    help.ready(test)
    -- a drag goes where the pointer does, and not onto a line with another node, which editortest_lines.lua tests
    test.call("onlr.setSetting", "lines", false)
    help.closeViewer(test)
    -- the number of a node file's view, once it shows it
    local function open(file)
      local id
      test.call("onlr.openFile", file)
      check(waitUntil(test, function()
        for _, panel in ipairs(test.panels()) do
          local shown = panel.type == "onlr.view" and test.panel(panel.id).test
          id = shown and shown.file == file and shown.drawn and panel.id or id
        end
        return id ~= nil
      end, 10), "a view shows " .. file)
      return id
    end
    -- the view of start.lua goes below, so both show at once
    open(FILE)
    local other = open("nodes/start.lua")
    test.call("ecs.layout.moveDown")
    test.wait(0.3)
    local viewId = open(FILE)
    help.waitTypes(test, { "teller", "onlr.shape", "onlr.sprite", "onlr.camera.view", "onlr.camera.limits" })
    test.call("onlr.toolShape")
    local before = test.call("onlr.text", FILE)

    local function text()
      return "\n" .. test.call("onlr.text", FILE)
    end
    local function rects()
      return test.panel(inspector).test.rects or {}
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
    -- a component of a node in the file, by the node's place under the first one
    local function kept(i)
      return assert(load(test.call("onlr.text", FILE)))().children[i]
    end
    local function near(a, b)
      return math.abs((a or 0) - b) < 0.01
    end

    test.key("F6")
    local view = test.rect(viewId)
    check(waitUntil(test, function()
      return test.panel(viewId).title == "Running game" and test.call("onlr.running").tree and test.panel(viewId).test.drawn
    end, 20), "the node view shows the running game")
    -- where a point of the world is in the window
    local function at(wx, wy)
      local shown = test.panel(viewId).test
      return view.x + (wx - shown.x) * shown.zoom, view.y + (wy - shown.y) * shown.zoom
    end
    -- chooses a running node by a click on it, and gives the start of its rows' ids, once the view has the handles that it should have
    local function choose(name, wx, wy, wanted)
      local key
      check(waitUntil(test, function()
        for _, node in ipairs(test.call("onlr.running").tree) do
          key = node.name == name and "run" .. node.n or key
        end
        test.click(at(wx, wy))
        test.wait(0.6)
        return rects()[tostring(key) .. ":name"] ~= nil
      end, 10), "a click chooses the running " .. name)
      check(waitUntil(test, function() return names() == wanted end, 4), "the handles of the running " .. name .. ": " .. names())
      return key
    end
    local function game()
      return test.call("onlr.running").values[1]
    end
    local function tells(wanted, what)
      check(waitUntil(test, function() return game().components.teller.told == wanted end, 4), what .. ": " .. game().components.teller.told)
    end
    -- presses a handle and moves it by a distance, without a release
    local function pull(name, dx, dy)
      local h = handles()[name]
      check(h ~= nil, "the Shape tool shows " .. name .. ": " .. names())
      test.press(view.x + h.x, view.y + h.y)
      test.move(view.x + h.x + dx / 2, view.y + h.y + dy / 2)
      test.move(view.x + h.x + dx, view.y + h.y + dy)
      return function()
        test.release(view.x + h.x + dx, view.y + h.y + dy)
      end
    end
    local function keep(id)
      check(waitUntil(test, function() return rects()[id .. ":keep"] ~= nil end, 4), id .. " has a Keep")
      test.click(help.inspected(test, id .. ":keep"))
      test.wait(0.2)
    end

    -- a circle's edge, beside a sprite: the script reads the radius in mid-drag, and Keep comes at the release
    local ring = choose("Ring", 60, 60, "onlr.shape:radius")
    local release = pull("onlr.shape:radius", 20, 0)
    tells("50 0", "the script reads the radius in mid-drag")
    check(rects()[ring .. ":onlr.shape:radius:keep"] == nil and test.call("onlr.text", FILE) == before, "nothing is to be kept yet:" .. text())
    -- Escape gives it back, and the release after it changes nothing
    test.key("Escape")
    tells("30 0", "Escape gives the game the radius from before the drag")
    release()
    test.wait(0.3)
    check(game().components.onlr == nil and near(game().components["onlr.shape"].radius, 30), "and the release leaves it there")
    check(rects()[ring .. ":onlr.shape:radius:keep"] == nil, "with nothing to keep")
    pull("onlr.shape:radius", 20, 0)()
    tells("50 0", "the script reads the radius of the release")
    check(near(game().posX, 60) and near(game().sclX, 1), "the node stays, and is not scaled")
    check(test.call("onlr.text", FILE) == before, "the node file is as it was:" .. text())
    keep(ring .. ":onlr.shape:radius")
    check(near(kept(2).components.onlr.shape.radius, 50), "Keep writes the radius:" .. text())
    test.key("Ctrl+Z")
    check(waitUntil(test, function() return test.call("onlr.text", FILE) == before end, 4), "one undo takes it back:" .. text())

    -- a line's points: a drag moves one, a double click adds one to the script's own list, and Delete takes out the one clicked last
    local line = choose("Line", 60, 160, "onlr.shape:points:1 onlr.shape:points:2 onlr.shape:points:3")
    pull("onlr.shape:points:2", 10, 20)()
    check(waitUntil(test, function()
      local points = game().components["onlr.shape"].points
      return near(points[2].x, 50) and near(points[2].y, 20) and near(points[3].x, 80)
    end, 4), "a drag moves one point of the running line")
    help.fold(test, line .. ":onlr.shape:points")
    check(waitUntil(test, function() return rects()[line .. ":onlr.shape:points#2:keep"] ~= nil end, 4)
      and rects()[line .. ":onlr.shape:points#1:keep"] == nil and rects()[line .. ":onlr.shape:points:keep"] == nil, "which has a Keep, alone")
    test.wait(0.6)
    local x, y = at(105, 170)
    test.click(x, y)
    test.click(x, y)
    tells("16 4", "a double click on the line adds a point, which the script's own list has")
    test.match(game().components["onlr.shape"].points[3], { x = 65, y = 30 }, "between the points of the line under it")
    check(names() == "onlr.shape:points:1 onlr.shape:points:2 onlr.shape:points:3 onlr.shape:points:4", "with a handle: " .. names())
    test.wait(0.6)
    local first = handles()["onlr.shape:points:1"]
    test.click(view.x + first.x, view.y + first.y)
    test.key("Delete")
    tells("16 3", "Delete takes the point clicked last out of the running line")
    keep(line .. ":onlr.shape:points")
    test.match(kept(3).components.onlr.shape.points, { { x = 50, y = 20 }, { x = 65, y = 30 }, { x = 80, y = 40 } }, "Keep writes all of them:" .. text())
    test.key("Ctrl+Z")
    check(waitUntil(test, function() return test.call("onlr.text", FILE) == before end, 4), "one undo takes them back:" .. text())

    -- a camera's limits
    choose("Camera", 300, 100, "onlr.camera.limits:b onlr.camera.limits:l onlr.camera.limits:lb onlr.camera.limits:lt onlr.camera.limits:r "
      .. "onlr.camera.limits:rb onlr.camera.limits:rt onlr.camera.limits:t")
    pull("onlr.camera.limits:lt", 20, 10)()
    check(waitUntil(test, function()
      local limits = game().components["onlr.camera.limits"]
      return near(limits.x, 20) and near(limits.y, 10) and near(limits.width, 300) and near(limits.height, 230)
    end, 4), "the corner of the running camera's limits")

    -- a node without a shape is scaled by its bounds, and stays where its other side is
    choose("Coin", 200, 60, "bounds:b bounds:l bounds:lb bounds:lt bounds:r bounds:rb bounds:rt bounds:t")
    local left, wide = handles()["bounds:l"].x, handles()["bounds:r"].x - handles()["bounds:l"].x
    pull("bounds:r", wide, 0)()
    check(waitUntil(test, function() return near(game().sclX, 2) and near(game().sclY, 1) end, 4), "the bounds scale the running node")
    check(waitUntil(test, function() return math.abs(handles()["bounds:l"].x - left) < 0.01 end, 4), "and its left side stays")

    -- a node that its script moves in mid-drag: the circle's edge goes on with the pointer
    choose("Walker", 160, 180, "onlr.shape:radius")
    local edge = handles()["onlr.shape:radius"]
    test.press(view.x + edge.x, view.y + edge.y)
    test.move(view.x + edge.x + 10, view.y + edge.y)
    check(waitUntil(test, function() return near(game().posX, 200) end, 4), "the script moves the node")
    test.wait(0.3)
    x, y = at(250, 180)
    test.move(x, y)
    test.release(x, y)
    check(waitUntil(test, function() return near(game().components["onlr.shape"].radius, 50) end, 4),
      "the radius is measured from where the node is now: " .. game().components["onlr.shape"].radius)

    -- the handles follow what a script changes, also while the node hierarchy and the inspector show the file of the other view
    local pulse = choose("Pulse", 260, 180, "onlr.shape:radius")
    local function follows()
      local places, count = {}, 0
      waitUntil(test, function()
        local h = handles()["onlr.shape:radius"]
        local place = h and math.floor(h.x) or 0
        count = count + (places[place] and 0 or 1)
        places[place] = true
        return count > 3
      end, 4)
      return count > 3
    end
    check(follows(), "the handle follows the script's radius")
    local below = test.rect(other)
    test.click(below.x + below.width - 10, below.y + 10)
    check(waitUntil(test, function() return rects()[pulse .. ":name"] == nil end, 4), "a click in the other view turns the inspector to its file")
    check(test.panel(viewId).title == "Running game" and follows(), "and the handle still follows")

    test.key("Shift+F5")
    check(waitUntil(test, function() return not test.call("onlr.running").playing end, 10), "the game stops")
    check(test.call("onlr.text", FILE) == before, "what was not kept is gone:" .. text())
    help.noFault(test)
  end,
}
