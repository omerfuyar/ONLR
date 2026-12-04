-- The Android build (DESIGN 14.3): LÖVE's own Android project, love-android, filled with the game and built by its own Gradle,
-- which the editor runs. The author installs Android's tools once; ONLR downloads love-android's source from its button in the
-- Export panel, never by itself (DESIGN 14.4).

local ecs = require("ecs")
local fs = require("fs")
local web = require("web")
local hash = require("hash")
local compress = require("compress")
local process = require("process")
local draw = require("draw")
local image = require("image")

local android = {}

local isWindows = package.config:sub(1, 1) == "\\"

---The version of love-android that ONLR builds with: LÖVE 11.5's Android hotfix (DESIGN 14.3).
android.VERSION = "11.5a"

---What ONLR downloads: love-android at the commit of its tag 11.5a, and LÖVE at the commit that it names as its submodule, in
---love/src/jni/love, each an archive of GitHub's at that commit, with its SHA-256 hash, its size and the folder inside it.
---@type {name: string, url: string, file: string, sha256: string, size: integer, inside: string, into: string}[]
android.SOURCES = {
  {
    name = "love-android",
    url = "https://codeload.github.com/love2d/love-android/tar.gz/55feb38fa144f4734c26742389f279fb07d955c0",
    file = "love-android.tar.gz",
    sha256 = "748dbb5b2bde9b65642daaf16b1ba6f1917875d6eea298dce6564929c3a0ef0f",
    size = 24990307,
    inside = "love-android-55feb38fa144f4734c26742389f279fb07d955c0/",
    into = "",
  },
  {
    name = "LÖVE",
    url = "https://codeload.github.com/love2d/love/tar.gz/6eb8d546736d5915a8b5af30b2cf33456dfdcb1a",
    file = "love.tar.gz",
    sha256 = "508334a4b118199415bd34f64709d04797e1a4f86caa9be5dba07f90cfa37abb",
    size = 3642871,
    inside = "love-6eb8d546736d5915a8b5af30b2cf33456dfdcb1a/",
    into = "love/src/jni/love/",
  },
}

---The NDK that love-android 11.5a names in its app/build.gradle.
android.NDK = "25.2.9519653"

-- The sizes of love-android's icons, by their folders (DESIGN 14.3).
local ICONS = { mdpi = 48, hdpi = 72, xhdpi = 96, xxhdpi = 144, xxxhdpi = 192 }

