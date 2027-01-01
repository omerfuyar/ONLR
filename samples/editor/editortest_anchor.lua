-- The editor's test of anchored nodes (DESIGN 10, 13.3, 13.4, 16): the node view shows them at their sides of the game's screen and of a box,
-- another side chosen in the inspector leaves a node where it is, and so does a size that the Shape tool drags. Then a component that puts
-- the nodes under its own in their places, as suit.layout does, whose nodes' outlines follow (6.5).

local help = dofile("editorhelp.lua")
local check, panelOf, waitUntil = help.check, help.panelOf, help.waitUntil

local FILE = "nodes/hud.lua"

-- puts the children of its node beside each other, as wide as their shapes are
help.write("components/beside.lua", [[
local Beside = {}

function Beside:drawEditor()
  local x, moved = 0, false
  for _, child in ipairs(self.node:getChildren()) do
    moved = moved or child.posX ~= x
    child.posX = x
    x = x + child.components.onlr.shape.width
  end
  return moved
end

return Beside
]])
help.write(FILE, [[
return {
  format = 1,
  id = "hud000",
  name = "Hud",
  children = {
    {
      id = "sc0re0",
      name = "Score",
      posX = -10,
      posY = 10,
      components = { onlr = { anchor = { align = "right" }, paint = {}, shape = { width = 60, height = 20 } } },
    },
    {
      id = "b4r000",
      name = "Bar",
      posX = 20,
      posY = -5,
      components = { onlr = { anchor = { align = "stretch", valign = "bottom" }, paint = {}, shape = { height = 20 } } },
    },
    {
      id = "b0x000",
      name = "Box",
      posX = 100,
      posY = 50,
      components = { onlr = { shape = { width = 100, height = 60, origin = { x = 50, y = 30 } } } },
      children = {
        { id = "cl0se0", name = "Close", posX = -5, posY = 5, components = { onlr = { anchor = { align = "right" }, shape = { width = 10, height = 10 } } } },
      },
    },
    { id = "c01n00", name = "Coin", posX = -10, posY = -40, components = { onlr = { anchor = { align = "right", valign = "bottom" }, sprite = { image = "images/coin.png" } } } },
    {
      id = "r0w000",
      name = "Row",
      posY = 100,
      components = { beside = {} },
      children = {
        { id = "f1rst0", name = "First", components = { onlr = { shape = { width = 30, height = 10 } } } },
        { id = "s3c0nd", name = "Second", components = { onlr = { shape = { width = 20, height = 10 } } } },
      },
    },
  },
}
]])

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    -- a drag goes where the pointer does, and not onto a line with another node, which editortest_lines.lua tests
    test.call("onlr.setSetting", "lines", false)
    test.call("onlr.openFile", FILE)
    local viewId
    check(waitUntil(test, function()
      for _, panel in ipairs(test.panels()) do
        if panel.type == "onlr.view" and (test.panel(panel.id).test or {}).file == FILE then
          viewId = panel.id
          return test.panel(viewId).test.drawn
        end
      end
      return false
    end, 20), "a view shows " .. FILE)
    local view = test.rect(viewId)
    help.waitTypes(test, { "beside", "onlr.anchor", "onlr.shape", "onlr.sprite" })

    local function text()
      return "\n" .. test.call("onlr.text", FILE)
    end
    -- where the node view shows a node: its box in the world, left, top, width and height
    local function shown(path)
      for _, node in ipairs(test.call("onlr.view", FILE).nodes) do
        if node.path == path then
          local p, r = node.place, node.rect or { 0, 0, 0, 0 }
          return ("%g %g %g %g"):format(p[1] * r[1] + p[5], p[4] * r[2] + p[6], p[1] * r[3], p[4] * r[4])
        end
      end
    end
    local function shows(path, wanted, what)
      check(waitUntil(test, function() return shown(path) == wanted end, 5), ("%s: %s is at %s, not at %s"):format(what, path, tostring(shown(path)), wanted))
    end
    local function fileHas(needle, what)
      check(help.waitText(test, needle, 4, FILE), what .. text())
    end
    local function choose(paths)
      test.call("onlr.choose", FILE, paths)
      test.wait(0.2)
    end

    -- the screen is the manifest's window, 320 x 240
    shows("sc0re0", "250 10 60 20", "10 from the right")
    shows("b4r000", "20 215 280 20", "as wide as the screen less 20 at each side")
    shows("cl0se0", "135 25 10 10", "in the corner of the box, whatever the box's origin is")

    -- another side, chosen in the inspector: the node stays, and its position counts from there
    local function side(path, name, value)
      choose({ path })
      test.click(help.inspected(test, path .. ":onlr.anchor:" .. name, 0.5))
      test.wait(0.1)
      -- from the list's first, as Down stops at its last
      for _ = 1, 3 do
        test.key("Up")
      end
      test.choose(value)
      test.wait(0.2)
    end
    local start = test.call("onlr.text", FILE)
    side("sc0re0", "align", "center")
    fileHas("posX = 120,", "from the middle of the screen")
    shows("sc0re0", "250 10 60 20", "center")
    side("sc0re0", "valign", "bottom")
    fileHas("posY = -210,", "from the bottom")
    shows("sc0re0", "250 10 60 20", "bottom")
    side("sc0re0", "align", "stretch")
    fileHas("posX = 10,", "the margin is the nearer side's")
    shows("sc0re0", "10 10 300 20", "stretch")
    side("sc0re0", "align", "left")
    shows("sc0re0", "10 10 60 20", "as wide as its shape again, at the side that it was")
    for _ = 1, 4 do
      test.key("Ctrl+Z")
    end
    check(waitUntil(test, function() return test.call("onlr.text", FILE) == start end, 4), "each side is one step of the history:" .. text())
    side("cl0se0", "align", "left")
    fileHas("posX = 85,", "a side of the box")
    shows("cl0se0", "135 25 10 10", "left")
    test.key("Ctrl+Z")
    shows("cl0se0", "135 25 10 10", "undone")

    -- the Shape tool: the edge across stays, though the position counts from the right one
    test.call("onlr.toolShape")
    local function handle(name)
      check(waitUntil(test, function() return (test.panel(viewId).test.handles or {})[name] ~= nil end, 4), "the tool shows " .. name)
      return test.panel(viewId).test.handles[name]
    end
    local function drag(name, dx, dy)
      local h = handle(name)
      test.drag(view.x + h.x, view.y + h.y, view.x + h.x + dx, view.y + h.y + dy)
      test.wait(0.2)
    end
    choose({ "sc0re0" })
    drag("onlr.shape:r", 20, 0)
    fileHas("posX = 10,", "20 wider to the right")
    shows("sc0re0", "250 10 80 20", "the left edge stays")
    test.key("Ctrl+Z")
    shows("sc0re0", "250 10 60 20", "undone")
    drag("onlr.shape:l", -30, 0)
    shows("sc0re0", "220 10 90 20", "the right edge stays")
    fileHas("posX = -10,", "and the distance from the right")
    test.key("Ctrl+Z")
    shows("sc0re0", "250 10 60 20", "undone")
    -- a sprite is scaled, by its bounds
    choose({ "c01n00" })
    local coin = shown("c01n00")
    local x, y, w, h = coin:match("(%S+) (%S+) (%S+) (%S+)")
    drag("bounds:l", -tonumber(w), 0)
    shows("c01n00", ("%g %s %g %s"):format(x - w, y, 2 * w, h), "the right edge stays")
    drag("bounds:r", tonumber(w), 0)
    shows("c01n00", ("%g %s %g %s"):format(x - w, y, 3 * w, h), "the left edge stays")
    test.key("Ctrl+Z")
    test.key("Ctrl+Z")
    shows("c01n00", coin, "undone")
    -- what the anchor stretches has no handle, and its number shows what the anchor makes of it
    choose({ "b4r000" })
    handle("onlr.shape:t")
    for name in pairs(test.panel(viewId).test.handles) do
      check(name == "onlr.shape:t" or name == "onlr.shape:b", "a stretched side has no handle: " .. name)
    end
    check(waitUntil(test, function() return test.panel(panelOf(test, "onlr.inspector")).test.rects["b4r000:onlr.shape:width"] ~= nil end, 4), "Size shows")
    local before = test.call("onlr.text", FILE)
    test.click(help.inspected(test, "b4r000:onlr.shape:width", 0.5))
    test.key("Ctrl+A")
    test.text("50")
    test.key("Return")
    test.wait(0.2)
    check(test.call("onlr.text", FILE) == before, "the width is the anchor's:" .. text())
    -- a component that moves the nodes under its own: while the size of one is dragged, the other's outline goes on too
    shows("s3c0nd", "30 100 20 10", "beside the first")
    choose({ "f1rst0" })
    local h1 = handle("onlr.shape:r")
    test.press(view.x + h1.x, view.y + h1.y)
    test.move(view.x + h1.x + 10, view.y + h1.y)
    test.move(view.x + h1.x + 15, view.y + h1.y)
    shows("f1rst0", "0 100 45 10", "the first is wider")
    shows("s3c0nd", "45 100 20 10", "and the second goes on")
    test.release(view.x + h1.x + 15, view.y + h1.y)
    fileHas("width = 45,", "the drag's width")
    shows("s3c0nd", "45 100 20 10", "after the drag too")
    test.call("onlr.toolMove")
    help.noFault(test)
  end,
}
