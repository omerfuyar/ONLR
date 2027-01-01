-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
-- Export (DESIGN 14): the Export panel, the .love file, and the Linux and Windows builds from runtimes that the test serves itself. The
-- Android build is in editortest_android.lua.
local help = dofile("editorhelp.lua")
local exporthelp = dofile("exporthelp.lua")
local read, check, panelOf, le, smallestExe = help.read, help.check, help.panelOf, help.le, help.smallestExe

local isWindows = package.config:sub(1, 1) == "\\"

-- Whether the runners' LÖVE is a whole runtime, which holds what a build needs beside its executable (DESIGN 15.2).
local function ownRuntime()
  local love = assert(os.getenv("LOVE"), "LOVE names LÖVE")
  if isWindows then
    return help.exists(love:gsub("[^/\\]*$", "") .. "love.dll")
  end
  local pipe = assert(io.popen('dirname "$(readlink -f "$(command -v "$LOVE")")"'))
  local folder = pipe:read("l")
  pipe:close()
  return help.exists(folder .. "/bin/love")
end

local function exportTest(test)
  local function listZip(path)
    return exporthelp.listZip(test, path)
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

  local function waitExport(what)
    return exporthelp.finish(test, what)
  end

  -- the .love file is a zip archive of the project, without what starts with a dot and without the export's folder
  test.call("onlr.exportLove")
  local loveState = waitExport("exportLove")
  check(loveState.status:find("Wrote ", 1, true) == 1, "exportLove reports status: " .. tostring(loveState.status))
  -- its line in the console shows the file where it lies, and a problem's opens the Export panel (DESIGN 14.4)
  local function linkOf(text)
    for _, entry in ipairs(test.call("console.entries")) do
      if entry.source == "export" and entry.text:find(text, 1, true) then
        return entry.links and entry.links[1] or nil
      end
    end
  end
  local wrote = linkOf("Wrote ")
  check(wrote and wrote.text == "Show in file manager" and wrote.tooltip == loveState.status:sub(#"Wrote " + 1),
    "Wrote leads to the file: " .. tostring(wrote and wrote.tooltip))
  check(read("out/Editor.love.part") == "", "no leftover .part file after .love export")
  local love = listZip("out/Editor.love")
  check(love:find(" main.lua\n") and love:find(" nodes/start.lua\n") and love:find(" packages/onlr/init.lua\n"), "the .love file holds the project:\n" .. love)
  check(not love:find("%.onlr") and not love:find("%d   out/"), "without .onlr/ and the export's folder")
  -- a project of no graphs leaves the graph compiler out, and no project holds the editor's annotations.lua (DESIGN 14.1)
  check(not love:find("packages/onlr/library/graph.lua", 1, true) and not love:find("packages/onlr/library/wires.lua", 1, true)
    and not love:find("packages/onlr/library/blocks/", 1, true) and love:find(" packages/onlr/library/component.lua\n")
    and not love:find("annotations.lua", 1, true), "without the graph compiler:\n" .. love)
  -- with a graph, the export holds the compiler, and none holds the script templates (DESIGN 13.7), a package's parts (DESIGN 13.16), or what an AI
  -- agent reads (DESIGN 13.15)
  test.call("onlr.newGraph", "ira-scripts/kept.lua")
  help.makeFolder(test, "templates")
  help.write("templates/enemy.lua", "return {}\n")
  help.makeFolder(test, "packages/demo/parts")
  help.write("packages/demo/parts/door.lua", 'return { format = 1, id = "d00r00", name = "Door" }\n')
  help.write("AGENTS.md", "# Our game\n")
  test.wait(0.3)
  test.call("onlr.exportLove")
  waitExport("exportLove with graph")
  love = listZip("out/Editor.love")
  check(love:find(" ira-scripts/kept.lua\n", 1, true) and love:find(" packages/onlr/library/graph.lua\n", 1, true)
    and love:find(" packages/onlr/library/wires.lua\n", 1, true) and love:find(" packages/onlr/library/blocks/math.lua\n", 1, true),
    "a project of a graph holds the compiler:\n" .. love)
  check(not love:find(" templates/", 1, true) and not love:find("AGENTS.md", 1, true), "without the script templates and AGENTS.md:\n" .. love)
  check(not love:find("packages/demo/parts/", 1, true), "without the parts of a package:\n" .. love)
  help.remove(test, "templates")
  help.remove(test, "packages/demo")
  os.remove("AGENTS.md")
  -- an export asked from outside goes where the call says, holds neither that folder nor the one of the panel, and leaves the panel's as it is
  local other = help.act(test, "exportGame", "love", { folder = "builds" })
  check(other.ok and other.result == help.here(test) .. "builds/Editor.love", "an export from outside gives its file: " .. tostring(other.result or other.error))
  other = help.act(test, "exportGame", "love", { folder = "builds" })
  love = listZip("builds/Editor.love")
  check(other.ok and love:find(" main.lua\n") and not love:find("%d   out/") and not love:find("%d   builds/"), "without the exports before it:\n" .. love)
  check(help.act(test, "exportGame", "love", { to = "builds" }).error:find("The options are folder and format", 1, true), "an option that is none is told")
  help.remove(test, "builds")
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
  love = listZip("out/Editor.love")
  check(love:find(" main.lua\n") and not love:find("%d   out/"), "./out is left out as out is:\n" .. love)
  -- the project's own folder is refused, since each export would hold the ones before it (typing "." normalizes to empty)
  exportTo(".")
  test.call("onlr.exportLove")
  local emptyRefused = waitExport("exportLove to .")
  check(read("Editor.love") == "", "no export into the project's own folder")
  check(emptyRefused.status:find("Choose the folder", 1, true) ~= nil, "empty folder status shown: " .. tostring(emptyRefused.status))
  exportTo((help.here(test):gsub("/$", "")))
  test.call("onlr.exportLove")
  local refused = waitExport("exportLove to project folder")
  check(read("Editor.love") == "", "no export into the project's own full path")
  local problem = linkOf("cannot be the project's own folder")
  check(problem and problem.text == "Open Export", "a problem of the export leads to the Export panel")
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
    local bigList = listZip("out/Editor.love")
    check(bigList:find("4194304", 1, true) and bigList:find(" big.bin\n", 1, true), "large streamed file is whole in zip:\n" .. bigList)
    -- a program has the last export open: Windows refuses to replace it, and the panel says why; Linux replaces it
    local before = read("out/Editor.love")
    local held = assert(io.open("out/Editor.love", "rb"))
    test.call("onlr.exportLove")
    local heldState = waitExport("exportLove over an open file")
    held:close()
    if jit.os == "Windows" then
      check(heldState.status:find("Editor.love is open in another program. Close it there, and export again.", 1, true) ~= nil,
        "the export says that the last one is open: " .. tostring(heldState.status))
      check(read("out/Editor.love") == before and read("out/Editor.love.part") == "", "the last export stays whole, with no .part file beside it")
    else
      check(heldState.status:find("Wrote ", 1, true) == 1, "an open file is replaced: " .. tostring(heldState.status))
    end
    -- a file that is marked as read-only is refused at once, and is no program's
    if jit.os == "Windows" then
      os.execute('attrib +R "out\\Editor.love"')
      test.call("onlr.exportLove")
      local marked = waitExport("exportLove over a read-only file")
      check(marked.status:find("Editor.love is marked as read-only.", 1, true) ~= nil, "the export says why: " .. tostring(marked.status))
      os.execute('attrib -R "out\\Editor.love"')
    end
    -- a program has the new file open, as a virus scanner has: the export waits for it, and says so
    if jit.os == "Windows" then
      -- open before the export, which writes it as it is, since an export may be done before a test finds its new file
      local part = assert(io.open("out/Editor.love.part", "wb"))
      test.call("onlr.exportLove")
      check(help.waitUntil(test, function()
        return tostring(test.panel(panelOf(test, "onlr.export")).test.line):find("Another program reads Editor.love", 1, true) ~= nil
      end, 20), "the panel says what the export waits for: " .. tostring(test.panel(panelOf(test, "onlr.export")).test.line))
      part:close()
      local waited = waitExport("exportLove over a scanned file")
      check(waited.status:find("Wrote ", 1, true) == 1, "the export goes on once the file is closed: " .. tostring(waited.status))
      -- a program that starts while the export writes does not get its file, which it would keep open: these run while hold.txt is there
      help.write("hold.txt", "")
      test.call("onlr.exportLove")
      local started = 0
      while started < 5 or started < 40 and test.panel(panelOf(test, "onlr.export")).test.busy do
        started = started + 1
        test.call("process.launch", { "cmd", "/c", "for /l %i in (1,1,100) do @if exist hold.txt ping -n 2 127.0.0.1 >nul" }, help.here(test), {})
        test.wait()
      end
      local beside = waitExport("exportLove while programs start")
      os.remove("hold.txt")
      check(beside.status:find("Wrote ", 1, true) == 1, "an export goes on beside programs that start: " .. tostring(beside.status))
    end
    -- a file that is read is checked against its checksum
    check(#(test.call("compress.zip.read", help.full(test, "out/Editor.love"), "big.bin") or "") == 4194304, "the large file reads whole from the zip")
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
  love = listZip("out/Editor.love")
  check(not love:find(" images/") and not love:find(" nodes/outer.lua\n") and love:find(" nodes/start.lua\n")
    and love:find(" components/thing.lua\n"), "exclude's patterns:\n" .. love)
  file = assert(io.open("manifest.lua", "wb"))
  file:write(manifest)
  file:close()
  test.wait(0.5)

  -- LÖVE's runtimes are downloaded from a server of the test's own, which ONLR_RUNTIMES names in place of LÖVE's releases
  -- (DESIGN 15.2, 16): small runtimes that hold files of LÖVE's names, a .zip for Windows and a .tar.gz for Linux, whose AppRun
  -- and bin/love are executable, served on this computer, with their hashes. Nothing is kept of an earlier run.
  local server = exporthelp.serverFolder(test)
  -- the runtimes are in the tool's data folder, in OpenECS's folder in the test's home (OpenECS DESIGN 16, 17.5)
  local runtimes = assert(tostring(test.setting("onlr.windowsRuntime")):gsub("\\", "/"):match("^(.*/runtimes/)"), "the runtimes' folder")
  help.remove(test, runtimes)
  exporthelp.writeTar(test, server .. "love-linux.tar.gz", {
    { name = "love-11.5-linux-x86_64/AppRun", data = "AppRun\n", executable = true },
    { name = "love-11.5-linux-x86_64/bin/love", data = "bin/love\n", executable = true },
    { name = "love-11.5-linux-x86_64/license.txt", data = "license.txt\n" },
    { name = "love-11.5-linux-x86_64/love.desktop", data = "[Desktop Entry]\nName=LOVE\n" },
    { name = "love-11.5-linux-x86_64/love.svg", data = "<svg>love</svg>\n" },
    { name = "love-11.5-linux-x86_64/share/applications/love.desktop", data = "[Desktop Entry]\nName=LOVE\n" },
    { name = "love-11.5-linux-x86_64/share/pixmaps/love.svg", data = "<svg>love</svg>\n" },
  })
  local fakeAppImageRuntime = "\127ELF" .. ("APPIMAGE_STUB_"):rep(8)
  help.write(server .. "appimage-runtime", fakeAppImageRuntime)
  -- love.exe is the smallest executable of Windows, of one section and no resources, whose icon and details the export
  -- writes (DESIGN 14.2)
  assert(test.call("compress.zip.write", help.full(test, server .. "win.zip"), {
    { name = "love-11.5-win64/love.exe", data = smallestExe() },
    { name = "love-11.5-win64/love.dll", data = "love.dll\n" },
    { name = "love-11.5-win64/license.txt", data = "license.txt\n" },
  }, 0))
  local stopServer = exporthelp.serve(test, server, {
    ["windows-x86_64"] = { url = "win.zip", file = "win.zip", inside = "love-11.5-win64/" },
    ["linux-x86_64"] = { url = "love-linux.tar.gz", file = "love-linux.tar.gz", inside = "love-11.5-linux-x86_64/" },
    ["appimage-x86_64"] = { url = "appimage-runtime", file = "appimage-runtime", size = #fakeAppImageRuntime },
  })
  local function served(file)
    local text = "\n" .. read(server .. "log.txt")
    return select(2, text:gsub("\nGET /" .. file:gsub("%p", "%%%0"), ""))
  end
  -- Runs a build's game, from a folder of its own, until its marker writes that it played.
  local function plays(program, folder)
    help.makeFolder(test, folder)
    local started = assert(test.call("process.start", { help.full(test, program) }, help.full(test, folder), {}))
    local played = help.waitUntil(test, function()
      return read(folder .. "played.txt") == "Start"
    end, 20)
    test.call("process.kill", started, true)
    return played
  end

  -- the build for the editor's own system is made from the runners' LÖVE when that is a whole runtime, as LOVE is in the checks: LÖVE's
  -- unpacked AppImage or ONLR's unpacked runtime on Linux, whose launcher runs the game, and LÖVE's own folder on Windows. Any other
  -- runtime is downloaded, and the build holds its files (DESIGN 15.2, 16)
  local own = ownRuntime()
  -- the Linux build defaults to .AppImage (Format dropdown under Settings, DESIGN 14.2, 14.4) and supports .tar.gz too.
  -- Neither downloads its runtime by itself: downloads come only from their buttons in the Export panel.
  local ownLinux = own and not isWindows
  test.call("onlr.setSetting", "linuxFormat", "targz")
  if not ownLinux then
    test.call("onlr.exportLinux")
    test.wait(0.3)
    check(not help.exists("out/Editor-linux-x86_64.tar.gz") and served("love-linux.tar.gz") == 0, "a Linux build without its runtime downloads nothing")
    test.call("onlr.downloadLinuxRuntime")
    check(help.waitUntil(test, function()
      return help.exists(runtimes .. "11.5/linux-x86_64/love/bin/love")
    end, 10), "the Linux runtime is downloaded")
    if not isWindows then
      for _, name in ipairs({ "AppRun", "bin/love" }) do
        check(os.execute(('[ -x "%s11.5/linux-x86_64/love/%s" ]'):format(runtimes, name)) == true, "the downloaded runtime's " .. name .. " keeps its mark that lets it run")
      end
    end
  end
  os.remove("out/Editor.love")
  test.call("onlr.exportLinux")
  local linuxState = waitExport("exportLinux tar.gz without icon")
  check(linuxState.status:find("Wrote ", 1, true) == 1, "exportLinux reports status: " .. tostring(linuxState.status))
  check(read("out/Editor.love.tmp") == "" and read("out/Editor-linux-x86_64.tar.gz.part") == "", "no temp files left after Linux export")
  do
    -- the marks that let the build's programs run are the export's own, so a build made on Windows has them too
    local linux, names = {}, {}
    for i, file in ipairs(exporthelp.readTar(test, "out/Editor-linux-x86_64.tar.gz")) do
      linux[file.name], names[i] = file, file.name
    end
    check(linux["Editor/Editor"] and linux["Editor/bin/love"] and linux["Editor/license.txt"] and linux["Editor/Editor.desktop"],
      "the Linux .tar.gz holds LÖVE's files and the game's .desktop:\n" .. table.concat(names, "\n"))
    check(not linux["Editor/love.desktop"] and not linux["Editor/share/applications/love.desktop"] and not linux["Editor/share/pixmaps/love.svg"],
      "the Linux .tar.gz strips LÖVE's stock .desktop and pixmap")
    check(linux["Editor/Editor.desktop"].data:find("Name=Editor\n", 1, true) ~= nil
      and linux["Editor/Editor.desktop"].data:find("Exec=Editor\n", 1, true) ~= nil,
      "the Linux .tar.gz .desktop names the game")
    check(linux["Editor/Editor"].executable and linux["Editor/bin/love"].executable and not linux["Editor/license.txt"].executable,
      "the Linux build's launcher and LÖVE can run")
  end
  if ownLinux then
    os.execute("mkdir -p out/linux && tar -xzf out/Editor-linux-x86_64.tar.gz -C out/linux")
    check(plays("out/linux/Editor/Editor", "out/linux-played/"), "the Linux build runs the game")
  end

  -- With window.icon set, both Linux .tar.gz and Linux .AppImage embed the 256x256 PNG icon and <name>.desktop (DESIGN 14.2).
  manifest = read("manifest.lua")
  file = assert(io.open("manifest.lua", "wb"))
  file:write((manifest:gsub("\n  window = {", '\n  window = {\n    icon = "images/coin.png",', 1)))
  file:close()
  test.wait(0.5)

  -- Linux .tar.gz with custom icon replaces love.svg with Editor.png and points Editor.desktop at Icon=Editor.
  os.remove("out/Editor-linux-x86_64.tar.gz")
  test.call("onlr.exportLinux")
  waitExport("exportLinux tar.gz with icon")
  do
    local linux = {}
    for _, entry in ipairs(exporthelp.readTar(test, "out/Editor-linux-x86_64.tar.gz")) do
      linux[entry.name] = entry
    end
    check(linux["Editor/Editor.png"] and linux["Editor/Editor.png"].data:sub(1, 4) == "\137PNG",
      "the Linux .tar.gz holds the game's icon as a PNG")
    check(not linux["Editor/love.svg"], "custom icon replaces LÖVE's stock love.svg in .tar.gz")
    check(linux["Editor/Editor.desktop"] and linux["Editor/Editor.desktop"].data:find("Icon=Editor\n", 1, true) ~= nil,
      "the Linux .tar.gz .desktop points at Icon=Editor")
    check(linux["Editor/README.txt"]
      and linux["Editor/README.txt"].data:find("./Editor", 1, true) ~= nil
      and linux["Editor/README.txt"].data:find("Editor.desktop", 1, true) ~= nil,
      "the Linux .tar.gz holds README.txt explaining how to run the game and install Editor.desktop")
  end

  -- Linux .AppImage (default format): refuses without AppImage runtime, downloads once, then writes ELF stub + SquashFS 4.0.
  test.call("onlr.setSetting", "linuxFormat", "appimage")
  test.call("onlr.exportLinux")
  test.wait(0.3)
  check(not help.exists("out/Editor-linux-x86_64.AppImage") and served("appimage-runtime") == 0,
    "a Linux AppImage build without its runtime downloads nothing")
  test.call("onlr.downloadAppImageRuntime")
  test.call("onlr.downloadAppImageRuntime")
  check(help.waitUntil(test, function()
    return help.exists(runtimes .. "appimage/runtime-x86_64")
  end, 10), "the AppImage runtime is downloaded")
  check(served("appimage-runtime") == 1, "two clicks of Download download the AppImage runtime once, not " .. served("appimage-runtime") .. " times")
  test.call("onlr.exportLinux")
  local appImageState = waitExport("exportLinux AppImage")
  check(appImageState.status:find("Wrote ", 1, true) == 1, "exportLinux AppImage reports status: " .. tostring(appImageState.status))
  check(read("out/Editor.love.tmp") == "" and read("out/Editor-linux-x86_64.AppImage.part") == "", "no temp files left after AppImage export")
  if not isWindows then
    check(os.execute('[ -x "out/Editor-linux-x86_64.AppImage" ]') == true, "the exported .AppImage is marked executable")
  end
  do
    local bytes = read("out/Editor-linux-x86_64.AppImage")
    check(bytes:sub(1, #fakeAppImageRuntime) == fakeAppImageRuntime, "the .AppImage starts with the AppImage runtime stub")
    local sqfs = exporthelp.readSquashfs(bytes, #fakeAppImageRuntime)
    check(sqfs["AppRun"] and sqfs["AppRun"].executable, "the .AppImage holds executable AppRun")
    check(sqfs["bin/love"] and sqfs["bin/love"].executable and sqfs["bin/love"].data:find("main.lua", 1, true) ~= nil,
      "the .AppImage holds executable bin/love with the .love archive fused to its end")
    check(sqfs["license.txt"] and not sqfs["license.txt"].executable, "the .AppImage holds license.txt")
    check(sqfs["Editor.png"] and sqfs["Editor.png"].data:sub(1, 4) == "\137PNG", "the .AppImage holds Editor.png")
    check(sqfs[".DirIcon"] and sqfs[".DirIcon"].kind == "symlink" and sqfs[".DirIcon"].target == "Editor.png",
      "the .AppImage links .DirIcon to Editor.png")
    check(sqfs["Editor.desktop"] and sqfs["Editor.desktop"].data:find("Name=Editor\n", 1, true) ~= nil
      and sqfs["Editor.desktop"].data:find("Icon=Editor\n", 1, true) ~= nil,
      "the .AppImage holds Editor.desktop with game name and icon")
    check(not sqfs["love.desktop"] and not sqfs["love.svg"] and not sqfs["share/applications/love.desktop"]
      and not sqfs["share/pixmaps/love.svg"], "the .AppImage strips LÖVE's stock desktop and icon files")
    check(not sqfs["README.txt"], "the .AppImage does not include the .tar.gz README.txt")
  end
  -- Clearing onlr.appimageRuntime disables fallback, and a quoted path works as with other runtime settings.
  os.remove("out/Editor-linux-x86_64.AppImage")
  test.setSetting("onlr.appimageRuntime", "")
  test.call("onlr.exportLinux")
  test.wait(0.3)
  check(read("out/Editor-linux-x86_64.AppImage") == "", "cleared appimageRuntime exports nothing instead of falling back")
  test.setSetting("onlr.appimageRuntime", ' "' .. runtimes .. 'appimage/runtime-x86_64" ')
  test.call("onlr.exportLinux")
  waitExport("exportLinux AppImage quoted runtime")
  check(read("out/Editor-linux-x86_64.AppImage"):sub(1, 4) == "\127ELF", "quoted appimageRuntime exports .AppImage")
  test.setSetting("onlr.appimageRuntime", nil)

  -- the Windows build is made from LÖVE's runtime, which its button downloads and checks against the hash that ONLR knows. What
  -- an unpack that was cut short left is taken away; two clicks while it downloads wait for one download
  -- the build's executable shows the window's icon, and the game's name and version
  local ownWindows = own and isWindows
  if not ownWindows then
    help.makeFolder(test, runtimes .. "11.5/windows-x86_64/unpacking/love-11.5-win64")
    help.write(runtimes .. "11.5/windows-x86_64/unpacking/love-11.5-win64/love.exe", "cut")
    test.call("onlr.exportWindows")
    test.wait(0.3)
    check(not help.exists("out/Editor-windows-x86_64.zip") and served("win.zip") == 0, "a Windows build without its runtime downloads nothing")
    test.call("onlr.downloadWindowsRuntime")
    test.call("onlr.downloadWindowsRuntime")
    local function kept()
      local names = {}
      for i, entry in ipairs(test.call("fs.list", runtimes .. "11.5/windows-x86_64", "") or {}) do
        names[i] = entry.name
      end
      return table.concat(names, " ")
    end
    help.waitUntil(test, function()
      return kept() == "love"
    end, 30)
    check(kept() == "love", "the runtime is kept whole, and nothing else: " .. kept())
    check(served("win.zip") == 1, "two clicks of Download download the Windows runtime once, not " .. served("win.zip") .. " times")
  end
  test.call("onlr.exportWindows")
  local winState = waitExport("exportWindows")
  check(winState.status:find("Wrote ", 1, true) == 1, "exportWindows reports status: " .. tostring(winState.status))
  check(read("out/Editor.love.tmp") == "" and read("out/Editor-windows-x86_64.zip.part") == "", "no temp files left after Windows export")
  stopServer()
  local windows = listZip("out/Editor-windows-x86_64.zip")
  check(windows:find(" Editor/Editor.exe\n") and windows:find(" Editor/love.dll\n") and windows:find(" Editor/license.txt\n"),
    "the Windows build holds the game's executable, LÖVE's libraries and its license.txt:\n" .. windows)
  assert(test.call("compress.zip.extract", help.full(test, "out/Editor-windows-x86_64.zip"), help.full(test, "out")))
  check(listZip("out/Editor/Editor.exe"):find(" main.lua\n"), "the .love file is joined to the executable's end")
  if ownWindows then
    check(plays("out/Editor/Editor.exe", "out/windows-played/"), "the Windows build runs the game")
  end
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
    -- the bytes of LÖVE's own icons stay in the file, where nothing shows them, so each of 16 pixels is looked at
    local start, middles, coin = le(40, 4) .. le(16, 4) .. le(32, 4), {}, false
    local at = built:find(start, 1, true)
    while at do
      local b, g, r, a = built:byte(at + 40 + (7 * 16 + 8) * 4, at + 40 + (7 * 16 + 8) * 4 + 3)
      middles[#middles + 1] = ("%s, %s, %s, %s"):format(b, g, r, a)
      coin = coin or (b and a and b < 64 and g > 160 and r > 224 and a == 255) or false
      at = built:find(start, at + 1, true)
    end
    check(coin, "the executable's icon is B, G, R, A, as Windows reads it: " .. table.concat(middles, "; "))
  end
  file = assert(io.open("manifest.lua", "wb"))
  file:write(manifest)
  file:close()
  test.wait(0.5)
  -- onlr.windowsRuntime may name the runtime's folder in double quotes and with spaces around, as Windows' Copy as path gives
  -- it: the export uses that folder, and downloads nothing (DESIGN 15.2)
  os.remove("out/Editor-windows-x86_64.zip")
  local folder = ownWindows and os.getenv("LOVE"):gsub("[^/\\]*$", "") or runtimes .. "11.5/windows-x86_64/love/"
  test.setSetting("onlr.windowsRuntime", '  "' .. folder .. '" ')
  test.call("onlr.exportWindows")
  waitExport("exportWindows quoted runtime")
  test.setSetting("onlr.windowsRuntime", nil)
  check(listZip("out/Editor-windows-x86_64.zip"):find(" Editor/love.dll\n"), "the export uses the runtime that the setting names in quotes")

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
  check(tostring(test.setting("onlr.appimageRuntime")):find("runtimes/appimage/runtime-x86_64", 1, true) ~= nil, "appimageRuntime defaults to runtime file")
  check(tostring(test.setting("onlr.androidSdk")) ~= "", "androidSdk has non-empty default folder")
  check(type(test.setting("onlr.jdk")) == "string", "jdk setting has string folder default")
  for _, name in ipairs({ "onlr.love", "onlr.windowsRuntime", "onlr.linuxRuntime", "onlr.appimageRuntime", "onlr.androidSdk", "onlr.jdk" }) do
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
  local made = help.here(test):gsub("[^/]*/$", "") .. "editor-fresh/"
  help.remove(test, made)
  check(test.call("onlr.create", made, { name = "Fresh", packages = { "flux", "bump" } }), "a new project is made")
  local manifest = read(made .. "manifest.lua")
  for _, line in ipairs({ '"packages/**/ONLR.md"', '"packages/onlr/library/formats.lua"', '"packages/bump/bump.lua"',
    '"packages/onlr/library/push/definitions.lua"' }) do
    check(manifest:find(line, 1, true), "the new project's exclude holds " .. line .. ":\n" .. manifest)
  end
  check(not manifest:find('"packages/onlr/library/component.lua"', 1, true), "the engine's code is not left out")
  test.call("onlr.setSetting", "exportFolder", "out")
  test.call("onlr.exportLove")
  local status = tostring(exporthelp.finish(test, "the new project's export").status)
  check(status:find("Wrote ", 1, true) == 1, "the new project is exported: " .. status)
  local list = exporthelp.listZip(test, made .. "out/Fresh.love")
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
