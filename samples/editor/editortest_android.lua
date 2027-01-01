-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
-- The Android build (DESIGN 14.3), with pure-Lua LÖVE stand-ins for the JDK and Android SDK tools (wrapped with LOVE on POSIX and
-- fused onto lovec.exe on Windows) and archives built with OpenECS-std's compress, so this part runs on both Linux and Windows.
local help = dofile("editorhelp.lua")
local exporthelp = dofile("exporthelp.lua")
local read, check = help.read, help.check

local isWindows = package.config:sub(1, 1) == "\\"

local TOOL_CONF = [[
function love.conf(t)
  t.window = false
  for name in pairs(t.modules) do
    t.modules[name] = false
  end
  t.modules.timer = true
end
]]

-- Common helpers for the stand-in JDK/SDK tools run inside LÖVE (fused on Windows, via .love on POSIX).
local TOOL_HEAD = [[
local function readAll(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local data = f:read("*a")
  f:close()
  return data
end
local function writeAll(path, text)
  local f = assert(io.open(path, "wb"))
  f:write(text)
  f:close()
end
local function say(text)
  io.stdout:write(text, "\n")
  io.stdout:flush()
end
local function fail(text)
  if text then say(text) end
  os.exit(1)
end
local start = (not love.filesystem.isFused() and arg[1] and arg[1]:match("%.love$")) and 2 or 1
local args = {}
for i = start, #arg do
  args[#args + 1] = arg[i]
end
local joined = table.concat(args, " ")
]]

local JAVA_TOOL = [[
local norm = joined:gsub("\\", "/")
if norm:find("GradleWrapperMain", 1, true) then
  local task = args[#args] or ""
  if not readAll("gradle/wrapper/gradle-wrapper.jar") then
    fail("no wrapper here")
  end
  local outputs = {
    assembleEmbedNoRecordDebug = "app/build/outputs/apk/embedNoRecord/debug/app-embed-noRecord-debug.apk",
    bundleEmbedRecordRelease = "app/build/outputs/bundle/embedRecordRelease/app-embed-record-release.aab",
    assembleEmbedNoRecordRelease = "app/build/outputs/apk/embedNoRecord/release/app-embed-noRecord-release-unsigned.apk",
  }
  local out = outputs[task]
  if not out then
    fail("no task " .. task)
  end
  say("> Task :app:" .. task)
  if readAll("hold_gradle.txt") then
    say("> Task :app:holding")
    for _ = 1, 400 do
      if not readAll("hold_gradle.txt") then
        break
      end
      love.timer.sleep(0.05)
    end
  end
  local props = (readAll("gradle.properties") or ""):gsub("\r\n", "\n"):gsub("\n$", "")
  local hasGame = readAll("app/src/embed/assets/game.love") ~= nil
  local icon = readAll("app/src/main/res/drawable-xxxhdpi/love.png") or ""
  local lines = {
    "task " .. task,
    "java " .. (os.getenv("JAVA_HOME") or ""),
    "sdk " .. (os.getenv("ANDROID_SDK_ROOT") or ""),
    props,
    hasGame and "game.love" or "",
    "icon " .. (icon == "love\n" and "default" or "replaced"),
  }
  writeAll(out, table.concat(lines, "\n") .. "\n")
  say("BUILD SUCCESSFUL")
  os.exit(0)
elseif norm:find("/9.0.0/lib/apksigner.jar", 1, true) then
  fail()
elseif norm:find("-jar ", 1, true) and norm:find("/lib/apksigner.jar", 1, true) then
  local out, alias, prev, input = "", "", nil, ""
  for _, a in ipairs(args) do
    if prev == "--out" then
      out = a
    elseif prev == "--ks-key-alias" then
      alias = a
    end
    prev, input = a, a
  end
  writeAll(out, (readAll(input) or "") .. "apksigned by " .. alias .. " with " .. (os.getenv("ONLR_KEY_PASSWORD") or "") .. "\n")
  os.exit(0)
else
  fail("java was given: " .. joined)
end
]]

local KEYTOOL_TOOL = [[
if joined:find("--", 1, true) then
  fail("a password on the command line")
end
local ks, dn, prev, gen = "", "", nil, false
for _, a in ipairs(args) do
  if prev == "-keystore" then
    ks = a
  elseif prev == "-dname" then
    dn = a
  end
  if a == "-genkeypair" then
    gen = true
  end
  prev = a
end
local pass = os.getenv("ONLR_KEY_PASSWORD") or ""
if gen then
  writeAll(ks, "key " .. pass .. " " .. dn .. "\n")
  os.exit(0)
end
local body = readAll(ks) or ""
local prefix = "key " .. pass .. " "
if body:sub(1, #prefix) ~= prefix then
  fail("keytool error: password was incorrect")
end
say("Alias name: upload\nCreation date: today\nEntry type: PrivateKeyEntry")
os.exit(0)
]]

local JARSIGNER_TOOL = [[
local out, prev = "", nil
for _, a in ipairs(args) do
  if prev == "-signedjar" then
    out = a
  end
  prev = a
end
local input, alias = args[#args - 1] or "", args[#args] or ""
writeAll(out, (readAll(input) or "") .. "jarsigned by " .. alias .. " with " .. (os.getenv("ONLR_KEY_PASSWORD") or "") .. "\n")
os.exit(0)
]]

local ZIPALIGN_TOOL = [[
local input, out = args[#args - 1] or "", args[#args] or ""
writeAll(out, (readAll(input) or "") .. "aligned\n")
os.exit(0)
]]

local FAIL_TOOL = [[
fail()
]]

local function shQuote(text)
  return "'" .. text:gsub("'", "'\\''") .. "'"
end

local function androidTest(test)
  -- in full, as Gradle and the SDK's tools get it
  local server = help.full(test, exporthelp.serverFolder(test))
  -- love-android's source and LÖVE's: a stand-in project, whose Gradle wrapper the stand-in JDK's java runs below, so the test
  -- checks how the editor fills the project and runs Gradle, without Android's tools (DESIGN 14.3, 16)
  local androidFiles = {
    { name = "love-android-x/app/build.gradle", data = "apply\n" },
    { name = "love-android-x/app/src/embed/assets/.gitkeep", data = "" },
    { name = "love-android-x/love/src/jni/.gitkeep", data = "" },
    { name = "love-android-x/gradle.properties",
      data = "app.name=LOVE\napp.application_id=org.love2d.android\n\n# No need to modify anything past this line!\nandroid.useAndroidX=true\n" },
    { name = "love-android-x/gradle/wrapper/gradle-wrapper.jar", data = "wrapper\n" },
    -- pre-create Gradle output folders so the stand-in java writes outputs directly with io.open on every OS
    { name = "love-android-x/app/build/outputs/apk/embedNoRecord/debug/.gitkeep", data = "" },
    { name = "love-android-x/app/build/outputs/bundle/embedRecordRelease/.gitkeep", data = "" },
    { name = "love-android-x/app/build/outputs/apk/embedNoRecord/release/.gitkeep", data = "" },
  }
  for _, d in ipairs({ "mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi" }) do
    androidFiles[#androidFiles + 1] = { name = "love-android-x/app/src/main/res/drawable-" .. d .. "/love.png", data = "love\n" }
  end
  exporthelp.writeTar(test, server .. "love-android.tar.gz", androidFiles)
  exporthelp.writeTar(test, server .. "love-source.tar.gz", {
    { name = "love-x/src/love.cpp", data = "int main;\n" },
  })
  local stopServer = exporthelp.serve(test, server, {
    android = {
      { name = "love-android", url = "love-android.tar.gz", size = 1, inside = "love-android-x/", into = "" },
      { name = "LÖVE", url = "love-source.tar.gz", size = 1, inside = "love-x/", into = "love/src/jni/love/" },
    },
  })
  test.call("onlr.setSetting", "exportFolder", "out")
  -- the Android build (DESIGN 14.3): a stand-in JDK 17 and Android SDK with its NDK, which the settings name. The build needs
  -- love-android, which it does not download by itself; its button downloads it, and the build fills it with the game and runs
  -- its Gradle wrapper with the JDK's java, with JAVA_HOME and ANDROID_SDK_ROOT. The package id is filled once from the manifest's id, which Android takes
  for _, dir in ipairs({
    "jdk/bin", "sdk/platform-tools", "sdk/ndk/25.2.9519653",
    "sdk/build-tools/34.0.0/lib", "sdk/build-tools/9.0.0/lib", "keys",
  }) do
    help.makeFolder(test, server .. dir)
  end
  help.write(server .. "jdk/release", 'JAVA_VERSION="17.0.9"\n')
  help.write(server .. "sdk/ndk/25.2.9519653/source.properties", "")
  help.write(server .. "sdk/build-tools/34.0.0/lib/apksigner.jar", "")
  help.write(server .. "sdk/build-tools/9.0.0/lib/apksigner.jar", "")
  -- the key's tools, stand-ins that write what they were given: keytool makes a key that holds its password and checks it,
  -- jarsigner and apksigner add a line that names the key and the password, and zipalign one of its own. The password comes in
  -- ONLR_KEY_PASSWORD, never on the command line (DESIGN 14.3). The build tools 9.0.0 are older than 34.0.0, whose tools sign
  do
    local loveExe = assert(os.getenv("LOVE"), "LOVE names LÖVE")
    local loveDir = loveExe:gsub("[^/\\]*$", "")
    local runnerExe, runnerBytes, copiedDirs = loveExe, nil, {}
    if isWindows then
      if help.exists(loveDir .. "lovec.exe") then
        runnerExe = loveDir .. "lovec.exe"
      end
      runnerBytes = read(runnerExe)
      check(runnerBytes ~= "", "readable Windows LÖVE executable for Android stand-in tools: " .. runnerExe)
    end
    local function copyLoveDlls(dir)
      if not isWindows or copiedDirs[dir] then
        return
      end
      copiedDirs[dir] = true
      local entries = test.call("fs.list", loveDir, "*.dll") or {}
      for _, entry in ipairs(entries) do
        local low = tostring(entry.name):lower()
        -- skip Mesa software OpenGL DLLs (stand-ins run with t.window = false and never touch OpenGL)
        if not low:find("opengl", 1, true) and not low:find("gallium", 1, true)
          and not low:find("dxil", 1, true) and not low:find("swrast", 1, true) and not low:find("zink", 1, true) then
          test.call("fs.copy", loveDir .. entry.name, dir .. entry.name)
        end
      end
    end
    local function tool(path, luaBody)
      local lovePath = server .. path .. ".love"
      assert(test.call("compress.zip.write", lovePath, {
        { name = "conf.lua", data = TOOL_CONF },
        { name = "main.lua", data = TOOL_HEAD .. luaBody },
      }, 0))
      if isWindows then
        local exePath = server .. path .. ".exe"
        copyLoveDlls(exePath:gsub("[^/\\]*$", ""))
        help.write(exePath, runnerBytes .. read(lovePath))
        os.remove(lovePath)
      else
        local fullPath = server .. path
        help.write(fullPath, "#!/bin/sh\nexec " .. shQuote(runnerExe) .. " " .. shQuote(lovePath) .. ' "$@"\n')
        assert(test.call("fs.setExecutable", fullPath, true))
      end
    end
    tool("jdk/bin/java", JAVA_TOOL)
    tool("jdk/bin/keytool", KEYTOOL_TOOL)
    tool("jdk/bin/jarsigner", JARSIGNER_TOOL)
    tool("sdk/build-tools/34.0.0/zipalign", ZIPALIGN_TOOL)
    tool("sdk/build-tools/9.0.0/zipalign", FAIL_TOOL)
  end
  test.setSetting("onlr.jdk", server .. "jdk")
  test.setSetting("onlr.androidSdk", server .. "sdk")
  -- the Export panel tells when a build ends
  test.call("onlr.showExport")
  test.wait(0.2)
  test.call("onlr.exportAndroid")
  exporthelp.finish(test)
  check(read("out/Editor-android.apk") == "" and read(server .. "log.txt") == "",
    "an Android build without love-android downloads nothing")
  test.call("onlr.downloadAndroid")
  local dataDir = assert(tostring(test.setting("onlr.windowsRuntime")):gsub("\\", "/"):match("^(.*)/runtimes/"), "the tool's data folder")
  local androidSource = dataDir .. "/android/11.5a/love-android/"
  check(help.waitUntil(test, function()
    return read(androidSource .. "app/build.gradle") ~= "" and read(androidSource .. "love/src/jni/love/src/love.cpp") ~= ""
  end, 60), "love-android downloads, with LÖVE's source as its submodule")
  -- the project settings' Phone faces and Window icon
  test.call("onlr.setManifest", "orientation", "any")
  test.call("onlr.setManifest", "window.icon", "images/coin.png")
  -- the sample's manifest holds a comment, so a save asks first: Return chooses Replace, as the user would
  test.key("Ctrl+S")
  test.wait(0.3)
  if test.dialog() then
    test.key("Return")
    test.wait(0.3)
  end
  -- a phone runs shaders as GLSL ES: the sample's fade.glsl fails as it, so the build is refused; with 1.0, it is made (DESIGN 6.7)
  test.call("onlr.exportAndroid")
  local refused = tostring(exporthelp.finish(test).status)
  check(read("out/Editor-android.apk") == "" and refused:find("fade.glsl", 1, true), "a shader that fails as GLSL ES refuses the Android build: " .. refused)
  local fade = read("fade.glsl")
  help.write("fade.glsl", (fade:gsub("float one = 1;", "float one = 1.0;")))
  -- the preview checks the new shader once the editor saw it change on disk, which a busy computer tells later
  for _ = 1, 10 do
    help.settle(test)
    test.call("onlr.exportAndroid")
    exporthelp.finish(test)
    if read("out/Editor-android.apk") ~= "" then
      break
    end
  end
  local apk = read("out/Editor-android.apk")
  check(apk:find("task assembleEmbedNoRecordDebug", 1, true) and apk:find("java " .. server .. "jdk\n", 1, true)
    and apk:find("sdk " .. server .. "sdk\n", 1, true), "Gradle builds the debug .apk with the JDK and the SDK:\n" .. apk)
  check(apk:find("app.name_byte_array=69,100,105,116,111,114\n", 1, true) and apk:find("app.application_id=org.onlr.samples.editor\n", 1, true)
    and apk:find("app.orientation=fullUser\n", 1, true) and apk:find("app.version_code=100\n", 1, true)
    and apk:find("app.version_name=0.1.0\n", 1, true) and apk:find("# No need to modify anything past this line!", 1, true)
    and not apk:find("app.name=", 1, true), "gradle.properties holds the game's name, id, side and version:\n" .. apk)
  -- the stand-in's icon is the text "love\n": the build writes the window's icon in its place
  check(apk:find("game.love", 1, true) and apk:find("icon replaced", 1, true), "the .love file is in the assets, and the icon is the window's:\n" .. apk)
  check(read("manifest.lua"):find('packageId = "org.onlr.samples.editor"', 1, true), "the first Android export keeps the package id")
  check(read("out/Editor.love") == "", "a build leaves only its own file, not the .love file that it is made from")
  -- the builds for the stores (DESIGN 14.3): a key that keytool makes, an .aab for Google Play of the variant that records the
  -- microphone, which the game's settings ask for, signed with jarsigner, and a release .apk aligned and signed with apksigner
  do
    -- the file shows before its program ends, after which the next build may start
    local function waitFor(path)
      exporthelp.finish(test, path)
      return read(path)
    end
    test.call("onlr.makeAndroidKey", server .. "keys/short", "Ann", "five5")
    exporthelp.finish(test)
    check(read(server .. "keys/short.jks") == "", "a key's password needs 6 characters or more")
    test.call("onlr.makeAndroidKey", server .. "keys/upload", 'Ann, "Studio"', "secret1")
    check(waitFor(server .. "keys/upload.jks") == 'key secret1 CN=Ann\\, \\"Studio\\"\n',
      "Make a key makes a .jks, whose certificate names the author:\n" .. read(server .. "keys/upload.jks"))
    test.call("onlr.makeAndroidKey", server .. "keys/upload.jks", "Bob", "secret2")
    exporthelp.finish(test)
    check(read(server .. "keys/upload.jks"):find("secret1", 1, true), "a key is never written over")
    test.call("onlr.setManifest", "audio.mic", true)
    test.call("onlr.setSetting", "androidBuild", "play")
    test.call("onlr.exportAndroidSigned", "wrong1")
    exporthelp.finish(test)
    check(read("out/Editor-android.aab") == "", "a wrong password builds nothing")
    test.call("onlr.exportAndroidSigned", "secret1")
    local aab = waitFor("out/Editor-android.aab")
    check(aab:find("task bundleEmbedRecordRelease", 1, true) and aab:find("jarsigned by upload with secret1", 1, true),
      "the .aab records the microphone and is signed with the key:\n" .. aab)
    test.call("onlr.setManifest", "audio.mic", nil)
    test.call("onlr.setSetting", "androidBuild", "store")
    test.call("onlr.exportAndroidSigned", "secret1")
    local release = waitFor("out/Editor-android-release.apk")
    check(release:find("task assembleEmbedNoRecordRelease", 1, true) and release:find("aligned\napksigned by upload with secret1", 1, true),
      "the release .apk is aligned, then signed with the newest build tools:\n" .. release)
    test.call("onlr.setSetting", "androidBuild", nil)
    test.call("onlr.setSetting", "androidKey", nil)
  end
  -- Cancelling and closing the project while Gradle runs stops the build cleanly without leaving busy state or writing an apk.
  do
    local exportPanel = help.panelOf(test, "onlr.export")
    local exportRect = test.rect(exportPanel)
    local holdFile = androidSource .. "hold_gradle.txt"
    os.remove("out/Editor-android.apk")
    help.write(holdFile, "hold\n")
    test.call("onlr.exportAndroid")
    check(help.waitUntil(test, function()
      local s = test.panel(exportPanel).test
      return s.cancel ~= nil and tostring(s.line):find("holding", 1, true) ~= nil
    end, 15), "Android Gradle build exposes Cancel button while running")
    local cancelRect = test.panel(exportPanel).test.cancel
    test.click(exportRect.x + cancelRect.x + cancelRect.width / 2, exportRect.y + cancelRect.y + cancelRect.height / 2)
    check(help.waitUntil(test, function()
      local s = test.panel(exportPanel).test
      return not s.busy and tostring(s.status):find("Export cancelled", 1, true) ~= nil
    end, 10), "Cancel button stops running Android Gradle build and clears busy state")
    check(read("out/Editor-android.apk") == "", "cancelled Android export writes no .apk")
    -- Closing the project while Gradle runs also cancels it cleanly
    local projectHere = help.here(test)
    test.call("onlr.exportAndroid")
    check(help.waitUntil(test, function()
      local s = test.panel(exportPanel).test
      return s.busy and tostring(s.line):find("holding", 1, true) ~= nil
    end, 15), "second Android Gradle build started")
    test.call("onlr.close")
    check(help.waitUntil(test, function()
      return not test.panel(exportPanel).test.busy
    end, 10), "closing project cancels running Android Gradle build and clears busy state")
    os.remove(holdFile)
    check(read("out/Editor-android.apk") == "", "closed-project Android export writes no .apk")
    test.call("onlr.open", projectHere)
    help.ready(test)
  end
  help.write("fade.glsl", fade)
  test.call("onlr.setManifest", "orientation", nil)
  test.call("onlr.setManifest", "window.icon", nil)
  test.call("onlr.setManifest", "android", nil)
  help.save(test)
  test.setSetting("onlr.jdk", nil)
  test.setSetting("onlr.androidSdk", nil)
  stopServer()
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    androidTest(test)
    help.noFault(test)
  end,
}
