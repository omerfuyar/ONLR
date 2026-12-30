-- The open project's packages (DESIGN 11.2, 13.11): ONLR's beside the project's, copying one in, updating and removing one, and
-- what of the project uses one.

local ecs = require("ecs")
local fs = require("fs")
local web = require("web")
local parse = require("parse")
local hash = require("hash")
local compress = require("compress")
local format = require("format")
local resolve = require("resolve")
local runtimes = require("runtimes")
local cache = require("projectfiles")
local edits = require("projectedits")
local assets = require("projectassets")
local projectuses = require("projectuses")
local absolute, writeFile, getFile, tree = cache.absolute, cache.writeFile, cache.getFile, cache.tree
local forgetTypes, scanTypes, edit, copyFolder = cache.forgetTypes, cache.scanTypes, cache.edit, cache.copyFolder
local replaceFolder, home = cache.replaceFolder, cache.home
local target, newNodeFile = edits.target, assets.newNodeFile

-- Where user-added packages live outside projects, when OpenECS has a tool folder.
local function userPackagesFolder()
  local tool = ecs.path.known("tool")
  return tool and (tool .. "packages/") or nil
end

-- A package's manifest, read as data, or nil.
local function packageManifest(folder)
  if folder:sub(-1) ~= "/" then
    folder = folder .. "/"
  end
  local text = format.readFile(folder .. "manifest.lua")
  local ok, data = pcall(format.read, text or "", "manifest.lua")
  return ok and type(data) == "table" and data or nil
end

-- Resolves the upstream folder, source ("onlr" or "user"), and manifest of a package by name.
---@return string? dir
---@return string? source
---@return table? manifest
local function packageOrigin(name)
  if type(name) ~= "string" or name == "onlr" or not name:match("^[%w_]+$") then
    return nil
  end
  local ours = home() .. "packages/" .. name
  if fs.info(ours .. "/manifest.lua") then
    return ours, "onlr", packageManifest(ours)
  end
  local user = userPackagesFolder()
  if user and fs.info(user .. name .. "/manifest.lua") then
    return user .. name, "user", packageManifest(user .. name)
  end
end

-- Resolves the upstream folder of a package by name (ONLR's built-in/first-party first, then the user's packages folder).
local function packageSource(name)
  return (packageOrigin(name))
end

-- The packages that a manifest names, without what is none: name -> { version?, source? }.
---@param raw any
---@return table<string, { version?: string, source?: string }>
local function packagesOf(raw)
  local out = {}
  if type(raw) ~= "table" then
    return out
  end
  for name, entry in pairs(raw) do
    if type(name) == "string" and name ~= "onlr" and type(entry) == "table" then
      out[name] = {
        version = type(entry.version) == "string" and entry.version or nil,
        source = type(entry.source) == "string" and entry.source or nil,
      }
    end
  end
  return out
end

-- Builds the manifest.packages record for a package name using installed or upstream metadata.
local function packageEntryFor(name, existing, folder)
  local installed = folder and packageManifest(folder .. "packages/" .. name) or nil
  local _, originSource, upstream = packageOrigin(name)
  local manifest = installed or upstream
  local version = manifest and type(manifest.version) == "string" and manifest.version or (existing and existing.version) or nil
  local source = originSource or (existing and existing.source) or "local"
  return { version = version, source = source }
end

-- Builds the initial manifest.packages map when creating a new project.
---@param names string[]?
---@return table<string, { version?: string, source?: string }>?
local function manifestPackagesFor(names)
  local out = {}
  for _, name in ipairs(names or {}) do
    if type(name) == "string" and name ~= "onlr" then
      out[name] = packageEntryFor(name, nil, nil)
    end
  end
  return next(out) ~= nil and out or nil
end

