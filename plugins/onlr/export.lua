-- Export (DESIGN 14): the .love file, and the builds, which are made from it and LÖVE's runtime by copying and joining files.

local ecs = require("ecs")
local shared = require("shared")
local ui = require("ui")
local fs = require("fs")
local format = require("format")
local paths = require("paths")
local project = require("project")
local console = require("console")
local runtimes = require("runtimes")
local draw = require("draw")
local image = require("image")
local android = require("android")
local runners = require("runners")
local fields = require("fields")
local links = require("links")
local parts = require("parts")
local scripttemplates = require("scripttemplates")

local STYLES = ui.styles()

local status = "" -- what the last export did
-- the export that runs, which the panel shows with its step and time, and whose other controls wait until it ends (DESIGN 14.4):
-- its steps, the step it is at, when it started, and the last line of its program or worker
---@type { steps: string[], step: integer, started: number, line: string? }?
local task = nil
local ticker = nil ---@type ecs.Timer?
local shaderTimer = nil ---@type ecs.Timer?
local activeWorker = nil ---@type ecs.Worker?
local activeTemps = nil ---@type string[]?
local exportGen = 0

ecs.event.declare("exported", "The export says what it did, which the Export panel shows")

-- The export that a call from outside asked for (DESIGN 13.15), whose folder, Linux format and Android build stand in for those that the
-- project's settings keep, and which is told once how it ended.
---@type { folder: string?, format: string?, done: fun(path: string?, message: string?) }?
local asked = nil

---@param path string? the file that was written
---@param message string? why there is none
local function tell(path, message)
  local done = asked and asked.done
  asked = nil
  if done then
    done(path, message)
  end
end

local statusTargets ---@type onlr.editor.Target[]? where status leads to
local PANEL = { panel = { type = "onlr.export", name = "Export" } }

-- Says what the export did, in the panel and the console, whose line links to a setting that it names (DESIGN 12.1) and to its targets: the
-- Export panel for a problem, which is solved there, unless the line gives others.
---@param text string?
---@param isError boolean?
---@param targets onlr.editor.Target[]?
local function say(text, isError, targets)
  text = tostring(text)
  -- an export may end on a problem that it said already, which leads where it led
  if text ~= status or targets then
    statusTargets = targets or isError and { PANEL } or nil
  end
  status = text
  links.say(text, isError and "error" or "info", statusTargets, "export")
  ecs.event.emit("onlr.exported", text)
  if isError then
    tell(nil, text)
  end
end

