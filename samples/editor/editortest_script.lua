-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
local help = dofile("editorhelp.lua")
local read, check, panelOf = help.read, help.check, help.panelOf
help.playInWindow()

-- An ira-script (DESIGN 6.8, 13.9): the list adds an event and a flow block, a drag joins their flow, a second block of the event
-- and a wire of kinds that cannot meet are refused with why, by the pointer and in the console, a property dragged with Alt makes a block that sets it, Copy as Lua
-- Script writes the built script, and the Script workspace's node view plays the node file that its dropdown chose, alone.
local function scriptTest(test)
  local function save()
    test.key("Ctrl+S")
    test.wait()
  end
  local function waitUntil(condition, seconds)
    return help.waitUntil(test, condition, seconds)
  end
  local function stopped()
    return not test.call("onlr.running").playing
  end
  test.call("onlr.newGraph", "ira-scripts/door.lua")
  test.call("onlr.openGraph", "ira-scripts/door.lua")
  local graphPanel = panelOf(test, "onlr.graph", 2)
  local function state()
    return test.panel(graphPanel).test
  end
  check(waitUntil(function()
    return state().file == "ira-scripts/door.lua"
  end, 4), "the Script workspace's graph panel shows the new ira-script")
  local board = test.rect(graphPanel)
  local function rects()
    return state().rects or {}
  end
  local function centre(id)
    local r = rects()[id]
    check(r, "the board shows " .. id)
    return board.x + r.x + r.width / 2, board.y + r.y + r.height / 2
  end
  local function count(pattern)
    return select(2, read("ira-scripts/door.lua"):gsub(pattern, ""))
  end
  -- a right click on empty board, where no block is, opens the list; the search finds the block, and Return adds it, whose pin
  -- of the pattern names it; a refused block adds nothing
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
    end, 4), "a right click on empty board opens the list of blocks")
    test.text(name)
    test.wait(0.1)
    test.key("Return")
    local made
    waitUntil(function()
      for id in pairs(rects()) do
        if not before[id] and id:match("^[^:]+:" .. pin .. "$") then
          made = id:match("^[^:]+")
        end
      end
      return made ~= nil
    end, 2)
    return made
  end
  local function consoleSays(text)
    return help.said(test, text)[1] ~= nil
  end
  local key = addBlock("Key Pressed", 270, 40, "flow:out")
  check(key, "the list adds Key Pressed")
  local printer = addBlock("Print", math.min(560, board.width - 200), 40, "flowIn")
  check(printer, "the list adds Print")
  -- a drag from Key Pressed's flow to Print's joins them, and Key Pressed's key, which its flow gives, feeds Print's value
  local fromX, fromY = centre(key .. ":flow:out")
  local toX, toY = centre(printer .. ":flowIn")
  test.drag(fromX, fromY, toX, toY)
  test.wait(0.2)
  fromX, fromY = centre(key .. ":out:key")
  toX, toY = centre(printer .. ":in:value")
  test.drag(fromX, fromY, toX, toY)
  test.wait(0.2)
  save()
  local text = read("ira-scripts/door.lua")
  check(text:find('flow = {%s*out = "' .. printer .. '",'), "a drag from a flow pin to a block's joins their flow:\n" .. text)
  check(text:find('value = "' .. key .. '.key"', 1, true), "the key feeds Print's value:\n" .. text)
  -- a wire dropped on empty space opens the list of blocks with only those that can join it, as a core menu that typing searches;
  -- the chosen one is added there and joined (DESIGN 13.9). An event takes no wire, so the Event family is not offered.
  fromX, fromY = centre(key .. ":out:key")
  test.drag(fromX, fromY, board.x + 400, board.y + board.height - 60)
  check(waitUntil(function()
    return test.menu() ~= nil
  end, 4), "a wire dropped on empty space opens the list")
  local families, order = {}, {}
  for i, entry in ipairs(test.menu() or {}) do
    families[entry.label] = i
    order[#order + 1] = tostring(entry.label)
  end
  check(families.Debug and not families.Event, "the list offers only what can join the wire")
  -- the blocks of the wire's kind first, a text's Text; then, under a heading, those that take any value, as Print
  check(families.Text and families["Takes any value"] and families.Text < families["Takes any value"]
    and families["Takes any value"] < families.Debug, "a text's blocks, then those that take any value: " .. table.concat(order, ", "))
  test.choose("Debug")
  test.choose("Print")
  test.wait(0.2)
  save()
  text = read("ira-scripts/door.lua")
  check(count('type = "debug.print"') == 2 and select(2, text:gsub('value = "' .. key .. '.key"', "")) == 2,
    "the chosen Print is added and joined to the wire:\n" .. text)
  test.key("Ctrl+Z")
  test.wait(0.2)
  save()
  check(count('type = "debug.print"') == 1, "Ctrl+Z takes it back")
  -- a second Key Pressed is refused, with why, as a graph holds one block of each event (DESIGN 6.8)
  check(not addBlock("Key Pressed", 270, board.height - 60, "flow:out"), "a second Key Pressed is refused")
  check(count('type = "event.keypressed"') == 1, "the graph keeps one Key Pressed")
  check(waitUntil(function()
    return consoleSays("Key Pressed cannot be added")
  end, 2), "the console says why a second Key Pressed is refused")
  -- a property dragged onto the board with Alt makes a block that sets it (similar to Unreal's variables) (DESIGN 13.9)
  local add = rects()["property:add"]
  check(add, "the properties' list has its button")
  test.click(board.x + add.x + add.width / 2, board.y + add.y + add.height / 2)
  test.wait(0.2)
  fromX, fromY = centre("property:1")
  test.drag(fromX, fromY, board.x + math.min(560, board.width - 200), board.y + 300, "Alt")
  test.wait(0.2)
  save()
  text = read("ira-scripts/door.lua")
  check(text:find('type = "property.set"', 1, true) and text:find('name = "value1"', 1, true), "Alt makes a Set of the property:\n" .. text)
  local set
  for id in pairs(rects()) do
    local block = id:match("^([^:]+):in:value$")
    if block and block ~= printer then
      set = block
    end
  end
  check(set ~= nil and rects()[set .. ":default"] == nil, "Set Property shows no default field under its property name")
  -- dragging the property without Alt makes a Get Property block, which keeps the editable default field (DESIGN 13.9)
  fromX, fromY = centre("property:1")
  test.drag(fromX, fromY, board.x + math.min(380, board.width - 280), board.y + 300)
  test.wait(0.2)
  local getBlock
  for id in pairs(rects()) do
    local block = id:match("^([^:]+):default$")
    if block then
      getBlock = block
    end
  end
  check(getBlock ~= nil and getBlock ~= set, "Get Property still shows the property's editable default field")
  test.key("Ctrl+Z")
  test.wait(0.2)
  -- the key, a string, cannot feed the Set of a number: the wire is refused, and the console says why
  if set then
    fromX, fromY = centre(key .. ":out:key")
    toX, toY = centre(set .. ":in:value")
    -- while the wire is over the pin that refuses it, the pin says why by the pointer (OpenECS-std's onDragOver)
    test.press(fromX, fromY)
    test.move(fromX + 20, fromY)
    test.move(toX, toY)
    check(state().note == "Input value: a string cannot join Set Property, which takes number",
      "the refused pin says why by the pointer: " .. tostring(state().note))
    test.release(toX, toY)
    test.wait(0.2)
    check(waitUntil(function()
      return consoleSays("The wire is refused")
    end, 2), "the console says why the wire is refused")
  end
  -- type description (collapsible section above Properties) and property description ([i] toggle -> Note row)
  local descHeading = rects()["description:heading"]
  check(descHeading, "an ira-script has a collapsible Description section")
  test.click(board.x + descHeading.x + descHeading.width / 2, board.y + descHeading.y + descHeading.height / 2)
  check(waitUntil(function()
    return rects()["description:text"] ~= nil
  end, 4), "clicking Description unfolds its field")
  local descField = rects()["description:text"]
  test.click(board.x + descField.x + descField.width / 2, board.y + descField.y + descField.height / 2)
  test.text("Opens a door.")
  -- the field holds several lines, and shows them all
  test.key("Shift+Return")
  test.text("Slowly.")
  test.key("Return")
  check(waitUntil(function()
    return test.call("onlr.text", "ira-scripts/door.lua"):find('description = "Opens a door.\\nSlowly."', 1, true) ~= nil
  end, 4), "type description is stored in the ira-script file")
  check(rects()["description:text"].height > descField.height * 1.5, "the field is as tall as its two lines")

  local descToggle = rects()["property:1:descToggle"]
  check(descToggle, "each property card has a description toggle button")
  test.click(board.x + descToggle.x + descToggle.width / 2, board.y + descToggle.y + descToggle.height / 2)
  check(waitUntil(function()
    return rects()["property:1:desc"] ~= nil
  end, 4), "clicking the description toggle reveals the Description field")
  local descInput = rects()["property:1:desc"]
  test.click(board.x + descInput.x + descInput.width / 2, board.y + descInput.y + descInput.height / 2)
  test.text("Door speed.")
  test.key("Return")
  check(waitUntil(function()
    return test.call("onlr.text", "ira-scripts/door.lua"):find('description = "Door speed."', 1, true) ~= nil
  end, 4), "property description is stored in options.description")
  test.key("Ctrl+Z")
  check(waitUntil(function()
    return not test.call("onlr.text", "ira-scripts/door.lua"):find('description = "Door speed."', 1, true)
  end, 4), "Ctrl+Z undoes the property description")
  test.key("Ctrl+Shift+Z")
  check(waitUntil(function()
    return test.call("onlr.text", "ira-scripts/door.lua"):find('description = "Door speed."', 1, true) ~= nil
  end, 4), "Ctrl+Shift+Z redoes the property description")

  -- the range of a number, in the same part: an empty side is no limit, the default stays inside, and a range upside down is refused
  local function door()
    return test.call("onlr.text", "ira-scripts/door.lua")
  end
  local before = door()
  local function typeIn(id, text)
    local field = rects()["property:1:" .. id]
    test.click(board.x + field.x + field.width / 2, board.y + field.y + field.height / 2)
    test.key("Ctrl+A")
    if text == "" then
      test.key("Delete")
    else
      test.text(text)
    end
    test.key("Return")
    test.wait(0.1)
  end
  local function has(text, what)
    check(waitUntil(function()
      return door():gsub("%s+", " "):find(text, 1, true) ~= nil
    end, 4), what .. ":\n" .. door())
  end
  check(rects()["property:1:min"] and rects()["property:1:max"], "a number's info shows its range")
  typeIn("max", "8")
  has('{ description = "Door speed.", max = 8, }', "the most value alone")
  typeIn("min", "5")
  has('{ description = "Door speed.", max = 8, min = 5, }', "both sides")
  local ranged = door()
  typeIn("min", "9")
  check(door() == ranged and consoleSays("The range of value1 is not changed: 9 is not below 8"), "a range upside down is refused:\n" .. door())
  typeIn("default", "20")
  has("default = 8", "a default is kept inside the range")
  -- the two changes of Max in a row are one record, for which a slow computer needs more than history.mergeTime's second
  test.setSetting("history.mergeTime", 10)
  typeIn("max", "7")
  has("default = 7", "and follows it")
  typeIn("max", "")
  has('{ description = "Door speed.", min = 5, }', "an emptied side is no limit")
  test.setSetting("history.mergeTime", nil)
  for _ = 1, 4 do
    test.key("Ctrl+Z")
  end
  check(waitUntil(function()
    return door() == before
  end, 4), "Ctrl+Z undoes the range:\n" .. door())

  -- clearing the panel via file removal and reopening it reuses the panel and resets openDescriptions
  save()
  local savedDoor = read("ira-scripts/door.lua")
  os.remove("ira-scripts/door.lua")
  check(waitUntil(function()
    return rects()["property:1:descToggle"] == nil
  end, 8), "removing the graph clears the panel")
  local f = assert(io.open("ira-scripts/door.lua", "wb"))
  f:write(savedDoor)
  f:close()
  test.call("onlr.openGraph", "ira-scripts/door.lua")
  check(waitUntil(function()
    return rects()["property:1:descToggle"] ~= nil and rects()["property:1:desc"] == nil
  end, 8), "reopening the graph on the same panel starts with property descriptions collapsed")

  save()
  test.screenshot("script.png")
  -- Copy as Lua script writes the built script into components/, where the save dialog starts
  local copy = rects().copyLua
  check(copy, "an ira-script's panel has Copy as Lua script")
  test.click(board.x + copy.x + copy.width / 2, board.y + copy.y + copy.height / 2)
  check(waitUntil(function()
    return test.fileDialog() ~= nil
  end, 8), "Copy as Lua script asks where to write")
  local target = test.fileDialog().location
  check(tostring(target):find("components/door_generated%.lua$"), "the dialog starts at <name>_generated.lua in components/: " .. tostring(target))
  test.fileDialog({ target })
  check(waitUntil(function()
    return read(target):find("keypressed", 1, true) ~= nil
  end, 4), "Copy as Lua script writes the built script:\n" .. read(target))
  check(read(target):find("Do not rename it to door.lua", 1, true), "and warns against the graph's name:\n" .. read(target))
  check(read(target):find('Door.description = "Opens a door.\\nSlowly."', 1, true), "Copy as Lua script emits type description:\n" .. read(target))
  check(read(target):find('description = "Door speed."', 1, true), "Copy as Lua script emits property description:\n" .. read(target))
  os.remove(target)
  -- the graph's own name is refused, as a script and an ira-script of one name stop the project loading, also in a path as Windows' dialog
  -- gives it
  test.click(board.x + copy.x + copy.width / 2, board.y + copy.y + copy.height / 2)
  check(waitUntil(function()
    return test.fileDialog() ~= nil
  end, 8), "Copy as Lua script asks again")
  local clash = target:gsub("door_generated%.lua$", "door.lua")
  test.fileDialog({ (clash:gsub("/", "\\")) })
  test.wait(0.3)
  local refused = false
  for _, entry in ipairs(test.call("console.entries")) do
    refused = refused or entry.text:find("Copy as Lua script does not write components/door.lua", 1, true) ~= nil
  end
  check(read(clash) == "" and refused, "Copy as Lua script does not write the graph's name, and says why")

  -- the Script workspace's node view follows the Node workspace at first; its dropdown chooses a node file of its own, which F5 plays alone,
  -- with the ira-script on its node (DESIGN 13.9). The node moves at each step, so the game tells of it with each frame, and it takes long
  -- to draw in a node view, so the game reads what the view asks only after the next one
  help.write("components/mover.lua", [[
local Mover = {}

function Mover:update(dt)
  self.node.posX = self.node.posX + dt
end

function Mover:drawEditor()
  love.timer.sleep(0.15)
end

return Mover
]])
  local file = assert(io.open("nodes/doortest.lua", "wb"))
  file:write('---@type onlr.NodeFile\nreturn {\n  format = 1,\n  id = "d00r00",\n  name = "DoorTest",\n  components = {\n    door = {},\n    marker = {},\n    mover = {},\n  },\n}\n')
  file:close()
  test.wait(0.5)
  local viewPanel = panelOf(test, "onlr.view", 2)
  test.match(test.panel(viewPanel).test.follow, true, "the Script workspace's node view follows the Node workspace")
  check(test.panel(viewPanel).title:find("^Follow Node workspace: "), "its title says so: " .. test.panel(viewPanel).title)
  local view = test.rect(viewPanel)
  test.click(view.x + 60, view.y + 16)
  test.wait(0.2)
  local labels = {}
  for _, entry in ipairs(test.menu() or {}) do
    labels[#labels + 1] = entry.label
  end
  -- it offers only the node files whose nodes use the ira-script shown, door, which start.lua's do not
  local listed = table.concat(labels, ",")
  check(labels[1] == "Follow Node workspace" and listed:find("nodes/doortest.lua", 1, true) and not listed:find("nodes/start.lua", 1, true),
    "its dropdown: " .. table.concat(labels, ", "))
  test.choose("nodes/doortest.lua")
  test.wait(0.3)
  test.match(test.panel(viewPanel).test, { follow = false, file = "nodes/doortest.lua" }, "the dropdown chooses a node file of its own")
  test.screenshot("script-view.png")
  os.remove("played.txt")
  test.key("F5")
  check(waitUntil(function()
    return read("played.txt") ~= ""
  end, 8), "Play plays in the Script workspace")
  check(read("played.txt") == "DoorTest", "Play plays the chosen node file alone: " .. read("played.txt"))
  test.wait(0.5)
  test.screenshot("script-play.png")
  -- a file chosen in the dropdown while the game plays opens in the view, which lets the game's nodes go: the frame that the game draws
  -- meanwhile changes nothing there (DESIGN 12.6)
  check(test.panel(viewPanel).title == "Running game", "the view shows the game: " .. test.panel(viewPanel).title)
  test.click(view.x + 60, view.y + 16)
  test.wait(0.2)
  test.choose("Follow Node workspace")
  test.wait(0.5)
  test.match(test.panel(viewPanel).test, { follow = true, drawn = true }, "Follow Node workspace follows it again")
  test.match(test.panel(viewPanel).title, "Follow Node workspace: start.lua", "and shows its file while the game plays")
  test.screenshot("script-play-file.png")
  help.noFault(test)
  test.key("Shift+F5")
  check(waitUntil(stopped, 10), "the game stops")
  -- following the Node workspace again, Play plays the game from its start
  os.remove("played.txt")
  test.key("F5")
  check(waitUntil(function()
    return read("played.txt") ~= ""
  end, 8), "Play plays the game")
  check(read("played.txt") == "Start", "Play plays the game from its start while the view follows the Node workspace: " .. read("played.txt"))
  test.wait(0.5)
  os.remove("played.txt")
  -- a node file opened while the Script workspace shows opens in the Node workspace's node views, and the Node workspace shows; the
  -- Script workspace's view stays as it was, with the game in it (DESIGN 12.6, 13.3)
  test.call("onlr.openFile", "nodes/doortest.lua")
  local opened
  check(waitUntil(function()
    for _, panel in ipairs(test.panels()) do
      if panel.type == "onlr.view" and panel.workspace == 1 and test.panel(panel.id).test.file == "nodes/doortest.lua" then
        opened = panel.id
      end
    end
    return opened ~= nil
  end, 4), "a node file opened from the Script workspace opens in the Node workspace's node views")
  local shown
  for _, item in ipairs(test.titleBar()) do
    shown = item.kind == "workspace" and item.label or shown
  end
  check(tostring(shown):find("Node", 1, true), "and the Node workspace shows: " .. tostring(shown))
  test.match(test.panel(viewPanel).test.follow, true, "the Script workspace's node view still follows the Node workspace")
  test.match(test.panel(viewPanel).title, "Running game", "and shows the game")
  test.screenshot("script-opens-node.png")
  test.key("Shift+F5")
  check(waitUntil(stopped, 10), "the game stops again")
  test.wait(0.1)
  test.match(test.panel(viewPanel).title, "Follow Node workspace: doortest.lua", "and the opened file after the game, which it followed to")
  -- its view closes again, and the Script workspace shows, where the graph is
  test.call("ecs.layout.close")
  test.call("ecs.workspace.switch2")
  test.wait(0.2)
  -- the list's Event holds a submenu for each kind of event, as Keyboard (DESIGN 13.9)
  test.click(board.x + 270, board.y + board.height - 40, 3)
  test.wait(0.2)
  test.choose("Event")
  test.choose("Keyboard")
  test.choose("Key Released")
  test.wait(0.2)
  save()
  check(count('type = "event.keyreleased"') == 1, "Event › Keyboard › Key Released adds its block")
  -- a type in a folder of the engine's is in a submenu of its folder: Calls › Engine › camera › view (DESIGN 13.9)
  test.move(board.x + board.width - 40, board.y + 40)
  test.key("Shift+A")
  test.wait(0.2)
  test.choose("Calls")
  test.choose("Engine")
  test.choose("camera")
  test.choose("view")
  local viewCalls = {}
  for _, entry in ipairs(test.menu() or {}) do
    viewCalls[#viewCalls + 1] = tostring(entry.label)
  end
  check(table.concat(viewCalls, ","):find("view:toWorld", 1, true), "Calls › Engine › camera › view: " .. table.concat(viewCalls, ", "))
  for _ = 1, 6 do
    if test.menu() then
      test.key("Escape")
      test.wait(0.1)
    end
  end
  -- a call that gives an object of a LÖVE class names it in its tooltip, so the list's search finds it by the class: ImageData
  -- finds love.window.getIcon (DESIGN 13.9)
  test.move(board.x + board.width - 40, board.y + 40)
  test.key("Shift+A")
  test.wait(0.2)
  test.text("ImageData")
  test.wait(0.2)
  local byClass = {}
  for _, entry in ipairs(test.menu() or {}) do
    byClass[#byClass + 1] = tostring(entry.label)
  end
  check(table.concat(byClass, ","):find("getIcon", 1, true), "a search of a class finds the calls that give it: " .. table.concat(byClass, ", "))
  for _ = 1, 6 do
    if test.menu() then
      test.key("Escape")
      test.wait(0.1)
    end
  end
  -- a message that a package sends, as its manifest lists it, is an event of its package: Event › Engine › Tile Changed, a
  -- Message of its name whose arguments have their kinds (DESIGN 6.8)
  test.move(board.x + board.width - 40, board.y + 40)
  test.key("Shift+A")
  test.wait(0.2)
  test.choose("Event")
  test.choose("Engine")
  test.choose("Tile Changed")
  test.wait(0.2)
  save()
  check(count('name = "tileChanged"') == 1 and count('arguments = "column: integer, row: integer"') == 1,
    "Event › Engine › Tile Changed adds a Message of its name and arguments:\n" .. read("ira-scripts/door.lua"))
  local column
  for id in pairs(rects()) do
    column = column or id:match("^([^:]+):out:column$")
  end
  check(column, "its arguments are its outputs")
  -- a placed Message of a package's message says when it is sent, as its entry in the list does, below why it is amber, as
  -- nothing runs after it (DESIGN 13.9)
  local messageBox = rects()[column]
  test.move(board.x + messageBox.x + messageBox.width / 2, board.y + messageBox.y + 8)
  check(waitUntil(function()
    local tip = test.tooltip()
    return tip ~= nil and tip.text == "Nothing runs after it: wire its out to a block\nA tile of the grid changed"
  end, 4), "a placed message's tooltip: " .. tostring(test.tooltip() and test.tooltip().text))
  -- a block that the graph can do without, as a Message with nothing after it, is amber, with why (DESIGN 13.9)
  check(waitUntil(function()
    return (state().warnings or {})[column] == "Nothing runs after it: wire its out to a block"
  end, 2), "an event with nothing after it warns")
  check(waitUntil(function()
    return consoleSays("Message: Nothing runs after it: wire its out to a block")
  end, 2), "and the console says so")
  -- Ctrl+F finds a block of the graph, chooses it and shows it (DESIGN 13.9)
  test.move(board.x + board.width - 40, board.y + 40)
  test.key("Ctrl+F")
  test.wait(0.2)
  check(test.menu() ~= nil, "Ctrl+F opens the graph's blocks")
  test.text("tileChanged")
  test.wait(0.1)
  test.key("Return")
  check(waitUntil(function()
    return table.concat(state().chosen or {}, ",") == column
  end, 2), "Ctrl+F's block is chosen: " .. table.concat(state().chosen or {}, ","))
  -- Search everything finds a graph's block too
  save()
  test.key("Ctrl+K")
  test.wait(0.3)
  test.text("tileChanged")
  test.wait(0.3)
  local foundBlock = (test.call("onlr.paletteShown") or {}).shown or {}
  check(foundBlock[1] == "Block Message  tileChanged ira-scripts/door.lua", "Search everything finds the block: " .. tostring(foundBlock[1]))
  test.key("Escape")
  test.wait(0.1)
  test.move(board.x + board.width - 40, board.y + 40)
  test.key("Ctrl+F")
  test.wait(0.2)
  test.text("Key Pressed")
  test.wait(0.1)
  test.key("Return")
  check(waitUntil(function()
    return table.concat(state().chosen or {}, ",") == key
  end, 2), "Ctrl+F chooses Key Pressed: " .. table.concat(state().chosen or {}, ","))
  test.key("Ctrl+K")
  test.wait(0.2)
  test.text("tileChanged")
  test.wait(0.3)
  local shownBefore = table.concat(((test.call("onlr.paletteShown") or {}).shown or {}), " | ")
  test.key("Return")
  check(waitUntil(function()
    return table.concat(state().chosen or {}, ",") == column
  end, 2), "and Return chooses it in its graph: " .. table.concat(state().chosen or {}, ",") .. ", the palette showed " .. shownBefore)
  -- frames (DESIGN 13.9): a block's Add Frame puts one around the chosen blocks; typing names it by Rename to; a drag of its title moves it
  -- with the blocks inside it; Delete takes it away and leaves the blocks
  test.call("onlr.showBlock", "ira-scripts/door.lua", key)
  test.wait(0.2)
  local keyTitle = rects()[key]
  test.click(board.x + keyTitle.x + keyTitle.width / 2, board.y + keyTitle.y + 8, 3)
  test.wait(0.2)
  test.choose("Add Frame")
  test.wait(0.2)
  save()
  local frameId = read("ira-scripts/door.lua"):match('frames = {%s*{.-id = "([^"]+)"')
  check(frameId, "Add Frame adds a frame to the graph's file:\n" .. read("ira-scripts/door.lua"))
  check(table.concat(state().chosen or {}, ",") == frameId, "and chooses it")
  local frameBox, keyBefore = rects()[frameId .. ":title"], rects()[key]
  check(frameBox and keyBefore and frameBox.x <= keyBefore.x and frameBox.y <= keyBefore.y, "around the chosen block")
  test.click(board.x + frameBox.x + frameBox.width - 12, board.y + frameBox.y + frameBox.height / 2, 3)
  test.wait(0.2)
  test.text("Movement")
  test.wait(0.1)
  test.choose("Rename to")
  test.wait(0.2)
  save()
  check(read("ira-scripts/door.lua"):find('title = "Movement"', 1, true), "Rename to names the frame by what was typed")
  frameBox = rects()[frameId .. ":title"]
  local fx, fy = board.x + frameBox.x + frameBox.width - 12, board.y + frameBox.y + frameBox.height / 2
  test.drag(fx, fy, fx + 64, fy + 32)
  test.wait(0.2)
  local keyAfter = rects()[key]
  check(keyAfter and keyAfter.x > keyBefore.x and keyAfter.y > keyBefore.y, "a drag of its title moves the blocks inside it")
  test.key("Delete")
  test.wait(0.2)
  save()
  check(not read("ira-scripts/door.lua"):find("frames = ", 1, true) and rects()[key], "Delete takes the frame away and leaves its blocks")
  test.key("Ctrl+Z")
  test.wait(0.2)
  save()
  check(read("ira-scripts/door.lua"):find('title = "Movement"', 1, true), "Undo brings it back")
  -- functions (DESIGN 13.9): Make Function puts the chosen blocks in a function, named by what was typed, with one block that
  -- uses it in their place, wired as they were; a double click goes into it, whose list shows its inputs; Escape comes back out
  test.call("onlr.showBlock", "ira-scripts/door.lua", printer)
  test.wait(0.2)
  local printTitle = rects()[printer]
  test.click(board.x + printTitle.x + printTitle.width / 2, board.y + printTitle.y + 8, 3)
  test.wait(0.2)
  test.text("Say")
  test.wait(0.1)
  test.choose("Make Function")
  test.wait(0.2)
  save()
  local made = read("ira-scripts/door.lua")
  local fid = made:match('type = "function%.([^"]+)"')
  check(fid and made:find('name = "Say"', 1, true), "Make Function makes a function named by what was typed:\n" .. made)
  local use = state().chosen[1]
  check(use and made:find('type = "function.' .. fid .. '"', 1, true), "and a block that uses it, which is chosen")
  check(made:find('key = "' .. key .. '.key"', 1, true) and made:find('kind = "string"', 1, true),
    "what fed Print is the function's input, of its kind:\n" .. made)
  check(made:find('out = "' .. use .. '"', 1, true), "and Key Pressed's flow runs the block that uses it")
  waitUntil(function()
    return rects()[use] ~= nil
  end, 2)
  local useRect = rects()[use]
  check(useRect, "the block that uses it shows: " .. tostring(use))
  test.click(board.x + useRect.x + useRect.width / 2, board.y + useRect.y + 8)
  test.click(board.x + useRect.x + useRect.width / 2, board.y + useRect.y + 8)
  test.wait(0.3)
  check((state().inside or {})[1] == fid, "a double click goes into the function: " .. tostring((state().inside or {})[1]))
  check(rects()["path:0"] and rects()["inputs:1"] and rects()[printer], "whose list shows its inputs, above its blocks the path back")
  test.screenshot("graph-function.png")
  test.key("Escape")
  test.wait(0.2)
  check((state().inside or {})[1] == nil and (state().chosen or {})[1] == use, "Escape comes back out, with the block that uses it chosen")
  test.key("Ctrl+Z")
  test.wait(0.2)
  save()
  check(not read("ira-scripts/door.lua"):find("functions = ", 1, true) and count('type = "debug.print"') == 1,
    "Undo puts the blocks back")
  -- a block that names a component type has Go to Type in its menu, which opens the type's file (DESIGN 13.9)
  local getter = addBlock("Get Component", math.min(820, board.width - 220), board.height - 200, "in:node")
  check(getter, "the list adds Get Component")
  test.click(centre(getter .. ":option:type"))
  test.wait(0.2)
  test.text("thing")
  test.wait(0.1)
  test.key("Return")
  test.wait(0.2)
  local getterBox = rects()[getter]
  test.click(board.x + getterBox.x + getterBox.width / 2, board.y + getterBox.y + 8, 3)
  test.wait(0.2)
  local labels = {}
  for _, entry in ipairs(test.menu() or {}) do
    labels[#labels + 1] = tostring(entry.label)
  end
  check(table.concat(labels, ","):find("Go to Type", 1, true), "Get Component's menu has Go to Type: " .. table.concat(labels, ", "))
  test.key("Escape")
  test.wait(0.1)
  -- a call's block follows its function's annotations when they change on disk, as one change that is undone (DESIGN 13.9)
  help.makeFolder(test, "shared")
  local calc = assert(io.open("shared/calc.lua", "wb"))
  calc:write("local calc = {}\n---Twice a number.\n---@param x number # The number to double\n---@return number value\n---@pure\n"
    .. "function calc.twice(x)\n  return x * 2\nend\nreturn calc\n")
  calc:close()
  test.wait(1)
  local twice = addBlock("twice", 270, board.height - 120, "out:value")
  check(twice, "the search adds a call of shared/'s twice")
  save()
  -- a call's pin says what its annotations say of it, which the graph's file does not keep (DESIGN 13.9)
  check(not read("ira-scripts/door.lua"):find("%sdoc = "), "the graph keeps no call's docs")
  test.move(centre(twice .. ":in:x"))
  check(waitUntil(function()
    local tip = test.tooltip()
    return tip ~= nil and tip.text == "x: number\nThe number to double"
  end, 4), "a call's pin's tooltip: " .. tostring(test.tooltip() and test.tooltip().text))
  calc = assert(io.open("shared/calc.lua", "wb"))
  calc:write("local calc = {}\n---A number times another.\n---@param x number\n---@param by number\n---@return number value\n"
    .. "---@pure\nfunction calc.twice(x, by)\n  return x * by\nend\nreturn calc\n")
  calc:close()
  check(waitUntil(function()
    return consoleSays("calc\").twice changed") or consoleSays("twice changed")
  end, 6), "the console says that the block takes its function's new pins")
  save()
  check(count('name = "by"') == 1, "the block takes the new parameter by")
  test.key("Ctrl+Z")
  test.wait(0.2)
  save()
  check(count('name = "by"') == 0, "Undo gives the block its pins back")
  -- and they stay so: a save, which looks at the functions again, gives the block no pins that the undo took away
  test.wait(0.3)
  save()
  check(count('name = "by"') == 0, "the block keeps what Undo gave it after a save")
  -- what changes every block of a graph reaches those in its functions, whichever the panel shows: a call there takes its new pins when the
  -- graph opens, and a property's new name goes into each block that reads the graph's own, and into none that reads another component's
  local call = read("ira-scripts/door.lua"):match("call = (%b{})")
  check(call, "the graph keeps the call's pins")
  help.write("ira-scripts/scopes.lua", ([[
---@type onlr.Graph
return {
  format = 1,
  properties = { { name = "value", kind = "number", default = 1 } },
  blocks = { { id = "use001", type = "function.fun001", x = 0, y = 0 } },
  functions = { { id = "fun001", name = "Inner", flow = true, blocks = {
    { id = "cal001", type = "call.function", x = 200, y = 200, call = %s },
    { id = "get001", type = "component.get", x = 0, y = 200, values = { type = "thing" } },
    { id = "inn001", type = "function.in", x = 0, y = 0 },
    { id = "oth001", type = "property.get", x = 200, y = 400, inputs = { component = "get001.component" }, values = { kind = "number", name = "value" } },
    { id = "out001", type = "function.out", x = 400, y = 0 },
    { id = "own001", type = "property.get", x = 0, y = 400, values = { name = "value" } },
  } } },
}
]]):format(call))
  test.wait(0.5)
  test.call("onlr.openGraph", "ira-scripts/scopes.lua")
  check(waitUntil(function()
    return (test.call("onlr.text", "ira-scripts/scopes.lua") or ""):find('name = "by"', 1, true) ~= nil
  end, 6), "a call in a function takes its new pins as the graph opens:\n" .. tostring(test.call("onlr.text", "ira-scripts/scopes.lua")))
  -- it opened in a graph panel of its own, beside the other
  local scoped
  for _, panel in ipairs(test.panels()) do
    if panel.type == "onlr.graph" and test.panel(panel.id).test.file == "ira-scripts/scopes.lua" then
      scoped = panel.id
    end
  end
  check(scoped, "the graph shows")
  local area, field = test.rect(scoped), test.panel(scoped).test.rects["property:1:name"]
  test.click(area.x + field.x + field.width / 2, area.y + field.y + field.height / 2)
  test.key("Ctrl+A")
  test.text("speed")
  test.key("Return")
  test.wait(0.2)
  local scopes = test.call("onlr.text", "ira-scripts/scopes.lua")
  local function blockText(id)
    return scopes:match('id = "' .. id .. '".-\n      },') or ""
  end
  check(blockText("own001"):find('name = "speed"', 1, true), "a property's new name reaches a block in a function:\n" .. scopes)
  check(blockText("oth001"):find('name = "value"', 1, true), "and not one that reads another component's:\n" .. scopes)
  test.call("onlr.discard", "ira-scripts/scopes.lua")
  test.call("ecs.layout.close")
  test.call("onlr.openGraph", "ira-scripts/door.lua")
  test.wait(0.3)
  -- an ira-script that another program changes on disk is a type that changed, as a script is: the preview loads it anew (DESIGN 13.9)
  local function writePace(property)
    help.write("ira-scripts/pace.lua", ('---@type onlr.Graph\nreturn {\n  format = 1,\n  properties = { { name = "%s", kind = "number", default = 1 } },\n  blocks = {},\n}\n'):format(property))
  end
  local function firstProperty()
    local info = test.call("onlr.typeInfo", "pace")
    return info and info.properties and info.properties[1] and info.properties[1].name
  end
  writePace("slow")
  check(waitUntil(function() return firstProperty() == "slow" end, 15), "the preview answers of a new graph's property")
  writePace("fast")
  check(waitUntil(function() return firstProperty() == "fast" end, 15), "a property that another program renamed in the graph reaches the preview: " .. tostring(firstProperty()))
  os.remove("ira-scripts/pace.lua")
  os.remove("ira-scripts/scopes.lua")
  os.remove("shared/calc.lua")
  -- Nested ira-scripts (ira-scripts/enemies/bat.lua) keep their subfolder on Copy as Lua script and Convert to script (DESIGN 13.9)
  do
    help.makeFolder(test, "ira-scripts/enemies")
    help.write("ira-scripts/enemies/bat.lua", '---@type onlr.Graph\nreturn {\n  format = 1,\n  properties = { { name = "flap", kind = "number", default = 2 } },\n  blocks = {},\n}\n')
    test.wait(0.4)
    test.call("onlr.openGraph", "ira-scripts/enemies/bat.lua")
    local batPanel
    check(waitUntil(function()
      for _, panel in ipairs(test.panels()) do
        if panel.type == "onlr.graph" and test.panel(panel.id).test.file == "ira-scripts/enemies/bat.lua" then
          batPanel = panel.id
          return true
        end
      end
      return false
    end, 6), "nested ira-script opens in graph panel")
    local batBoard = test.rect(batPanel)
    local batRects = function()
      return test.panel(batPanel).test.rects or {}
    end
    local batCopy = assert(batRects().copyLua, "nested ira-script has Copy as Lua script")
    test.click(batBoard.x + batCopy.x + batCopy.width / 2, batBoard.y + batCopy.y + batCopy.height / 2)
    check(waitUntil(function()
      return test.fileDialog() ~= nil
    end, 8), "nested Copy as Lua script opens save dialog")
    local batTarget = tostring(test.fileDialog().location)
    check(batTarget:find("components/enemies/bat_generated%.lua$") ~= nil,
      "nested Copy as Lua script keeps subfolder in default path: " .. batTarget)
    -- Refuses clashing components/enemies/bat.lua
    local batClash = batTarget:gsub("bat_generated%.lua$", "bat.lua")
    test.fileDialog({ batClash })
    test.wait(0.3)
    check(read("components/enemies/bat.lua") == "" and consoleSays("Copy as Lua script does not write components/enemies/bat.lua"),
      "nested Copy as Lua script refuses clashing components/enemies/bat.lua")
    -- Writes components/enemies/bat_generated.lua, creating components/enemies/
    test.click(batBoard.x + batCopy.x + batCopy.width / 2, batBoard.y + batCopy.y + batCopy.height / 2)
    check(waitUntil(function()
      return test.fileDialog() ~= nil
    end, 8), "nested Copy as Lua script asks again")
    test.fileDialog({ batTarget })
    check(waitUntil(function()
      return read("components/enemies/bat_generated.lua"):find("Do not rename it to enemies/bat.lua", 1, true) ~= nil
    end, 6), "nested Copy as Lua script creates subfolder and writes generated script:\n" .. read("components/enemies/bat_generated.lua"))
    os.remove("components/enemies/bat_generated.lua")
    -- Convert to script writes components/enemies/bat.lua and removes ira-scripts/enemies/bat.lua
    local batConvert = assert(batRects().convertLua, "nested ira-script has Convert to script")
    test.click(batBoard.x + batConvert.x + batConvert.width / 2, batBoard.y + batConvert.y + batConvert.height / 2)
    check(waitUntil(function()
      return test.dialog() ~= nil
    end, 4), "nested Convert to script asks first")
    check(test.dialog().message:find("components/enemies/bat.lua", 1, true) ~= nil,
      "nested Convert to script names subfolder path: " .. tostring(test.dialog().message))
    test.key("Return")
    check(waitUntil(function()
      return read("components/enemies/bat.lua"):find("Converted from the ira-script ira-scripts/enemies/bat.lua", 1, true) ~= nil
        and read("ira-scripts/enemies/bat.lua") == ""
    end, 8), "nested Convert to script writes components/enemies/bat.lua and trashes the graph")
    test.call("ecs.layout.close")
    help.remove(test, "components/enemies")
    help.remove(test, "ira-scripts/enemies")
    test.call("onlr.openGraph", "ira-scripts/door.lua")
    test.wait(0.3)
  end

  -- Convert to script asks, then writes components/door.lua and moves the graph to the trash; the panel shows no graph then
  local convert = rects().convertLua
  check(convert, "an ira-script's panel has Convert to script")
  test.click(board.x + convert.x + convert.width / 2, board.y + convert.y + convert.height / 2)
  check(waitUntil(function()
    return test.dialog() ~= nil
  end, 4), "Convert to script asks first")
  check(test.dialog().message:find("components/door.lua", 1, true), "naming the script: " .. tostring(test.dialog().message))
  test.key("Return")
  check(waitUntil(function()
    return read("components/door.lua"):find("keypressed", 1, true) ~= nil and read("ira-scripts/door.lua") == ""
  end, 8), "Convert to script replaces the graph with the script")
  check(waitUntil(function()
    return state().file == nil
  end, 4), "and the graph panel shows no graph")
  test.screenshot("script-converted.png")
  os.remove("components/door.lua")
  os.remove("components/mover.lua")
  os.remove("nodes/doortest.lua")
  os.remove("ira-scripts/door.lua")
  test.call("ecs.workspace.switch1")
  test.wait(0.2)
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    scriptTest(test)
    help.noFault(test)
  end,
}