-- Offers to copy packages declared in manifest.packages when their folders are missing from packages/, e.g. in a freshly cloned git repo.
-- Reports version mismatches against the recorded manifest entry and warns explicitly about packages not found locally.
local function restoreMissingPackages(folder)
  local manifestText = format.readFile(folder .. "manifest.lua")
  local okRead, manifest = pcall(format.read, manifestText or "", folder .. "manifest.lua")
  if not okRead or type(manifest) ~= "table" or type(manifest.packages) ~= "table" then
    return
  end
  local declared = packagesOf(manifest.packages)
  local names = {}
  for name in pairs(declared) do
    names[#names + 1] = name
  end
  table.sort(names)

  local restorable, unavailable = {}, {}
  for _, name in ipairs(names) do
    if not fs.info(folder .. "packages/" .. name .. "/manifest.lua") then
      local want = declared[name]
      local src, source, upstream = packageOrigin(name)
      if src then
        local haveVersion = upstream and type(upstream.version) == "string" and upstream.version or nil
        restorable[#restorable + 1] = {
          name = name, dir = src, source = source,
          wantVersion = want.version, haveVersion = haveVersion,
        }
      else
        unavailable[#unavailable + 1] = {
          name = name, version = want.version, source = want.source,
        }
      end
    end
  end

  local function formatItem(item)
    local sourceLabel = item.source == "user" and "user" or "ONLR"
    if item.wantVersion and item.haveVersion and item.wantVersion ~= item.haveVersion then
      return ("%s (manifest %s → %s %s)"):format(item.name, item.wantVersion, sourceLabel, item.haveVersion)
    elseif item.haveVersion then
      return ("%s (%s)"):format(item.name, item.haveVersion)
    end
    return item.name
  end
  local function formatUnavailable(item)
    local parts = {}
    if item.version then parts[#parts + 1] = item.version end
    if item.source then parts[#parts + 1] = item.source end
    return #parts > 0 and ("%s (%s)"):format(item.name, table.concat(parts, ", ")) or item.name
  end

  if #unavailable > 0 then
    local list = {}
    for _, item in ipairs(unavailable) do
      list[#list + 1] = formatUnavailable(item)
    end
    ecs.log.warn(("Missing packages not found locally (install manually): %s."):format(table.concat(list, ", ")))
  end

  if #restorable == 0 then
    if #unavailable > 0 then
      local list = {}
      for _, item in ipairs(unavailable) do
        list[#list + 1] = formatUnavailable(item)
      end
      ecs.dialog.showMessage("Missing packages",
        ("The project lists these packages in manifest.lua, which are missing from packages/ and not found locally:\n\n%s"):format(table.concat(list, ", ")),
        { "OK" })
    end
    return
  end

  local restoreLabels = {}
  for _, item in ipairs(restorable) do
    restoreLabels[#restoreLabels + 1] = formatItem(item)
  end
  local message = ("The project lists %s in manifest.lua, which %s missing from packages/. Restore now?"):format(
    table.concat(restoreLabels, ", "), #restorable == 1 and "is" or "are")
  if #unavailable > 0 then
    local unavailLabels = {}
    for _, item in ipairs(unavailable) do
      unavailLabels[#unavailLabels + 1] = formatUnavailable(item)
    end
    message = message .. ("\n\nNot found locally (install manually): %s."):format(table.concat(unavailLabels, ", "))
  end
  local answer = ecs.dialog.showMessage("Restore packages", message, { "Restore", "Skip" })
  if answer ~= 1 then
    return
  end
  local restored, manifestChanged = {}, false
  for _, item in ipairs(restorable) do
    local ok, why = copyFolder(item.dir, folder .. "packages/" .. item.name)
    if not ok then
      ecs.dialog.showMessage("Restore packages",
        ("The package %s could not be copied: %s"):format(item.name, tostring(why)), { "OK" })
    else
      restored[#restored + 1] = item.name
      local prev = declared[item.name]
      if prev.version ~= item.haveVersion or prev.source ~= item.source then
        declared[item.name] = { version = item.haveVersion, source = item.source }
        manifestChanged = true
      end
    end
  end
  if manifestChanged then
    manifest.packages = next(declared) ~= nil and declared or nil
    format.writeFile(folder .. "manifest.lua", format.write(manifest, "manifest"))
  end
  if #restored > 0 then
    cache.say(("Restored %s in packages/."):format(table.concat(restored, ", ")))
  end
end

-- Syncs manifest.packages map entries for added/updated and removed packages (DESIGN 3.2).
---@param adds string[]
---@param removes string[]
---@return boolean changed
local function syncManifestPackages(adds, removes)
  local file = getFile("manifest.lua")
  if not (file and file.data) then
    return false
  end
  local map = packagesOf(file.data.packages)
  for _, name in ipairs(removes) do
    map[name] = nil
  end
  for _, name in ipairs(adds) do
    if name ~= "onlr" then
      map[name] = packageEntryFor(name, map[name], cache.P and cache.P.folder or nil)
    end
  end
  local nextMap = next(map) ~= nil and map or nil
  if format.same(file.data.packages, nextMap) then
    return false
  end
  file.data.packages = nextMap
  local text = format.write(file.data, "manifest")
  file.text = text
  if not file.dirty then
    writeFile("manifest.lua", text)
    file.saved, file.disk = text, text
  end
  return true
end

-- Copies a package of ONLR's, or of the user's packages folder, into the project, without telling anyone.
---@return boolean done
---@return string? message why it is not
local function copyIn(name)
  local src = packageSource(name)
  if not src then
    return false, ("ONLR's %s package is not in %spackages/."):format(name, home())
  end
  local folder = "packages/" .. name
  local coming = { [folder] = "folder" }
  for _, dir in ipairs({ "/components", "/ira-scripts" }) do
    coming[folder .. dir] = fs.info(src .. dir) and "folder" or nil
  end
  local refused = cache.typeRefused(folder, coming)
  if refused then
    return false, refused:gsub("%.$", "") .. ", so the package is not added."
  end
  local done, why = copyFolder(src, absolute(folder))
  if not done then
    return false, ("%s could not be copied: %s"):format(name, tostring(why))
  end
  return true
end

-- Copies a package of ONLR's into the project when the project lacks it, as Add component does for a type of a package that the
-- project lacks (DESIGN 11.2, 13.4), and makes its types known.
---@param name string such as "bump"
---@param forType string? the type that it is added for, which the console names
---@return boolean done
---@return string? message why it is not
local function addPackage(name, forType)
  -- what the editor adds on its own, it says in the console (DESIGN 13.6)
  if fs.info(absolute("packages/" .. name .. "/manifest.lua")) then
    if syncManifestPackages({ name }, {}) then
      cache.say(("manifest.lua now lists the %s package."):format(name))
    end
    return true
  end
  local done, why = copyIn(name)
  if not done then
    return false, why
  end
  syncManifestPackages({ name }, {})
  cache.say(("Added ONLR's %s package to the project, in packages/%s%s."):format(name, name, forType and (", for " .. forType) or ""))
  scanTypes()
  forgetTypes(assert(cache.P))
  -- the preview loads the packages' types when it starts, so it starts again before the panels ask it of the new ones
  ecs.event.emit("onlr.restartPreview")
  ecs.event.emit("onlr.types")
  return true
end

-- Scales the game to the window, as one click of the project settings does (DESIGN 11.10): an onlr.screen of the window's size on
-- the top node, which is made when there is none.
---@return boolean done
---@return string? message why it is not
local function scaleToWindow()
  local manifest = getFile("manifest.lua")
  local data = manifest and manifest.data
  if not data then
    return false, "The manifest does not load."
  end
  -- the top node that the manifest names, else nodes/top.lua, the one there or a new one, as a reset of Top node leaves the file
  local named = type(data.topNode) == "string" and data.topNode or nil
  local top = named and fs.info(absolute(named)) and named or "nodes/top.lua"
  local made = not fs.info(absolute(top))
  local file = not made and getFile(top)
  local there = file and file.data and tree(top).first
  if not made and (not there or there.broken) then
    return false, top .. " is not a node file that loads."
  end
  local window = type(data.window) == "table" and data.window or {}
  local ok, why = true, nil ---@type boolean, string?
  local changed = edit("Scale the game to the window", function(touch, _, make)
    local settings = touch("manifest.lua")
    if made then
      ok, why = newNodeFile(make, top)
      if not ok then
        return
      end
    end
    settings.topNode = top
    touch(top)
    local first = tree(top).first
    local screen = resolve.component(target(first, true), "onlr.screen", true)
    screen.width, screen.height = window.width or 800, window.height or 600
  end)
  if changed then
    cache.say(("Scale to window gave the top node of %s%s an onlr.screen of %dx%d."):format(top, made and ", a new node file," or "",
      window.width or 800, window.height or 600))
  end
  return changed, why
end

-- The Packages panel (DESIGN 11.2, 13.11): ONLR's packages beside the project's, and what of the project uses one.

-- Whether a version, "1.2.3", is older than another.
local function older(a, b)
  local x, y = {}, {}
  for n in tostring(a):gmatch("%d+") do
    x[#x + 1] = tonumber(n)
  end
  for n in tostring(b):gmatch("%d+") do
    y[#y + 1] = tonumber(n)
  end
  for i = 1, math.max(#x, #y) do
    if (x[i] or 0) ~= (y[i] or 0) then
      return (x[i] or 0) < (y[i] or 0)
    end
  end
  return false
end

-- What packages() found last, kept until a package or the project's files change, as the panels that show it draw it again on each
-- hover, and finding it reads every package's folder and manifest (DESIGN 13.11).
local packagesFound
-- Cached list of dynamic require(...) calls found in project scripts (DESIGN 13.11).
---@type { file: string, line: integer, text: string }[]?
local dynamicCache
-- Cached remote update check results for user packages, by package name, cleared when a project opens/closes or the package changes.
---@class onlr.editor.RemoteUpdate
---@field version string? latest remote version
---@field older boolean whether the project's installed version is older than version
---@field archive string? downloadable .zip or .tar.gz URL
---@field sha256 string? optional expected SHA-256 hex digest
---@field inside string? optional folder prefix inside the archive
---@field page string? human-viewable URL to open in a browser
---@field error string? why the remote check failed
---@type table<string, onlr.editor.RemoteUpdate>
local remoteUpdates = {}
---@type table<string, boolean>
local remoteUpdating = {}
local remoteChecking = false
local remoteCheckId = 0
local remoteStatus ---@type string?

-- The folders of a folder, or none when it is not there, as the user's packages folder is until the user makes it.
local function folders(dir)
  local out = {}
  for _, entry in ipairs(format.list(dir)) do
    if entry.type == "folder" then
      out[#out + 1] = entry.name
    end
  end
  return out
end

-- The packages that ONLR ships, but the engine, and the project's, by name: each with ONLR's manifest, the project's, whether
-- the project's is older than ONLR's or has differing files, its source, and the component types that the project's holds.
---@return { name: string, group: "builtin"|"firstParty"|"user", source: string, ours: table?, user: table?, theirs: table?, older: boolean, changed: boolean, types: string[] }[]
local function packages()
  if packagesFound then
    return packagesFound
  end
  local byName, list = {}, {}
  local function add(name, key, manifest)
    if name == "onlr" or not manifest then
      return
    end
    if not byName[name] then
      byName[name] = { name = name, older = false, changed = false, group = "user", source = "local" }
      list[#list + 1] = byName[name]
    end
    byName[name][key] = manifest
  end
  for _, name in ipairs(folders(home() .. "packages")) do
    add(name, "ours", packageManifest(home() .. "packages/" .. name .. "/"))
  end
  local user = userPackagesFolder()
  if user then
    for _, name in ipairs(folders(user)) do
      if not (byName[name] and byName[name].ours) then
        add(name, "user", packageManifest(user .. name .. "/"))
      end
    end
  end
  local manifestPkgs = {}
  if cache.P then
    local mf = getFile("manifest.lua")
    manifestPkgs = packagesOf(mf and mf.data and mf.data.packages)
    for _, name in ipairs(folders(absolute("packages"))) do
      add(name, "theirs", packageManifest(absolute("packages/" .. name .. "/")) or { name = name })
    end
  end
  for _, entry in ipairs(list) do
    entry.types = {}
    if entry.theirs then
      local components = absolute("packages/" .. entry.name .. "/components")
      for _, file in ipairs(format.list(components)) do
        if file.type == "file" and file.name:match("%.lua$") then
          entry.types[#entry.types + 1] = entry.name .. "." .. file.name:gsub("%.lua$", "")
        end
      end
      table.sort(entry.types)
    end
    local upstream = entry.ours or entry.user
    local upstreamDir, originSource = packageOrigin(entry.name)
    if entry.ours then
      entry.group = type(entry.ours.library) == "table" and "firstParty" or "builtin"
    else
      entry.group = "user"
    end
    entry.source = originSource or (manifestPkgs[entry.name] and manifestPkgs[entry.name].source) or "local"
    entry.older = upstream ~= nil and entry.theirs ~= nil and older(entry.theirs.version, upstream.version)
    entry.changed = upstream ~= nil and entry.theirs ~= nil and not entry.older and upstreamDir ~= nil
      and not cache.foldersMatch(upstreamDir, absolute("packages/" .. entry.name))
  end
  table.sort(list, function(a, b)
    return a.name < b.name
  end)
  packagesFound = list
  return list
end

for _, name in ipairs({ "onlr.packages", "onlr.opened", "onlr.closed", "onlr.disk" }) do
  ecs.event.subscribe(name, function()
    packagesFound = nil
    dynamicCache = nil
    if name == "onlr.opened" or name == "onlr.closed" then
      remoteCheckId = remoteCheckId + 1
      remoteUpdates = {}
      remoteUpdating = {}
      remoteChecking = false
      remoteStatus = nil
    end
  end)
end
ecs.event.subscribe("onlr.saved", function()
  dynamicCache = nil
end)

-- Dynamic require(...) scanner (DESIGN 13.11): tokenizes Lua source skipping comments and string literals,
-- flagging any require(...) call whose argument is not a single string literal (ignoring field/method .require or :require).
local function dynamicRequiresIn(text)
  local len = #text
  local i, line = 1, 1
  local tokens = {} ---@type { kind: string, value: string, line: integer }[]

  local function advanceLines(from, to)
    for _ in text:sub(from, to):gmatch("\n") do
      line = line + 1
    end
  end

  local function longBracket(at)
    if text:sub(at, at) ~= "[" then
      return nil
    end
    local j = at + 1
    while text:sub(j, j) == "=" do
      j = j + 1
    end
    if text:sub(j, j) ~= "[" then
      return nil
    end
    local close = "]" .. ("="):rep(j - at - 1) .. "]"
    local stop = text:find(close, j + 1, true)
    return stop and (stop + #close) or (len + 1)
  end

  while i <= len do
    local ch = text:sub(i, i)
    if ch == "\n" then
      line = line + 1
      i = i + 1
    elseif ch:match("%s") then
      i = i + 1
    elseif ch == "-" and text:sub(i + 1, i + 1) == "-" then
      local after = longBracket(i + 2)
      if after then
        advanceLines(i, after - 1)
        i = after
      else
        local nl = text:find("\n", i + 2, true)
        i = nl or (len + 1)
      end
    elseif ch == '"' or ch == "'" then
      local startLine = line
      local q = ch
      i = i + 1
      while i <= len do
        local c = text:sub(i, i)
        if c == "\\" then
          if text:sub(i + 1, i + 1) == "\n" then
            line = line + 1
          end
          i = i + 2
        elseif c == q then
          i = i + 1
          break
        else
          if c == "\n" then
            line = line + 1
          end
          i = i + 1
        end
      end
      tokens[#tokens + 1] = { kind = "str", value = "", line = startLine }
    elseif ch == "[" and (text:sub(i + 1, i + 1) == "[" or text:sub(i + 1, i + 1) == "=") then
      local startLine = line
      local after = longBracket(i)
      if after then
        advanceLines(i, after - 1)
        i = after
        tokens[#tokens + 1] = { kind = "str", value = "", line = startLine }
      else
        tokens[#tokens + 1] = { kind = "sym", value = "[", line = line }
        i = i + 1
      end
    elseif ch:match("[%a_]") then
      local s, e = text:find("^[%a_][%w_]*", i)
      tokens[#tokens + 1] = { kind = "id", value = text:sub(s, e), line = line }
      i = e + 1
    elseif ch:match("%d") then
      local _, e = text:find("^%d[%w%.]*", i)
      tokens[#tokens + 1] = { kind = "num", value = "", line = line }
      i = e + 1
    else
      tokens[#tokens + 1] = { kind = "sym", value = ch, line = line }
      i = i + 1
    end
  end

  local lines
  local function lineText(n)
    if not lines then
      lines = {}
      local pos = 1
      while true do
        local nl = text:find("\n", pos, true)
        if not nl then
          lines[#lines + 1] = text:sub(pos):match("^%s*(.-)%s*$")
          break
        end
        lines[#lines + 1] = text:sub(pos, nl - 1):match("^%s*(.-)%s*$")
        pos = nl + 1
      end
    end
    return lines[n] or ""
  end

  local found, seenLine = {}, {}
  for idx = 1, #tokens do
    local tok = tokens[idx]
    local prev = tokens[idx - 1]
    local nextTok = tokens[idx + 1]
    if tok.kind == "id" and tok.value == "require"
      and not (prev and prev.kind == "sym" and (prev.value == "." or prev.value == ":"))
      and nextTok and nextTok.kind == "sym" and nextTok.value == "(" then
      -- Static only when the call has a single string-literal token directly inside (...)
      local arg1, arg2 = tokens[idx + 2], tokens[idx + 3]
      local isStatic = arg1 and arg1.kind == "str" and arg2 and arg2.kind == "sym" and arg2.value == ")"
      if not isStatic and not seenLine[tok.line] then
        seenLine[tok.line] = true
        found[#found + 1] = { line = tok.line, text = lineText(tok.line) }
      end
    end
  end
  return found
end

---Lists all non-literal require(...) calls in the project's own Lua scripts (excluding packages/) (DESIGN 13.11).
---@return { file: string, line: integer, text: string }[]
local function dynamicRequires()
  if not cache.P then
    return {}
  end
  if dynamicCache then
    return dynamicCache
  end
  local out = {}
  projectuses.eachScript(function(path, pkg)
    if pkg then
      return
    end
    local text = format.readFile(absolute(path))
    if text and text:find("require", 1, true) then
      for _, hit in ipairs(dynamicRequiresIn(text)) do
        out[#out + 1] = { file = path, line = hit.line, text = hit.text }
      end
    end
  end)
  table.sort(out, function(a, b)
    if a.file ~= b.file then
      return a.file < b.file
    end
    return a.line < b.line
  end)
  dynamicCache = out
  return out
end

-- Remote user-package update checking & downloading (DESIGN 11.2, 13.11).

local function isHttpUrl(url)
  return type(url) == "string" and (url:match("^https?://") ~= nil)
end

-- Resolves an absolute or relative URL against a base HTTP(S) URL.
local function resolveUrl(baseUrl, ref)
  if type(ref) ~= "string" or ref == "" then
    return nil
  end
  if isHttpUrl(ref) then
    return ref
  end
  local origin = baseUrl:match("^(https?://[^/]+)")
  if not origin then
    return nil
  end
  if ref:sub(1, 1) == "/" then
    return origin .. ref
  end
  local dir = baseUrl:match("^(https?://.*/)") or (origin .. "/")
  return dir .. ref
end

local function githubRepo(url)
  if type(url) ~= "string" then
    return nil
  end
  local owner, repo = url:match("^https?://github%.com/([%w%-%._]+)/([%w%-%._]+)/?$")
  if owner and repo then
    repo = repo:gsub("%.git$", "")
    return owner, repo
  end
end

-- Returns the HTTP(S) source URL declared in an installed user package's manifest, or nil.
local function remoteSourceOf(entry)
  local m = entry and entry.group == "user" and entry.theirs
  if m and isHttpUrl(m.source) then
    return m.source
  end
end

-- Parses a remote manifest.lua body safely via format.read (sandboxed empty env).
local function parseRemoteManifest(body, url)
  local ok, data = pcall(format.read, body or "", url)
  if not ok or type(data) ~= "table" then
    return nil, "remote manifest is not a valid package manifest"
  end
  if type(data.version) ~= "string" or data.version == "" then
    return nil, "remote manifest names no version"
  end
  return {
    version = data.version,
    archive = resolveUrl(url, data.archive),
    sha256 = type(data.sha256) == "string" and data.sha256 ~= "" and data.sha256 or nil,
    inside = type(data.inside) == "string" and data.inside ~= "" and data.inside or nil,
  }
end

-- Checks one user package's remote source URL and calls cb(result).
local function checkOneRemote(entry, cb)
  local source = remoteSourceOf(entry)
  local installedVer = entry.theirs and entry.theirs.version or ""
  local owner, repo = githubRepo(source)

  local function finish(info, err)
    if err and not info then
      cb({ older = false, page = source, error = err })
      return
    end
    local ver = info.version
    cb({
      version = ver,
      older = ver ~= nil and older(installedVer, ver),
      archive = info.archive,
      sha256 = info.sha256,
      inside = info.inside,
      page = info.page or source,
    })
  end

  if owner and repo then
    local rawUrl = ("https://raw.githubusercontent.com/%s/%s/HEAD/manifest.lua"):format(owner, repo)
    local req, reqErr = web.get(rawUrl, function(r)
      local fromManifest
      if r:status() == 200 then
        fromManifest = parseRemoteManifest(r:body(), rawUrl)
      end
      if fromManifest and fromManifest.archive then
        fromManifest.page = source
        return finish(fromManifest)
      end
      -- Query latest GitHub release for tag version and archive URL.
      local apiUrl = ("https://api.github.com/repos/%s/%s/releases/latest"):format(owner, repo)
      local headers = { "Accept: application/vnd.github+json", "User-Agent: ONLR" }
      local r2, err2 = web.request("GET", apiUrl, headers, "", function(rel)
        if rel:status() == 200 then
          local obj = parse.json.read(rel:body())
          if type(obj) == "table" then
            local tag = type(obj.tag_name) == "string" and obj.tag_name:gsub("^[vV]", "") or nil
            local archiveUrl
            for _, asset in ipairs(type(obj.assets) == "table" and obj.assets or {}) do
              local u = type(asset) == "table" and asset.browser_download_url
              if type(u) == "string" and (u:match("%.zip$") or u:match("%.tar%.gz$") or u:match("%.tgz$")) then
                archiveUrl = u
                break
              end
            end
            archiveUrl = archiveUrl or (type(obj.zipball_url) == "string" and obj.zipball_url or nil)
            local pageUrl = type(obj.html_url) == "string" and obj.html_url or source
            if fromManifest then
              local useRel = tag and older(fromManifest.version, tag)
              return finish({
                version = useRel and tag or fromManifest.version,
                archive = archiveUrl,
                sha256 = useRel and nil or fromManifest.sha256,
                inside = useRel and nil or fromManifest.inside,
                page = pageUrl,
              })
            elseif tag then
              return finish({ version = tag, archive = archiveUrl, page = pageUrl })
            end
          end
        end
        if fromManifest then
          fromManifest.page = source
          return finish(fromManifest)
        end
        local status = rel:status()
        finish(nil, status == -1 and rel:error() or ("could not reach " .. source .. " (status " .. status .. ")"))
      end)
      if not r2 then
        if fromManifest then
          fromManifest.page = source
          return finish(fromManifest)
        end
        finish(nil, tostring(err2))
      end
    end)
    if not req then
      finish(nil, tostring(reqErr))
    end
    return
  end

  local req, reqErr = web.get(source, function(r)
    if r:status() ~= 200 then
      local status = r:status()
      return finish(nil, status == -1 and r:error() or ("HTTP status " .. status))
    end
    local info, perr = parseRemoteManifest(r:body(), source)
    if not info then
      return finish(nil, perr)
    end
    info.page = source
    finish(info)
  end)
  if not req then
    finish(nil, tostring(reqErr))
  end
end

---Whether any installed user package declares an http(s) source URL for remote update checks (DESIGN 13.11).
---@return boolean
local function hasRemoteSources()
  if not cache.P then
    return false
  end
  for _, entry in ipairs(packages()) do
    if remoteSourceOf(entry) then
      return true
    end
  end
  return false
end

---Manually checks all installed user packages with an http(s) source URL for newer remote versions (DESIGN 13.11).
---@param done? fun(results: table<string, onlr.editor.RemoteUpdate>, status: string)
local function checkRemoteUpdates(done)
  if not cache.P or remoteChecking then
    return
  end
  local targets = {}
  for _, entry in ipairs(packages()) do
    if remoteSourceOf(entry) then
      targets[#targets + 1] = entry
    end
  end
  if #targets == 0 then
    remoteStatus = "No user packages declare a remote source URL."
    ecs.event.emit("onlr.packages")
    if done then
      done(remoteUpdates, remoteStatus)
    end
    return
  end
  remoteCheckId = remoteCheckId + 1
  local id = remoteCheckId
  remoteChecking = true
  remoteStatus = nil
  ecs.event.emit("onlr.packages")
  local remaining = #targets
  local foundNew, failed = 0, 0
  for _, entry in ipairs(targets) do
    checkOneRemote(entry, function(res)
      if id ~= remoteCheckId then
        return
      end
      remoteUpdates[entry.name] = res
      if res.older then
        foundNew = foundNew + 1
      elseif res.error then
        failed = failed + 1
      end
      remaining = remaining - 1
      if remaining == 0 then
        remoteChecking = false
        if foundNew > 0 then
          remoteStatus = ("Found %d package update%s."):format(foundNew, foundNew == 1 and "" or "s")
        elseif failed > 0 then
          remoteStatus = ("Could not check %d package%s."):format(failed, failed == 1 and "" or "s")
        else
          remoteStatus = "All user packages are up to date."
        end
        ecs.event.emit("onlr.packages")
        if done then
          done(remoteUpdates, remoteStatus)
        end
      end
    end)
  end
end

-- Unpacks a downloaded .zip or .tar.gz archive safely into stagingDir, validating every entry path against traversal.
local function unpackPackageArchive(archiveUrl, body, stagingDir)
  local cleanUrl = archiveUrl:gsub("[?#].*$", ""):lower()
  if cleanUrl:match("%.tar%.gz$") or cleanUrl:match("%.tgz$") then
    return runtimes.unpackTar(body, stagingDir, "")
  end
  -- Treat .zip or GitHub zipball URLs as zip archives.
  if not cleanUrl:match("%.zip$") and not cleanUrl:find("/zipball/", 1, true) then
    return false, "only .zip and .tar.gz archives are supported"
  end
  local tmpZip = stagingDir .. "_download.zip"
  if not fs.write(tmpZip, body) then
    return false, "could not write temporary archive"
  end
  local entries, listErr = compress.zip.list(tmpZip)
  if not entries then
    fs.remove(tmpZip)
    return false, listErr or "could not read zip archive"
  end
  for _, e in ipairs(entries) do
    if not runtimes.insideName(e.name) then
      fs.remove(tmpZip)
      return false, "archive contains unsafe path: " .. tostring(e.name)
    end
  end
  local ok, extErr = compress.zip.extract(tmpZip, stagingDir)
  fs.remove(tmpZip)
  if not ok then
    return false, extErr or "could not unpack zip archive"
  end
  return true
end

-- Locates the folder holding manifest.lua inside a staging folder (at optional inside prefix, root, or single top-level directory).
local function locatePackageRoot(stagingDir, inside)
  if inside and inside ~= "" then
    if not runtimes.insideName(inside) then
      return nil, "remote inside path is unsafe: " .. inside
    end
    local dir = stagingDir .. inside:gsub("/+$", "")
    if fs.info(dir .. "/manifest.lua") then
      return dir
    end
    return nil, "manifest.lua not found under " .. inside
  end
  if fs.info(stagingDir .. "manifest.lua") then
    return stagingDir:gsub("/+$", "")
  end
  local top = format.list(stagingDir)
  if #top == 1 and top[1].type == "folder" then
    local sub = stagingDir .. top[1].name
    if fs.info(sub .. "/manifest.lua") then
      return sub
    end
  end
  return nil, "archive contains no manifest.lua at its root or in a single top-level folder"
end

local packagesChanged -- below

---Downloads, verifies, unpacks, and replaces an installed user package from its cached remote archive (DESIGN 11.2, 13.11).
---@param name string
---@param done? fun(ok: boolean, message: string?)
local function updateRemotePackage(name, done)
  local function reply(ok, why)
    remoteUpdating[name] = nil
    ecs.event.emit("onlr.packages")
    if done then
      done(ok, why)
    end
  end
  if not cache.P or not name:match("^[%w_]+$") or name == "onlr" then
    return reply(false, "No such package.")
  end
  local remote = remoteUpdates[name]
  if not (remote and isHttpUrl(remote.archive)) then
    return reply(false, ("No downloadable archive is known for %s."):format(name))
  end
  if remoteUpdating[name] then
    return
  end
  local projectFolder = cache.P.folder
  remoteUpdating[name] = true
  ecs.event.emit("onlr.packages")

  local req, reqErr = web.get(remote.archive, function(r)
    if not cache.P or cache.P.folder ~= projectFolder then
      remoteUpdating[name] = nil
      return
    end
    if r:status() ~= 200 then
      local status = r:status()
      return reply(false, ("Could not download %s from %s: %s"):format(name, remote.archive,
        status == -1 and r:error() or ("HTTP status " .. status)))
    end
    local body = r:body()
    if remote.sha256 then
      local sum = hash.of("sha256", body)
      if sum:lower() ~= remote.sha256:lower() then
        return reply(false, ("%s download did not match SHA-256 (%s, expected %s). Update cancelled."):format(
          name, sum, remote.sha256))
      end
    end
    local staging = absolute(".onlr/pkg-update-" .. name .. "/")
    fs.remove(staging)
    fs.makeFolder(staging)
    local okUnpack, unpackErr = unpackPackageArchive(remote.archive, body, staging)
    if not okUnpack then
      fs.remove(staging)
      return reply(false, ("Could not unpack %s: %s"):format(name, tostring(unpackErr)))
    end
    local pkgDir, locErr = locatePackageRoot(staging, remote.inside)
    if not pkgDir then
      fs.remove(staging)
      return reply(false, ("Invalid %s package archive: %s"):format(name, tostring(locErr)))
    end
    local manifest = packageManifest(pkgDir)
    if not manifest then
      fs.remove(staging)
      return reply(false, ("The downloaded %s manifest.lua could not be read."):format(name))
    end
    if manifest.name and manifest.name ~= name then
      fs.remove(staging)
      return reply(false, ("Archive is for package %s, not %s."):format(tostring(manifest.name), name))
    end
    local okReplace, repErr = replaceFolder(pkgDir, absolute("packages/" .. name))
    fs.remove(staging)
    if not okReplace then
      return reply(false, ("%s could not be replaced: %s"):format(name, tostring(repErr)))
    end
    remoteUpdates[name] = nil
    syncManifestPackages({ name }, {})
    local ver = type(manifest.version) == "string" and (" " .. manifest.version) or ""
    cache.say(("Updated %s%s from %s in packages/%s/."):format(name, ver, remote.archive, name))
    remoteUpdating[name] = nil
    packagesChanged()
    if done then
      done(true)
    end
  end)
  if not req then
    reply(false, "Could not start download: " .. tostring(reqErr))
  end
end

-- What of the project uses each of some packages (projectuses.lua, DESIGN 13.7): what names its folder's files, component types and module. Its
-- own files do not count. One pass finds the uses of every package, so the Packages panel marks each one used or not at once.
---@param names string[]
---@return table<string, onlr.editor.Use[]> uses by the package's name
local function usesOf(names)
  local paths, out = {}, {}
  for i, name in ipairs(names) do
    paths[i] = "packages/" .. name
  end
  local found = projectuses.ofAll(paths)
  for i, name in ipairs(names) do
    out[name] = found[paths[i]]
  end
  return out
end

-- What of the project uses a package (usesOf).
---@param name string
---@return onlr.editor.Use[]
local function packageUses(name)
  return usesOf({ name })[name]
end

-- After a package came, went or changed: its types known again, and the preview started again, as it loads them when it starts.
packagesChanged = function()
  scanTypes()
  forgetTypes(assert(cache.P))
  ecs.event.emit("onlr.restartPreview")
  ecs.event.emit("onlr.types")
  ecs.event.emit("onlr.packages")
end

-- Replaces a package of ONLR's in the project with ONLR's version, edits in its folder lost (DESIGN 11.2).
---@return boolean done
---@return string? message
local function updatePackage(name)
  if not cache.P or not name:match("^[%w_]+$") or name == "onlr" then
    return false, "No such package."
  end
  local src, source, upstream = packageOrigin(name)
  if not src then
    return false, ("ONLR has no package %s; it is the project's own."):format(name)
  end
  local done, why = replaceFolder(src, absolute("packages/" .. name))
  if not done then
    return false, ("%s could not be copied, so the project keeps its own: %s"):format(name, tostring(why))
  end
  syncManifestPackages({ name }, {})
  local ver = upstream and type(upstream.version) == "string" and (" " .. upstream.version) or ""
  cache.say(("Updated %s%s from %s in packages/%s/."):format(name, ver, source == "user" and "your packages folder" or "ONLR", name))
  packagesChanged()
  return true
end

-- Adds and removes the project's packages in one step, as the Packages panel's Apply does (DESIGN 11.2, 13.11): each of adds is
-- copied in from ONLR's or the user's packages folder, and each of removes goes to the system's trash, refused while anything uses
-- it. The manifest's packages follow, the types are read once and the preview starts once again, and the console says what was done.
---@param adds string[]
---@param removes string[]
---@return boolean done whether every one was done
---@return string? message why one was not
local function changePackages(adds, removes)
  if not cache.P then
    return false, "No project is open."
  end
  local added, removed, failed = {}, {}, {}
  for _, name in ipairs(adds) do
    if type(name) ~= "string" or not name:match("^[%w_]+$") or name == "onlr" then
      failed[#failed + 1] = ("%s is no package."):format(tostring(name))
    elseif not fs.info(absolute("packages/" .. name .. "/manifest.lua")) then
      local done, why = copyIn(name)
      if done then
        added[#added + 1] = name
      else
        failed[#failed + 1] = why
      end
    end
  end
  for _, name in ipairs(removes) do
    if type(name) ~= "string" or not name:match("^[%w_]+$") or name == "onlr" then
      failed[#failed + 1] = ("%s is no package."):format(tostring(name))
    elseif fs.info(absolute("packages/" .. name)) then
      local uses = packageUses(name)
      if #uses > 0 then
        failed[#failed + 1] = ("%s is used in %d place%s, such as %s."):format(name, #uses, #uses == 1 and "" or "s", uses[1].file)
      else
        local done, why = fs.trash(absolute("packages/" .. name))
        if done then
          removed[#removed + 1] = name
        else
          failed[#failed + 1] = ("%s could not be moved to the trash: %s"):format(name, tostring(why))
        end
      end
    end
  end
  syncManifestPackages(added, removed)
  if #added > 0 then
    cache.say(("Added %s to the project's packages/."):format(table.concat(added, ", ")))
  end
  if #removed > 0 then
    cache.say(("Moved %s from the project's packages/ to the trash."):format(table.concat(removed, ", ")))
  end
  if #added + #removed > 0 then
    packagesChanged()
  end
  if #failed > 0 then
    return false, table.concat(failed, " ")
  end
  return true
end

-- Removes a package from the project, refused while anything uses it (DESIGN 11.2).
---@return boolean done
---@return string? message
local function removePackage(name)
  return changePackages({}, { name })
end

-- The project's packages that nothing uses, which None unticks in the Packages panel.
---@return string[]
local function unusedPackages()
  local held = {}
  for _, entry in ipairs(packages()) do
    if entry.theirs then
      held[#held + 1] = entry.name
    end
  end
  local uses, list = usesOf(held), {}
  for _, name in ipairs(held) do
    if #uses[name] == 0 then
      list[#list + 1] = name
    end
  end
  return list
end

-- What of the project uses each of the project's packages, by name (usesOf).
---@return table<string, onlr.editor.Use[]>
local function usesOfPackages()
  local held = {}
  for _, entry in ipairs(packages()) do
    if entry.theirs then
      held[#held + 1] = entry.name
    end
  end
  return usesOf(held)
end

-- The component types of a folder of components, named from the package, with a folder's name for each folder under it (DESIGN 6.1).
local function typesIn(dir, prefix, package, out)
  for _, entry in ipairs(format.list(dir)) do
    if entry.type == "file" and entry.name:match("%.lua$") then
      out[#out + 1] = { name = prefix .. "." .. entry.name:gsub("%.lua$", ""), package = package }
    elseif entry.type == "folder" then
      typesIn(dir .. "/" .. entry.name, prefix .. "." .. entry.name, package, out)
    end
  end
end

-- The types of the packages that ONLR ships, or the user's folder holds, that the project lacks, each with its package: Add component
-- offers them, and adds the package with the first (DESIGN 11.2, 13.4).
---@return { name: string, package: string }[]
local function missingPackageTypes()
  local out = {}
  for _, entry in ipairs(packages()) do
    local src = not entry.theirs and packageSource(entry.name)
    if src then
      typesIn(src .. "/components", entry.name, entry.name, out)
    end
  end
  table.sort(out, function(a, b)
    return a.name < b.name
  end)
  return out
end

-- The components whose packages came in with them, whose needs come once the preview, started again with the package, answers them
local waiting = {}

-- Adds a component of a package that the project lacks: the package first, which the console says, then the component; the types that
-- it needs follow when the preview answers them (DESIGN 11.2, 13.4).
---@return boolean added
local function addPackageComponent(file, paths, typeName, package)
  local ok, why = addPackage(package, typeName)
  if not ok then
    cache.say(why or ("The %s package was not added."):format(package))
    return false
  end
  ecs.event.emit("onlr.packages")
  waiting[#waiting + 1] = { file = file, paths = paths, type = typeName }
  return (edits.addComponent(file, paths, typeName))
end

ecs.event.subscribe("onlr.types", function()
  for i = #waiting, 1, -1 do
    local w = waiting[i]
    if not cache.P then
      waiting[i] = nil
    elseif cache.P.answered[w.type] then
      table.remove(waiting, i)
      -- the component is there already, so only what it needs and the nodes lack is added; one that was undone meanwhile is left out
      local still = {}
      for _, path in ipairs(w.paths) do
        local node = tree(w.file).index[path]
        if node and node.components and node.components[w.type] then
          still[#still + 1] = path
        end
      end
      if #still > 0 then
        edits.addComponent(w.file, still, w.type)
      end
    end
  end
end)

local packaging = {
  packageSource = packageSource,
  manifestPackagesFor = manifestPackagesFor,
  restoreMissingPackages = restoreMissingPackages,
  addPackage = addPackage,
  missingPackageTypes = missingPackageTypes,
  addPackageComponent = addPackageComponent,
  scaleToWindow = scaleToWindow,
  packages = packages,
  packageUses = packageUses,
  updatePackage = updatePackage,
  removePackage = removePackage,
  changePackages = changePackages,
  unusedPackages = unusedPackages,
  usesOfPackages = usesOfPackages,
  dynamicRequires = dynamicRequires,
  remoteUpdates = function() return remoteUpdates end,
  remoteStatus = function() return remoteStatus end,
  isCheckingUpdates = function() return remoteChecking end,
  isUpdatingRemote = function(name) return remoteUpdating[name] == true end,
  hasRemoteSources = hasRemoteSources,
  checkRemoteUpdates = checkRemoteUpdates,
  updateRemotePackage = updateRemotePackage,
}
---The manifests of the project's packages, each with its folder's name, by name: what each declares for the editor, such as the
---messages that its components send and its effects (DESIGN 6.8, 11.2). A manifest that does not read is passed over.
---@return {name: string, manifest: table}[]
function packaging.manifests()
  local out = {}
  if not cache.P then
    return out
  end
  local entries = format.list(absolute("packages")) or {}
  table.sort(entries, function(a, b)
    return a.name < b.name
  end)
  for _, entry in ipairs(entries) do
    local path = absolute("packages/" .. entry.name .. "/manifest.lua")
    if entry.type == "folder" and fs.info(path) then
      local ok, manifest = pcall(function()
        return format.read(fs.read(path) or "", path)
      end)
      if ok and type(manifest) == "table" then
        out[#out + 1] = { name = entry.name, manifest = manifest }
      end
    end
  end
  return out
end

return packaging