-- Starts a long export's steps, or goes on to its next one; the panel redraws each second, so its time goes on.
---@param steps string[]?
local function step(steps)
  if steps then
    task = { steps = steps, step = 1, started = os.time() }
  elseif task then
    task.step = math.min(#task.steps, task.step + 1)
    task.line = nil
  end
  if not ticker then
    ticker = ecs.timer.start(1, true, function()
      ecs.event.emit("onlr.exported", status)
    end)
  end
  ecs.event.emit("onlr.exported", status)
end

local function removeTemps(temps)
  for _, path in ipairs(temps or {}) do
    fs.remove(path)
  end
end

-- Ends the long export: it says how it ended, and the panel's controls work again.
local function ended(text, isError, targets)
  task = nil
  activeWorker = nil
  activeTemps = nil
  if shaderTimer then
    shaderTimer:stop()
    shaderTimer = nil
  end
  if ticker then
    ticker:stop()
    ticker = nil
  end
  say(text, isError, targets)
end

-- Ends the long export with the file that it wrote, which its line shows where it lies.
local function endedWith(path)
  ended("Wrote " .. path, false, { { written = path } })
  tell(path)
end

-- Stops any running export step (shader check, worker or Android tool) and removes partial output files.
local function cancelExport()
  if not activeWorker and not shaderTimer and not android.building() and not task then
    return
  end
  exportGen = exportGen + 1
  local worker = activeWorker
  local timer = shaderTimer
  local temps = activeTemps
  local building = android.building()
  activeWorker = nil
  shaderTimer = nil
  activeTemps = nil
  if timer then
    timer:stop()
  end
  if worker then
    worker:stop()
  end
  if building then
    android.cancel()
  end
  removeTemps(temps)
  ended("Export cancelled.")
  tell(nil, "The export was cancelled.")
end

-- Starts export_worker.lua on a background thread, forwarding progress to the Export panel.
-- When keepTask is true, keeps the caller's existing task steps (e.g. Android's multi-step build).
---@param steps string[]?
---@param job table
---@param temps string[]
---@param onDone fun(ok: boolean, result: any)
---@param keepTask boolean?
local function startWorker(steps, job, temps, onDone, keepTask)
  if not keepTask then
    step(steps)
  end
  local gen = exportGen
  activeTemps = temps
  local worker, err = ecs.worker.start({
    file = "export_worker.lua",
    input = job,
    message = function(msg)
      if gen ~= exportGen or not task or type(msg) ~= "table" then
        return
      end
      if not keepTask and type(msg.step) == "number" then
        task.step = math.max(1, math.min(#task.steps, msg.step))
      end
      if msg.line ~= nil then
        task.line = tostring(msg.line)
      end
      ecs.event.emit("onlr.exported", status)
    end,
    done = function(ok, result)
      if gen ~= exportGen then
        removeTemps(temps)
        return
      end
      activeWorker = nil
      activeTemps = nil
      if not ok then
        removeTemps(temps)
        return onDone(false, tostring(result))
      end
      if type(result) == "table" and result.ok then
        return onDone(true, result.path)
      end
      removeTemps(temps)
      return onDone(false, type(result) == "table" and tostring(result.error) or "Export failed.")
    end,
  })
  if not worker then
    removeTemps(temps)
    if keepTask then
      return onDone(false, tostring(err))
    end
    return ended("The export could not start: " .. tostring(err), true)
  end
  activeWorker = worker
end

ecs.event.subscribe("onlr.closed", cancelExport)

local function read(path)
  return (fs.read(path))
end

local function write(path, data)
  return fs.write(path, data) == true
end

-- The parts of a path between its slashes.
local function partsOf(path)
  local parts = {}
  for part in path:gmatch("[^/]+") do
    parts[#parts + 1] = part
  end
  return parts
end

---A pattern of the manifest's exclude, made ready to match (DESIGN 3.2): it names a path from the project's folder, part by
---part. In a part, * stands for any part of a name; a part ** stands for any folders, or none; and a pattern that ends with /
---names a folder, with all that it holds.
---@param pattern string
---@return {parts: (string|true)[], folder: boolean}
local function compile(pattern)
  local parts = partsOf(pattern)
  for i, part in ipairs(parts) do
    parts[i] = part == "**" or "^" .. (part:gsub("[%^%$%(%)%%%.%[%]%+%-%?]", "%%%0"):gsub("%*", ".*")) .. "$"
  end
  return { parts = parts, folder = pattern:sub(-1) == "/" }
end

---Whether a path matches a pattern of exclude; a folder's path ends with a slash.
---@param pattern {parts: (string|true)[], folder: boolean}
---@param path string
---@return boolean
local function matches(pattern, path)
  local names, isFolder = partsOf(path), path:sub(-1) == "/"
  local function at(i, j)
    if i > #pattern.parts then
      if j > #names then
        return not pattern.folder or isFolder
      end
      return pattern.folder
    end
    local part = pattern.parts[i]
    if part == true then
      for k = j, #names + 1 do
        if at(i + 1, k) then
          return true
        end
      end
      return false
    end
    return j <= #names and names[j]:match(part) ~= nil and at(i + 1, j + 1)
  end
  return at(1, 1)
end

-- A folder's path made whole, ending with a slash, so two ways to write one folder give one path (DESIGN 13.1).
local function whole(path)
  local full = paths.whole(path)
  return full:sub(-1) == "/" and full or full .. "/"
end

-- Where an export goes that was asked from outside and names no folder, when the user has chosen none (DESIGN 13.15); a new project's .gitignore
-- names it.
local OUT = "out"

---The export's folder, made whole and ending with a slash: the one that the user chose, which the editor keeps for the project.
---A path that does not start at a root is in the project's folder.
---@param folder string? another folder, to make whole as the export's
---@return string? folder nil when none is chosen
local function exportFolder(folder)
  folder = folder or asked and asked.folder or project.setting("exportFolder") or asked and OUT
  if type(folder) ~= "string" or folder == "" then
    return nil
  end
  folder = folder:gsub("\\", "/")
  if not folder:match("^/") and not folder:match("^%a:/") then
    folder = project.folder() .. folder
  end
  return whole(folder)
end

-- The game's name as a file's name.
local function fileName()
  local manifest = project.manifest() or {}
  local name = tostring(manifest.name or "game"):gsub('[<>:"/\\|%?%*%c]', ""):gsub("^%s+", ""):gsub("%s+$", "")
  return name ~= "" and name or "game"
end

-- The graph compiler, the engine's files that build a graph's code (DESIGN 6.8), which an export leaves out when the project
-- holds no graph (DESIGN 14.1); the engine requires them only for a graph's file.
local COMPILER = { "packages/onlr/library/graph.lua", "packages/onlr/library/wires.lua", "packages/onlr/library/blocks/" }

-- Whether a file of the project is a graph: in ira-scripts/ or ira-shaders/, the project's or a package's.
local function isGraph(path)
  local inner = path:match("^packages/[%w_]+/(.*)$") or path
  return inner:match("^ira%-scripts/") ~= nil or inner:match("^ira%-shaders/") ~= nil
end

-- Whether a file is the graph compiler's.
local function isCompiler(path)
  for _, part in ipairs(COMPILER) do
    if path == part or part:sub(-1) == "/" and path:sub(1, #part) == part then
      return true
    end
  end
  return false
end

---The files that an export holds: every file of the project, apart from those whose name starts with a dot, what exclude
---in the manifest names, what is for the editor alone, which is the script templates, the packages' parts and AGENTS.md, the folders
---inside the project where exports go, and the graph compiler when the project holds no graph (DESIGN 14.1). Only paths are collected so
---the export worker streams the bytes off the editor's thread.
---@return {name: string, path: string}[] files in the order of their names
local function collectPaths()
  local root = project.folder()
  local manifest = project.manifest() or {}
  local patterns = {}
  for _, pattern in ipairs(type(manifest.exclude) == "table" and manifest.exclude or {}) do
    patterns[#patterns + 1] = compile(tostring(pattern))
  end
  local home = whole(root)
  -- the folders inside the project where exports go: this one's, the one that the user chose, and the one of those asked from outside
  local skip = {}
  for _, out in pairs({ exportFolder() or false, exportFolder(project.setting("exportFolder")) or false, exportFolder(OUT) or false }) do
    if out and out:sub(1, #home) == home then
      skip[out:sub(#home + 1)] = true
    end
  end
  local files = {}
  local function excluded(path)
    for _, pattern in ipairs(patterns) do
      if matches(pattern, path) then
        return true
      end
    end
    return false
  end
  local function walk(dir)
    for _, entry in ipairs(format.list(root .. dir)) do
      local path = dir .. entry.name
      if entry.name:sub(1, 1) ~= "." then
        if entry.type == "folder" then
          if not skip[path .. "/"] and not excluded(path .. "/") then
            walk(path .. "/")
          end
        elseif not excluded(path) and not scripttemplates.isTemplate(path) and not parts.isPart(path) and path ~= "AGENTS.md" then
          files[#files + 1] = { name = path, path = root .. path }
        end
      end
    end
  end
  walk("")
  local graphs = false
  for _, file in ipairs(files) do
    graphs = graphs or isGraph(file.name)
  end
  if not graphs then
    local kept = {}
    for _, file in ipairs(files) do
      if not isCompiler(file.name) then
        kept[#kept + 1] = file
      end
    end
    files = kept
  end
  table.sort(files, function(a, b)
    return a.name < b.name
  end)
  return files
end

-- Makes ready for an export: saves the project, and gives the export's folder.
local function prepare()
  if project.folder() == "" then
    say("No project is open.", true, {})
    return nil
  end
  local folder = exportFolder()
  if not folder then
    say("Choose the folder that exports are written to first.", true)
    return nil
  end
  -- the project's own folder would put each export into the next one (DESIGN 14.1)
  if folder == whole(project.folder()) then
    say("The export's folder cannot be the project's own folder, since each export would hold the ones before it. Choose another, such as out.", true)
    return nil
  end
  if not project.saveAll() then
    say("The project is not saved, so nothing is exported.", true, { { save = true } })
    return nil
  end
  fs.makeFolder(folder)
  return folder
end

---Whether an export is already running (a shader check, worker or Android tool).
local function exportBusy()
  return task ~= nil or activeWorker ~= nil or shaderTimer ~= nil or android.building()
end

---Writes the .love file on a background worker: a zip archive of the project's folder, with main.lua at its root (DESIGN 14.1).
local function exportLove()
  if exportBusy() then
    return say("An export runs already.", true)
  end
  local folder = prepare()
  if not folder then
    return
  end
  local path = folder .. fileName() .. ".love"
  local files = collectPaths()
  startWorker({ "Packing the .love file" }, { kind = "love", outPath = path, projectFiles = files }, { path .. ".part" },
    function(ok, result)
      if not ok then
        return ended("The .love file was not written: " .. tostring(result), true)
      end
      endedWith(path)
    end)
end

-- Where what ONLR downloads is asked for: in the panel, or from outside, by its name there (DESIGN 13.15).
local function getIt(what)
  return asked and ("Download it with onlr.download and %s."):format(what) or "Download it in the Export panel, under Needs."
end

-- Why a build cannot be made: its runtime is missing, and where to get it (DESIGN 14.4). A runtime that ONLR downloads is
-- downloaded under Needs; else the message says what to do, and names the setting, which the console links to.
local function missing(target, message, download)
  return ("The %s build needs LÖVE's runtime for %s. %s"):format(target, target,
    download and getIt(target:lower()) or message or "")
end

-- The files of a runtime's folder, by their relative and full paths.
---@return {name: string, path: string}[]
local function runtimeFiles(folder)
  local files = {}
  local function walk(dir)
    for _, entry in ipairs(format.list(folder .. dir)) do
      if entry.name:sub(1, 1) ~= "." then
        local rel = dir .. entry.name
        if entry.type == "folder" then
          walk(rel .. "/")
        elseif entry.type == "file" then
          files[#files + 1] = { name = rel, path = folder .. rel }
        end
      end
    end
  end
  walk("")
  table.sort(files, function(a, b)
    return a.name < b.name
  end)
  return files
end

-- The Linux build formats in the Export panel's Format dropdown (DESIGN 14.2, 14.4).
local LINUX_FORMATS = {
  { id = "appimage", label = "AppImage (.AppImage)", ending = "-linux-x86_64.AppImage",
    tooltip = "Single-file Linux AppImage with LÖVE runtime, desktop entry, and game icon" },
  { id = "targz", label = "Archive (.tar.gz)", ending = "-linux-x86_64.tar.gz",
    tooltip = "Packaged Linux build (.tar.gz) with LÖVE runtime, launcher, desktop entry, and game icon" },
}

-- The Linux format kept for the project in .onlr/editor.lua, AppImage at first.
local function chosenLinuxFormat()
  local id = asked and asked.format or project.setting("linuxFormat")
  for i, fmt in ipairs(LINUX_FORMATS) do
    if fmt.id == id then
      return fmt, i
    end
  end
  return LINUX_FORMATS[1], 1
end

local ICON_SIZES = { 16, 24, 32, 48, 64, 256 } -- the sizes that Windows shows an executable's icon at
local LINUX_ICON_SIZE = 256 -- size of the square PNG icon written into Linux .AppImage and .tar.gz builds

---The game's icon, the manifest's window.icon, at each of the sizes: square, centred, and stretched to fit (DESIGN 14.2, 14.3).
---@param sizes integer[]
---@return {size: integer, pixels: string}[]? icons none when the manifest names no icon; nothing if it cannot be read
---@return string? error why the icon cannot be read; nothing if it can
local function squareIcons(sizes)
  local manifest = project.manifest() or {}
  local icon = type(manifest.window) == "table" and manifest.window.icon or nil
  if type(icon) ~= "string" or icon == "" then
    return {}
  end
  local path = project.folder() .. icon
  local full, err = image.load(path, 1)
  if not full then
    return nil, "The window's icon, " .. icon .. ", cannot be read: " .. tostring(err)
  end
  local width, height = draw.imageSize(full)
  draw.freeImage(full)
  local icons = {}
  for _, size in ipairs(sizes) do
    local picture = image.load(path, size / math.max(width, height))
    if not picture then
      return nil, "The window's icon, " .. icon .. ", cannot be read."
    end
    local w, h = draw.imageSize(picture)
    local pixels, stride = draw.imagePixels(picture), w * 4
    w, h = math.min(w, size), math.min(h, size)
    local left, top = math.floor((size - w) / 2), math.floor((size - h) / 2)
    local side, rows = string.rep("\0", left * 4), {}
    local right = string.rep("\0", (size - w - left) * 4)
    local empty = string.rep("\0", size * 4)
    for y = 0, size - 1 do
      local row = y - top
      if row >= 0 and row < h then
        rows[#rows + 1] = side .. pixels:sub(row * stride + 1, row * stride + w * 4) .. right
      else
        rows[#rows + 1] = empty
      end
    end
    draw.freeImage(picture)
    icons[#icons + 1] = { size = size, pixels = table.concat(rows) }
  end
  return icons
end

-- Encodes one square icon into PNG bytes using OpenECS-std's image writer via a short-lived temp file.
local function encodeIconPng(icon, folder)
  local picture = draw.newImage(icon.size, icon.size, icon.pixels)
  if not picture then
    return nil, "The icon could not be prepared."
  end
  local tempPath = folder .. ".onlr-icon-tmp.png"
  local saved = image.save(picture, tempPath)
  draw.freeImage(picture)
  if not saved then
    fs.remove(tempPath)
    return nil, "The icon PNG could not be written."
  end
  local bytes = fs.read(tempPath)
  fs.remove(tempPath)
  if not bytes or #bytes == 0 then
    return nil, "The icon PNG could not be read back."
  end
  return bytes
end

---Makes the Linux build on a background worker: either a single-file Type-2 .AppImage (default) or a .tar.gz archive,
---both with LÖVE fused to the .love file, a .desktop entry, and the game's icon (DESIGN 14.2).
local function exportLinux()
  if exportBusy() then
    return say("An export runs already.", true)
  end
  local fmt = chosenLinuxFormat()
  -- the runtime first, so a build that cannot be made writes nothing
  local runtime, message, download = runtimes.find("linux-x86_64")
  if not runtime then
    return say(missing("Linux", message, download), true)
  end
  local appimage
  if fmt.id == "appimage" then
    local aiMsg, aiDl
    appimage, aiMsg, aiDl = runtimes.findAppImage()
    if not appimage then
      return say("The Linux AppImage build needs the AppImage runtime. " .. (aiDl and getIt("appimage") or aiMsg or ""), true)
    end
  end
  local icons, iconError = squareIcons({ LINUX_ICON_SIZE })
  if not icons then
    return say(iconError, true)
  end
  local folder = prepare()
  if not folder then
    return
  end
  local iconPng
  if icons[1] then
    local pngErr
    iconPng, pngErr = encodeIconPng(icons[1], folder)
    if not iconPng then
      return say(pngErr, true)
    end
  end
  local name = fileName()
  local manifest = project.manifest() or {}
  local tempLove = folder .. name .. ".love.tmp"
  local path = folder .. name .. fmt.ending
  local isAppImage = fmt.id == "appimage"
  local job = {
    kind = isAppImage and "linuxAppImage" or "linux",
    name = name,
    displayName = tostring(manifest.name or name),
    tempLove = tempLove,
    outPath = path,
    projectFiles = collectPaths(),
    runtimeFiles = runtimeFiles(runtime),
    appimageRuntime = appimage,
    iconPng = iconPng,
  }
  local stepLabel = isAppImage and "Packing the Linux AppImage" or "Packing the Linux build"
  startWorker({ "Packing the .love file", stepLabel }, job, { tempLove, tempLove .. ".part", path .. ".part" }, function(ok, result)
    if not ok then
      return ended("The Linux build was not written: " .. tostring(result), true)
    end
    if isAppImage then
      fs.setExecutable(path, true)
    end
    endedWith(path)
  end)
end

---Makes the Windows build on a background worker: love.exe with the game's icon and details, and the .love file joined to
---its end, named after the game, beside LÖVE's libraries, in a zip archive (DESIGN 14.2).
local function exportWindows()
  if exportBusy() then
    return say("An export runs already.", true)
  end
  -- the runtime first, so a build that cannot be made writes nothing
  local runtime, message, download = runtimes.find("windows-x86_64")
  if not runtime then
    return say(missing("Windows", message, download), true)
  end
  local icons, iconError = squareIcons(ICON_SIZES)
  if not icons then
    return say(iconError, true)
  end
  local folder = prepare()
  if not folder then
    return
  end
  local name = fileName()
  local manifest = project.manifest() or {}
  local tempLove = folder .. name .. ".love.tmp"
  local path = folder .. name .. "-windows-x86_64.zip"
  local job = {
    kind = "windows",
    name = name,
    tempLove = tempLove,
    outPath = path,
    projectFiles = collectPaths(),
    runtimeFiles = runtimeFiles(runtime),
    icons = icons,
    exeInfo = {
      name = tostring(manifest.name or name),
      version = tostring(manifest.gameVersion or ""),
      fileName = name .. ".exe",
    },
  }
  startWorker({ "Packing the .love file", "Packing the Windows build" }, job, { tempLove, tempLove .. ".part", path .. ".part" }, function(ok, result)
    if not ok then
      return ended("The Windows build was not written: " .. tostring(result), true)
    end
    endedWith(path)
  end)
end

-- The shaders that a phone runs, which must compile as GLSL ES (DESIGN 6.7): the .glsl files of the project and its ira-shaders,
-- apart from shared/'s, whose calls a shader takes in, and the packages'.
local function phoneShaders(files)
  local shaders = {}
  for _, file in ipairs(files) do
    local name = file.name
    if (name:match("%.glsl$") and not name:match("^shared/") and not name:match("^packages/"))
      or name:match("^ira%-shaders/.+%.lua$") or name:match("^packages/[%w_]+/ira%-shaders/.+%.lua$") then
      shaders[#shaders + 1] = name
    end
  end
  return shaders
end

-- Asks the preview to check each shader as GLSL ES, and gives the ones that fail, once it answered for all, or nil and why when it
-- cannot (DESIGN 6.7, 12.5). A preview that is starting, as after a save of the manifest, is asked once it has started.
local function checkShaders(shaders, done)
  if #shaders == 0 then
    return done({})
  end
  if not runners.ensurePreview() then
    return done(nil, "The shaders cannot be checked as GLSL ES, which a phone runs, since the node preview does not run.")
  end
  local waited = 0
  local gen = exportGen
  local timer
  timer = ecs.timer.start(0.1, true, function()
    if gen ~= exportGen then
      timer:stop()
      if shaderTimer == timer then
        shaderTimer = nil
      end
      return
    end
    waited = waited + 0.1
    local failing, missingAnswer = {}, false
    for _, path in ipairs(shaders) do
      local info = project.shaderInfo(path)
      if not info then
        missingAnswer = true
        runners.askShader(path)
      elseif info.error or info.warning then
        failing[#failing + 1] = path
      end
    end
    if missingAnswer and waited < 10 then
      return
    end
    timer:stop()
    if shaderTimer == timer then
      shaderTimer = nil
    end
    if missingAnswer then
      return done(nil, "The node preview did not check every shader as GLSL ES in ten seconds.")
    end
    done(failing)
  end)
  shaderTimer = timer
end

-- What the Android build needs, each found or not (DESIGN 14.3, 14.4).
local function androidNeeds()
  local sdk, sdkPlace = android.sdk()
  local jdk = android.jdk()
  return { source = android.source(), sdk = sdk, sdkPlace = sdkPlace, ndk = android.ndk(sdk), jdk = jdk }
end

-- The Export panel that shows now, whose Export button a popup opens below; nil when none shows.
local shownPanel = nil ---@type ecs.Panel?
local shownScale = 1 -- its scale, by which ui's rects in it are pixels

-- A popup below the Export panel's element `below` that asks for a few texts, such as a key's password (DESIGN 14.3): a heading, a row
-- for each field, a secret one for a password, and Cancel and the button `confirm`. check gets the texts, and gives what is wrong, which the
-- popup shows, or nil, when the popup closes and done gets them. Nothing it asks is kept.
---@param below string
---@param heading string
---@param asked {id: string, label: string, secret: boolean?, text: string?}[]
---@param confirm string
---@param check fun(values: table<string, string>): string?
---@param done fun(values: table<string, string>)
local function ask(below, heading, asked, confirm, check, done)
  local panel = shownPanel
  local r = panel and ui.rect(panel, below)
  if not panel or not r then
    return say("The Export panel must show to ask for this.", true)
  end
  local scale = shownScale
  local values = {} ---@type table<string, string>
  for _, field in ipairs(asked) do
    values[field.id] = field.text or ""
  end
  local popup, message = fields.form(panel, {
    anchor = { x = 8 * scale, y = r.y * scale, height = r.height * scale },
    -- as wide as the panel, whose column the popup stands in for
    width = math.max(240, (ui.rect(panel, "panel") or r).width - 16),
    height = 110 + 32 * #asked,
    edit = "ask:" .. asked[1].id, heading = heading, confirm = confirm,
    rows = function(_, submit)
      local rows = {}
      for _, field in ipairs(asked) do
        rows[#rows + 1] = ui.property(field.label, nil, {
          ui.field(values[field.id], { id = "ask:" .. field.id, secret = field.secret, onChange = function(text)
            values[field.id] = text
          end, onSubmit = submit }),
        })
      end
      return rows
    end,
    submit = function()
      local problem = check(values)
      if not problem then
        done(values)
      end
      return problem
    end,
  })
  if not popup then
    say(message or "The popup cannot open.", true)
  end
end

-- The Android build that the editor keeps for the project, of android.BUILDS: Try at first (DESIGN 14.3).
local function chosenBuild()
  -- a call from outside gets the build to try, as one for a store takes a password (DESIGN 13.15)
  return android.buildOf(not asked and project.setting("androidBuild") or nil)
end

-- The author's key that signs the builds for the stores, which the editor keeps for the project, as a path on this computer (DESIGN
-- 14.3); nil when none is chosen.
local function chosenKey()
  local key = project.setting("androidKey")
  return type(key) == "string" and key ~= "" and key or nil
end

---Makes the Android build that Build chooses: love-android filled with the game and built by its own Gradle (DESIGN 14.3). To try on a
---phone, a debug .apk; for a store, an .aab or a release .apk, signed with the author's key, whose password a popup asks for, unless a
---test gives it. The password is kept nowhere.
---@param password string?
local function exportAndroid(password)
  if exportBusy() then
    return say("An export runs already.", true)
  end
  local found = androidNeeds()
  local missingNeed = not found.source and "love-android's source" .. (asked and "" or ", which the Export panel downloads under Needs")
    or not found.jdk and "JDK 17" or not found.sdk and "the Android SDK" or not found.ndk and ("the NDK " .. android.NDK)
  if missingNeed then
    return say("The Android build needs " .. missingNeed .. ". " .. (asked and not found.source and getIt("android")
      or "The Export panel says where to get it, under Needs."), true)
  end
  local manifest = project.manifest() or {}
  -- the package id, the manifest's own, else its id when Android takes it, written once and never changed by itself after (DESIGN 14.3)
  local id = type(manifest.android) == "table" and manifest.android.packageId or nil
  if id == nil then
    id = android.suggestId(manifest.id)
    if id == nil then
      return say("The Android build needs a package id, such as com.mystudio.coinrun: type it under Settings.", true)
    end
    project.setManifest("android.packageId", id)
  end
  if not android.validId(id) then
    return say(("The package id %s is not one that Android takes: two parts or more between dots, each a letter and then letters, "
      .. "digits or _, such as com.mystudio.coinrun."):format(tostring(id)), true)
  end
  local code = android.versionCode(manifest.gameVersion or "")
  if not code then
    return say(("The game's version %s cannot give Android's version code: its second and third numbers must be under 100."):format(
      tostring(manifest.gameVersion)), true)
  end
  local build = chosenBuild()
  local key = chosenKey()
  if build.signed and not (key and fs.info(key)) then
    return say(key and ("The key " .. key .. " is not there: choose it again under Key, or make one.")
      or "A build for a store is signed with your own key: choose it under Key, or make one with Make a key.", true)
  end
  if build.signed and not password then
    return ask("export", "The password of " .. tostring(key):match("([^/\\]+)$"), { { id = "password", label = "Password", secret = true } }, "Sign",
      function(values)
        return values.password == "" and "Type the key's password." or nil
      end, function(values)
        exportAndroid(values.password)
      end)
  end
  local icons, iconError = squareIcons(android.iconSizes())
  if not icons then
    return say(iconError, true)
  end
  local gen = exportGen
  local function make(alias)
    if gen ~= exportGen then
      return
    end
    if not build.signed then
      step({ "Checking the shaders for phones", "Filling love-android with the game", "Building with Gradle" })
    else
      step()
    end
    checkShaders(phoneShaders(collectPaths()), function(failing, why)
      if gen ~= exportGen then
        return
      end
      if not failing then
        return ended(why, true)
      end
      if #failing > 0 then
        return ended("A phone runs shaders as GLSL ES, which these fail, so the Android build is not made: " .. table.concat(failing, ", ")
          .. ". The inspector and the console show why; a number such as 1 must often be 1.0.", true)
      end
      step()
      local folder = prepare()
      if not folder then
        return ended(status, true)
      end
      local ok, err = android.fill(found.source, {
        love = false, name = tostring(manifest.name or fileName()), id = id, version = tostring(manifest.gameVersion or "0.1.0"),
        code = code, orientation = manifest.orientation, icons = icons,
      })
      if not ok then
        return ended("love-android could not be filled with the game: " .. tostring(err), true)
      end
      local gameLove = found.source .. "app/src/embed/assets/game.love"
      local job = { kind = "androidLove", outPath = gameLove, projectFiles = collectPaths() }
      startWorker(nil, job, { gameLove .. ".part" }, function(packed, packErr)
        if gen ~= exportGen then
          return
        end
        if not packed then
          return ended("The .love file was not written: " .. tostring(packErr), true)
        end
        local path = folder .. fileName() .. build.ending
        step()
        say("Building for Android with Gradle. The first build takes many minutes, and downloads Gradle's own parts.")
        -- the variant that records the microphone only when the game does, LÖVE's t.audio.mic, as Android then asks the player (DESIGN 14.3)
        local record = type(manifest.audio) == "table" and manifest.audio.mic == true
        android.build(found.source, found.sdk, found.jdk, build, record, function(text, isError)
          if gen ~= exportGen then
            return
          end
          console.add(text, isError and "error" or "info", nil, "export")
          if task then
            task.line = text
            ecs.event.emit("onlr.exported", status)
          end
        end, function(made, message)
          if gen ~= exportGen then
            ecs.event.emit("onlr.exported", status)
            return
          end
          if not made then
            return ended(message or "Gradle's build failed.", true)
          end
          if not build.signed then
            if not write(path, read(made) or "") then
              return ended("The .apk could not be written to " .. path, true)
            end
            return endedWith(path)
          end
          step()
          say("Signing with the key " .. tostring(key))
          android.sign(found.jdk, found.sdk, tostring(key), tostring(alias), tostring(password), made, path, function(signed, signError)
            if gen ~= exportGen then
              ecs.event.emit("onlr.exported", status)
              return
            end
            if not signed then
              return ended(signError, true)
            end
            endedWith(path)
          end)
        end)
      end, true)
    end)
  end
  if not build.signed then
    return make(nil)
  end
  -- the key is read before the build, which takes minutes, so a wrong password is said at once
  step({ "Reading the key", "Checking the shaders for phones", "Filling love-android with the game", "Building with Gradle", "Signing" })
  android.keyAlias(found.jdk, tostring(key), tostring(password), function(alias, message)
    if gen ~= exportGen then
      ecs.event.emit("onlr.exported", status)
      return
    end
    if not alias then
      return ended(message, true)
    end
    make(alias)
  end)
end

-- Makes the author's key with the JDK's keytool (DESIGN 14.3): the popup asks for their name and the password, twice, and the system's
-- dialog where the file goes; a test gives them. The key is then the project's, under Key.
---@param path string?
---@param name string?
---@param password string?
local function makeAndroidKey(path, name, password)
  local jdk = android.jdk()
  if not jdk then
    return say("Making a key needs JDK 17, whose keytool makes it. The Export panel says where to get it, under Needs.", true)
  end
  local openedFolder = project.folder()
  local function made(file, author, secret)
    if not file:match("%.[%w]+$") then
      file = file .. ".jks"
    end
    android.makeKey(jdk, file, author, secret, function(ok, message)
      if project.folder() ~= openedFolder then
        return
      end
      if not ok then
        return say(message, true)
      end
      project.setSetting("androidKey", file)
      say("Made the key " .. file .. ". Keep it, and its password, safe, and copies of both: an app on Google Play is updated only "
        .. "with the same key, and Google can reset a lost upload key, but other stores cannot.", false, { { written = file } })
    end)
  end
  if path then
    return made(path, name or "", password or "")
  end
  ask("makeKey", "Your key, which signs your games for the stores", {
    { id = "name", label = "Your name" },
    { id = "password", label = "Password", secret = true },
    { id = "repeat", label = "Again", secret = true },
  }, "Make…", function(values)
    return values.name == "" and "Type your name or your studio's, which the key's certificate shows."
      or #values.password < 6 and "A key's password needs 6 characters or more."
      or values.password ~= values["repeat"] and "The two passwords differ."
      or nil
  end, function(values)
    local ok, message = ecs.dialog.show({ type = "saveFile", filters = { { name = "Key", pattern = "jks" } } }, function(files)
      if files and files[1] then
        made(files[1], values.name, values.password)
      end
    end)
    if not ok then
      say(message or "Cannot show the file dialog.", true)
    end
  end)
end

-- Downloads love-android's source, from its button in the Export panel (DESIGN 14.4).
local function downloadAndroid()
  if android.downloading() then
    return
  end
  android.download(function(folder, message)
    if folder then
      say("love-android " .. android.VERSION .. " is in " .. folder)
    else
      say(message or "love-android was not downloaded.", true)
    end
  end)
  if android.downloading() then
    say("Downloading love-android " .. android.VERSION .. " and LÖVE's source.")
  end
end

-- Downloads the AppImage Type-2 runtime stub, from its button in the Export panel (DESIGN 14.2, 14.4).
local function downloadAppImage()
  if runtimes.downloading("appimage-x86_64") then
    return
  end
  runtimes.downloadAppImage(function(file, message)
    if file then
      say("The AppImage runtime is in " .. file)
    else
      say(message or "The AppImage runtime was not downloaded.", true)
    end
  end)
  if runtimes.downloading("appimage-x86_64") then
    say("Downloading the AppImage runtime.")
  end
end

-- Downloads a platform's runtime, from its button in the Export panel (DESIGN 14.4).
local function downloadRuntime(platform)
  if runtimes.downloading(platform) then
    return
  end
  local label = platform:match("^%a+"):gsub("^%l", string.upper)
  runtimes.download(platform, function(folder, message)
    if folder then
      say("LÖVE's runtime for " .. label .. " is in " .. folder)
    else
      say(message or ("LÖVE's runtime for " .. label .. " was not downloaded."), true)
    end
  end)
  if runtimes.downloading(platform) then
    say("Downloading LÖVE's runtime for " .. label .. ".")
  end
end

-- The targets of an export, in the Export panel's dropdown (DESIGN 14.4): each its label, the platform of its runtime, the
-- button's tooltip and the function that exports.
local TARGETS = {
  { id = "love", label = ".love file", tooltip = "Single .love archive that runs with LÖVE on any platform", export = function() exportLove() end },
  { id = "linux", label = "Linux", platform = "linux-x86_64",
    tooltip = "Packaged Linux build (.AppImage or .tar.gz) with LÖVE runtime and game icon", export = exportLinux },
  { id = "windows", label = "Windows", platform = "windows-x86_64",
    tooltip = "Packaged Windows build (.zip) with LÖVE runtime and custom .exe icon", export = exportWindows },
  { id = "android", label = "Android", tooltip = "Android .apk or .aab built with Gradle", export = function()
    exportAndroid()
  end },
}

-- The target that the editor keeps for the project, the .love file at first.
local function chosenTarget()
  local id = project.setting("exportTarget")
  for i, target in ipairs(TARGETS) do
    if target.id == id then
      return target, i
    end
  end
  return TARGETS[1], 1
end

-- A size in bytes, as the Download button shows it.
local function megabytes(size)
  return ("%.1f MB"):format(size / 1000000)
end

---An Export panel.
---@class onlr.editor.Export
---@field panel ecs.Panel
local Export = {}
Export.__index = Export

function Export.create(panel)
  return setmetatable({ panel = panel }, Export)
end

-- What a target needs, each a row with its mark: done, with where it is, or missing, with its Download button, or the setting
-- that names a folder to use (DESIGN 14.4).
---@return table[] rows
---@return string? missing what is missing, for the Export button's tooltip
-- A text whose links name settings, each of which opens the Settings window there (DESIGN 14.4).
local function guideText(id, spans)
  return ui.text(spans, { id = id, style = STYLES.note, wrap = true, onLink = function(link)
    -- OpenECS-std's Settings window, at the setting (ONLR's own part named settings is the project's settings)
    ecs.service.get("settings.show")(link)
  end })
end

local function setting(name)
  return { text = name, link = name }
end

-- A need of a target (DESIGN 14.4): a notice, done with the folder that holds it below, or an error with what gets it, a download at its
-- right and the guide below.
local function need(rows, ok, label, detail, button)
  rows[#rows + 1] = ui.notice(ok and "done" or "error", label, {}, { not ok and button or false })
  if ok and detail then
    rows[#rows + 1] = ui.text(detail, { style = STYLES.note, wrap = true })
  end
  return ok
end

-- What the Android build needs: love-android's source, which ONLR downloads, and Android's tools, which the author installs once
-- (DESIGN 14.3, 14.4).
local function androidRows()
  local rows, missingText = {}, nil
  local found = androidNeeds()
  local function row(ok, label, detail, button)
    if not need(rows, ok, label, detail, button) and not missingText then
      missingText = label .. " is missing." .. (button and " Download it above first." or " See above for how to add it.")
    end
    return ok
  end
  row(found.source, "love-android " .. android.VERSION, found.source,
    ui.button(android.downloading() and "Downloading…" or ("Download " .. megabytes(android.downloadSize())), {
      id = "download:android", tooltip = "Download love-android and LÖVE source from GitHub", onClick = downloadAndroid }))
  if not row(found.jdk, "JDK 17", found.jdk) then
    rows[#rows + 1] = guideText("guide:jdk", { "Install JDK 17 (such as Eclipse Temurin 17; newer versions are unsupported by love-android). Set its folder in ", setting("onlr.jdk"), ", or in JAVA_HOME." })
  end
  if not row(found.sdk, "Android SDK", found.sdk) then
    rows[#rows + 1] = guideText("guide:sdk", { "Install Android Studio and run it once to install the SDK in "
      .. tostring(found.sdkPlace) .. ", or set the folder in ", setting("onlr.androidSdk"), ". The SDK folder must be writable." })
  end
  -- the package id, which nothing downloads: the manifest's id when Android takes it, else one typed under Settings (DESIGN 14.3)
  local manifest = project.manifest() or {}
  local packageId = type(manifest.android) == "table" and manifest.android.packageId or android.suggestId(manifest.id)
  if not row(packageId ~= nil, "Package id", packageId) then
    rows[#rows + 1] = guideText("guide:packageId", { "Game ID " .. tostring(manifest.id or "none") .. " is invalid for Android (must contain at least two dot-separated parts, like com.yourname." .. tostring(manifest.id or "game") .. ")." })
  end
  if not row(found.ndk, "NDK " .. android.NDK, found.ndk) then
    rows[#rows + 1] = guideText("guide:ndk", { "In Android Studio SDK Manager: under SDK Platforms, select Android API "
      .. android.PLATFORM .. ". Under SDK Tools, enable Show Package Details, then select NDK (Side by side) "
      .. android.NDK .. ", Android SDK Build-Tools " .. android.PLATFORM .. ", and Android SDK Command-line Tools (latest), then Apply." })
  end
  return rows, missingText
end

local function needs(target)
  if target.id == "android" then
    return androidRows()
  end
  if not target.platform then
    return {}
  end
  local rows, missingText = {}, nil
  local name = "LÖVE " .. runtimes.VERSION .. " for " .. target.label
  local folder, message, download = runtimes.find(target.platform)
  need(rows, folder ~= nil, name, folder, download and ui.button(runtimes.downloading(target.platform) and "Downloading…" or
      ("Download" .. (download.size and " " .. megabytes(download.size) or "")),
      { id = "download:" .. target.id, tooltip = "Download the " .. target.label .. " LÖVE runtime from " .. download.url,
        onClick = function()
          downloadRuntime(target.platform)
        end }) or nil)
  if not folder then
    missingText = name .. " is missing." .. (download and " Download it above first." or " See above for how to add it.")
    local settingName = "onlr." .. target.id .. "Runtime"
    -- the setting's own message names it already; the guide gives it as a link
    local guide = download and "Or name a folder that holds it, such as a LÖVE you built, in the setting "
      or message and message:find(settingName, 1, true) and "ONLR cannot download it here. Name a folder that holds it in the setting "
      or (message or "") .. " "
    rows[#rows + 1] = guideText("guide:" .. target.id, { guide, setting(settingName) })
  end
  if target.id == "linux" and chosenLinuxFormat().id == "appimage" then
    local appPath, aiMessage, aiDownload = runtimes.findAppImage()
    need(rows, appPath ~= nil, "AppImage runtime", appPath, aiDownload and ui.button(runtimes.downloading("appimage-x86_64") and "Downloading…" or
      ("Download" .. (aiDownload.size and " " .. megabytes(aiDownload.size) or "")),
      { id = "download:appimage", tooltip = "Download the AppImage Type-2 runtime from " .. aiDownload.url,
        onClick = downloadAppImage }) or nil)
    if not appPath then
      if not missingText then
        missingText = "AppImage runtime is missing." .. (aiDownload and " Download it above first." or " See above for how to add it.")
      end
      local aiGuide = aiDownload and "Or name a runtime file to use in the setting "
        or aiMessage and aiMessage:find("onlr.appimageRuntime", 1, true) and "ONLR cannot download it here. Name a runtime file in the setting "
        or (aiMessage or "") .. " "
      rows[#rows + 1] = guideText("guide:appimage", { aiGuide, setting("onlr.appimageRuntime") })
    end
  end
  return rows, missingText
end

-- The target's own settings, as property rows (DESIGN 14.3): Android's package id, build and key, kept in the manifest and the project's
-- settings; a note where the target takes a setting from elsewhere.
local function targetSettings(target)
  local rows = {}
  if target.id == "android" then
    local manifest = project.manifest() or {}
    local id = type(manifest.android) == "table" and manifest.android.packageId or nil
    local suggested = android.suggestId(manifest.id)
    rows[#rows + 1] = ui.property("Package id", {
      tooltip = "Application package ID (such as com.mystudio.coinrun); cannot change after publishing to Google Play" }, {
      ui.field(id or "", { id = "packageId", valid = id == nil or android.validId(id), placeholder = suggested or "com.yourname.game",
        onSubmit = function(text)
          project.setManifest("android.packageId", text ~= "" and text or nil)
        end }),
    })
    if tostring(id or suggested or ""):match("^com%.example%.") then
      rows[#rows + 1] = ui.notice("warning", "com.example is for testing only; change it before uploading to Google Play.")
    end
    local build = chosenBuild()
    local buildLabels, buildIndex = {}, 1
    for i, each in ipairs(android.BUILDS) do
      buildLabels[i] = each.label
      buildIndex = each == build and i or buildIndex
    end
    rows[#rows + 1] = ui.property("Build", { tooltip = build.tooltip }, {
      ui.dropdown(buildIndex, buildLabels, { id = "androidBuild", onChange = function(choice)
        project.setSetting("androidBuild", android.BUILDS[choice].id)
      end }),
    })
    if build.signed then
      -- the author's key, kept as a path on this computer, outside the project unless they put it there (DESIGN 14.3)
      local key = chosenKey()
      rows[#rows + 1] = ui.property("Key", { tooltip = "Signing keystore file (must stay the same across store updates)" }, {
        ui.path(key or "", { id = "androidKey", dialog = "openFile", pattern = "jks;keystore;p12", valid = key == nil or fs.info(key) ~= nil,
          placeholder = "Keystore file (such as upload.jks)", onSubmit = function(text)
            -- kept with / between its folders, as every path that the editor shows (DESIGN 13.1)
            project.setSetting("androidKey", text ~= "" and paths.normal(text) or nil)
          end }),
        ui.button("Make a key…", { id = "makeKey", slot = "end", tooltip = "Create a new signing key using keytool",
          onClick = function()
            makeAndroidKey()
          end }),
      })
      rows[#rows + 1] = ui.notice("info", "Password is requested each export and never saved. Keep the keystore outside the project and back up both the file and password.")
    end
    rows[#rows + 1] = ui.notice("info", "Screen orientation and microphone permission come from Project settings.")
  elseif target.id == "linux" then
    local fmt, fmtIndex = chosenLinuxFormat()
    local fmtLabels = {}
    for i, each in ipairs(LINUX_FORMATS) do
      fmtLabels[i] = each.label
    end
    rows[#rows + 1] = ui.property("Format", { tooltip = fmt.tooltip }, {
      ui.dropdown(fmtIndex, fmtLabels, { id = "linuxFormat", onChange = function(choice)
        project.setSetting("linuxFormat", LINUX_FORMATS[choice].id)
      end }),
    })
    rows[#rows + 1] = ui.notice("info", "Uses the game name and window icon from Project settings.")
  elseif target.id == "windows" then
    rows[#rows + 1] = ui.notice("info", "The .exe uses the game name, version, and window icon from Project settings.")
  end
  return rows
end

function Export:view(surface)
  shownPanel, shownScale = self.panel, surface.scale
  if project.folder() == "" then
    return ui.scroll({ id = "panel", padding = 8, gap = 8 }, { fields.noProject() })
  end
  local target, index = chosenTarget()
  local labels = {}
  for i, each in ipairs(TARGETS) do
    labels[i] = each.label
  end
  local children = {
    ui.property("Folder", { tooltip = "Destination folder for exported builds" }, {
      ui.path(tostring(project.setting("exportFolder") or ""), { id = "folder", dialog = "openFolder", onSubmit = function(text)
        project.setSetting("exportFolder", paths.normal(text))
      end }),
    }),
    ui.property("Target", { tooltip = "Target platform to export for" }, {
      ui.dropdown(index, labels, { id = "target", onChange = function(choice)
        project.setSetting("exportTarget", TARGETS[choice].id)
      end }),
    }),
  }
  local rows, missingText = needs(target)
  if #rows > 0 then
    children[#children + 1] = ui.section("Needs", { id = "needs" }, rows)
  end
  local settings = targetSettings(target)
  if #settings > 0 then
    children[#children + 1] = ui.section("Settings", { id = "settings" }, settings)
  end
  -- dimmed while a need is missing, its tooltip saying which (DESIGN 14.4)
  local exportTooltip = target.id == "linux" and chosenLinuxFormat().tooltip or target.tooltip
  children[#children + 1] = ui.button("Export " .. target.label, { id = "export", stretch = true, disabled = missingText ~= nil,
    tooltip = missingText or exportTooltip, onClick = target.export })
  -- while a long export or a download runs, the panel's controls wait, so another export cannot change its settings or start beside
  -- it, and its steps show under them (DESIGN 14.4)
  local busy = task ~= nil or android.building() or android.downloading() or runtimes.downloading("linux-x86_64")
    or runtimes.downloading("windows-x86_64") or runtimes.downloading("appimage-x86_64")
  local out = { ui.column({ gap = 8, disabled = busy }, children) }
  if task then
    local seconds = os.difftime(os.time(), task.started)
    local lines = {
      ui.text(("Step %d of %d: %s"):format(task.step, #task.steps, task.steps[task.step]), { wrap = true }),
      ui.text(("%d:%02d"):format(math.floor(seconds / 60), seconds % 60), { style = STYLES.note }),
    }
    -- a bar of the steps: those done filled, the one under way and those to come in the fields' colour, as a slider's track, which shows on the section's card
    local bar = {}
    for i = 1, #task.steps do
      bar[i] = ui.row({ grow = 1, width = 0, height = 6, background = i < task.step and "accent" or "field" }, {})
    end
    lines[#lines + 1] = ui.row({ gap = 4 }, bar)
    if task.line then
      lines[#lines + 1] = ui.text(task.line, { style = STYLES.note, wrap = true })
    end
    if activeWorker or shaderTimer or android.building() then
      lines[#lines + 1] = ui.button("Cancel", { id = "cancel", tooltip = "Cancel export", onClick = cancelExport })
    end
    out[#out + 1] = ui.section("Exporting", { id = "progress", fold = false }, lines)
  elseif busy then
    out[#out + 1] = ui.notice("info", "Downloading; export controls will resume when finished.")
  end
  if status ~= "" then
    out[#out + 1] = ui.text(status, { wrap = true })
  end
  return ui.scroll({ id = "panel", padding = 8, gap = 8 }, out)
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1)
function Export:testState()
  -- not read back; a test finds the folder's field and export progress here
  return {
    folder = ui.rect(self.panel, "folder"),
    busy = exportBusy(),
    status = status,
    step = task and task.step or nil,
    line = task and task.line or nil,
    progress = ui.rect(self.panel, "progress"),
    cancel = ui.rect(self.panel, "cancel"),
  }
end

ecs.panel.registerType(ui.panelType({
  name = "export",
  title = "Export",
  category = "Project",
  open = "onlr.showExport",
  redrawOn = { "onlr.opened", "onlr.closed", "onlr.settings", "onlr.exported" },
  create = Export.create,
  view = Export.view,
  testState = Export.testState,
}))

local functions = {
  showExport = { sig = "void()", doc = "Show the Export panel", fn = function()
    shared.show("onlr.export")
  end },
  exportLove = { sig = "void()", doc = "Export the .love file", fn = function()
    exportLove()
  end },
  exportLinux = { sig = "void()", doc = "Export a Linux build", fn = exportLinux },
  exportWindows = { sig = "void()", doc = "Export a Windows build", fn = exportWindows },
  exportAndroid = { sig = "void()", doc = "Export the selected Android build", fn = function()
    exportAndroid()
  end },
  exportAndroidSigned = { sig = "void(string password)", doc = "Export a signed Android build with the given keystore password",
    fn = exportAndroid },
  makeAndroidKey = { sig = "void(string path, string name, string password)", doc = "Create an Android signing keystore", fn = makeAndroidKey },
  downloadAndroid = { sig = "void()", doc = "Download love-android for Android exports", fn = downloadAndroid },
  downloadLinuxRuntime = { sig = "void()", doc = "Download the Linux LÖVE runtime", fn = function()
    downloadRuntime("linux-x86_64")
  end },
  downloadAppImageRuntime = { sig = "void()", doc = "Download the AppImage Type-2 runtime for Linux AppImage exports", fn = downloadAppImage },
  downloadWindowsRuntime = { sig = "void()", doc = "Download the Windows LÖVE runtime", fn = function()
    downloadRuntime("windows-x86_64")
  end },
}

-- The other parts call the functions themselves; init.lua registers them as the plugin's (DESIGN 13.1).
---@type table<string, any>
local part = { functions = functions }
for name, entry in pairs(functions) do
  part[name] = entry.fn
end

---Exports for a call from outside (DESIGN 13.15).
---@param target string love, linux, windows or android
---@param options { folder: string?, format: string? }
---@param done fun(path: string?, message: string?) told the file that was written, or why there is none
function part.run(target, options, done)
  if exportBusy() then
    return done(nil, "An export runs already.")
  end
  for _, each in ipairs(TARGETS) do
    if each.id == target then
      asked = { folder = options.folder, format = options.format, done = done }
      return each.export()
    end
  end
  done(nil, ("There is no export for %s. The targets are love, linux, windows and android."):format(tostring(target)))
end

part.LINUX_FORMATS = LINUX_FORMATS
return part
