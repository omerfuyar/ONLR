-- The open project's packages (DESIGN 11.2, 13.11): ONLR's beside the project's, copying one in, updating and removing one, and
-- what of the project uses one.

local ecs = require("ecs")
local fs = require("fs")
local format = require("format")
local resolve = require("resolve")
local cache = require("projectfiles")
local edits = require("projectedits")
local assets = require("projectassets")
local absolute, writeFile, walk, getFile, tree = cache.absolute, cache.writeFile, cache.walk, cache.getFile, cache.tree
local forgetTypes, scanTypes, edit, copyFolder = cache.forgetTypes, cache.scanTypes, cache.edit, cache.copyFolder
local replaceFolder, home = cache.replaceFolder, cache.home
local target, newNodeFile, nodeFiles = edits.target, assets.newNodeFile, assets.nodeFiles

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

-- Converts manifest.packages into a map of name -> { version?, source? }, accepting legacy string lists too.
---@param raw any
---@return table<string, { version?: string, source?: string }>
local function normalizeManifestPackages(raw)
  local out = {}
  if type(raw) ~= "table" then
    return out
  end
  if raw[1] ~= nil then
    for _, name in ipairs(raw) do
      if type(name) == "string" and name ~= "onlr" then
        out[name] = {}
      end
    end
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
  local declared = normalizeManifestPackages(manifest.packages)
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
  local map = normalizeManifestPackages(file.data.packages)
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
  local done, why = copyFolder(src, absolute("packages/" .. name))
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
  if made then
    local ok, message = newNodeFile(top)
    if not ok then
      return false, message
    end
  end
  local file = getFile(top)
  if not (file and file.data) then
    return false, top .. " is not a node file that loads."
  end
  local window = type(data.window) == "table" and data.window or {}
  local changed = edit("Scale the game to the window", function(touch)
    touch("manifest.lua").topNode = top
    touch(top)
    local first = tree(top).first
    local screen = resolve.component(target(first, true), "onlr.screen", true)
    screen.width, screen.height = window.width or 800, window.height or 600
  end)
  if changed then
    cache.say(("Scale to window gave the top node of %s%s an onlr.screen of %dx%d."):format(top, made and ", a new node file," or "",
      window.width or 800, window.height or 600))
  end
  return changed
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
    manifestPkgs = normalizeManifestPackages(mf and mf.data and mf.data.packages)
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
  end)
end

-- What of the project uses each package, each a file and how: a node of a node file with one of its component types, or a file of
-- the project's own, outside packages/, that requires it, a graph that names one of its types, or one that names one of its files.
-- One pass over the project's files finds the uses of every package, so the Packages panel marks each one used or not at once.
---@param names string[]
---@return table<string, { file: string, how: string }[]>
local function usesOf(names)
  local found = {}
  for _, name in ipairs(names) do
    found[name] = {}
  end
  if not cache.P then
    return found
  end
  local seen = {}
  local function use(name, file, how)
    seen[name] = seen[name] or {}
    if not seen[name][file] then
      seen[name][file] = true
      table.insert(found[name], { file = file, how = how })
    end
  end
  local byPrefix = {}
  for _, name in ipairs(names) do
    byPrefix[name] = { prefix = name .. ".", own = "packages/" .. name .. "/", quoted = (name:gsub("%p", "%%%0")) }
  end
  for _, file in ipairs(nodeFiles()) do
    for _, node in ipairs(tree(file).order or {}) do
      for typeName in pairs(node.components) do
        local name = typeName:match("^([^.]+)%.")
        local spec = name and byPrefix[name]
        -- a package's own node files use its types, as its components do, and are not the project's uses
        if spec and file:sub(1, #spec.own) ~= spec.own then
          use(name, file, typeName .. " on " .. (node.name or node.path))
        end
      end
    end
  end
  walk("", function(path)
    -- the packages' own files, the engine's too, are not the project's uses: they name one another in their comments and definitions
    if not path:match("%.lua$") or path:match("^packages/") or path:match("^build/") then
      return
    end
    local text = format.readFile(absolute(path)) or ""
    if path == "manifest.lua" then
      -- the manifest names a package's file as a node or an icon; its exclude, which leaves the package's definitions out, is no use
      local manifest = getFile("manifest.lua")
      local fields = format.copy(manifest and manifest.data or {})
      fields.exclude = nil
      text = format.write(fields, "data")
    end
    local graph = path:match("ira%-scripts/") or path:match("ira%-shaders/")
    for _, name in ipairs(names) do
      local spec = byPrefix[name]
      if not (seen[name] and seen[name][path]) then
        if text:match("require%s*%(?%s*[\"']" .. spec.quoted .. "[\"'.]") then
          use(name, path, "requires " .. name)
        elseif graph and text:match("[\"']" .. spec.quoted .. "%.[%w_]+[\"']") then
          use(name, path, "names a type of " .. name)
        elseif text:find(spec.own, 1, true) then
          use(name, path, "names a file of " .. name)
        end
      end
    end
  end)
  for _, uses in pairs(found) do
    table.sort(uses, function(a, b)
      return a.file < b.file
    end)
  end
  return found
end

-- What of the project uses a package (usesOf).
---@param name string
---@return { file: string, how: string }[]
local function packageUses(name)
  return usesOf({ name })[name]
end

-- After a package came, went or changed: its types known again, and the preview started again, as it loads them when it starts.
local function packagesChanged()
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
        failed[#failed + 1] = ("%s is used by %d file%s, such as %s."):format(name, #uses, #uses == 1 and "" or "s", uses[1].file)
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
---@return table<string, { file: string, how: string }[]>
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
