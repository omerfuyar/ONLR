-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
local help = dofile("editorhelp.lua")
local read, check, panelOf = help.read, help.check, help.panelOf

local SCALE = 1.5

-- The editor at ecs.scale 1.5, as on a dense screen, set while it runs (OpenECS DESIGN 5.1): the node view draws its world larger, and
-- the pointer finds and moves what is drawn there and in the panels, by the units of the world and of the fields, not by pixels.
local function scaleTest(test)
  local start = read("nodes/start.lua")
  local function waitUntil(condition, seconds)
    return help.waitUntil(test, condition, seconds)
  end
  local scale = 1
  -- a place of the world: a node view starts with the world's point -40, -40 at its top left, at a zoom of 1
  local function at(x, y)
    local view = test.rect(panelOf(test, "onlr.view"))
    return view.x + (x + 40) * scale, view.y + (y + 40) * scale
  end
  -- A is 32 units wide from 40, so its last unit is drawn past 1.5 times its first at the scale
  local function drawn(message)
    check(waitUntil(function()
      return test.pixel(at(42, 42)) == "#FF0000" and test.pixel(at(69, 69)) == "#FF0000" and test.pixel(at(76, 56)) ~= "#FF0000"
    end, 20), message)
  end
  drawn("the node view shows A")

  scale = SCALE
  test.setSetting("ecs.scale", scale)
  test.match(test.setting("ecs.scale"), scale, "the scale")
  drawn("at 1.5, the node view shows A half as large again")

  -- a click in the node view chooses the node there, and a drag moves it by the world's units
  local x, y = at(56, 56)
  test.click(x, y)
  check(waitUntil(function()
    return (test.call("onlr.chosen").paths or {})[1] == "aaaaaa"
  end), "at 1.5, a click chooses A")
  test.wait(0.6)
  x, y = at(68, 68)
  test.drag(x, y, x + 64 * scale, y + 32 * scale)
  test.wait(0.3)
  help.save(test)
  check(read("nodes/start.lua") == start:gsub("posX = 40,\n      posY = 40,", "posX = 104,\n      posY = 72,", 1),
    "at 1.5, a drag moves A by 64 and 32 units:\n" .. read("nodes/start.lua"))
  test.key("Ctrl+Z")
  help.save(test)
  check(read("nodes/start.lua") == start, "the drag is undone")

  -- a number of the inspector, dragged sideways: the field is found where it is drawn
  local inspector = test.rect(panelOf(test, "onlr.inspector"))
  local posX
  check(waitUntil(function()
    posX = (test.panel(panelOf(test, "onlr.inspector")).test.rects or {})["aaaaaa:posX"]
    return posX
  end), "the inspector shows A's Position X")
  x, y = inspector.x + (posX.x + posX.width / 2) * scale, inspector.y + (posX.y + posX.height / 2) * scale
  test.drag(x, y, x + 20 * scale, y)
  test.wait(0.2)
  help.save(test)
  check(read("nodes/start.lua") == start:gsub("posX = 40,", "posX = 60,", 1),
    "at 1.5, 20 units of a drag on Position X add 20:\n" .. read("nodes/start.lua"))
  test.key("Ctrl+Z")
  help.save(test)
  check(read("nodes/start.lua") == start, "the drag on Position X is undone")
  test.screenshot("scale-node.png")

  -- every workspace draws at the scale, with a graph open in the Script workspace and the Shader's: a panel that fails shows a fault
  test.call("onlr.newGraph", "ira-scripts/dense.lua")
  test.call("onlr.openGraph", "ira-scripts/dense.lua")
  test.wait(0.5)
  test.screenshot("scale-script.png")
  test.call("onlr.newGraph", "ira-shaders/dense.lua")
  test.call("onlr.openGraph", "ira-shaders/dense.lua")
  local preview = panelOf(test, "onlr.preview", 3)
  check(waitUntil(function()
    return test.panel(preview).test.shown == true
  end, 20), "at 1.5, the Preview panel shows the ira-shader")
  test.screenshot("scale-shader.png")
  test.call("ecs.workspace.switch4")
  test.wait(0.5)
  test.screenshot("scale-tile.png")
  help.noFault(test)
  test.call("ecs.workspace.switch1")

  scale = 1
  test.setSetting("ecs.scale", scale)
  drawn("back at 1, the node view shows A as before")
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    scaleTest(test)
    help.noFault(test)
  end,
}
