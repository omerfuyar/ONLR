-- LÖVE's runtimes (DESIGN 15.2): LÖVE for one version and one platform, as files in a folder.
-- A runtime is downloaded from its button, never by itself: the Export panel's for a build (DESIGN 14.4), the Game bar's for the
-- editor's own LÖVE. It is checked against the SHA-256 hash that ONLR ships, and kept in the user's data folder, by version and
-- platform.

local ecs = require("ecs")
local fs = require("fs")
local web = require("web")
local hash = require("hash")
local compress = require("compress")
local process = require("process")

local runtimes = {}

---The version of LÖVE that this version of ONLR serves (DESIGN 15.1).
runtimes.VERSION = "11.5"

---What ONLR knows of each platform's runtime: where it is downloaded from, the SHA-256 hash of that file, taken from
---LÖVE's release, its size in bytes, which the Export panel shows, and the folder inside it that holds LÖVE's files.
---@type table<string, {url: string?, file: string, sha256: string?, size: integer?, inside: string?}>
runtimes.KNOWN = {
  ["windows-x86_64"] = {
    url = "https://github.com/omerfuyar/ONLR/releases/download/runtimes-11.5/love-11.5-win64.zip",
    file = "love-11.5-win64.zip",
    sha256 = "ba6e56be2685e53c817749c4a5007f51137136fe5a3ab64920508babc2e74369",
    size = 4512260,
    inside = "love-11.5-win64/",
  },
  -- LÖVE's AppImage, unpacked into a .tar.gz, so any system unpacks it, and its contents run without the system's AppImage
  -- support (DESIGN 15.2)
  ["linux-x86_64"] = {
    url = "https://github.com/omerfuyar/ONLR/releases/download/runtimes-11.5/love-11.5-linux-x86_64.tar.gz",
    file = "love-11.5-linux-x86_64.tar.gz",
    sha256 = "c31a3cd3cc35d02be754c5ee505008ce04cfb3248bc623bf0424b254744dbabf",
    size = 4909597,
    inside = "love-11.5-linux-x86_64/",
  },
  -- AppImage/type2-runtime 20251108 static ELF stub, mirrored on runtimes-11.5 (DESIGN 14.2, 15.2)
  ["appimage-x86_64"] = {
    url = "https://github.com/omerfuyar/ONLR/releases/download/runtimes-11.5/appimage-runtime-20251108-x86_64",
    file = "appimage-runtime-20251108-x86_64",
    sha256 = "2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d",
    size = 944632,
  },
}

---What is known of the runtimes: runtimes.KNOWN, or the table that the Lua file which the variable ONLR_RUNTIMES names
---returns, in its place, read at each export, so a test downloads from a server of its own (DESIGN 15.2, 16).
---@return table<string, {url: string?, file: string, sha256: string?, size: integer?, inside: string?}>? known
---@return string? message why the file named cannot be used
local function known()
  local path = os.getenv("ONLR_RUNTIMES")
  if not path or path == "" then
    return runtimes.KNOWN
  end
  local text = fs.read(path)
  if not text then
    return nil, "The variable ONLR_RUNTIMES names " .. path .. ", which cannot be read."
  end
  local chunk, err = load(text, "@" .. path, "t", {})
  local ok, result = false, err
  if chunk then
    ok, result = pcall(chunk)
  end
  if not ok or type(result) ~= "table" then
    return nil, ("The variable ONLR_RUNTIMES names %s, which returns no table: %s"):format(path, tostring(result))
  end
  return result
end

local isWindows = package.config:sub(1, 1) == "\\"

-- The folder where the runtimes are kept: runtimes/ in the tool's data folder, which every version of the editor shares, so a new version does
-- not download them again (OpenECS DESIGN 16); or one in the program's folder when there is no data folder.
local function dataFolder()
  return (ecs.path.data() or "./") .. "runtimes/" .. runtimes.VERSION .. "/"
end

local function defaultRuntimeFolder(platform)
  return dataFolder() .. platform .. "/love/"
end

local function appimageFolder()
  return (ecs.path.data() or "./") .. "runtimes/appimage/"
end

local function defaultAppImageRuntime()
  return appimageFolder() .. "runtime-x86_64"
end

---The platform of the editor's own system, whose runtime the runners run.
runtimes.OWN = isWindows and "windows-x86_64" or "linux-x86_64"

