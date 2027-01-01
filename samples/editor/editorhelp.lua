-- What the editor's tests share (DESIGN 16): each editortest*.lua of this sample is an OpenECS test of its own, which test.sh runs
-- on a copy of the sample of its own, beside the others, and loads this file from its folder with dofile.
local help = {}

---A file's text, or an empty text when there is no such file.
---@return string
function help.read(path)
  local file = io.open(path, "rb")
  if not file then
    return ""
  end
  local text = file:read("a")
  file:close()
  return text
end

-- Whether there is a file at a path. The file is closed at once, as Windows removes none that is open.
function help.exists(path)
  local file = io.open(path, "rb")
  if file then
    file:close()
  end
  return file ~= nil
end

-- Writes a file, in a folder that is there.
function help.write(path, text)
  local file = assert(io.open(path, "wb"))
  file:write(text)
  file:close()
end

-- Before the editor starts: Play gives the game a window of its own, as Window on the Game bar does (DESIGN 13.18), so the node view stays in front
-- for a test of the running game in it.
function help.playInWindow()
  os.execute("mkdir .onlr")
  help.write(".onlr/editor.lua", "return { format = 1, playWindow = true }\n")
end

-- The folder that the test runs in, the copy of the sample, with / between its folders and at its end.
function help.here(test)
  return (assert(test.call("fs.currentFolder"), "the test runs in a folder"))
end

-- The same folder, asked of the system before the test runs, for a session that the test starts from.
function help.folder()
  local pipe = assert(io.popen(package.config:sub(1, 1) == "\\" and "cd" or "pwd"))
  -- a shell may give the folder as its variable PWD names it, with a / at its end too
  local folder = pipe:read("*l"):gsub("\\", "/"):gsub("/$", "")
  pipe:close()
  return folder .. "/"
end

