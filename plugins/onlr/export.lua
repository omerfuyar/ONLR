-- Export (DESIGN 14): the .love file, and the builds, which are made from it and LÖVE's runtime by copying and joining files.

local ecs = require("ecs")
local shared = require("shared")
local ui = require("ui")
local fs = require("fs")
local format = require("format")
local paths = require("paths")
local compress = require("compress")
local project = require("project")
local console = require("console")
local runtimes = require("runtimes")
local draw = require("draw")
local image = require("image")
local exe = require("exe")
local android = require("android")
local runners = require("runners")
local fields = require("fields")

local STYLES = ui.styles()

local status = "" -- what the last export did
-- the long export that runs, which the panel shows with its step and time, and whose other controls wait until it ends (DESIGN 14.4):
-- its steps, the step it is at, when it started, and the last line of its program
---@type { steps: string[], step: integer, started: number, line: string? }?
local task = nil
local ticker = nil ---@type ecs.Timer?

ecs.event.declare("exported", "The export says what it did, which the Export panel shows")

-- Says what the export did, in the panel and the console, whose entry links to a setting that it names (DESIGN 12.1).
local function say(text, isError)
  status = text
  console.add(text, isError and "error" or "info", nil, "export")
  ecs.event.emit("onlr.exported", text)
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

-- Ends the long export: it says how it ended, and the panel's controls work again.
local function ended(text, isError)
  task = nil
  if ticker then
    ticker:stop()
    ticker = nil
  end
  say(text, isError)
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

-- A folder's path made whole, ending with a slash, so two ways to write one folder give one path (DESIGN 13.1).
local function whole(path)
  local full = paths.whole(path)
  return full:sub(-1) == "/" and full or full .. "/"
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
---in the manifest names, the export's folder when it is inside the project, and the graph compiler when the project holds no
---graph (DESIGN 14.1).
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
    for _, entry in ipairs(format.list(root .. dir)) do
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
---@param build? boolean for a build, which takes the file's data and removes the file, so the build is the only file it leaves
---@return string? path the .love file, removed for a build
---@return string? data the .love file's data, for a build
local function exportLove(build)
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
  if not build then
    say("Wrote " .. path)
    return path
  end
  local data = read(path)
  fs.remove(path)
  if not data then
    say("The .love file could not be read back: " .. path, true)
    return nil
  end
  return path, data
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
    for _, entry in ipairs(format.list(folder .. dir)) do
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
  local love, loveData = exportLove(true)
  if not love or not loveData then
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
        data = data .. loveData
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