---The default executable path for `onlr.love`: the `LOVE` environment variable when set, else ONLR's downloaded runtime executable.
---@return string
function runtimes.defaultLove()
  local env = os.getenv("LOVE")
  if env and env ~= "" then
    return env
  end
  return defaultRuntimeFolder(runtimes.OWN) .. (isWindows and "love.exe" or "AppRun")
end

for _, platform in ipairs({ "linux", "windows" }) do
  ecs.setting.declare({
    name = platform .. "Runtime",
    type = "folder",
    description = ("Folder containing the LÖVE runtime for %s exports"):format(
      platform == "linux" and "Linux" or "Windows"),
    default = defaultRuntimeFolder(platform == "linux" and "linux-x86_64" or "windows-x86_64"),
  })
end
ecs.setting.declare({
  name = "appimageRuntime",
  type = "path",
  description = "AppImage Type-2 runtime file used for Linux AppImage exports",
  default = defaultAppImageRuntime(),
})

---A path that a setting names, without the spaces around it and one pair of double quotes around it, as Windows' Copy as path
---gives it, such as "C:\Program Files\LOVE\love.exe" with its quotes; nil when it names none (DESIGN 15.2).
---@param name string the setting, such as "onlr.love"
---@return string?
function runtimes.settingPath(name)
  local path = ecs.setting.get(name)
  if type(path) ~= "string" then
    return nil
  end
  path = path:match("^%s*(.-)%s*$")
  path = path:match('^"(.*)"$') or path
  return path ~= "" and path or nil
end

local isRuntime -- below

---The LÖVE that runs the preview and the game (DESIGN 15.2): the executable that the setting `onlr.love` names, whose default is `LOVE`
---or the runtime downloaded by ONLR.
---@return string? love its executable; nil when cleared or not downloaded yet
function runtimes.love()
  local path = runtimes.settingPath("onlr.love")
  if not path then
    return nil
  end
  local kept = defaultRuntimeFolder(runtimes.OWN)
  local defaultExe = kept .. (isWindows and "love.exe" or "AppRun")
  if path:gsub("\\", "/") == defaultExe:gsub("\\", "/") then
    -- on Linux, the unpacked AppImage's AppRun, which tells LÖVE where its libraries are
    return isRuntime(kept, runtimes.OWN) and path or nil
  end
  return path
end

-- Removes a folder and everything in it, as fs does.
local function removeAll(path)
  fs.remove(path)
end

---Whether the name of an entry of an archive stays inside the folder that it is unpacked into: no / or \ at its start, no drive's letter,
---and no .. among its folders, so an archive that a download gave never writes elsewhere (DESIGN 15.2).
---@param name string
---@return boolean
function runtimes.insideName(name)
  local path = name:gsub("\\", "/")
  return path ~= "" and not path:find("^/") and not path:find("^%a:") and not ("/" .. path .. "/"):find("/%.%./")
end

