-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
local help = dofile("editorhelp.lua")
local read, check, panelOf = help.read, help.check, help.panelOf

-- An ira-shader (DESIGN 13.9): the Shader workspace's graph panel starts with its Output, the Preview panel draws it, each block shows
-- a picture of its value, a block that names no property is red, and Copy as GLSL writes the whole shader.
local function shaderTest(test)
  local function save()
    test.key("Ctrl+S")
    test.wait()
  end
  local function waitUntil(condition, seconds)
    return help.waitUntil(test, condition, seconds)
  end
  test.call("onlr.newGraph", "ira-shaders/glow.lua")
  -- as a user does it: the Shader workspace first, whose empty graph panel has the focus when a file opens in it
  test.call("ecs.workspace.switch3")
  local graphPanel, previewPanel = panelOf(test, "onlr.graph", 3), panelOf(test, "onlr.preview", 3)
  local empty = test.rect(graphPanel)
  test.click(empty.x + empty.width / 2, empty.y + empty.height / 2)
  test.call("onlr.openGraph", "ira-shaders/glow.lua")
  local function state()
    return test.panel(graphPanel).test
  end
  check(waitUntil(function()
    return state().file == "ira-shaders/glow.lua"
  end, 4), "the Shader workspace's graph panel shows the new ira-shader")
  check(read("ira-shaders/glow.lua"):find('type = "output.color"', 1, true), "a new ira-shader has its Output:\n" .. read("ira-shaders/glow.lua"))
  check(waitUntil(function()
    return test.panel(previewPanel).test.shown == true
  end, 8), "the Preview panel shows the shader")
  -- a new Output's colour is one for every pixel, so its picture starts folded (DESIGN 13.9); Drawn Pixel's wire unfolds it, below
  test.wait(0.5)
  check((state().pictures or 0) == 0, "a new Output's picture starts folded: " .. tostring(state().pictures))
  local board = test.rect(graphPanel)
  local function rects()
    return state().rects or {}
  end
  local output
  for id in pairs(rects()) do
    output = output or id:match("^([^:]+):in:color$")
  end
  check(output, "the Output block has its colour's pin")
  -- the list adds Image, whose colour is wired into the Output's
  local before = {}
  for id in pairs(rects()) do
    before[id] = true
  end
  test.click(board.x + 300, board.y + 80, 3)
  test.wait(0.2)
  -- the right click opens the core's menu of blocks, which typing searches (DESIGN 13.9)
  check(waitUntil(function()
    return test.menu() ~= nil
  end, 4), "a right click opens the list of blocks")
  test.text("Drawn Pixel")
  test.wait(0.1)
  test.key("Return")
  local image
  check(waitUntil(function()
    for id in pairs(rects()) do
      if not before[id] and id:match(":out:color$") then
        image = id:match("^[^:]+")
      end
    end
    return image ~= nil
  end, 4), "the list adds Image")
  local function centre(id)
    local r = rects()[id]
    check(r, "the board shows " .. id)
    return board.x + r.x + r.width / 2, board.y + r.y + r.height / 2
  end
  local fromX, fromY = centre(image .. ":out:color")
  local toX, toY = centre(output .. ":in:color")
  test.drag(fromX, fromY, toX, toY)
  test.wait(0.2)
  save()
  check(read("ira-shaders/glow.lua"):find('color = "' .. image .. '.color"', 1, true), "Image's colour feeds the Output:\n" .. read("ira-shaders/glow.lua"))
  check(waitUntil(function()
    return (state().pictures or 0) >= 2
  end, 8), "Drawn Pixel shows its picture too, and the Output, which it reaches")
  -- a right click on a block opens its menu (DESIGN 13.9): Disconnect takes its wires off, as one change that Ctrl+Z undoes
  local bx, by = centre(image)
  test.click(bx, by - rects()[image].height / 2 + 6, 3)
  check(waitUntil(function()
    return test.menu() ~= nil
  end, 4), "a right click on a block opens its menu")
  local labels = {}
  for _, entry in ipairs(test.menu() or {}) do
    labels[#labels + 1] = entry.label
  end
  check(table.concat(labels, ", ") == "Duplicate, Copy, Delete, Disconnect, Add Frame, Make Function", "the block's menu: " .. table.concat(labels, ", "))
  test.choose("Disconnect")
  test.wait(0.2)
  save()
  check(not read("ira-shaders/glow.lua"):find(image .. '.color"', 1, true), "Disconnect takes the wire off:\n" .. read("ira-shaders/glow.lua"))
  test.key("Ctrl+Z")
  test.wait(0.2)
  save()
  check(read("ira-shaders/glow.lua"):find('color = "' .. image .. '.color"', 1, true), "Ctrl+Z puts it back")
  -- a Gradient shows its picture at once, though no wire feeds it, as its uv is the drawn place; and a click on a stop of its ramp
  -- chooses it, which the panel keeps, and shows its colour (DESIGN 13.9)
  before = {}
  for id in pairs(rects()) do
    before[id] = true
  end
  local shownPictures = state().pictures or 0
  -- right of the blocks, where its ramp is in view
  test.click(board.x + 920, board.y + 40, 3)
  check(waitUntil(function()
    return test.menu() ~= nil
  end, 4), "the list opens for a Gradient")
  -- the search offers a new gradient property too, so the block is chosen by its whole label
  test.text("Gradient")
  test.wait(0.1)
  test.choose("Gradient")
  local ramp
  check(waitUntil(function()
    for id in pairs(rects()) do
      ramp = ramp or not before[id] and id:match("^[^:]+:value:ramp$") or nil
    end
    return ramp ~= nil
  end, 4), "the Gradient's block shows its ramp")
  check(waitUntil(function()
    return (state().pictures or 0) > shownPictures
  end, 8), "the Gradient shows its picture without a wire")
  check(not rects()[ramp .. ":color"], "no stop is chosen yet")
  local bar = rects()[ramp]
  test.click(board.x + bar.x + 5, board.y + bar.y + bar.height - 4)
  check(waitUntil(function()
    return rects()[ramp .. ":color"] ~= nil
  end, 4), "a click on the first stop shows its colour")
  test.screenshot("shader-gradient.png")
  test.key("Ctrl+Z")
  test.wait(0.2)
  -- a Get that names no property: the graph does not build, the block is red, and the Preview panel says why
  for id in pairs(rects()) do
    before[id] = true
  end
  -- below the blocks, which their pictures make tall
  test.click(board.x + 300, board.y + board.height - 60, 3)
  test.wait(0.2)
  -- the right click opens the core's menu of blocks, which typing searches (DESIGN 13.9)
  check(waitUntil(function()
    return test.menu() ~= nil
  end, 4), "the list opens again")
  test.text("Get")
  test.wait(0.1)
  test.key("Return")
  check(waitUntil(function()
    return state().problem ~= nil and state().problem ~= ""
  end, 8), "a Get that names no property is red: " .. tostring(state().problem))
  check(waitUntil(function()
    return test.panel(previewPanel).test.problem ~= nil
  end, 8), "the Preview panel says why")
  test.screenshot("shader-error.png")
  test.key("Ctrl+Z")
  check(waitUntil(function()
    return state().problem == nil and test.panel(previewPanel).test.problem == nil
  end, 8), "Ctrl+Z takes the Get away, and the graph builds again")
  -- Shader description (collapsible section above Properties) and property description ([i] toggle -> Description)
  local descHeading = rects()["description:heading"]
  check(descHeading, "an ira-shader has a collapsible Description section")
  test.click(board.x + descHeading.x + descHeading.width / 2, board.y + descHeading.y + descHeading.height / 2)
  check(waitUntil(function()
    return rects()["description:text"] ~= nil
  end, 4), "clicking Description unfolds its field")
  local descField = rects()["description:text"]
  test.click(board.x + descField.x + descField.width / 2, board.y + descField.y + descField.height / 2)
  test.text("Adds a soft glow.")
  test.key("Return")
  check(waitUntil(function()
    return test.call("onlr.text", "ira-shaders/glow.lua"):find('description = "Adds a soft glow."', 1, true) ~= nil
  end, 4), "shader description is stored in the ira-shader file")

  local addProp = rects()["property:add"]
  check(addProp, "an ira-shader has Add property")
  test.click(board.x + addProp.x + addProp.width / 2, board.y + addProp.y + addProp.height / 2)
  check(waitUntil(function()
    return rects()["property:1:descToggle"] ~= nil
  end, 4), "added shader property has a description toggle")
  local descToggle = rects()["property:1:descToggle"]
  test.click(board.x + descToggle.x + descToggle.width / 2, board.y + descToggle.y + descToggle.height / 2)
  check(waitUntil(function()
    return rects()["property:1:desc"] ~= nil
  end, 4), "clicking the description toggle reveals the Description field")
  local propDescField = rects()["property:1:desc"]
  test.click(board.x + propDescField.x + propDescField.width / 2, board.y + propDescField.y + propDescField.height / 2)
  test.text("Glow strength.")
  test.key("Return")
  check(waitUntil(function()
    return test.call("onlr.text", "ira-shaders/glow.lua"):find('description = "Glow strength."', 1, true) ~= nil
  end, 4), "shader property description is stored in options.description")
  -- the range of a shader's number reaches its extern's note, with one side as with both
  for _, side in ipairs({ { "min", "0" }, { "max", "2.5" } }) do
    local field = rects()["property:1:" .. side[1]]
    test.click(board.x + field.x + field.width / 2, board.y + field.y + field.height / 2)
    test.text(side[2])
    test.key("Return")
    check(waitUntil(function()
      return test.call("onlr.text", "ira-shaders/glow.lua"):find(side[1] .. " = " .. side[2], 1, true) ~= nil
    end, 4), "a shader's number has a range")
  end
  save()
  test.screenshot("shader.png")
  -- Copy as GLSL writes the whole shader where the save dialog says
  local copy = rects().copyGlsl
  check(copy, "an ira-shader's panel has Copy as GLSL")
  test.click(board.x + copy.x + copy.width / 2, board.y + copy.y + copy.height / 2)
  check(waitUntil(function()
    return test.fileDialog() ~= nil
  end, 8), "Copy as GLSL asks where to write")
  local target = test.fileDialog().location
  check(tostring(target):find("ira%-shaders/glow%.glsl$"), "the dialog starts at a .glsl beside the graph: " .. tostring(target))
  test.fileDialog({ target })
  check(waitUntil(function()
    return read(target):find("vec4 effect", 1, true) ~= nil
  end, 4), "Copy as GLSL writes the whole shader:\n" .. read(target))
  check(read(target):find("// Adds a soft glow.", 1, true), "Copy as GLSL includes the shader description comment:\n" .. read(target))
  check(read(target):find("// 0 to 2.5, default 0: Glow strength.", 1, true), "Copy as GLSL includes the property description in the extern note:\n" .. read(target))
  os.remove(target)
  -- clearing the panel via file removal and reopening it reuses the panel and resets openDescriptions
  local savedGlow = read("ira-shaders/glow.lua")
  os.remove("ira-shaders/glow.lua")
  check(waitUntil(function()
    return rects()["property:1:descToggle"] == nil
  end, 8), "removing the shader clears the panel")
  local f = assert(io.open("ira-shaders/glow.lua", "wb"))
  f:write(savedGlow)
  f:close()
  test.call("onlr.openGraph", "ira-shaders/glow.lua")
  check(waitUntil(function()
    return rects()["property:1:descToggle"] ~= nil and rects()["property:1:desc"] == nil
  end, 8), "reopening the shader on the same panel starts with property descriptions collapsed")
  -- a graph with a change that is not saved, whose panel closes with Discard, goes back to what is on disk: opened again, it
  -- shows no change (DESIGN 13.6)
  local onDisk = read("ira-shaders/glow.lua")
  test.click(board.x + 300, board.y + board.height - 60, 3)
  check(waitUntil(function()
    return test.menu() ~= nil
  end, 4), "the list opens for a change to discard")
  test.text("Checkers")
  test.wait(0.1)
  test.key("Return")
  check(waitUntil(function()
    return test.call("onlr.text", "ira-shaders/glow.lua"):find("pattern.checkers", 1, true) ~= nil
  end, 4), "the graph holds a change that is not saved")
  test.key("Alt+W")
  test.key("X")
  check(waitUntil(function()
    return test.dialog() ~= nil
  end, 4), "closing the graph with a change asks first")
  check(test.dialog().buttons[2] == "Discard", "its second button discards: " .. tostring(test.dialog().buttons[2]))
  test.key("Right")
  test.key("Return")
  test.wait(0.3)
  check(not test.call("onlr.text", "ira-shaders/glow.lua"):find("pattern.checkers", 1, true), "Discard takes the change away")
  check(read("ira-shaders/glow.lua") == onDisk, "and writes nothing")
  test.call("onlr.openGraph", "ira-shaders/glow.lua")
  test.wait(0.3)
  -- the Preview panel draws the shader on an image that the system's dialog answers with, also with a path as Windows' gives it
  local preview = test.rect(previewPanel)
  local function chooseImage()
    local choose = test.panel(previewPanel).test.choose
    test.click(preview.x + choose.x + choose.width / 2, preview.y + choose.y + choose.height / 2)
    check(test.fileDialog(), "the Preview panel asks for an image")
  end
  chooseImage()
  local dialog = assert(test.fileDialog())
  test.fileDialog({ ((dialog.location .. "images/coin.png"):gsub("/", "\\")) })
  check(waitUntil(function()
    return test.panel(previewPanel).test.image == "images/coin.png"
  end, 4), "the image is the project's: " .. tostring(test.panel(previewPanel).test.image))
  -- no code can close that dialog, so it may be answered after the Preview panel closed: the answer goes nowhere
  chooseImage()
  test.call("ecs.layout.close")
  test.fileDialog({ dialog.location .. "images/coin.png" })
  test.wait(0.2)
  help.noFault(test)
  os.remove("ira-shaders/glow.lua")
  test.call("ecs.workspace.switch1")
  test.wait(0.2)
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    shaderTest(test)
    help.noFault(test)
  end,
}
