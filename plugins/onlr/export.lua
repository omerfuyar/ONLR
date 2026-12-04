-- Export (DESIGN 14): the .love file, and the builds, which are made from it and LÖVE's runtime by copying and joining files.

local ecs = require("ecs")
local shared = require("shared")
local ui = require("ui")
local fs = require("fs")
local compress = require("compress")
local project = require("project")
local console = require("console")
local runtimes = require("runtimes")
local draw = require("draw")
local image = require("image")
local exe = require("exe")

local STYLES = ui.styles()

local status = "" -- what the last export did

ecs.event.declare("exported", "The export says what it did, which the Export panel shows")

-- Says what the export did, in the panel and the console, whose entry links to a setting that it names (DESIGN 12.1).
local function say(text, isError)
  status = text
  console.add(text, isError and "error" or "info", nil, "export")
  ecs.event.emit("onlr.exported", text)
end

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

-- A folder's path made whole, ending with a slash: its . and .. parts worked out, and each part between single slashes, so two
-- ways to write one folder give one path.
local function whole(path)
  local lead = path:match("^%a:/") or path:match("^/") or ""
  local parts = {}
  for part in path:sub(#lead + 1):gmatch("[^/]+") do
    if part == ".." then
      parts[#parts] = nil
    elseif part ~= "." then
      parts[#parts + 1] = part
    end
  end
  return lead .. table.concat(parts, "/") .. (#parts > 0 and "/" or "")
end

---The export's folder, made whole and ending with a slash: the one that the user chose, which the editor keeps for the project.
---A path that does not start at a root is in the project's folder.
---@return string? folder nil when none is chosen
local function exportFolder()
  local folder = project.setting("exportFolder")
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

---The files that an export holds: every file of the project, apart from those whose name starts with a dot, what exclude
---in the manifest names, and the export's folder when it is inside the project (DESIGN 14.1).
---@return {name: string, data: string}[] files in the order of their names
local function collect()
  local root = project.folder()
  local manifest = project.manifest() or {}
  local patterns = {}
  for _, pattern in ipairs(type(manifest.exclude) == "table" and manifest.exclude or {}) do
    patterns[#patterns + 1] = compile(tostring(pattern))
  end
  local out = exportFolder()
  local home = whole(root)
  local skip = out and out:sub(1, #home) == home and out:sub(#home + 1) or nil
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
    for _, entry in ipairs(fs.list(root .. dir, "") or {}) do
      local path = dir .. entry.name
      if entry.name:sub(1, 1) ~= "." then
        if entry.type == "folder" then
          if path .. "/" ~= skip and not excluded(path .. "/") then
            walk(path .. "/")
          end
        elseif not excluded(path) then
          files[#files + 1] = { name = path, data = read(root .. path) or "" }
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

-- Makes ready for an export: saves the project, and gives the export's folder.
local function prepare()
  if project.folder() == "" then
    say("No project is open.", true)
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
    say("The project is not saved, so nothing is exported.", true)
    return nil
  end
  fs.makeFolder(folder)
  return folder
end

---Writes the .love file: a zip archive of the project's folder, with main.lua at its root (DESIGN 14.1).
---@return string? path the .love file
local function exportLove()
  local folder = prepare()
  if not folder then
    return nil
  end
  local path = folder .. fileName() .. ".love"
  local ok, err = compress.zip.write(path, collect(), 0)
  if not ok then
    say("The .love file was not written: " .. tostring(err), true)
    return nil
  end
  say("Wrote " .. path)
  return path
end

-- Why a build cannot be made: its runtime is missing, and where to get it (DESIGN 14.4). A runtime that ONLR downloads is
-- downloaded under Needs; else the message says what to do, and names the setting, which the console links to.
local function missing(target, message, download)
  return ("The %s build needs LÖVE's runtime for %s. %s"):format(target, target,
    download and "Download it in the Export panel, under Needs." or message or "")
end

-- The files of a runtime's folder, by their paths in it.
local function runtimeFiles(folder)
  local files = {}
  local function walk(dir)
    for _, entry in ipairs(fs.list(folder .. dir, "") or {}) do
      if entry.name:sub(1, 1) ~= "." then
        if entry.type == "folder" then
          walk(dir .. entry.name .. "/")
        elseif entry.type == "file" then
          files[#files + 1] = dir .. entry.name
        end
      end
    end
  end
  walk("")
  table.sort(files)
  return files
end

---Makes the Linux build: LÖVE's files, with the .love file joined to the end of LÖVE's executable, in a .tar.gz archive,
---and a launcher named after the game (DESIGN 14.2).
local function exportLinux()
  -- the runtime first, so a build that cannot be made writes nothing
  local runtime, message, download = runtimes.find("linux-x86_64")
  if not runtime then
    return say(missing("Linux", message, download), true)
  end
  local love = exportLove()
  if not love then
    return
  end
  local out = love:match("^(.*/)")
  do
    local name = fileName()
    local files = { { name = name .. "/" } }
    local folders = {}
    for _, path in ipairs(runtimeFiles(runtime)) do
      local data = read(runtime .. path) or ""
      local target = path
      local executable = path:match("^bin/") ~= nil or path:match("%.so") ~= nil
      if path == "bin/love" then
        -- LÖVE runs a .love file that is joined to the end of its executable.
        data = data .. (read(love) or "")
      elseif path == "AppRun" then
        -- LÖVE's own launcher sets where its libraries are, and starts bin/love: the build names it after the game.
        target, executable = name, true
      end
      local dir = target:match("^(.*/)")
      if dir and not folders[dir] then
        -- each folder above the file, the outer ones first
        local at = ""
        for part in dir:gmatch("[^/]+/") do
          at = at .. part
          if not folders[at] then
            folders[at] = true
            files[#files + 1] = { name = name .. "/" .. at }
          end
        end
      end
      files[#files + 1] = { name = name .. "/" .. target, data = data, executable = executable }
    end
    local packed, err = compress.tar.pack(files)
    if packed then
      packed, err = compress.gzip.pack(packed, 0)
    end
    local path = out .. name .. "-linux-x86_64.tar.gz"
    if not packed or not write(path, packed) then
      return say("The Linux build was not written: " .. tostring(err), true)
    end
    say("Wrote " .. path)
  end
end

local ICON_SIZES = { 16, 24, 32, 48, 64, 256 } -- the sizes that Windows shows an executable's icon at

---The game's icon, the manifest's window.icon, at each size that Windows shows: square, centred, and stretched to fit
---(DESIGN 14.2).
---@return {size: integer, pixels: string}[]? icons none when the manifest names no icon; nothing if it cannot be read
---@return string? error why the icon cannot be read; nothing if it can
local function windowsIcons()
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
  for _, size in ipairs(ICON_SIZES) do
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

---Makes the Windows build: love.exe with the game's icon and details, and the .love file joined to its end, named after
---the game, beside LÖVE's libraries, in a zip archive (DESIGN 14.2).
local function exportWindows()
  -- the runtime first, so a build that cannot be made writes nothing
  local runtime, message, download = runtimes.find("windows-x86_64")
  if not runtime then
    return say(missing("Windows", message, download), true)
  end
  local love = exportLove()
  if not love then
    return
  end
  local out = love:match("^(.*/)")
  do
    local name = fileName()
    local icons, iconError = windowsIcons()
    if not icons then
      return say(iconError, true)
    end
    local manifest = project.manifest() or {}
    local files = {}
    for _, path in ipairs(runtimeFiles(runtime)) do
      local lower = path:lower()
      if lower == "love.exe" then
        -- the game's icon and details in place of LÖVE's (DESIGN 14.2)
        local data, err = exe.rewrite(read(runtime .. path) or "", icons, {
          name = tostring(manifest.name or name),
          version = tostring(manifest.gameVersion or ""),
          fileName = name .. ".exe",
        })
        if not data then
          return say("LÖVE's love.exe cannot take the game's icon and details: " .. tostring(err), true)
        end
        files[#files + 1] = { name = name .. "/" .. name .. ".exe", data = data .. (read(love) or "") }
      elseif lower:match("%.dll$") or lower == "license.txt" then
        -- LÖVE's libraries, and its license.txt, which lists the licences of LÖVE and of the libraries inside it.
        files[#files + 1] = { name = name .. "/" .. path, data = read(runtime .. path) or "" }
      end
    end
    local path = out .. name .. "-windows-x86_64.zip"
    local ok, err = compress.zip.write(path, files, 0)
    if not ok then
      return say("The Windows build was not written: " .. tostring(err), true)
    end
    say("Wrote " .. path)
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
  { id = "love", label = ".love file", tooltip = "The game as one file, which LÖVE runs anywhere", export = exportLove },
  { id = "linux", label = "Linux", platform = "linux-x86_64",
    tooltip = "The game with LÖVE's files, in a .tar.gz with a launcher named after the game", export = exportLinux },
  { id = "windows", label = "Windows", platform = "windows-x86_64",
    tooltip = "The game with LÖVE, its .exe showing the game's icon and details, in a .zip", export = exportWindows },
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
local function needs(target)
  if not target.platform then
    return {}
  end
  local rows, missingText = {}, nil
  local name = "LÖVE " .. runtimes.VERSION .. " for " .. target.label
  local folder, message, download = runtimes.find(target.platform)
  local mark = folder and { text = "✓ ", color = "accent" } or { text = "✗ ", color = "error" }
  rows[#rows + 1] = ui.text({ mark, name }, { wrap = true })
  rows[#rows + 1] = download and ui.button(runtimes.downloading(target.platform) and "Downloading…" or
      ("Download" .. (download.size and " " .. megabytes(download.size) or "")),
      { id = "download:" .. target.id, tooltip = "Download LÖVE's runtime for " .. target.label .. " from " .. download.url
        .. ", once for every project and version of ONLR",
        onClick = function()
          downloadRuntime(target.platform)
        end }) or false
  if folder then
    rows[#rows + 1] = ui.text(folder, { style = STYLES.note, wrap = true })
  else
    missingText = name .. " is missing."
    local setting = "onlr." .. target.id .. "Runtime"
    -- the setting's own message names it already; the guide gives it as a link
    local guide = download and "Or name a folder that holds it, such as a LÖVE you built, in the setting "
      or message and message:find(setting, 1, true) and (target.id == "linux"
        and "Only Linux unpacks LÖVE's AppImage. Name a folder that holds it, such as the AppImage unpacked with --appimage-extract on Linux, in the setting "
        or "ONLR cannot download it here. Name a folder that holds it in the setting ")
      or (message or "") .. " "
    rows[#rows + 1] = ui.text({ guide, { text = setting, link = setting } }, { id = "guide:" .. target.id, style = STYLES.note, wrap = true,
      onLink = function(link)
        -- OpenECS-std's Settings window, at the setting (ONLR's own part named settings is the project's settings)
        ecs.service.get("settings.show")(link)
      end })
  end
  return rows, missingText
end

function Export:view()
  local children = {}
  if project.folder() == "" then
    children[1] = ui.text("No project is open.", { style = STYLES.note })
  else
    local target, index = chosenTarget()
    local labels = {}
    for i, each in ipairs(TARGETS) do
      labels[i] = each.label
    end
    children = {
      ui.text("The folder that exports are written to", { style = STYLES.heading }),
      ui.path(tostring(project.setting("exportFolder") or ""), { id = "folder", stretch = true, dialog = "openFolder",
        tooltip = "The folder that exports go to: Return keeps a typed one, and the button chooses one in the system's dialog", onSubmit = function(text)
          project.setSetting("exportFolder", text)
        end }),
      ui.row({ gap = 6, align = "center" }, {
        ui.text("Target"),
        ui.dropdown(index, labels, { id = "target", grow = 1, tooltip = "Where the game is exported to: only its needs and settings show below",
          onChange = function(choice)
            project.setSetting("exportTarget", TARGETS[choice].id)
          end }),
      }),
    }
    local rows, missingText = needs(target)
    if #rows > 0 then
      children[#children + 1] = ui.text("Needs", { style = STYLES.heading })
      for _, row in ipairs(rows) do
        children[#children + 1] = row
      end
    end
    if target.id == "windows" then
      children[#children + 1] = ui.text("The .exe shows the game's icon, the Window icon of the project's settings, and its name and version.",
        { style = STYLES.note, wrap = true })
    end
    children[#children + 1] = ui.button("Export for " .. target.label, { id = "export",
      tooltip = missingText and (missingText .. " Download it above first.") or target.tooltip, onClick = target.export })
    children[#children + 1] = ui.text(status, { wrap = true })
  end
  return ui.column({ padding = 8, gap = 8 }, children)
end

ecs.panel.registerType(ui.panelType({
  name = "export",
  title = "Export",
  redrawOn = { "onlr.opened", "onlr.closed", "onlr.settings", "onlr.exported" },
  create = Export.create,
  view = Export.view,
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
  downloadLinuxRuntime = { sig = "void()", doc = "Download LÖVE's runtime for Linux builds", fn = function()
    downloadRuntime("linux-x86_64")
  end },
  downloadWindowsRuntime = { sig = "void()", doc = "Download LÖVE's runtime for Windows builds", fn = function()
    downloadRuntime("windows-x86_64")
  end },
}

-- The other parts call the functions themselves; init.lua registers them as the plugin's (DESIGN 13.1).
---@type table<string, any>
local part = { functions = functions }
for name, entry in pairs(functions) do
  part[name] = entry.fn
end
return part