-- Writes a session as the editor keeps it when it is closed (DESIGN 13.2): with the project of a folder open, a node view of each of the files
-- named, the last one shown, a graph panel of an ira-script, and the focus in the console. A test that names it as its session starts as the
-- editor does, and its files are then the command line's.
function help.writeSession(path, folder, files, graph)
  local views = {}
  for i, file in ipairs(files) do
    views[i] = ('{ type = "onlr.view", id = %d, stateVersion = 1, state = { file = %q, x = %d, y = 0, zoom = 2 } },'):format(i + 3, file, i)
  end

  -- the panels that the preset holds, so OpenECS adds none that this small layout leaves out (OpenECS DESIGN 13.5)
  local held = {}
  local function count(node, types)
    for _, panel in ipairs(node.panels or {}) do
      types[panel.type] = (types[panel.type] or 0) + 1
    end
    for _, child in ipairs(node) do
      count(child, types)
    end
  end
  for i, workspace in ipairs(dofile("../../../../preset.lua").workspaces) do
    local types, texts = {}, {}
    for _, window in ipairs(workspace.windows) do
      count(window, types)
    end
    for type, number in pairs(types) do
      texts[#texts + 1] = ("[%q] = %d"):format(type, number)
    end
    held[i] = ("[%q] = { %s },"):format(workspace.name, table.concat(texts, ", "))
  end

  help.write(path, ([[
return {
  format = 5,
  name = "onlr",
  version = "0.0.0",
  app = { id = "io.github.omerfuyar.ONLR", name = "ONLR" },
  depends = {},
  preset = "../../../../preset.lua",
  presetPanels = { %s },
  workspaces = { { name = "Node", number = 1, focus = 2, windows = { { split = "horizontal",
    { size = 300, panels = { { type = "onlr.hierarchy", id = 1 } } },
    %s
    { size = 300, panels = { { type = "onlr.graph", id = 3, state = { kind = "script", file = %q } } } },
    { size = 400, panels = { { type = "console.log", id = 2 } } },
  } } } },
  currentWorkspace = 1,
  pluginState = { onlr = { stateVersion = 2, state = { folder = %q } } },
}
]]):format(table.concat(held, " "),
    #files > 0 and ("{ share = 1, shown = %d, panels = { %s } },"):format(#files, table.concat(views, " ")) or "", graph or "", folder))
end

-- What a start from such a session shows: the file of each node view, with its place, then the node hierarchy's file and the graph panel's
function help.started(test)
  help.check(help.waitUntil(test, function() return test.call("onlr.previewReady") end, 60), "the preview runs")
  test.wait(0.5)
  help.check(test.call("onlr.folder") == help.here(test), "the project is open: " .. test.call("onlr.folder"))
  local shown = {}
  for _, panel in ipairs(test.panels()) do
    if panel.type == "onlr.view" then
      local view = test.panel(panel.id).test
      shown[#shown + 1] = view.file and ("%s at %d"):format(view.file, view.x) or "nothing"
    end
  end
  return ("%s; hierarchy %s; graph %s"):format(#shown > 0 and table.concat(shown, ", ") or "no node view", test.panel(1).test.file or "of nothing",
    test.panel(3).test.file or "of nothing")
end

-- A path in full, since a relative one starts at the test's folder for Lua's io and at OpenECS's for fs.
function help.full(test, path)
  return (path:find("^/") or path:find("^%a:")) and path or help.here(test) .. path
end

-- Makes a folder, with those above it. fs makes and removes them on every system, where a shell's commands differ (DESIGN 16).
function help.makeFolder(test, path)
  assert(test.call("fs.makeFolder", help.full(test, path)))
end

-- Removes a file, or a folder with all in it, if it is there. Windows removes no file that a program has open, as the preview has a
-- script that it reads, so it is tried again for 5 seconds.
function help.remove(test, path)
  local reason
  for _ = 1, 50 do
    if not test.call("fs.info", help.full(test, path)) then
      return
    end
    local removed
    removed, reason = test.call("fs.remove", help.full(test, path))
    if removed then
      return
    end
    test.wait(0.1)
  end
  error(reason, 2)
end

function help.check(condition, message)
  if not condition then
    error(message, 2)
  end
end

-- The id of the panel of a type, in a workspace: the Node workspace's when none is named, as the Script's and the Shader's have files
-- panels, consoles and Action bars too (DESIGN 13.1).
function help.panelOf(test, type, workspace)
  for _, panel in ipairs(test.panels()) do
    if panel.type == type and panel.workspace == (workspace or 1) then
      return panel.id
    end
  end
  error("no panel " .. type)
end

-- Shows a panel that is a tab behind the panel shown, by a click on its tab, which is across pixels from the shown panel's left, and
-- gives its rectangle. The files panel, the console and the Git panel are tabs of one group (DESIGN 13.12), so when the panel named
-- shown is behind another of them, that one's left is the group's.
function help.showTab(test, type, shown, across)
  local id = help.panelOf(test, type)
  local ok, rect = pcall(test.rect, id)
  if ok then
    return rect
  end
  local beside
  for _, other in ipairs({ shown, "git.view", "files.tree", "console.log" }) do
    local found, place = pcall(test.rect, help.panelOf(test, other))
    if found and not beside then
      beside = place
    end
  end
  beside = beside or test.rect(help.panelOf(test, shown))
  test.click(beside.x + across, beside.y - 14)
  test.wait(0.2)
  return test.rect(id)
end

-- A number's bytes, little endian.
function help.le(n, bytes)
  local out = {}
  for i = 1, bytes do
    out[i] = string.char(math.floor(n / 256 ^ (i - 1)) % 256)
  end
  return table.concat(out)
end

-- The smallest executable of Windows, 64-bit, of one section that returns, and no resources.
function help.smallestExe()
  local optional = help.le(0x20B, 2) .. ("\0"):rep(14) .. help.le(0x1000, 4) .. help.le(0x1000, 4) .. help.le(0x140000000, 8) .. help.le(0x1000, 4)
    .. help.le(0x200, 4) .. ("\0"):rep(8) .. help.le(6, 2) .. ("\0"):rep(6) .. help.le(0x2000, 4) .. help.le(0x200, 4) .. help.le(0, 4) .. help.le(2, 2)
    .. ("\0"):rep(2 + 32 + 4) .. help.le(16, 4) .. ("\0"):rep(128)
  local headers = "MZ" .. ("\0"):rep(0x3A) .. help.le(0x40, 4) .. "PE\0\0" .. help.le(0x8664, 2) .. help.le(1, 2) .. ("\0"):rep(12)
    .. help.le(#optional, 2) .. help.le(0x22, 2) .. optional .. ".text\0\0\0" .. help.le(0x10, 4) .. help.le(0x1000, 4) .. help.le(0x200, 4)
    .. help.le(0x200, 4) .. ("\0"):rep(12) .. help.le(0x60000020, 4)
  return headers .. ("\0"):rep(0x200 - #headers) .. "\195" .. ("\0"):rep(0x1FF)
end

-- Waits until condition gives true, at most seconds (10 if left out), and gives whether it did: the editor sees a change on disk
-- and the preview, another process, answers in their own time, so a check waits for what it checks, not for a fixed time that a
-- slower computer outlasts. OpenECS's test.waitUntil checks after each pass of the editor's loop (OpenECS DESIGN 17.5); a check
-- that fails says what it waited for
function help.waitUntil(test, condition, seconds)
  return (pcall(test.waitUntil, condition, seconds))
end

-- The console's lines that hold a text, the oldest first. All of them are looked through: a console panel tells a test only the first ten that it
-- shows, out of which a line goes when others come.
---@return string[]
function help.said(test, text)
  local found = {}
  for _, entry in ipairs(test.call("console.entries")) do
    if entry.text:find(text, 1, true) then
      found[#found + 1] = entry.text
    end
  end
  return found
end

-- Calls one of the functions that are offered outside (DESIGN 13.15) and answer once the component types are known, such as addNode, setProperty
-- or renameFile. Gives whether it did, what it gave, which for addNode is the new node's id and for addComponent what was added, and why it did not.
---@return { ok: boolean, result: any, id: any, added: any, error: string? }
function help.act(test, name, ...)
  local answer
  local args, count = { ... }, select("#", ...)
  args[count + 1] = function(result, why)
    answer = { ok = result ~= nil, result = result, id = result, added = result, error = why }
  end
  test.call("onlr." .. name, unpack(args, 1, count + 1))
  help.check(answer or help.waitUntil(test, function() return answer ~= nil end, 20), name .. " answers")
  return answer
end

-- Saves: every changed file is written before Ctrl+S is handled, so the file is read right after it
function help.save(test)
  test.key("Ctrl+S")
  test.wait()
end

-- Waits until the preview has started and answered what the types declare: node A's red square shows in the node view, whose world's
-- point -40, -40 is at its top left at a zoom of 1, which takes longer on a slow computer
-- A part runs beside the others, so the computer may be busy: the limit is long, and a fast computer goes on at once (DESIGN 16).
function help.ready(test)
  local view = test.rect(help.panelOf(test, "onlr.view"))
  help.check(help.waitUntil(test, function()
    return test.call("onlr.previewReady") and test.pixel(view.x + 56 + 40, view.y + 56 + 40) == "#FF0000"
  end, 60), "the preview runs, and the node view shows its first frame")
  test.wait(0.5)
end

-- Waits until the preview has answered the declarations of the named component types.
function help.waitTypes(test, names, seconds)
  help.check(help.waitUntil(test, function()
    for _, name in ipairs(names) do
      if not test.call("onlr.typeAnswered", name) then
        return false
      end
    end
    return true
  end, seconds or 20), "the preview answers " .. table.concat(names, ", "))
end

function help.hasPanel(test, typeName)
  for _, panel in ipairs(test.panels()) do
    if panel.type == typeName then
      return true
    end
  end
  return false
end

-- Closes the asset viewer under the inspector so the inspector gets the whole column.
function help.closeViewer(test)
  local viewer = test.rect(help.panelOf(test, "viewer.file"))
  test.click(viewer.x + viewer.width / 2, viewer.y + viewer.height / 2)
  test.call("ecs.layout.close")
  help.waitUntil(test, function()
    return not help.hasPanel(test, "viewer.file")
  end, 2)
end

-- Deletes a file as a user does: its tile in the files panel, which shows, Delete, and the question's first button.
function help.deleteFile(test, path)
  test.call("files.reveal", path)
  help.settle(test)
  local panel = help.panelOf(test, "files.tree")
  local shown, tile = test.rect(panel), test.panel(panel).test.tileRects[path]
  test.click(shown.x + tile.x + tile.width / 2, shown.y + tile.y + tile.height / 2)
  test.key("Delete")
  test.match(test.dialog(), { title = "Delete " .. path }, "Delete asks")
  test.key("Return")
  help.check(help.waitUntil(test, function() return not help.exists(path) end, 4), path .. " is deleted")
  help.settle(test)
end

-- Waits until the editor's in-memory text of a node file (nodes/start.lua by default) holds needle.
function help.waitText(test, needle, seconds, file)
  return help.waitUntil(test, function()
    return test.call("onlr.text", file or "nodes/start.lua"):find(needle, 1, true) ~= nil
  end, seconds or 4)
end

-- Lets the editor read a change on disk that nothing shows, such as a file put back as the editor holds it: fs's watch reads
-- changes ten times a second, and the editor reads them 0.05 seconds after the first (DESIGN 13.6).
function help.settle(test)
  test.wait(0.5)
end

-- Types text into an inspected field, confirms with Return and saves.
function help.typeInto(test, id, typed)
  test.click(help.inspected(test, id, 0.3))
  test.key("Ctrl+A")
  test.text(typed)
  test.key("Return")
  test.wait()
  help.save(test)
end

-- The place of an element of a panel that saves its elements' rectangles by their ids (DESIGN 16), across and down it, its middle when left
-- out. One outside the panel's view is brought into it with the wheel, as a user scrolls. The panel is the Node workspace's when no workspace is
-- named.
function help.placeIn(test, type, id, across, down, workspace)
  local panel = help.panelOf(test, type, workspace)
  local box = test.rect(panel)
  for _ = 1, 40 do
    local r = test.panel(panel).test.rects[id]
    help.check(r ~= nil, type .. " shows " .. id)
    local y = box.y + r.y + r.height * (down or 0.5)
    if y >= box.y + box.height - 4 then
      test.wheel(box.x + box.width / 2, box.y + box.height / 2, -1)
    elseif y <= box.y + 4 then
      test.wheel(box.x + box.width / 2, box.y + box.height / 2, 1)
    else
      return box.x + r.x + r.width * (across or 0.5), y
    end
    test.wait(0.05)
  end
  error(("%s is not brought into the view of %s"):format(id, type))
end

-- A row of the inspector, such as A's "aaaaaa:thing:speed".
function help.inspected(test, id, across, down)
  return help.placeIn(test, "onlr.inspector", id, across, down)
end

-- A click on a component's heading folds it, and another opens it, for every node with one.
function help.fold(test, id)
  test.click(help.inspected(test, id .. ":heading", 0.2))
  test.wait(0.2)
end

-- No panel failed, and no code of the editor's did elsewhere, such as in what it does with a message of the preview's.
function help.noFault(test)
  for _, text in ipairs(test.errors()) do
    help.check(not text:find("\tonlr/", 1, true), "the editor's code failed: " .. text)
  end
  for _, panel in ipairs(test.panels()) do
    help.check(not test.panel(panel.id).fault, panel.type .. " failed: " .. tostring(test.panel(panel.id).fault))
  end
end

return help
