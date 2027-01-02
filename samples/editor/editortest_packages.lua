-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
-- Packages panel (DESIGN 11.2, 13.11): dynamic require(...) detection and manual remote update checking / downloading for user packages.
local help = dofile("editorhelp.lua")
local exporthelp = dofile("exporthelp.lua")
local read, check, waitUntil = help.read, help.check, help.waitUntil

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    -- Remove test harness files copied into the temporary project so script scans see only the project's own scripts.
    for _, entry in ipairs(test.call("fs.list", help.here(test), "")) do
      if entry.name:match("^editor.*%.lua$") or entry.name == "exporthelp.lua" then
        help.remove(test, entry.name)
      end
    end
    help.ready(test)
    help.settle(test)

    local function shown(kind)
      for _, panel in ipairs(test.panels()) do
        if panel.type == kind and pcall(test.rect, panel.id) then
          return panel.id
        end
      end
    end

    -- 1. Dynamic require(...) detection (DESIGN 13.11)
    test.call("onlr.showPackages")
    local packagesId
    check(waitUntil(test, function()
      packagesId = shown("onlr.packages")
      return packagesId ~= nil and test.panel(packagesId).test.rects.checkUpdates ~= nil
    end), "Packages panel opens")

    local function state()
      return test.panel(packagesId).test
    end
    local FIXED = { all = true, none = true, apply = true, cancel = true, showUses = true, checkUpdates = true, showDynamic = true }
    local function click(id)
      local p = test.rect(packagesId)
      local r = assert(state().rects[id], "Packages panel shows " .. id)
      if not FIXED[id] then
        local sc = assert(state().rects.packages, "Packages scroll area")
        local tries = 0
        while (r.y + r.height > sc.y + sc.height - 4 or r.y < sc.y + 4) and tries < 30 do
          local dir = r.y < sc.y + 4 and 1 or -1
          test.wheel(p.x + sc.x + sc.width / 2, p.y + sc.y + sc.height / 2, dir)
          test.wait(0.05)
          r = assert(state().rects[id], "Packages panel shows " .. id)
          tries = tries + 1
        end
      end
      test.click(p.x + r.x + r.width / 2, p.y + r.y + r.height / 2)
    end

    check(#state().dynamicRequires == 0 and state().rects.showDynamic == nil,
      "no dynamic require warning before dynamic scripts exist")

    -- Without a chosen package, the details prompt stays compact instead of reserving 230 px (DESIGN 13.11).
    local emptyScroll = assert(state().rects.chosenScroll, "Packages panel shows details prompt")
    local emptyList = assert(state().rects.packages, "Packages panel shows list")
    check(emptyScroll.height < 60, "unselected Packages details prompt is compact, not " .. tostring(emptyScroll.height))
    test.screenshot("packages-unselected.png")
    do
      local tick = assert(state().rects["tick:particles"], "Packages panel lists particles")
      local p = test.rect(packagesId)
      test.click(p.x + tick.x + tick.width + 40, p.y + tick.y + tick.height / 2)
      check(waitUntil(test, function()
        return state().chosen == "particles" and state().rects.chosenScroll and state().rects.chosenScroll.height >= 200
      end), "choosing a package expands details scroll area")
      check(state().rects.packages.height < emptyList.height - 100, "list gives room to details only while a package is chosen")
      test.screenshot("packages-selected.png")
    end

    help.write("components/loader.lua", [[
-- require(commented_out)
local note = "require(in_a_string)"
local onlr = require("onlr")
local ok = require 'bump'
local obj = { require = function(x) return x end }
local Loader = {}
function Loader:load()
  local a = obj.require(note)
  local b = obj:require(note)
  local m1 = require(self.name)
  local m2 = require("packages." .. self.name)
  return onlr, ok, a, b, m1, m2
end
return Loader
]])
    check(waitUntil(test, function()
      return #state().dynamicRequires == 2 and state().rects.showDynamic ~= nil
    end), "dynamic require(...) scanner flags only real non-literal calls, skipping comments, strings, literals, and .require/:require")

    local dyn = state().dynamicRequires
    check(dyn[1].file == "components/loader.lua" and dyn[1].line == 10
      and dyn[2].file == "components/loader.lua" and dyn[2].line == 11,
      ("dynamic require lines match: %s:%s and %s:%s"):format(
        tostring(dyn[1].file), tostring(dyn[1].line), tostring(dyn[2].file), tostring(dyn[2].line)))

    click("showDynamic")
    check(waitUntil(test, function()
      return test.menu() ~= nil
    end, 4), "Show button opens dynamic require menu")
    local labels = {}
    for _, item in ipairs(test.menu() or {}) do
      labels[#labels + 1] = item.label
    end
    test.match(labels, { "components/loader.lua", "line 10", "line 11" },
      "dynamic require menu lists file heading and exact lines")
    test.key("Escape")

    -- Remove confirmation dialog includes the dynamic require reminder while dynamic scripts exist.
    check(test.call("onlr.addPackage", "binser"), "add binser to test Remove confirmation reminder")
    check(waitUntil(test, function()
      for _, e in ipairs(test.call("onlr.packages")) do
        if e.name == "binser" and e.theirs ~= nil then
          return true
        end
      end
    end), "binser is in the project")
    click("none")
    check(waitUntil(test, function()
      return state().want.binser == false
    end), "None unticks unused binser")
    click("apply")
    check(waitUntil(test, function()
      return test.dialog() ~= nil
    end, 4), "Remove packages asks confirmation")
    check(test.dialog().message:find("dynamically", 1, true) ~= nil,
      "Remove dialog warns about dynamic require(...): " .. tostring(test.dialog().message))
    test.key("Escape")
    check(waitUntil(test, function()
      return test.dialog() == nil
    end, 4), "Escape cancels Remove confirmation")
    click("cancel")
    check(test.call("onlr.removePackage", "binser"), "remove binser cleanly")

    -- A manifest that a person wrote in keeps its text until a save, which asks (DESIGN 4.2, 11.2)
    local plain = read("manifest.lua")
    local noted = plain:gsub("return {", "return { -- the team's own", 1)
    help.write("manifest.lua", noted)
    help.settle(test)
    check(test.call("onlr.addPackage", "binser"), "a package is added to a project whose manifest holds a note")
    check(read("manifest.lua") == noted and test.call("onlr.text", "manifest.lua"):find("binser = {", 1, true) ~= nil,
      "the file keeps its note, and the editor holds the package's entry as a change")
    test.key("Ctrl+S")
    check(waitUntil(test, function() return test.dialog() ~= nil end, 4), "the save asks")
    test.match(test.dialog(), { title = "Save manifest.lua", buttons = { "Replace", "Keep the file" } }, "the question")
    test.key("Escape")
    check(waitUntil(test, function() return test.dialog() == nil end, 4) and read("manifest.lua") == noted, "Keep the file writes nothing")
    check(test.call("onlr.removePackage", "binser") and #test.call("onlr.unsavedFiles") == 0, "without the package, nothing waits for a save")
    help.write("manifest.lua", plain)
    help.settle(test)

    os.remove("components/loader.lua")
    check(waitUntil(test, function()
      return #state().dynamicRequires == 0 and state().rects.showDynamic == nil
    end), "removing dynamic require script clears warning")

    -- 2. What a package's source offers (DESIGN 11.2): the version of a repository's latest release is its tag, whatever the manifest at the
    -- branch's head says, whose checksum is that archive's only for the same version.
    local source = dofile("../../../../plugins/onlr/packagesource.lua")
    local function offered(version, tag, asset)
      local manifest = source.ofManifest({ version = version, sha256 = "abc", inside = "lib" }, "https://raw.githubusercontent.com/me/lib/HEAD/manifest.lua")
      local offer = source.ofRelease({ tag_name = tag, zipball_url = "https://api.github.com/zipball/" .. tag, html_url = "https://github.com/me/lib/releases",
        assets = { { browser_download_url = "https://github.com/me/notes.txt" }, asset and { browser_download_url = asset } or nil } }, manifest)
      return ("%s %s %s %s"):format(offer.version, offer.archive, tostring(offer.sha256), tostring(offer.inside))
    end
    check(offered("1.0.0", "v1.1.0", "https://github.com/me/lib.zip") == "1.1.0 https://github.com/me/lib.zip nil lib",
      "a newer release has no checksum of an older manifest's: " .. offered("1.0.0", "v1.1.0", "https://github.com/me/lib.zip"))
    check(offered("1.2.0", "v1.1.0", "https://github.com/me/lib.zip") == "1.1.0 https://github.com/me/lib.zip nil lib",
      "a manifest that is ahead of the last release offers the release: " .. offered("1.2.0", "v1.1.0", "https://github.com/me/lib.zip"))
    check(offered("1.1.0", "v1.1.0", "https://github.com/me/lib.tar.gz") == "1.1.0 https://github.com/me/lib.tar.gz abc lib",
      "the checksum holds for the version that the manifest names")
    check(offered("1.1.0", "1.1.0") == "1.1.0 https://api.github.com/zipball/1.1.0 nil nil", "without an archive attached, it is GitHub's own")
    check(source.ofRelease({ message = "Not Found" }) == nil, "a repository without a release offers none")
    check(source.refused("http://example.com/a.zip") ~= nil and source.refused("http://127.0.0.1.example.com/a.zip") ~= nil
      and source.refused("http://localhost@example.com/a.zip") ~= nil, "a package does not come over http")
    check(source.refused("https://example.com/a.zip") == nil and source.refused("http://127.0.0.1:8080/a.zip") == nil
      and source.refused("http://localhost/a.zip") == nil, "but over https, or from this computer")
    check(source.ofManifest({ version = "2", archive = "../a.zip" }, "https://example.com/b/manifest.lua").archive == "https://example.com/b/../a.zip",
      "an archive is found from where its manifest is")
    local zip = "https://example.com/lib.zip"
    check(source.updated("lib", "1.1.0", { version = "1.1.0", archive = zip }) == "Updated lib 1.1.0 from https://example.com/lib.zip in packages/lib/.",
      "an update says what it brought")
    local says, wrong = source.updated("lib", "1.0.0", { version = "1.1.0", archive = zip })
    check(wrong and says:find("names the version 1.0.0, not the version 1.1.0 that its source offers", 1, true),
      "an archive that names another version is offered again, and says why: " .. says)

    -- 3. Remote user-package update checking & downloading (DESIGN 11.2, 13.11)
    local server = exporthelp.serverFolder(test)
    help.makeFolder(test, server .. "coolpkg")
    help.makeFolder(test, server .. "tarpkg")
    help.makeFolder(test, server .. "pagepkg")
    local stopServer, port = exporthelp.serve(test, server)

    local function runRemoteTests()
      local base = "http://127.0.0.1:" .. port .. "/"

      -- Install three user packages in the project:
      --   coolpkg: 0.1.0 -> remote 0.2.0 .zip (first bad sha256, then valid sha256)
      --   tarpkg:  0.1.0 -> remote 0.3.0 .tar.gz
      --   pagepkg: 0.1.0 -> remote 0.4.0 with no archive (shows Open button)
      -- and httppkg, whose source is not a safe address.
      for _, spec in ipairs({
        { name = "coolpkg", ver = "0.1.0", url = base .. "coolpkg/manifest.lua" },
        { name = "tarpkg", ver = "0.1.0", url = base .. "tarpkg/manifest.lua" },
        { name = "pagepkg", ver = "0.1.0", url = base .. "pagepkg/manifest.lua" },
        { name = "httppkg", ver = "0.1.0", url = "http://packages.test/httppkg/manifest.lua" },
      }) do
        help.makeFolder(test, "packages/" .. spec.name)
        help.write("packages/" .. spec.name .. "/manifest.lua", ([[
return {
  format = 1,
  name = %q,
  description = "User test package",
  version = %q,
  license = "0BSD",
  source = %q,
}
]]):format(spec.name, spec.ver, spec.url))
        help.write("packages/" .. spec.name .. "/init.lua", "return { version = " .. ("%q"):format(spec.ver) .. " }\n")
      end

      -- Build remote .zip for coolpkg 0.2.0 (single top-level folder inside archive)
      local zipManifest = ([[
return {
  format = 1,
  name = "coolpkg",
  description = "User test package updated",
  version = "0.2.0",
  license = "0BSD",
  source = %q,
}
]]):format(base .. "coolpkg/manifest.lua")
      assert(test.call("compress.zip.write", help.full(test, server .. "coolpkg/coolpkg-0.2.0.zip"), {
        { name = "coolpkg-0.2.0/manifest.lua", data = zipManifest },
        { name = "coolpkg-0.2.0/init.lua", data = 'return { version = "0.2.0" }\n' },
      }, 0))
      local zipSha = assert(test.call("hash.of", "sha256", read(server .. "coolpkg/coolpkg-0.2.0.zip")))

      -- Build remote .tar.gz for tarpkg 0.3.0
      local tarManifest = ([[
return {
  format = 1,
  name = "tarpkg",
  description = "Tar test package updated",
  version = "0.3.0",
  license = "0BSD",
  source = %q,
}
]]):format(base .. "tarpkg/manifest.lua")
      exporthelp.writeTar(test, server .. "tarpkg/tarpkg-0.3.0.tar.gz", {
        { name = "manifest.lua", data = tarManifest },
        { name = "init.lua", data = 'return { version = "0.3.0" }\n' },
      })
      local tarSha = assert(test.call("hash.of", "sha256", read(server .. "tarpkg/tarpkg-0.3.0.tar.gz")))

      -- Start with a mismatched sha256 on coolpkg so we verify checksum rejection first
      help.write(server .. "coolpkg/manifest.lua", [[
return {
  format = 1,
  name = "coolpkg",
  description = "User test package",
  version = "0.2.0",
  license = "0BSD",
  archive = "coolpkg-0.2.0.zip",
  sha256 = "0000000000000000000000000000000000000000000000000000000000000000",
}
]])
      help.write(server .. "tarpkg/manifest.lua", ([[
return {
  format = 1,
  name = "tarpkg",
  description = "Tar test package",
  version = "0.3.0",
  license = "0BSD",
  archive = "tarpkg-0.3.0.tar.gz",
  sha256 = %q,
}
]]):format(tarSha))
      help.write(server .. "pagepkg/manifest.lua", [[
return {
  format = 1,
  name = "pagepkg",
  description = "Page-only package",
  version = "0.4.0",
  license = "0BSD",
}
]])

      -- Wait for the disk watch to see the user packages, and verify NO network request happened automatically
      check(waitUntil(test, function()
        for _, name in ipairs({ "coolpkg", "tarpkg", "pagepkg", "httppkg" }) do
          if state().rects["tick:" .. name] == nil then
            return false
          end
        end
        return true
      end), "Packages panel lists all four installed user packages")
      check(read(server .. "log.txt") == "", "no network check runs before Check updates is clicked")

      -- Click Check updates
      click("checkUpdates")
      check(waitUntil(test, function()
        local s = state()
        return not s.checkingUpdates and s.remoteUpdates.coolpkg and s.remoteUpdates.tarpkg and s.remoteUpdates.pagepkg
      end, 10), "Check updates fetches remote manifests for all user packages")
      check(state().status == "Found 3 package updates. Could not check 1 package; choose it to see why.",
        "status reports 3 updates and the package that could not be checked: " .. tostring(state().status))
      check(state().rects.Updatecoolpkg ~= nil and state().rects.Updatetarpkg ~= nil and state().rects.Openpagepkg ~= nil,
        "archive packages show Update and manifest-only package shows Open")
      check(tostring(state().remoteUpdates.httppkg.error):find("https://", 1, true) ~= nil and state().rects.Updatehttppkg == nil,
        "a source over http is refused, and says why: " .. tostring(state().remoteUpdates.httppkg.error))

      -- Bad SHA-256 refuses the update and keeps 0.1.0 untouched
      click("Updatecoolpkg")
      check(waitUntil(test, function()
        return test.dialog() ~= nil
      end, 4), "Updatecoolpkg asks confirmation before downloading")
      check(test.dialog().message:find("0.2.0", 1, true) ~= nil and test.dialog().message:find("SHA-256", 1, true) ~= nil,
        "confirmation dialog names version and SHA-256 check: " .. tostring(test.dialog().message))
      test.key("Return")
      check(waitUntil(test, function()
        return tostring(state().message):find("SHA-256", 1, true) ~= nil
      end, 10), "mismatched SHA-256 is rejected with clear message: " .. tostring(state().message))
      check(read("packages/coolpkg/init.lua"):find("0.1.0", 1, true) ~= nil,
        "rejected SHA-256 leaves existing package untouched")

      -- Fix SHA-256, re-check, and download/replace .zip
      help.write(server .. "coolpkg/manifest.lua", ([[
return {
  format = 1,
  name = "coolpkg",
  description = "User test package",
  version = "0.2.0",
  license = "0BSD",
  archive = "coolpkg-0.2.0.zip",
  sha256 = %q,
}
]]):format(zipSha))
      click("checkUpdates")
      check(waitUntil(test, function()
        local r = state().remoteUpdates.coolpkg
        return not state().checkingUpdates and r and r.sha256 == zipSha
      end, 10), "re-checking picks up valid SHA-256")
      click("Updatecoolpkg")
      check(waitUntil(test, function()
        return test.dialog() ~= nil
      end, 4), "Updatecoolpkg confirms before downloading valid .zip")
      test.key("Return")
      check(waitUntil(test, function()
        return read("packages/coolpkg/init.lua"):find("0.2.0", 1, true) ~= nil
      end, 10), "valid .zip update replaces packages/coolpkg/ with 0.2.0")
      check(read("packages/coolpkg/manifest.lua"):find('version = "0.2.0"', 1, true) ~= nil,
        "updated manifest.lua has version 0.2.0")
      check(read("manifest.lua"):find('version = "0.2.0"', 1, true) ~= nil,
        "project manifest.packages syncs to 0.2.0")

      -- Download/replace .tar.gz for tarpkg
      click("Updatetarpkg")
      check(waitUntil(test, function()
        return test.dialog() ~= nil
      end, 4), "Updatetarpkg confirms before downloading .tar.gz")
      test.key("Return")
      check(waitUntil(test, function()
        return read("packages/tarpkg/init.lua"):find("0.3.0", 1, true) ~= nil
      end, 10), "valid .tar.gz update replaces packages/tarpkg/ with 0.3.0")

      -- Re-checking now reports only 1 update left (pagepkg)
      click("checkUpdates")
      check(waitUntil(test, function()
        return not state().checkingUpdates and state().status:find("^Found 1 package update%.") ~= nil
      end, 10), "after updating coolpkg and tarpkg, only pagepkg remains older: " .. tostring(state().status))

      -- A project package whose version is newer than its local upstream copy (e.g. after a remote update) must NOT be
      -- marked changed or offer a local downgrade, while still offering Update at the same version when files differ.
      check(test.call("onlr.addPackage", "tick"), "add tick to test newer-than-local version handling")
      local origTickInit = read("packages/tick/init.lua")
      local origTickManifest = read("packages/tick/manifest.lua")
      help.write("packages/tick/init.lua", origTickInit .. "\n-- local edit\n")
      check(waitUntil(test, function()
        return state().rects.Updatetick ~= nil
      end, 6), "modified package at matching version offers local Update (changed)")
      help.write("packages/tick/manifest.lua", (origTickManifest:gsub('version = "[^"]+"', 'version = "9.0.0"', 1)))
      check(waitUntil(test, function()
        return state().rects.Updatetick == nil
      end, 6), "project package newer than upstream copy does not offer a local downgrade")
      test.screenshot("packages-newer.png")
      check(test.call("onlr.removePackage", "tick"), "remove temporary tick package")
      -- Advance remote coolpkg to 0.3.0 and verify Check updates surfaces Updatecoolpkg
      help.write(server .. "coolpkg/manifest.lua", ([[
return {
  format = 1,
  name = "coolpkg",
  description = "User test package",
  version = "0.3.0",
  license = "0BSD",
  archive = "coolpkg-0.2.0.zip",
  sha256 = %q,
}
]]):format(zipSha))
      click("checkUpdates")
      check(waitUntil(test, function()
        local r = state().remoteUpdates.coolpkg
        return not state().checkingUpdates and r and r.version == "0.3.0" and state().rects.Updatecoolpkg ~= nil
      end, 10), "remote update check surfaces newer version 0.3.0")
    end

    local ok, err = pcall(runRemoteTests)
    stopServer()
    help.remove(test, server)
    if not ok then
      error(err, 0)
    end
  end,
}