---Makes the Windows build: love.exe with the game's icon and details, and the .love file joined to its end, named after
---the game, beside LÖVE's libraries, in a zip archive (DESIGN 14.2).
local function exportWindows()
  -- the runtime first, so a build that cannot be made writes nothing
  local runtime, message, download = runtimes.find("windows-x86_64")
  if not runtime then
    return say(missing("Windows", message, download), true)
  end
  local love, loveData = exportLove(true)
  if not love or not loveData then
    return
  end
  local out = love:match("^(.*/)")
  do
    local name = fileName()
    local icons, iconError = squareIcons(ICON_SIZES)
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
        files[#files + 1] = { name = name .. "/" .. name .. ".exe", data = data .. loveData }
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
-- cannot (DESIGN 6.7, 12.5).
local function checkShaders(shaders, done)
  if #shaders == 0 then
    return done({})
  end
  if not runners.previewReady() then
    return done(nil, "The shaders cannot be checked as GLSL ES, which a phone runs, since the node preview does not run.")
  end
  for _, path in ipairs(shaders) do
    if not project.shaderInfo(path) then
      runners.askShader(path)
    end
  end
  local waited = 0
  local timer
  timer = ecs.timer.start(0.1, true, function()
    waited = waited + 0.1
    local failing, missingAnswer = {}, false
    for _, path in ipairs(shaders) do
      local info = project.shaderInfo(path)
      if not info then
        missingAnswer = true
      elseif info.error or info.warning then
        failing[#failing + 1] = path
      end
    end
    if missingAnswer and waited < 10 then
      return
    end
    timer:stop()
    if missingAnswer then
      return done(nil, "The node preview did not check every shader as GLSL ES in ten seconds.")
    end
    done(failing)
  end)
end

-- What the Android build needs, each found or not (DESIGN 14.3, 14.4).
local function androidNeeds()
  local sdk, sdkPlace = android.sdk()
  local jdk = android.jdk()
  return { source = android.source(), sdk = sdk, sdkPlace = sdkPlace, ndk = android.ndk(sdk), jdk = jdk }
end

-- The Export panel that shows now, whose Export button a popup opens below; nil when none shows.
local shownPanel = nil ---@type ecs.Panel?

-- A popup below the Export panel's element `below` that asks for a few texts, such as a key's password (DESIGN 14.3): a heading, a row
-- for each field, a secret one for a password, and Cancel and the button `confirm`. check gets the texts, and gives what is wrong, which the
-- popup shows, or nil, when the popup closes and done gets them. Nothing it asks is kept.
---@param below string
---@param heading string
---@param fields {id: string, label: string, secret: boolean?, text: string?}[]
---@param confirm string
---@param check fun(values: table<string, string>): string?
---@param done fun(values: table<string, string>)
local function ask(below, heading, fields, confirm, check, done)
  local panel = shownPanel
  local r = panel and ui.rect(panel, below)
  if not panel or not r then
    return say("The Export panel must show to ask for this.", true)
  end
  local scale = ecs.setting.get("ecs.scale") or 1
  local values, problem = {}, nil ---@type table<string, string>, string?
  local popup ---@type ecs.Popup?
  for _, field in ipairs(fields) do
    values[field.id] = field.text or ""
  end
  local function submit()
    problem = check(values)
    if problem then
      return popup and popup:redraw()
    end
    if popup then
      popup:close()
    end
    done(values)
  end
  local message
  popup, message = ui.popup(panel, {
    anchor = { x = 8 * scale, y = r.y * scale, height = r.height * scale },
    -- as wide as the panel, whose column the popup stands in for
    width = math.max(240, (ui.rect(panel, "panel") or r).width - 16),
    height = 96 + 30 * #fields,
    edit = "ask:" .. fields[1].id,
    view = function()
      local children = { ui.text(problem or heading, { style = problem and STYLES.note or STYLES.heading, wrap = true }) }
      for _, field in ipairs(fields) do
        children[#children + 1] = ui.row({ gap = 6, align = "center" }, {
          ui.text(field.label, { width = 80 }),
          ui.field(values[field.id], { id = "ask:" .. field.id, grow = 1, secret = field.secret, onChange = function(text)
            values[field.id] = text
          end, onSubmit = submit }),
        })
      end
      children[#children + 1] = ui.row({ gap = 6, align = "center" }, {
        ui.space(),
        ui.button("Cancel", { id = "ask:cancel", onClick = function()
          if popup then
            popup:close()
          end
        end }),
        ui.button(confirm, { id = "ask:confirm", onClick = submit }),
      })
      return ui.column({ padding = 8, gap = 6 }, children)
    end,
  })
  if not popup then
    say(message or "The popup cannot open.", true)
  end
end