-- The files that an export changes, which are kept as love-android has them, so each export starts from them.
local CHANGED = { "gradle.properties" }
for density in pairs(ICONS) do
  CHANGED[#CHANGED + 1] = "app/src/main/res/drawable-" .. density .. "/love.png"
end

ecs.setting.declare({
  name = "androidSdk",
  type = "string",
  description = "The Android SDK's folder, for Android builds; when empty, ANDROID_SDK_ROOT or ANDROID_HOME names it, or else Android Studio's own",
  default = "",
})
ecs.setting.declare({
  name = "jdk",
  type = "string",
  description = "JDK 17's folder, which builds for Android; when empty, JAVA_HOME names it, or else the system's usual places",
  default = "",
})

---What ONLR knows of love-android's sources: android.SOURCES, or the field android of the table that the Lua file which the
---variable ONLR_RUNTIMES names returns, so a test downloads from a server of its own (DESIGN 15.2, 16).
local function sources()
  local path = os.getenv("ONLR_RUNTIMES")
  if path and path ~= "" then
    local text = fs.read(path)
    local chunk = text and load(text, "@" .. path, "t", {})
    local ok, result = false, nil
    if chunk then
      ok, result = pcall(chunk)
    end
    if ok and type(result) == "table" and type(result.android) == "table" then
      return result.android
    end
  end
  return android.SOURCES
end

-- A folder's path with forward slashes, ending with one.
local function folderPath(path)
  path = path:gsub("\\", "/")
  return path:sub(-1) == "/" and path or path .. "/"
end

-- A setting's path, without spaces and one pair of double quotes around it, as runtimes.settingPath reads it.
local function settingPath(name)
  local path = ecs.setting.get(name)
  if type(path) ~= "string" then
    return nil
  end
  path = path:match("^%s*(.-)%s*$")
  path = path:match('^"(.*)"$') or path
  return path ~= "" and path or nil
end

local function home()
  return os.getenv(isWindows and "USERPROFILE" or "HOME") or ""
end

-- The folder where love-android is kept, in the tool's data folder, which every version of the editor shares.
local function dataFolder()
  return (ecs.path.data() or "./") .. "android/" .. android.VERSION .. "/"
end

---love-android's folder, once it is downloaded whole.
---@return string? folder
function android.source()
  local folder = dataFolder() .. "love-android/"
  if fs.info(folder .. "app/build.gradle") and fs.info(folder .. "love/src/jni/love/src") then
    return folder
  end
end

---The Android SDK: the setting's folder, the variables', or Android Studio's own place.
---@return string? folder
---@return string? where the folder that was looked at, when none is found
function android.sdk()
  local candidates = {}
  local set = settingPath("onlr.androidSdk")
  if set then
    candidates[1] = set
  else
    for _, name in ipairs({ "ANDROID_SDK_ROOT", "ANDROID_HOME" }) do
      local value = os.getenv(name)
      if value and value ~= "" then
        candidates[#candidates + 1] = value
      end
    end
    candidates[#candidates + 1] = isWindows and ((os.getenv("LOCALAPPDATA") or "") .. "/Android/Sdk") or (home() .. "/Android/Sdk")
  end
  for _, candidate in ipairs(candidates) do
    local folder = folderPath(candidate)
    if fs.info(folder .. "platform-tools") or fs.info(folder .. "platforms") or fs.info(folder .. "ndk") then
      return folder
    end
  end
  return nil, folderPath(candidates[1])
end

---The NDK that love-android names, in the SDK's ndk/ folder.
---@param sdk string?
---@return string? folder
function android.ndk(sdk)
  local folder = sdk and (sdk .. "ndk/" .. android.NDK .. "/")
  if folder and fs.info(folder .. "source.properties") then
    return folder
  end
end

-- Whether a folder is a JDK of version 17, by its release file.
local function isJdk17(folder)
  local release = fs.info(folder .. "release") and fs.read(folder .. "release")
  local java = folder .. "bin/" .. (isWindows and "java.exe" or "java")
  return release and release:find('JAVA_VERSION="17', 1, true) ~= nil and fs.info(java) ~= nil
end

---JDK 17: the setting's folder, JAVA_HOME's, or one in the system's usual places, as love-android needs it, not later and not
---earlier.
---@return string? folder
---@return string? found a JDK of another version that was found, which the guide names
function android.jdk()
  local set = settingPath("onlr.jdk")
  local candidates = {}
  if set then
    candidates[1] = folderPath(set)
  else
    local javaHome = os.getenv("JAVA_HOME")
    if javaHome and javaHome ~= "" then
      candidates[#candidates + 1] = folderPath(javaHome)
    end
    local places = isWindows and {
      "C:/Program Files/Eclipse Adoptium/", "C:/Program Files/Java/", "C:/Program Files/Microsoft/", "C:/Program Files/Zulu/",
      "C:/Program Files/Android/Android Studio/",
    } or { "/usr/lib/jvm/", "/usr/lib64/jvm/", "/opt/", home() .. "/.jdks/", "/opt/android-studio/", home() .. "/android-studio/" }
    for _, place in ipairs(places) do
      for _, entry in ipairs(fs.list(place, "") or {}) do
        if entry.type == "folder" and (entry.name:find("17", 1, true) or entry.name == "jbr") then
          candidates[#candidates + 1] = place .. entry.name .. "/"
        end
      end
    end
  end
  for _, candidate in ipairs(candidates) do
    if isJdk17(candidate) then
      return candidate
    end
  end
  return nil, candidates[1]
end

-- The downloads under way, with the functions that wait for them.
local waiting = nil ---@type fun(folder: string?, message: string?)[]?

---Whether love-android is being downloaded.
function android.downloading()
  return waiting ~= nil
end

---The size of what android.download downloads, in bytes.
function android.downloadSize()
  local size = 0
  for _, source in ipairs(sources()) do
    size = size + (source.size or 0)
  end
  return size
end

-- Writes the files of a .tar.gz's body into a folder, those under its inside folder, which it takes off their names.
local function unpackInto(body, inside, folder)
  local tar, err = compress.gzip.unpack(body)
  local files = tar and compress.tar.unpack(tar)
  if not files then
    return false, err or "it is no tar archive"
  end
  for _, entry in ipairs(files) do
    local name = entry.name
    if name:find("%.%.") then
      return false, "it names a file outside its folder: " .. name
    end
    if name:sub(1, #inside) == inside then
      name = name:sub(#inside + 1)
      if name ~= "" then
        if name:sub(-1) == "/" then
          fs.makeFolder(folder .. name)
        elseif not fs.write(folder .. name, entry.data or "") then
          return false, "it could not write " .. name
        end
      end
    end
  end
  return true
end

---Downloads love-android and LÖVE's source, which only the Export panel's button asks for (DESIGN 14.4), each checked against
---the hash that ONLR ships, and unpacks them into one folder, renamed into place whole, as a runtime is (DESIGN 15.2).
---@param done fun(folder: string?, message: string?)
function android.download(done)
  local found = android.source()
  if found then
    return done(found)
  end
  if waiting then
    waiting[#waiting + 1] = done
    return
  end
  waiting = { done }
  local function finish(folder, message)
    local callbacks = waiting or {}
    waiting = nil
    for _, each in ipairs(callbacks) do
      each(folder, message)
    end
  end
  local list = sources()
  local bodies = {}
  local function unpackAll()
    local folder = dataFolder()
    local unpacking = folder .. "unpacking/"
    fs.remove(unpacking)
    fs.remove(folder .. "love-android/")
    fs.makeFolder(unpacking)
    for i, source in ipairs(list) do
      local ok, why = unpackInto(bodies[i], source.inside or "", unpacking .. (source.into or ""))
      if not ok then
        fs.remove(unpacking)
        return finish(nil, ("%s's source could not be unpacked: %s"):format(source.name, tostring(why)))
      end
    end
    -- the files that each export changes, as love-android has them
    for _, path in ipairs(CHANGED) do
      local data = fs.read(unpacking .. path)
      if data then
        fs.write(folder .. "original/" .. path, data)
      end
    end
    local moved, err = fs.move(unpacking, folder .. "love-android/")
    if moved ~= true then
      fs.remove(unpacking)
      return finish(nil, "love-android could not be put in place: " .. tostring(err))
    end
    finish(android.source(), android.source() == nil and "love-android's source holds no project." or nil)
  end
  local function get(i)
    local source = list[i]
    if not source then
      return unpackAll()
    end
    local request, err = web.get(source.url, function(request)
      if request:status() ~= 200 then
        return finish(nil, ("%s's source was not downloaded from %s: %s"):format(source.name, source.url,
          request:status() == -1 and request:error() or ("status " .. request:status())))
      end
      local body = request:body()
      local sum = hash.of("sha256", body)
      if sum ~= source.sha256 then
        return finish(nil, ("%s's source from %s is not the file that ONLR knows: its SHA-256 hash is %s, not %s. It is not used."):format(
          source.name, source.url, sum, tostring(source.sha256)))
      end
      bodies[i] = body
      get(i + 1)
    end)
    if not request then
      finish(nil, "The download could not start: " .. tostring(err))
    end
  end
  get(1)
end

---The package id that the first Android export gives a game, from its name: com.example.coinrun (DESIGN 14.3).
---@param name string
---@return string
function android.suggestId(name)
  local word = tostring(name):lower():gsub("[^%w]", "")
  if word == "" then
    word = "game"
  elseif word:match("^%d") then
    word = "game" .. word
  end
  return "com.example." .. word
end

---Whether a package id is one that Android takes: two parts or more, between dots, each a letter and then letters, digits or _.
---@param id string
---@return boolean
function android.validId(id)
  if type(id) ~= "string" or not id:find(".", 1, true) then
    return false
  end
  for part in (id .. "."):gmatch("(.-)%.") do
    if not part:match("^[%a][%w_]*$") then
      return false
    end
  end
  return true
end

---The version code that gameVersion gives: its first three numbers as major × 10000 + minor × 100 + patch, at least 1 (DESIGN 14.3).
---@param version string
---@return integer? code nil when minor or patch is 100 or more
function android.versionCode(version)
  local numbers = {}
  for digits in tostring(version or ""):gmatch("%d+") do
    numbers[#numbers + 1] = tonumber(digits)
    if #numbers == 3 then
      break
    end
  end
  local major, minor, patch = numbers[1] or 0, numbers[2] or 0, numbers[3] or 0
  if minor >= 100 or patch >= 100 then
    return nil
  end
  return math.max(1, major * 10000 + minor * 100 + patch)
end

-- Android's names of the manifest's orientation, each taking either side of the phone (DESIGN 14.3).
local ORIENTATIONS = { landscape = "sensorLandscape", portrait = "sensorPortrait", any = "fullUser" }

---Fills love-android with the game: the .love file, gradle.properties and the icons (DESIGN 14.3).
---@param folder string love-android's folder
---@param game {love: string, name: string, id: string, version: string, code: integer, orientation: string?, icons: {size: integer, pixels: string}[]?}
---@return boolean ok
---@return string? why
function android.fill(folder, game)
  -- each export starts from love-android's own files
  local original = dataFolder() .. "original/"
  for _, path in ipairs(CHANGED) do
    local data = fs.read(original .. path)
    if data then
      fs.write(folder .. path, data)
    end
  end
  local assets = folder .. "app/src/embed/assets/"
  for _, entry in ipairs(fs.list(assets, "") or {}) do
    if entry.name ~= ".gitkeep" then
      fs.remove(assets .. entry.name)
    end
  end
  if not fs.write(assets .. "game.love", fs.read(game.love) or "") then
    return false, "the .love file could not be copied into love-android"
  end
  -- the name as UTF-8 bytes, so every name shows; love-android takes one of app.name and app.name_byte_array
  local bytes = {}
  for i = 1, #game.name do
    bytes[i] = tostring(game.name:byte(i))
  end
  local lines = {
    "# Written by ONLR at each Android export (DESIGN 14.3).",
    "app.name_byte_array=" .. table.concat(bytes, ","),
    "app.application_id=" .. game.id,
    "app.orientation=" .. (ORIENTATIONS[game.orientation or "landscape"] or ORIENTATIONS.landscape),
    "app.version_code=" .. game.code,
    "app.version_name=" .. game.version,
  }
  local properties = fs.read(folder .. "gradle.properties") or ""
  local rest = properties:match("\n(# No need to modify anything past this line!.*)$") or ""
  if not fs.write(folder .. "gradle.properties", table.concat(lines, "\n") .. "\n\n" .. rest) then
    return false, "gradle.properties could not be written"
  end
  for density, size in pairs(ICONS) do
    for _, icon in ipairs(game.icons or {}) do
      if icon.size == size then
        local picture = draw.newImage(size, size, icon.pixels)
        local ok = picture and image.save(picture, folder .. "app/src/main/res/drawable-" .. density .. "/love.png")
        if picture then
          draw.freeImage(picture)
        end
        if not ok then
          return false, "the icon of " .. size .. " pixels could not be written"
        end
      end
    end
  end
  return true
end

---The sizes of the icons that the build writes.
---@return integer[]
function android.iconSizes()
  local sizes = {}
  for _, size in pairs(ICONS) do
    sizes[#sizes + 1] = size
  end
  table.sort(sizes)
  return sizes
end

-- The build under way, its timer: one at a time, since every project builds in the same folder.
local running = nil ---@type ecs.Timer?

---Whether a build runs.
function android.building()
  return running ~= nil
end

---Runs love-android's Gradle, which builds a debug .apk that Gradle signs with Android's debug key (DESIGN 14.3). Its lines of
---tasks and its result go to line; on a failure, the last lines of its output.
---@param folder string love-android's folder
---@param sdk string
---@param jdk string
---@param line fun(text: string, isError: boolean?)
---@param done fun(apk: string?, message: string?)
function android.build(folder, sdk, jdk, line, done)
  if running then
    return done(nil, "An Android build runs already.")
  end
  local command = isWindows and { "cmd", "/c", "gradlew.bat", "assembleEmbedNoRecordDebug" } or { "sh", "gradlew", "assembleEmbedNoRecordDebug" }
  local environment = { "JAVA_HOME=" .. jdk:gsub("/$", ""), "ANDROID_SDK_ROOT=" .. sdk:gsub("/$", ""), "ANDROID_HOME=" .. sdk:gsub("/$", "") }
  local program, err = process.start(command, folder, environment)
  if not program then
    return done(nil, "Gradle did not start: " .. tostring(err))
  end
  local output, partial = {}, ""
  local function take(text)
    partial = partial .. text
    for each in partial:gmatch("([^\n]*)\n") do
      each = each:gsub("\r$", "")
      output[#output + 1] = each
      if #output > 200 then
        table.remove(output, 1)
      end
      if each:match("^> Task") or each:match("^BUILD ") then
        line(each)
      end
    end
    partial = partial:match("([^\n]*)$") or ""
  end
  running = ecs.timer.start(0.2, true, function()
    take(tostring(program:read() or ""))
    take(tostring(program:readErrors() or ""))
    local exited, code = program:exited()
    if not exited then
      return
    end
    if running then
      running:stop()
    end
    running = nil
    take(tostring(program:read() or "") .. "\n")
    local apk = folder .. "app/build/outputs/apk/embedNoRecord/debug/app-embed-noRecord-debug.apk"
    if code == 0 and fs.info(apk) then
      return done(apk)
    end
    done(nil, ("Gradle's build failed, with code %s. Its last lines:\n%s"):format(tostring(code),
      table.concat(output, "\n", math.max(1, #output - 40))))
  end)
end

return android
