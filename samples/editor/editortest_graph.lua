-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
local help = dofile("editorhelp.lua")
local read, check, panelOf = help.read, help.check, help.panelOf

local function graphTest(test)
  local function save()
    test.key("Ctrl+S")
    test.wait()
  end
  local function waitUntil(condition, seconds)
    return help.waitUntil(test, condition, seconds)
  end
  -- a graph (DESIGN 6.8, 13.9): New Ira-Script makes it and shows it in the Script workspace's graph panel, whose list adds blocks;
  -- a drag from a pin to a pin wires them, a field sets a value, and each change is undone as one
  test.call("onlr.newGraph", "ira-scripts/sum.lua")
  test.call("onlr.openGraph", "ira-scripts/sum.lua")
  local graphPanel = panelOf(test, "onlr.graph", 2)
  check(waitUntil(function()
    return test.panel(graphPanel).test.file == "ira-scripts/sum.lua"
  end, 4), "the Script workspace's graph panel shows the new graph")
  local shownWorkspace
  for _, item in ipairs(test.titleBar()) do
    if item.kind == "workspace" then
      shownWorkspace = item.label or item.text
    end
  end
  check(shownWorkspace == nil or tostring(shownWorkspace):find("Script", 1, true), "the Script workspace shows: " .. tostring(shownWorkspace))
  check(read("ira-scripts/sum.lua"):find("format = 1", 1, true), "the graph's file is written:\n" .. read("ira-scripts/sum.lua"))
  -- an ira-script's Needs, under its properties, as a script's needs (DESIGN 6.6, 13.9): Add need offers the types in a core menu
  do
    local add
    check(waitUntil(function()
      add = test.panel(graphPanel).test.rects and test.panel(graphPanel).test.rects["need:add"]
      return add
    end, 4), "the list has Add need")
    local panelRect = test.rect(graphPanel)
    test.click(panelRect.x + add.x + add.width / 2, panelRect.y + add.y + add.height / 2)
    check(waitUntil(function()
      return test.menu() ~= nil
    end, 4), "Add need opens the menu of types")
    test.text("shape")
    test.wait(0.1)
    test.key("Return")
    test.wait(0.2)
    test.key("Ctrl+S")
    test.wait()
    check(read("ira-scripts/sum.lua"):find('needs = {%s*"onlr.shape"'), "Add need writes the needs:\n" .. read("ira-scripts/sum.lua"))
    test.key("Ctrl+Z")
    test.wait(0.2)
    test.key("Ctrl+S")
    test.wait()
    check(not read("ira-scripts/sum.lua"):find("needs", 1, true), "Ctrl+Z takes the need off")
  end
  local board = test.rect(graphPanel)
  local function rects()
    return test.panel(graphPanel).test.rects or {}
  end
  -- a right click on the board opens the list of blocks; the search finds Add, and Return adds it at the click
  local function addBlock(name, x, y, pin)
    local before = {}
    for id in pairs(rects()) do
      before[id] = true
    end
    test.click(board.x + x, board.y + y, 3)
    test.wait(0.2)
    -- the right click opens the core's menu of blocks, which typing searches (DESIGN 13.9)
    check(waitUntil(function()
      return test.menu() ~= nil
    end, 4), "a right click opens the list of blocks")
    test.text(name)
    test.wait(0.1)
    test.key("Return")
    local made
    check(waitUntil(function()
      for id in pairs(rects()) do
        if not before[id] and id:match("^[^:]+:out:" .. (pin or "result") .. "$") then
          made = id:match("^[^:]+")
        end
      end
      return made ~= nil
    end, 4), "the list adds " .. name)
    return made
  end
  -- the graph shares its row with the node view (DESIGN 13.9), so the blocks go where the board shows them whole
  local first = addBlock("Add", 260, 80)
  local second = addBlock("Add", math.min(600, board.width - 240), 160)
  -- the second Add, unsaved, went to the preview, which draws no node view again for an ira-script, so no view owes it a frame,
  -- and the preview is not ended after two seconds (DESIGN 12.1). Each answer is timed on its own, so the view of a moving shader,
  -- which answers at every frame, does not hide the others. The owner saw the preview ended 17 times in five minutes, while each
  -- change of an ira-script owed a frame from every view.
  check(waitUntil(function()
    return test.call("onlr.previewReady")
  end, 20), "the preview runs")
  test.wait(2.5)
  for _, line in ipairs(test.panel(panelOf(test, "console.log", 2)).test.order or {}) do
    check(not line:find("did not answer", 1, true), "an ira-script's change does not end the preview: " .. line)
  end
  local function centre(id)
    local r = rects()[id]
    check(r, "the board shows " .. id)
    return board.x + r.x + r.width / 2, board.y + r.y + r.height / 2
  end
  local fromX, fromY = centre(first .. ":out:result")
  local toX, toY = centre(second .. ":in:a")
  test.drag(fromX, fromY, toX, toY)
  test.wait(0.2)
  save()
  local text = read("ira-scripts/sum.lua")
  check(text:find('a = "' .. first .. '.result"', 1, true), "a drag from a pin to a pin wires them:\n" .. text)
  -- the second Add's b has no wire, so it shows a field
  local field = rects()[second .. ":value:b"]
  check(field, "an input without a wire shows a field")
  test.click(board.x + field.x + field.width / 2, board.y + field.y + field.height / 2)
  test.wait(0.1)
  test.key("Ctrl+A")
  test.text("5")
  test.key("Return")
  test.wait(0.2)
  save()
  text = read("ira-scripts/sum.lua")
  check(text:find("b = 5", 1, true), "the field sets the block's value:\n" .. text)
  test.screenshot("graph-wired.png")
  test.key("Ctrl+Z")
  save()
  text = read("ira-scripts/sum.lua")
  check(not text:find("b = 5", 1, true) and text:find('a = "' .. first .. '.result"', 1, true), "Ctrl+Z takes back the value only:\n" .. text)
  test.key("Ctrl+Z")
  save()
  check(not read("ira-scripts/sum.lua"):find(".result", 1, true), "and again, the wire")
  test.screenshot("graph.png")

  -- a list (DESIGN 6.8, 13.9): New property's list adds one with a Get, whose rows are numbers until Of says another; a wire from it
  -- goes into Get Item's table, whose item then takes the kind of what it feeds
  local get = addBlock("Create list property", 260, 240, "value")
  local item = addBlock("Gives an item of a list", 480, 240, "item")
  fromX, fromY = centre(get .. ":out:value")
  toX, toY = centre(item .. ":in:table")
  test.drag(fromX, fromY, toX, toY)
  test.wait(0.2)
  local of = rects()["property:1:item"]
  check(of ~= nil and rects()["property:1:default"] == nil, "a list property shows Of, and no default")
  test.click(board.x + of.x + of.width / 2, board.y + of.y + of.height / 2)
  test.wait(0.2)
  test.choose("vector")
  test.wait(0.2)
  save()
  text = read("ira-scripts/sum.lua")
  check(text:find('item = "vector"', 1, true) and text:find('kind = "list"', 1, true), "Of sets the kind of the list's rows:\n" .. text)
  check(text:find('table = "' .. get .. '.value"', 1, true), "the list goes into Get Item's table:\n" .. text)
  test.screenshot("graph-list.png")
  -- a name that the graph cannot take is refused as it is typed, and the console says why (DESIGN 13.9)
  for name, why in pairs({ ["end"] = "end is a word of Lua", update = "update is the function of the event Update" }) do
    local nameField = rects()["property:1:name"]
    test.click(board.x + nameField.x + nameField.width / 2, board.y + nameField.y + nameField.height / 2)
    test.wait(0.1)
    test.key("Ctrl+A")
    test.text(name)
    test.key("Return")
    test.wait(0.2)
    save()
    check(read("ira-scripts/sum.lua"):find('name = "list1"', 1, true), "the property keeps its name:\n" .. read("ira-scripts/sum.lua"))
    local said = false
    for _, line in ipairs(test.panel(panelOf(test, "console.log", 2)).test.order or {}) do
      said = said or line:find("The property list1 is not renamed: " .. why, 1, true) ~= nil
    end
    check(said, "the console says why " .. name .. " is refused")
  end
  test.screenshot("graph-name.png")
  os.remove("ira-scripts/sum.lua")
  test.call("ecs.workspace.switch1")
  test.wait(0.2)
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    graphTest(test)
    help.noFault(test)
  end,
}