-- The Android build that the editor keeps for the project, of android.BUILDS: Try at first (DESIGN 14.3).
local function chosenBuild()
  return android.buildOf(project.setting("androidBuild"))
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
  if android.building() then
    return say("An Android build runs already.", true)
  end
  local found = androidNeeds()
  local missingNeed = not found.source and "love-android's source, which the Export panel downloads under Needs"
    or not found.jdk and "JDK 17" or not found.sdk and "the Android SDK" or not found.ndk and ("the NDK " .. android.NDK)
  if missingNeed then
    return say("The Android build needs " .. missingNeed .. ". The Export panel says where to get it, under Needs.", true)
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
  local function make(alias)
    if not build.signed then
      step({ "Checking the shaders for phones", "Filling love-android with the game", "Building with Gradle" })
    else
      step()
    end
    checkShaders(phoneShaders(collect()), function(failing, why)
      if not failing then
        return ended(why, true)
      end
      if #failing > 0 then
        return ended("A phone runs shaders as GLSL ES, which these fail, so the Android build is not made: " .. table.concat(failing, ", ")
          .. ". The inspector and the console show why; a number such as 1 must often be 1.0.", true)
      end
      step()
      local love, loveData = exportLove(true)
      if not love or not loveData then
        return ended(status, true)
      end
      local ok, err = android.fill(found.source, {
        love = loveData, name = tostring(manifest.name or fileName()), id = id, version = tostring(manifest.gameVersion or "0.1.0"),
        code = code, orientation = manifest.orientation, icons = icons,
      })
      if not ok then
        return ended("love-android could not be filled with the game: " .. tostring(err), true)
      end
      local path = love:match("^(.*/)") .. fileName() .. build.ending
      step()
      say("Building for Android with Gradle. The first build takes many minutes, and downloads Gradle's own parts.")
      -- the variant that records the microphone only when the game does, LÖVE's t.audio.mic, as Android then asks the player (DESIGN 14.3)
      local record = type(manifest.audio) == "table" and manifest.audio.mic == true
      android.build(found.source, found.sdk, found.jdk, build, record, function(text, isError)
        console.add(text, isError and "error" or "info", nil, "export")
        if task then
          task.line = text
          ecs.event.emit("onlr.exported", status)
        end
      end, function(made, message)
        if not made then
          return ended(message or "Gradle's build failed.", true)
        end
        if not build.signed then
          if not write(path, read(made) or "") then
            return ended("The .apk could not be written to " .. path, true)
          end
          return ended("Wrote " .. path)
        end
        step()
        say("Signing with the key " .. tostring(key))
        android.sign(found.jdk, found.sdk, tostring(key), tostring(alias), tostring(password), made, path, function(signed, signError)
          ended(signed and ("Wrote " .. path) or signError, not signed)
        end)
      end)
    end)
  end
  if not build.signed then
    return make(nil)
  end
  -- the key is read before the build, which takes minutes, so a wrong password is said at once
  step({ "Reading the key", "Checking the shaders for phones", "Filling love-android with the game", "Building with Gradle", "Signing" })
  android.keyAlias(found.jdk, tostring(key), tostring(password), function(alias, message)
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
  local function made(file, author, secret)
    if not file:match("%.[%w]+$") then
      file = file .. ".jks"
    end
    android.makeKey(jdk, file, author, secret, function(ok, message)
      if not ok then
        return say(message, true)
      end
      project.setSetting("androidKey", file)
      say("Made the key " .. file .. ". Keep it, and its password, safe, and copies of both: an app on Google Play is updated only "
        .. "with the same key, and Google can reset a lost upload key, but other stores cannot.")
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
  { id = "love", label = ".love file", tooltip = "The game as one file, which LÖVE runs anywhere", export = function() exportLove() end },
  { id = "linux", label = "Linux", platform = "linux-x86_64",
    tooltip = "The game with LÖVE's files, in a .tar.gz with a launcher named after the game", export = exportLinux },
  { id = "windows", label = "Windows", platform = "windows-x86_64",
    tooltip = "The game with LÖVE, its .exe showing the game's icon and details, in a .zip", export = exportWindows },
  { id = "android", label = "Android", tooltip = "An .apk or an .aab, as Build chooses, built by love-android's Gradle", export = function()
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
      missingText = label .. " is missing."
    end
    return ok
  end
  row(found.source, "love-android " .. android.VERSION, found.source,
    ui.button(android.downloading() and "Downloading…" or ("Download " .. megabytes(android.downloadSize())), {
      id = "download:android", tooltip = "Download love-android, LÖVE's Android project, and LÖVE's source from GitHub, once for every "
        .. "project and version of ONLR", onClick = downloadAndroid }))
  if not row(found.jdk, "JDK 17", found.jdk) then
    rows[#rows + 1] = guideText("guide:jdk", { "Install JDK 17, such as Eclipse Temurin 17: not a later one, which love-android's "
      .. "Gradle does not run on. Name its folder in the setting ", setting("onlr.jdk"), ", or in JAVA_HOME." })
  end
  if not row(found.sdk, "Android SDK", found.sdk) then
    rows[#rows + 1] = guideText("guide:sdk", { "Install Android Studio, and open it once, which installs the SDK in "
      .. tostring(found.sdkPlace) .. ". Or name the SDK's folder in the setting ", setting("onlr.androidSdk"), ". The SDK's folder "
      .. "must be one you can write to: a system package's SDK, such as one in /opt, makes the SDK Manager call it missing or out of "
      .. "date." })
  end
  -- the package id, which nothing downloads: the manifest's id when Android takes it, else one typed under Settings (DESIGN 14.3)
  local manifest = project.manifest() or {}
  local packageId = type(manifest.android) == "table" and manifest.android.packageId or android.suggestId(manifest.id)
  if not row(packageId ~= nil, "Package id", packageId) then
    rows[#rows + 1] = guideText("guide:packageId", { "The game's id, " .. tostring(manifest.id or "none") .. ", is not one that Android takes, "
      .. "which needs two parts or more between dots: type one under Settings, such as com.yourname." .. tostring(manifest.id or "game") .. "." })
  end
  if not row(found.ndk, "NDK " .. android.NDK, found.ndk) then
    rows[#rows + 1] = guideText("guide:ndk", { "In Android Studio's SDK Manager, under SDK Platforms, tick Android API "
      .. android.PLATFORM .. ", which love-android builds against. Under SDK Tools, tick Show Package Details, then NDK (Side by side) "
      .. android.NDK .. ", Android SDK Build-Tools " .. android.PLATFORM .. " and Android SDK Command-line Tools (latest), and Apply." })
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
      { id = "download:" .. target.id, tooltip = "Download LÖVE's runtime for " .. target.label .. " from " .. download.url
        .. ", once for every project and version of ONLR",
        onClick = function()
          downloadRuntime(target.platform)
        end }) or nil)
  if not folder then
    missingText = name .. " is missing."
    local settingName = "onlr." .. target.id .. "Runtime"
    -- the setting's own message names it already; the guide gives it as a link
    local guide = download and "Or name a folder that holds it, such as a LÖVE you built, in the setting "
      or message and message:find(settingName, 1, true) and "ONLR cannot download it here. Name a folder that holds it in the setting "
      or (message or "") .. " "
    rows[#rows + 1] = guideText("guide:" .. target.id, { guide, setting(settingName) })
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
      tooltip = "The app's identity on a phone and on Google Play, such as com.mystudio.coinrun; it never changes once the game is on Play" }, {
      ui.field(id or "", { id = "packageId", valid = id == nil or android.validId(id), placeholder = suggested or "com.yourname.game",
        onSubmit = function(text)
          project.setManifest("android.packageId", text ~= "" and text or nil)
        end }),
    })
    if tostring(id or suggested or ""):match("^com%.example%.") then
      rows[#rows + 1] = ui.notice("warning", "com.example is for trying only: give your own, such as com.yourname.game, before Google Play.")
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
      rows[#rows + 1] = ui.property("Key", { tooltip = "The key file that signs the build: the same for every update of the game on a store" }, {
        ui.path(key or "", { id = "androidKey", dialog = "openFile", pattern = "jks;keystore;p12", valid = key == nil or fs.info(key) ~= nil,
          placeholder = "Your key file, such as upload.jks", onSubmit = function(text)
            project.setSetting("androidKey", text ~= "" and text or nil)
          end }),
        ui.button("Make a key…", { id = "makeKey", slot = "end", tooltip = "Make a new key with the JDK's keytool, once for all your games",
          onClick = function()
            makeAndroidKey()
          end }),
      })
      rows[#rows + 1] = ui.notice("info", "The export asks for the key's password each time, and keeps it nowhere. Keep the key file "
        .. "outside the project, and a copy of it and its password: every update must be signed with the same key.")
    end
    rows[#rows + 1] = ui.notice("info", "Which side the phone faces is the project's setting Phone faces, and whether the game records the "
      .. "microphone, its setting Microphone.")
  elseif target.id == "windows" then
    rows[#rows + 1] = ui.notice("info", "The .exe shows the game's icon, the Window icon of the project's settings, and its name and version.")
  end
  return rows
end

function Export:view()
  shownPanel = self.panel
  if project.folder() == "" then
    return ui.scroll({ id = "panel", padding = 8, gap = 8 }, { fields.empty("No project is open: open one to export it.") })
  end
  local target, index = chosenTarget()
  local labels = {}
  for i, each in ipairs(TARGETS) do
    labels[i] = each.label
  end
  local children = {
    ui.property("Folder", { tooltip = "The folder that exports go to: Return keeps a typed one, and the button chooses one in the system's dialog" }, {
      ui.path(tostring(project.setting("exportFolder") or ""), { id = "folder", dialog = "openFolder", onSubmit = function(text)
        project.setSetting("exportFolder", text)
      end }),
    }),
    ui.property("Target", { tooltip = "Where the game is exported to: only its needs and settings show below" }, {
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
  children[#children + 1] = ui.button("Export for " .. target.label, { id = "export", stretch = true, disabled = missingText ~= nil,
    tooltip = missingText and (missingText .. " Download it above first.") or target.tooltip, onClick = target.export })
  -- while a long export or a download runs, the panel's controls wait, so another export cannot change its settings or start beside
  -- it, and its steps show under them (DESIGN 14.4)
  local busy = task ~= nil or android.building() or android.downloading() or runtimes.downloading("linux-x86_64")
    or runtimes.downloading("windows-x86_64")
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
    if android.building() and task.steps[task.step] == "Building with Gradle" then
      lines[#lines + 1] = ui.button("Cancel", { id = "cancel", tooltip = "Stop Gradle's build", onClick = android.cancel })
    end
    out[#out + 1] = ui.section("Exporting", { id = "progress", fold = false }, lines)
  elseif busy then
    out[#out + 1] = ui.notice("info", "Downloading: the panel waits until it ends.")
  end
  if status ~= "" then
    out[#out + 1] = ui.text(status, { wrap = true })
  end
  return ui.scroll({ id = "panel", padding = 8, gap = 8 }, out)
end

function Export:saveState()
  -- not read back; a test finds the folder's field here
  return { folder = ui.rect(self.panel, "folder") }
end

ecs.panel.registerType(ui.panelType({
  name = "export",
  title = "Export",
  category = "Project",
  open = "onlr.showExport",
  redrawOn = { "onlr.opened", "onlr.closed", "onlr.settings", "onlr.exported" },
  create = Export.create,
  view = Export.view,
  saveState = Export.saveState,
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
  exportAndroid = { sig = "void()", doc = "Export an Android build, as the Export panel's Build chooses", fn = function()
    exportAndroid()
  end },
  exportAndroidSigned = { sig = "void(string password)", doc = "Export an Android build for a store, signed with the key and this password",
    fn = exportAndroid },
  makeAndroidKey = { sig = "void(string path, string name, string password)", doc = "Make a key that signs Android builds", fn = makeAndroidKey },
  downloadAndroid = { sig = "void()", doc = "Download love-android, for Android builds", fn = downloadAndroid },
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