---Writes the files of a .tar.gz's body into a folder: those under its inside folder, which it takes off their names, or all of
---them; fs makes the folders above each file, and gives an executable one its mark that lets it run, as LÖVE's AppRun.
---@param body string
---@param folder string
---@param inside string? such as "love-11.5-linux-x86_64/"
---@return boolean ok
---@return string? message
function runtimes.unpackTar(body, folder, inside)
  inside = inside or ""
  local tar, err = compress.gzip.unpack(body)
  local files = tar and compress.tar.unpack(tar)
  if not files then
    return false, err or "it is no tar archive"
  end
  for _, entry in ipairs(files) do
    local name = entry.name
    if not runtimes.insideName(name) then
      return false, "it names a file outside its folder: " .. name
    end
    if name:sub(1, #inside) == inside then
      name = name:sub(#inside + 1)
      if name ~= "" then
        if name:sub(-1) == "/" then
          fs.makeFolder(folder .. name)
        elseif not fs.write(folder .. name, entry.data or "") then
          return false, "it could not write " .. name
        elseif entry.executable and not fs.setExecutable(folder .. name, true) then
          return false, "it could not mark " .. name .. " as a program"
        end
      end
    end
  end
  return true
end

-- Unpacks an archive into a folder, by its format: a .zip, or a .tar.gz.
---@return boolean ok
---@return string? message
local function unpack(archive, body, folder)
  if archive:match("%.zip$") then
    return compress.zip.extract(archive, folder)
  end
  if not archive:match("%.tar%.gz$") then
    return false, "ONLR unpacks a .zip or a .tar.gz, not " .. archive
  end
  return runtimes.unpackTar(body, folder)
end

-- The downloads under way, by platform, with the functions that wait for each.
---@type table<string, fun(folder: string?, message: string?, setting: string?)[]>
local waiting = {}

isRuntime = function(folder, platform)
  local program = platform == "windows-x86_64" and "love.exe" or "bin/love"
  return fs.info(folder .. program) ~= nil
end

-- The LÖVE that runs the preview and the game is the runtime of the editor's own platform when its folder holds one, as the
-- downloaded one does, or a LOVE that names an unpacked AppImage's contents on Linux, or LÖVE's own folder on Windows.
-- It is found again only when the runners' LÖVE changes, since the Export panel asks at each draw.
local runners = { love = nil, folder = nil }
local function runnersRuntime()
  local love = runtimes.love()
  if not love then
    return nil
  end
  if runners.love == love then
    return runners.folder
  end
  runners.love, runners.folder = love, nil
  if isWindows then
    local folder = love:gsub("\\", "/"):match("^(.*/)[^/]*$")
    runners.folder = folder and isRuntime(folder, "windows-x86_64") and folder or nil
    return runners.folder
  end
  local out = process.run({ "sh", "-c", 'readlink -f "$(command -v "$0")"', love }, "", {}, "")
  local folder = out and out:match("^(.*/)[^/\n]*\n?$")
  if folder and isRuntime(folder, "linux-x86_64") then
    runners.folder = folder
  end
  return runners.folder
end

---Finds a platform's runtime, and downloads nothing (DESIGN 15.2): the folder that its setting names, the one kept in the
---data folder, or the runners' LÖVE when it is a runtime of the editor's own platform.
---@param platform "linux-x86_64"|"windows-x86_64"
---@return string? folder the runtime's folder, ending with a slash; nil when there is none
---@return string? message why there is none, which names the setting that chooses the folder when it can help, so the console
---links to it (DESIGN 12.1)
---@return {url: string, size: integer?}? download where ONLR downloads it from, when it knows
function runtimes.find(platform)
  local setting = "onlr." .. platform:match("^%a+") .. "Runtime"
  local set = runtimes.settingPath(setting)
  if not set then
    return nil, ("The setting %s is empty."):format(setting)
  end
  set = set:gsub("\\", "/"):gsub("/+$", "") .. "/"
  if isRuntime(set, platform) then
    return set
  end
  if set ~= defaultRuntimeFolder(platform):gsub("\\", "/") then
    return nil, ("The setting %s names %s, which holds no LÖVE."):format(setting, set)
  end
  if platform == (isWindows and "windows-x86_64" or "linux-x86_64") then
    local own = runnersRuntime()
    if own then
      return own
    end
  end
  local all, message = known()
  if not all then
    return nil, message
  end
  local entry = all[platform] or {}
  if not entry.url or not entry.file then
    return nil, ("ONLR has no address to download LÖVE's runtime for %s from yet. The setting %s names a folder to use."):format(
      platform, setting)
  end
  return nil, ("LÖVE's runtime for %s is not downloaded yet."):format(platform), { url = entry.url, size = entry.size }
end

local function isAppImageFile(path)
  local info = fs.info(path)
  return info ~= nil and info.type == "file" and (info.size or 0) > 0
end

---Finds the AppImage Type-2 ELF runtime stub for Linux AppImage exports, downloading nothing (DESIGN 14.2, 15.2).
---@return string? file path to the runtime binary; nil when missing
---@return string? message why it is missing
---@return {url: string, size: integer?}? download where ONLR downloads it from, when known
function runtimes.findAppImage()
  local setting = "onlr.appimageRuntime"
  local set = runtimes.settingPath(setting)
  if not set then
    return nil, ("The setting %s is empty."):format(setting)
  end
  local clean = set:gsub("\\", "/")
  if isAppImageFile(clean) then
    return clean
  end
  if clean ~= defaultAppImageRuntime():gsub("\\", "/") then
    return nil, ("The setting %s names %s, which holds no AppImage runtime."):format(setting, clean)
  end
  local all, message = known()
  if not all then
    return nil, message
  end
  local entry = all["appimage-x86_64"] or {}
  if not entry.url or not entry.file then
    return nil, ("ONLR has no address to download the AppImage runtime from. The setting %s names a file to use."):format(setting)
  end
  return nil, "The AppImage runtime is not downloaded yet.", { url = entry.url, size = entry.size }
end

---Downloads the AppImage Type-2 runtime stub, verified against its pinned SHA-256 hash (DESIGN 14.2, 15.2).
---@param done fun(file: string?, message: string?)
function runtimes.downloadAppImage(done)
  local found, message, download = runtimes.findAppImage()
  if found or not download then
    return done(found, message)
  end
  local key = "appimage-x86_64"
  local entry = (known() or {})[key]
  if waiting[key] then
    table.insert(waiting[key], done)
    return
  end
  waiting[key] = { done }
  local function finish(path, why)
    local callbacks = waiting[key]
    waiting[key] = nil
    for _, each in ipairs(callbacks) do
      each(path, why)
    end
  end
  local request, err = web.get(entry.url, function(request)
    if request:status() ~= 200 then
      return finish(nil, ("The AppImage runtime was not downloaded from %s: %s"):format(entry.url,
        request:status() == -1 and request:error() or ("status " .. request:status())))
    end
    local body = request:body()
    local sum = hash.of("sha256", body)
    if sum ~= entry.sha256 then
      return finish(nil, ("The AppImage runtime from %s is not the file that ONLR knows: its SHA-256 hash is %s, not %s. It is not used."):format(
        entry.url, sum, tostring(entry.sha256)))
    end
    local folder = appimageFolder()
    local target = defaultAppImageRuntime()
    local part = target .. ".part"
    fs.makeFolder(folder)
    fs.remove(part)
    fs.remove(target)
    if not fs.write(part, body) then
      return finish(nil, "The AppImage runtime could not be written to " .. target)
    end
    local moved, moveErr = fs.move(part, target)
    if moved ~= true then
      fs.remove(part)
      return finish(nil, "The AppImage runtime could not be moved into place: " .. tostring(moveErr))
    end
    finish(target)
  end)
  if not request then
    finish(nil, "The download could not start: " .. tostring(err))
  end
end

---Whether a platform's runtime is being downloaded.
---@param platform string
---@return boolean
function runtimes.downloading(platform)
  return waiting[platform] ~= nil
end

---Downloads a platform's runtime, which only the Export panel's button asks for (DESIGN 14.4), and checks it against the hash
---that ONLR ships. A second ask while it downloads waits for the same download.
---@param platform "linux-x86_64"|"windows-x86_64"
---@param done fun(folder: string?, message: string?) gets the runtime's folder, ending with a slash, or nil and why there is none
function runtimes.download(platform, done)
  local found, message, download = runtimes.find(platform)
  if found or not download then
    return done(found, message)
  end
  local entry = (known() or {})[platform]
  local folder = dataFolder() .. platform .. "/"
  local kept = folder .. "love/"
  -- A second ask while the runtime downloads waits for the same download.
  if waiting[platform] then
    table.insert(waiting[platform], done)
    return
  end
  waiting[platform] = { done }
  local function finish(path, why)
    local callbacks = waiting[platform]
    waiting[platform] = nil
    for _, each in ipairs(callbacks) do
      each(path, why)
    end
  end
  local request, err = web.get(entry.url, function(request)
    if request:status() ~= 200 then
      return finish(nil, ("LÖVE's runtime was not downloaded from %s: %s"):format(entry.url,
        request:status() == -1 and request:error() or ("status " .. request:status())))
    end
    local body = request:body()
    -- The download is checked against the hash that ONLR ships, before anything of it is used.
    local sum = hash.of("sha256", body)
    if sum ~= entry.sha256 then
      return finish(nil, ("LÖVE's runtime from %s is not the file that ONLR knows: its SHA-256 hash is %s, not %s. It is not used."):format(
        entry.url, sum, tostring(entry.sha256)))
    end
    -- What an unpack that was cut short left is taken away first.
    local unpacking = folder .. "unpacking/"
    removeAll(unpacking)
    removeAll(kept)
    fs.makeFolder(unpacking)
    local archive = folder .. entry.file
    if not fs.write(archive, body) then
      return finish(nil, "The runtime could not be written to " .. archive)
    end
    local ok, why = unpack(archive, body, unpacking)
    fs.remove(archive)
    local inside = unpacking .. (entry.inside or "")
    if ok and not isRuntime(inside, platform) then
      ok, why = false, "it holds no LÖVE"
    end
    if ok then
      local moved, err = fs.move(inside, kept)
      ok, why = moved == true, err
    end
    removeAll(unpacking)
    if not ok then
      removeAll(kept)
      return finish(nil, "The runtime could not be unpacked: " .. tostring(why))
    end
    finish(kept)
  end)
  if not request then
    finish(nil, "The download could not start: " .. tostring(err))
  end
end

return runtimes
