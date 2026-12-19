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

-- No panel failed
function help.noFault(test)
  for _, panel in ipairs(test.panels()) do
    help.check(not test.panel(panel.id).fault, panel.type .. " failed: " .. tostring(test.panel(panel.id).fault))
  end
end

return help
