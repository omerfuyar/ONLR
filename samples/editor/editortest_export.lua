-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
-- Export (DESIGN 14): the Export panel, the .love file, and the Linux, Windows and Android builds from runtimes and tools that
-- the test serves itself.
local help = dofile("editorhelp.lua")
local read, check, panelOf, le, smallestExe = help.read, help.check, help.panelOf, help.le, help.smallestExe

local function exportTest(test)
  local function save()
    help.save(test)
  end
  -- Export: the Export panel is not in the layout, and the title bar's Panel menu shows it; showing it again gives the open one the
  -- focus, not a second one (DESIGN 13.2). The folder that exports are written to is typed into it
  local function count(type)
    local n = 0
    for _, panel in ipairs(test.panels()) do
      n = n + (panel.type == type and 1 or 0)
    end
    return n
  end
  test.match({ count("onlr.export"), count("onlr.settings") }, { 0, 0 }, "Project and Export wait in the Panel menu")
  -- the title bar's menus are the preset's, in its order, and the plugin fills File, Edit and Game (DESIGN 13.2)
  local menus = {}
  local game ---@type table
  for _, part in ipairs(test.titleBar()) do
    if part.kind == "menu" then
      menus[#menus + 1] = part.label
      game = part.label == "Game" and part or game
    end
  end
  test.match(menus, { "File", "Edit", "Game", "Panel", "Window" }, "the preset's menus, in its order")
  test.click(game.rect.x + game.rect.width / 2, game.rect.y + game.rect.height / 2)
  test.match(test.menu(), { { label = "Play", keys = "F5" }, { label = "Play this node" }, { label = "Pause" }, { label = "Step" }, { label = "Stop" },
    { label = "Restart LÖVE link" } }, "the menu Game, with its keys")
  test.key("Escape")
  test.call("onlr.showExport")
  test.wait(0.2)
  test.call("onlr.showExport")
  test.wait(0.2)
  test.match(count("onlr.export"), 1, "Export opens once")
  local export, folderField = test.rect(panelOf(test, "onlr.export")), (test.panel(panelOf(test, "onlr.export")).test.own or test.panel(panelOf(test, "onlr.export")).test).folder
  test.click(export.x + folderField.x + 20, export.y + folderField.y + folderField.height / 2)
  test.key("Ctrl+A")
  test.text("out")
  test.key("Return")
  test.wait(0.2)

  local function exportState()
    return test.panel(panelOf(test, "onlr.export")).test
  end
  local function waitExport(what)
    for _ = 1, 300 do
      local st = exportState()
      if not st.busy then
        return st
      end
      test.wait(0.1)
    end
    error((what or "export") .. " did not finish in 30 seconds")
  end

  -- the .love file is a zip archive of the project, without what starts with a dot and without the export's folder
  test.call("onlr.exportLove")
  local loveState = waitExport("exportLove")
  check(loveState.status:find("Wrote ", 1, true) == 1, "exportLove reports status: " .. tostring(loveState.status))
  check(read("out/Editor.love.part") == "", "no leftover .part file after .love export")
  local function list(command)
    local pipe = assert(io.popen(command))
    local text = pipe:read("a")
    pipe:close()
    return text
  end
  local love = list("unzip -l out/Editor.love")
  check(love:find(" main.lua\n") and love:find(" nodes/start.lua\n") and love:find(" packages/onlr/init.lua\n"), "the .love file holds the project:\n" .. love)
  check(not love:find("%.onlr") and not love:find("%d   out/"), "without .onlr/ and the export's folder")
  -- a project of no graphs leaves the graph compiler out, and no project holds the editor's annotations.lua (DESIGN 14.1)
  check(not love:find("packages/onlr/library/graph.lua", 1, true) and not love:find("packages/onlr/library/wires.lua", 1, true)
    and not love:find("packages/onlr/library/blocks/", 1, true) and love:find(" packages/onlr/library/component.lua\n")
    and not love:find("annotations.lua", 1, true), "without the graph compiler:\n" .. love)
  -- with a graph, the export holds the compiler
  test.call("onlr.newGraph", "ira-scripts/kept.lua")
  test.wait(0.3)
  test.call("onlr.exportLove")
  waitExport("exportLove with graph")
  love = list("unzip -l out/Editor.love")
  check(love:find(" ira-scripts/kept.lua\n", 1, true) and love:find(" packages/onlr/library/graph.lua\n", 1, true)
    and love:find(" packages/onlr/library/wires.lua\n", 1, true) and love:find(" packages/onlr/library/blocks/math.lua\n", 1, true),
    "a project of a graph holds the compiler:\n" .. love)
  os.remove("ira-scripts/kept.lua")
  os.remove("ira-scripts")
  test.wait(0.5)

  -- ./out names the same folder, which the next export leaves out too, so no export holds the ones before it (DESIGN 14.1)
  local function exportTo(folder)
    test.click(export.x + folderField.x + 20, export.y + folderField.y + folderField.height / 2)
    test.key("Ctrl+A")
    test.text(folder)
    test.key("Return")
    test.wait(0.2)
  end
  exportTo("./out")
  test.call("onlr.exportLove")
  waitExport("exportLove to ./out")
  love = list("unzip -l out/Editor.love")
  check(love:find(" main.lua\n") and not love:find("%d   out/"), "./out is left out as out is:\n" .. love)
  -- the project's own folder is refused, since each export would hold the ones before it (typing "." normalizes to empty)
  exportTo(".")
  test.call("onlr.exportLove")
  local emptyRefused = waitExport("exportLove to .")
  check(read("Editor.love") == "", "no export into the project's own folder")
  check(emptyRefused.status:find("Choose the folder", 1, true) ~= nil, "empty folder status shown: " .. tostring(emptyRefused.status))
  exportTo(assert(os.getenv("PWD"), "PWD is set"))
  test.call("onlr.exportLove")
  local refused = waitExport("exportLove to project folder")
  check(read("Editor.love") == "", "no export into the project's own full path")
  check(refused.status:find("cannot be the project's own folder", 1, true) ~= nil, "refused status shown: " .. tostring(refused.status))
  exportTo("out")
  -- streaming a multi-megabyte file succeeds with no leftover temp files and valid zip contents
  do
    local big = assert(io.open("big.bin", "wb"))
    local block = ("0123456789ABCDEF"):rep(4096) -- 64 KiB
    for _ = 1, 64 do -- 4 MiB
      big:write(block)
    end
    big:close()
    test.wait(0.3)
    test.call("onlr.exportLove")
    local bigState = waitExport("exportLove large file")
    check(bigState.status:find("Wrote ", 1, true) == 1, "large export succeeded: " .. tostring(bigState.status))
    check(read("out/Editor.love.part") == "", "no .part file left after large export")
    local bigList = list("unzip -l out/Editor.love")
    check(bigList:find("4194304", 1, true) and bigList:find(" big.bin\n", 1, true), "large streamed file is whole in zip:\n" .. bigList)
    check(list("unzip -tq out/Editor.love"):find("No errors detected", 1, true) ~= nil, "large zip passes CRC check")
    os.remove("big.bin")
    test.wait(0.3)
  end
  -- exclude's patterns name paths part by part: ** is any folders or none, and a folder's pattern takes all that it holds
  local manifest = read("manifest.lua")
  local file = assert(io.open("manifest.lua", "wb"))
  file:write((manifest:gsub("\n  format = 1,", '\n  exclude = { "images/", "**/outer.lua", "**/thing.lu" },\n  format = 1,', 1)))
  file:close()
  test.wait(0.5)
  test.call("onlr.exportLove")
  waitExport("exportLove with exclude")
  love = list("unzip -l out/Editor.love")
  check(not love:find(" images/") and not love:find(" nodes/outer.lua\n") and love:find(" nodes/start.lua\n")
    and love:find(" components/thing.lua\n"), "exclude's patterns:\n" .. love)
  file = assert(io.open("manifest.lua", "wb"))
  file:write(manifest)
  file:close()
  test.wait(0.5)

  -- LÖVE's runtimes are downloaded from a server of the test's own, which ONLR_RUNTIMES names in place of LÖVE's releases
  -- (DESIGN 15.2, 16): small runtimes that hold files of LÖVE's names, a .zip for Windows and a .tar.gz for Linux, whose AppRun
  -- and bin/love are executable, served on this computer, with their hashes. Nothing is kept of an earlier run
  local server = "../editor-server/"
  -- the runtimes are in the tool's data folder, in OpenECS's folder in the test's home (OpenECS DESIGN 16, 17.5)
  local runtimes = os.getenv("XDG_DATA_HOME") .. "/OpenECS/tools/io.github.omerfuyar.ONLR/data/runtimes"
  os.execute("rm -rf " .. server .. ' "' .. runtimes .. '" "' .. runtimes:gsub("runtimes$", "android") .. '" && mkdir -p ' .. server .. "win/love-11.5-win64 && cd " .. server
    .. " && for f in love.dll license.txt; do echo $f > win/love-11.5-win64/$f; done"
    .. " && mkdir -p linux/love-11.5-linux-x86_64/bin && for f in AppRun bin/love license.txt; do echo $f > linux/love-11.5-linux-x86_64/$f; done"
    .. " && chmod +x linux/love-11.5-linux-x86_64/AppRun linux/love-11.5-linux-x86_64/bin/love"
    .. " && (cd linux && tar -czf ../love-linux.tar.gz love-11.5-linux-x86_64)")
  -- love.exe is the smallest executable of Windows, of one section and no resources, whose icon and details the export
  -- writes (DESIGN 14.2)
  file = assert(io.open(server .. "win/love-11.5-win64/love.exe", "wb"))
  file:write(smallestExe())
  file:close()
  os.execute("cd " .. server .. " && (cd win && zip -qr ../win.zip love-11.5-win64)")
  -- love-android's source and LÖVE's, for the Android build: a stand-in project, whose Gradle wrapper the stand-in JDK's java
  -- runs below, so the test checks how the editor fills the project and runs Gradle, without Android's tools (DESIGN 14.3, 16)
  os.execute("cd " .. server .. " && mkdir -p la/love-android-x/app/src/embed/assets la/love-android-x/love/src/jni"
    .. " la/love-x/src && echo 'apply' > la/love-android-x/app/build.gradle && touch la/love-android-x/app/src/embed/assets/.gitkeep"
    .. " && echo 'int main;' > la/love-x/src/love.cpp"
    .. " && printf 'app.name=LOVE\\napp.application_id=org.love2d.android\\n\\n# No need to modify anything past this line!\\nandroid.useAndroidX=true\\n'"
    .. " > la/love-android-x/gradle.properties"
    .. " && for d in mdpi hdpi xhdpi xxhdpi xxxhdpi; do mkdir -p la/love-android-x/app/src/main/res/drawable-$d"
    .. " && echo love > la/love-android-x/app/src/main/res/drawable-$d/love.png; done"
    .. " && mkdir -p la/love-android-x/gradle/wrapper && echo wrapper > la/love-android-x/gradle/wrapper/gradle-wrapper.jar && "
    .. "(cd la && tar -czf ../love-android.tar.gz love-android-x && tar -czf ../love-source.tar.gz love-x)")
  -- the server is a LÖVE program of no modules, which answers each GET with the file of its folder that it names, one at a
  -- time, with LÖVE's LuaSocket. It writes its port when it listens, and each request to log.txt; its pid is timeout's,
  -- which passes on the kill
  file = assert(io.open(server .. "conf.lua", "wb"))
  file:write([[
function love.conf(t)
t.window = false
for name in pairs(t.modules) do
  t.modules[name] = false
end
end
]])
  file:close()
  file = assert(io.open(server .. "main.lua", "wb"))
  file:write([==[
local socket = require("socket")
io.stdout:setvbuf("line")
local listener = assert(socket.bind("127.0.0.1", 0))
local port = assert(io.open("port.part", "wb"))
port:write((select(2, listener:getsockname())))
port:close()
os.rename("port.part", "port")
while true do
local client = listener:accept()
client:settimeout(5)
local line = client:receive("*l") or ""
repeat
  local header = client:receive("*l")
until not header or header == ""
print(line)
local path = line:match("^GET /([%w%-%._/]*) HTTP/1%.[01]$")
local found = path and not path:find("..", 1, true) and io.open(path, "rb")
local body = found and found:read("*a") or "not found\n"
if found then
  found:close()
end
local response = ("HTTP/1.1 %s\r\nContent-Type: application/octet-stream\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s"):format(
  found and "200 OK" or "404 Not Found", #body, body)
local sent, done, err = 0, nil, "timeout"
while not done and err == "timeout" do
  done, err, sent = client:send(response, sent + 1)
  sent = done or sent
end
client:close()
end
]==])
  file:close()
  os.execute("cd " .. server .. ' && (sh -c \'echo $$ > pid; exec timeout 120 "$LOVE" .\' > log.txt 2>&1 &)')
  for _ = 1, 50 do
    if read(server .. "port") ~= "" then
      break
    end
    test.wait(0.1)
  end
  local port = read(server .. "port")
  check(port ~= "", "the test's server starts")
  local function sha(name)
    return (list("sha256sum " .. server .. name):match("^(%x+)"))
  end
  file = assert(io.open(assert(os.getenv("ONLR_RUNTIMES"), "shuild names the file of the runtimes in ONLR_RUNTIMES"), "wb"))
  file:write(("return {\n  [\"windows-x86_64\"] = { url = \"http://127.0.0.1:%s/win.zip\", file = \"win.zip\", sha256 = \"%s\", inside = \"love-11.5-win64/\" },\n"
    .. "  [\"linux-x86_64\"] = { url = \"http://127.0.0.1:%s/love-linux.tar.gz\", file = \"love-linux.tar.gz\", sha256 = \"%s\", inside = \"love-11.5-linux-x86_64/\" },\n"
    .. "  android = {\n"
    .. "    { name = \"love-android\", url = \"http://127.0.0.1:%s/love-android.tar.gz\", sha256 = \"%s\", size = 1, inside = \"love-android-x/\", into = \"\" },\n"
    .. "    { name = \"LÖVE\", url = \"http://127.0.0.1:%s/love-source.tar.gz\", sha256 = \"%s\", size = 1, inside = \"love-x/\", into = \"love/src/jni/love/\" },\n"
    .. "  },\n}\n"):format(port, sha("win.zip"), port, sha("love-linux.tar.gz"), port, sha("love-android.tar.gz"), port, sha("love-source.tar.gz")))
  file:close()

  -- the Linux build is LÖVE's files with the .love file joined to LÖVE's executable. The build takes the runners' LÖVE when it
  -- is LÖVE's unpacked AppImage, or ONLR's unpacked runtime, as LOVE is in the checks: unpacked, its launcher runs the game. With another LÖVE, the
  -- runtime is downloaded, a .tar.gz, and the build holds its files (DESIGN 15.2, 16)
  local unpacked = list('d=$(dirname "$(readlink -f "$(command -v "$LOVE")")"); [ -x "$d/bin/love" ] && echo yes') ~= ""
  -- a build downloads nothing by itself: its runtime comes from its button in the Export panel (DESIGN 14.4)
  if not unpacked then
    test.call("onlr.exportLinux")
    test.wait(0.3)
    check(read("out/Editor-linux-x86_64.tar.gz") == "" and not read(server .. "log.txt"):find("GET /love%-linux"),
      "a Linux build without its runtime downloads nothing")
    test.call("onlr.downloadLinuxRuntime")
    for _ = 1, 100 do
      test.wait(0.1)
      if list('ls "' .. runtimes .. '/11.5/linux-x86_64/love/bin" 2>/dev/null') ~= "" then
        break
      end
    end
    check(list('[ -x "' .. runtimes .. '/11.5/linux-x86_64/love/bin/love" ] && [ -x "' .. runtimes .. '/11.5/linux-x86_64/love/AppRun" ] && echo yes') == "yes\n",
      "the downloaded runtime's AppRun and bin/love keep their mark that lets them run")
  end
  os.remove("out/Editor.love")
  test.call("onlr.exportLinux")
  local linuxState = waitExport("exportLinux")
  check(linuxState.status:find("Wrote ", 1, true) == 1, "exportLinux reports status: " .. tostring(linuxState.status))
  check(read("out/Editor.love.tmp") == "" and read("out/Editor-linux-x86_64.tar.gz.part") == "", "no temp files left after Linux export")
  if unpacked then
    os.execute("mkdir -p out/linux && tar -xzf out/Editor-linux-x86_64.tar.gz -C out/linux && cd out/linux && "
      .. "SDL_VIDEODRIVER=offscreen ALSOFT_DRIVERS=null timeout 3 ./Editor/Editor > /dev/null 2>&1")
    check(read("out/linux/played.txt") == "Start", "the Linux build runs the game")
    check(read("out/linux/Editor/license.txt") ~= "", "and holds LÖVE's license.txt")
  else
    local linux = list("tar -tzf out/Editor-linux-x86_64.tar.gz")
    check(linux:find("Editor/Editor\n", 1, true) and linux:find("Editor/bin/love\n", 1, true) and linux:find("Editor/license.txt\n", 1, true),
      "the Linux build holds the downloaded runtime's files:\n" .. linux)
  end

  -- the Windows build is made from LÖVE's runtime, which its button downloads and checks against the hash that ONLR knows. What
  -- an unpack that was cut short left is taken away; two clicks while it downloads wait for one download
  -- the build's executable shows the window's icon, and the game's name and version
  manifest = read("manifest.lua")
  file = assert(io.open("manifest.lua", "wb"))
  file:write((manifest:gsub("\n  window = {", '\n  window = {\n    icon = "images/coin.png",', 1)))
  file:close()
  test.wait(0.5)
  os.execute('mkdir -p "' .. runtimes .. '/11.5/windows-x86_64/unpacking/love-11.5-win64" && '
    .. 'echo cut > "' .. runtimes .. '/11.5/windows-x86_64/unpacking/love-11.5-win64/love.exe"')
  test.call("onlr.exportWindows")
  test.wait(0.3)
  check(read("out/Editor-windows-x86_64.zip") == "" and not read(server .. "log.txt"):find("GET /win.zip"),
    "a Windows build without its runtime downloads nothing")
  test.call("onlr.downloadWindowsRuntime")
  test.call("onlr.downloadWindowsRuntime")
  for _ = 1, 300 do
    test.wait(0.1)
    if list('ls "' .. runtimes .. '/11.5/windows-x86_64/" 2>/dev/null') == "love\n" then
      break
    end
  end
  test.wait(0.3)
  test.call("onlr.exportWindows")
  local winState = waitExport("exportWindows")
  check(winState.status:find("Wrote ", 1, true) == 1, "exportWindows reports status: " .. tostring(winState.status))
  check(read("out/Editor.love.tmp") == "" and read("out/Editor-windows-x86_64.zip.part") == "", "no temp files left after Windows export")
  local served = select(2, read(server .. "log.txt"):gsub("GET /win.zip", ""))
  check(served == 1, "two clicks of Download download the Windows runtime once, not " .. served .. " times")
  check(list('ls "' .. runtimes .. '/11.5/windows-x86_64/"') == "love\n",
    "the runtime is kept whole, and nothing else:\n" .. list('ls "' .. runtimes .. '/11.5/windows-x86_64/"'))
  -- the Android build (DESIGN 14.3): a stand-in JDK 17 and Android SDK with its NDK, which the settings name. The build needs
  -- love-android, which it does not download by itself; its button downloads it, and the build fills it with the game and runs
  -- its Gradle wrapper with the JDK's java, with JAVA_HOME and ANDROID_SDK_ROOT. The package id is filled once from the manifest's id, which Android takes
  os.execute("cd " .. server .. " && mkdir -p jdk/bin sdk/platform-tools sdk/ndk/25.2.9519653 && echo 'JAVA_VERSION=\"17.0.9\"' > jdk/release"
    .. " && touch sdk/ndk/25.2.9519653/source.properties")
  -- the key's tools, stand-ins that write what they were given: keytool makes a key that holds its password and checks it,
  -- jarsigner and apksigner add a line that names the key and the password, and zipalign one of its own. The password comes in
  -- ONLR_KEY_PASSWORD, never on the command line (DESIGN 14.3). The build tools 9.0.0 are older than 34.0.0, whose tools sign
  do
    local function tool(path, text)
      local script = assert(io.open(server .. path, "wb"))
      script:write("#!/bin/sh\n" .. text)
      script:close()
      os.execute("chmod +x " .. server .. path)
    end
    os.execute("mkdir -p " .. server .. "sdk/build-tools/34.0.0/lib " .. server .. "sdk/build-tools/9.0.0/lib " .. server .. "keys"
      .. " && touch " .. server .. "sdk/build-tools/34.0.0/lib/apksigner.jar " .. server .. "sdk/build-tools/9.0.0/lib/apksigner.jar")
    -- the JDK's java runs Gradle's wrapper, each of whose tasks writes its own output, as love-android's Gradle does, with what it
    -- was given; and apksigner's jar, which adds a line that names the key and the password; the build tools 9.0.0's jar fails
    tool("jdk/bin/java", 'case "$*" in\n'
      .. '  *GradleWrapperMain*) for a; do task=$a; done\n'
      .. '    [ -f gradle/wrapper/gradle-wrapper.jar ] || { echo "no wrapper here"; exit 1; }\n'
      .. '    case $task in\n'
      .. '      assembleEmbedNoRecordDebug) out=app/build/outputs/apk/embedNoRecord/debug/app-embed-noRecord-debug.apk ;;\n'
      .. '      bundleEmbedRecordRelease) out=app/build/outputs/bundle/embedRecordRelease/app-embed-record-release.aab ;;\n'
      .. '      assembleEmbedNoRecordRelease) out=app/build/outputs/apk/embedNoRecord/release/app-embed-noRecord-release-unsigned.apk ;;\n'
      .. '      *) echo "no task $task"; exit 1 ;;\n    esac\n'
      .. '    mkdir -p "$(dirname "$out")"\n    echo "> Task :app:$task"\n'
      .. '    { echo "task $task"; echo "java $JAVA_HOME"; echo "sdk $ANDROID_SDK_ROOT"; cat gradle.properties;'
      .. ' ls app/src/embed/assets; cksum < app/src/main/res/drawable-xxxhdpi/love.png; } > "$out"\n'
      .. '    echo "BUILD SUCCESSFUL" ;;\n'
      .. '  */9.0.0/lib/apksigner.jar*) exit 1 ;;\n'
      .. '  *"-jar "*/lib/apksigner.jar*) for a; do case $prev in --out) out=$a ;; --ks-key-alias) alias=$a ;; esac; prev=$a; input=$a; done\n'
      .. '    { cat "$input"; echo "apksigned by $alias with $ONLR_KEY_PASSWORD"; } > "$out" ;;\n'
      .. '  *) echo "java was given: $*"; exit 1 ;;\nesac\n')
    tool("jdk/bin/keytool", 'case "$*" in *--*) echo "a password on the command line"; exit 1 ;; esac\n'
      .. 'for a; do case $prev in -keystore) ks=$a ;; -dname) dn=$a ;; esac; prev=$a; done\n'
      .. 'case "$*" in *-genkeypair*) echo "key $ONLR_KEY_PASSWORD $dn" > "$ks"; exit 0 ;; esac\n'
      .. 'grep -q "^key $ONLR_KEY_PASSWORD " "$ks" || { echo "keytool error: password was incorrect"; exit 1; }\n'
      .. 'printf "Alias name: upload\\nCreation date: today\\nEntry type: PrivateKeyEntry\\n"\n')
    tool("jdk/bin/jarsigner", 'for a; do case $prev in -signedjar) out=$a ;; esac; prev=$a; input=$alias; alias=$a; done\n'
      .. '{ cat "$input"; echo "jarsigned by $alias with $ONLR_KEY_PASSWORD"; } > "$out"\n')
    tool("sdk/build-tools/34.0.0/zipalign", 'for a; do input=$out; out=$a; done\n{ cat "$input"; echo aligned; } > "$out"\n')
    tool("sdk/build-tools/9.0.0/zipalign", "exit 1\n")
  end
  local here = list("pwd"):gsub("\n$", "") .. "/"
  test.setSetting("onlr.jdk", here .. server .. "jdk")
  test.setSetting("onlr.androidSdk", here .. server .. "sdk")
  test.call("onlr.exportAndroid")
  test.wait(0.3)
  check(read("out/Editor-android.apk") == "" and not read(server .. "log.txt"):find("GET /love%-android"),
    "an Android build without love-android downloads nothing")
  test.call("onlr.downloadAndroid")
  local androidSource = os.getenv("XDG_DATA_HOME") .. "/OpenECS/tools/io.github.omerfuyar.ONLR/data/android/11.5a/love-android/"
  for _ = 1, 100 do
    test.wait(0.1)
    if read(androidSource .. "app/build.gradle") ~= "" then
      break
    end
  end
  check(read(androidSource .. "love/src/jni/love/src/love.cpp") ~= "", "LÖVE's source is love-android's submodule")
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
  test.wait(2)
  check(read("out/Editor-android.apk") == "", "a shader that fails as GLSL ES refuses the Android build")
  local fade = read("fade.glsl")
  file = assert(io.open("fade.glsl", "wb"))
  file:write((fade:gsub("float one = 1;", "float one = 1.0;")))
  file:close()
  test.wait(0.5)
  test.call("onlr.exportAndroid")
  for _ = 1, 200 do
    test.wait(0.1)
    if read("out/Editor-android.apk") ~= "" then
      break
    end
  end
  local apk = read("out/Editor-android.apk")
  check(apk:find("task assembleEmbedNoRecordDebug", 1, true) and apk:find("java " .. here .. server .. "jdk\n", 1, true)
    and apk:find("sdk " .. here .. server .. "sdk\n", 1, true), "Gradle builds the debug .apk with the JDK and the SDK:\n" .. apk)
  check(apk:find("app.name_byte_array=69,100,105,116,111,114\n", 1, true) and apk:find("app.application_id=org.onlr.samples.editor\n", 1, true)
    and apk:find("app.orientation=fullUser\n", 1, true) and apk:find("app.version_code=100\n", 1, true)
    and apk:find("app.version_name=0.1.0\n", 1, true) and apk:find("# No need to modify anything past this line!", 1, true)
    and not apk:find("app.name=", 1, true), "gradle.properties holds the game's name, id, side and version:\n" .. apk)
  -- the stand-in's icon is the text love, whose cksum is 931631873 5: the build writes the window's icon in its place
  check(apk:find("game.love", 1, true) and not apk:find("931631873 5", 1, true), "the .love file is in the assets, and the icon is the window's")
  check(read("manifest.lua"):find('packageId = "org.onlr.samples.editor"', 1, true), "the first Android export keeps the package id")
  check(read("out/Editor.love") == "", "a build leaves only its own file, not the .love file that it is made from")
  -- the builds for the stores (DESIGN 14.3): a key that keytool makes, an .aab for Google Play of the variant that records the
  -- microphone, which the game's settings ask for, signed with jarsigner, and a release .apk aligned and signed with apksigner
  do
    local function waitFor(path)
      for _ = 1, 100 do
        test.wait(0.1)
        if read(path) ~= "" then
          break
        end
      end
      -- the file shows before its program ends, after which the next build may start
      test.wait(0.5)
      return read(path)
    end
    test.call("onlr.makeAndroidKey", here .. server .. "keys/short", "Ann", "five5")
    test.wait(0.5)
    check(read(server .. "keys/short.jks") == "", "a key's password needs 6 characters or more")
    test.call("onlr.makeAndroidKey", here .. server .. "keys/upload", 'Ann, "Studio"', "secret1")
    check(waitFor(server .. "keys/upload.jks") == 'key secret1 CN=Ann\\, \\"Studio\\"\n',
      "Make a key makes a .jks, whose certificate names the author:\n" .. read(server .. "keys/upload.jks"))
    test.call("onlr.makeAndroidKey", here .. server .. "keys/upload.jks", "Bob", "secret2")
    test.wait(0.5)
    check(read(server .. "keys/upload.jks"):find("secret1", 1, true), "a key is never written over")
    test.call("onlr.setManifest", "audio.mic", true)
    test.call("onlr.setSetting", "androidBuild", "play")
    test.call("onlr.exportAndroidSigned", "wrong1")
    test.wait(1)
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
  file = assert(io.open("fade.glsl", "wb"))
  file:write(fade)
  file:close()
  test.call("onlr.setManifest", "orientation", nil)
  test.call("onlr.setManifest", "window.icon", nil)
  test.call("onlr.setManifest", "android", nil)
  save()
  test.setSetting("onlr.jdk", nil)
  test.setSetting("onlr.androidSdk", nil)
  os.execute("kill $(cat " .. server .. "pid)")
  local windows = list("unzip -l out/Editor-windows-x86_64.zip")
  check(windows:find(" Editor/Editor.exe\n") and windows:find(" Editor/love.dll\n") and windows:find(" Editor/license.txt\n"),
    "the Windows build holds the game's executable, LÖVE's libraries and its license.txt:\n" .. windows)
  os.execute("cd out && unzip -q -o Editor-windows-x86_64.zip")
  check(list("unzip -l out/Editor/Editor.exe 2>&1"):find(" main.lua\n"), "the .love file is joined to the executable's end")
  do
    local function utf16(text)
      return (text:gsub(".", "%0\0"))
    end
    local built = read("out/Editor/Editor.exe")
    -- a detail's name and its value, with the name's end and the padding to four bytes between them
    local function detail(name, value)
      local key, text = utf16(name) .. "\0\0", utf16(value) .. "\0\0"
      return built:find(key .. text, 1, true) or built:find(key .. "\0\0" .. text, 1, true)
    end
    check(detail("ProductName", "Editor") and detail("ProductVersion", "0.1.0"),
      "the executable's details are the game's name and version")
    check(built:find(le(40, 4) .. le(256, 4) .. le(512, 4), 1, true) and built:find(le(40, 4) .. le(16, 4) .. le(32, 4), 1, true),
      "the executable's icon is the window's, from 16 to 256 pixels")
    -- Windows holds an icon's pixels as B, G, R, A, from the bottom row up: the yellow coin's middle, 255, 204, 26, is
    -- 26, 204, 255 there, so red and blue are not swapped (DESIGN 14.2)
    local icon16 = built:find(le(40, 4) .. le(16, 4) .. le(32, 4), 1, true)
    local b, g, r, a = built:byte(icon16 + 40 + (7 * 16 + 8) * 4, icon16 + 40 + (7 * 16 + 8) * 4 + 3)
    check(b < 64 and g > 160 and r > 224 and a == 255,
      ("the executable's icon is B, G, R, A, as Windows reads it: %s, %s, %s, %s"):format(b, g, r, a))
  end
  file = assert(io.open("manifest.lua", "wb"))
  file:write(manifest)
  file:close()
  test.wait(0.5)
  -- onlr.windowsRuntime may name the runtime's folder in double quotes and with spaces around, as Windows' Copy as path gives
  -- it: the export uses that folder, and downloads nothing (DESIGN 15.2)
  os.remove("out/Editor-windows-x86_64.zip")
  test.setSetting("onlr.windowsRuntime", '  "' .. runtimes .. '/11.5/windows-x86_64/love/" ')
  test.call("onlr.exportWindows")
  waitExport("exportWindows quoted runtime")
  test.setSetting("onlr.windowsRuntime", nil)
  check(list("unzip -l out/Editor-windows-x86_64.zip"):find(" Editor/love.dll\n"), "the export uses the runtime that the setting names in quotes")

  -- Clearing onlr.windowsRuntime to empty string disables the downloaded fallback instead of silently falling back.
  os.remove("out/Editor-windows-x86_64.zip")
  test.setSetting("onlr.windowsRuntime", "")
  test.call("onlr.exportWindows")
  test.wait(0.3)
  check(read("out/Editor-windows-x86_64.zip") == "", "cleared windowsRuntime exports nothing instead of falling back")
  test.setSetting("onlr.windowsRuntime", nil)

  -- Settings real defaults, Settings panel controls, and hidden internal flags.
  local envLove = os.getenv("LOVE")
  if envLove and envLove ~= "" then
    check(test.setting("onlr.love") == envLove, "onlr.love defaults to LOVE when set: " .. tostring(test.setting("onlr.love")))
  else
    check(tostring(test.setting("onlr.love")):find("runtimes/11.5/", 1, true) ~= nil, "onlr.love defaults to downloaded runtime")
  end
  check(tostring(test.setting("onlr.windowsRuntime")):find("windows-x86_64/love/", 1, true) ~= nil, "windowsRuntime defaults to runtime folder")
  check(tostring(test.setting("onlr.linuxRuntime")):find("linux-x86_64/love/", 1, true) ~= nil, "linuxRuntime defaults to runtime folder")
  check(tostring(test.setting("onlr.androidSdk")) ~= "", "androidSdk has non-empty default folder")
  check(type(test.setting("onlr.jdk")) == "string", "jdk setting has string folder default")
  for _, name in ipairs({ "onlr.love", "onlr.windowsRuntime", "onlr.linuxRuntime", "onlr.androidSdk", "onlr.jdk" }) do
    test.call("settings.show", name)
    test.wait()
    check(test.panel(panelOf(test, "settings.window")).test.selected == name, "Settings shows " .. name)
  end
  local okPlaying = pcall(test.call, "settings.show", "onlr.playing")
  local okPaused = pcall(test.call, "settings.show", "onlr.paused")
  check(not okPlaying and not okPaused, "settings.show rejects hidden playing and paused settings")
  test.misuses()
  test.call("ecs.layout.close")
  test.wait(0.1)
end

-- A new project's exclude starts with ONLR's files that a game never reads (DESIGN 3.2, 14.1): each package's ONLR.md and the
-- definitions of ---@meta, so its export holds the packages' code and none of them
local function newProjectTest(test)
  local made = assert(os.getenv("PWD"), "the test runs in a folder") .. "/../editor-fresh/"
  os.execute('rm -rf "' .. made .. '"')
  check(test.call("onlr.create", made, { name = "Fresh", packages = { "flux", "bump" } }), "a new project is made")
  local manifest = read(made .. "manifest.lua")
  for _, line in ipairs({ '"packages/**/ONLR.md"', '"packages/onlr/library/formats.lua"', '"packages/bump/bump.lua"',
    '"packages/onlr/library/push/definitions.lua"' }) do
    check(manifest:find(line, 1, true), "the new project's exclude holds " .. line .. ":\n" .. manifest)
  end
  check(not manifest:find('"packages/onlr/library/component.lua"', 1, true), "the engine's code is not left out")
  test.call("onlr.setSetting", "exportFolder", "out")
  test.call("onlr.exportLove")
  for _ = 1, 300 do
    test.wait(0.1)
    if not test.panel(panelOf(test, "onlr.export")).test.busy then
      break
    end
  end
  local list = assert(io.popen('unzip -l "' .. made .. 'out/Fresh.love"')):read("a")
  -- the engine's screen, and push's code and licence, which it wraps, are in every export (DESIGN 11.10)
  check(list:find(" packages/onlr/components/screen.lua\n", 1, true) and list:find(" packages/onlr/library/push/push.lua\n", 1, true)
    and list:find(" packages/onlr/library/push/LICENSE.txt\n", 1, true) and list:find(" packages/bump/init.lua\n", 1, true)
    and list:find(" packages/onlr/library/component.lua\n", 1, true), "the export holds the packages' code:\n" .. list)
  check(not list:find("ONLR.md", 1, true) and not list:find("formats.lua", 1, true) and not list:find("definitions.lua", 1, true)
    and not list:find(" packages/bump/bump.lua\n", 1, true), "and none of ONLR's files that a game never reads:\n" .. list)
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    exportTest(test)
    newProjectTest(test)
    help.noFault(test)
  end,
}
