-- The open project's packages (DESIGN 11.2, 13.11): ONLR's beside the project's, copying one in, updating and removing one, and
-- what of the project uses one.

local ecs = require("ecs")
local fs = require("fs")
local format = require("format")
local resolve = require("resolve")
local cache = require("projectfiles")
local edits = require("projectedits")
local absolute, writeFile, walk, getFile, tree = cache.absolute, cache.writeFile, cache.walk, cache.getFile, cache.tree
local forgetTypes, scanTypes, edit, copyFolder = cache.forgetTypes, cache.scanTypes, cache.edit, cache.copyFolder
local replaceFolder, home = cache.replaceFolder, cache.home
local target, newNodeFile, nodeFiles = edits.target, edits.newNodeFile, edits.nodeFiles

-- Where user-added packages live outside projects, when OpenECS has a tool folder.
local function userPackagesFolder()
  local tool = ecs.path.known("tool")
  return tool and (tool .. "packages/") or nil
end

-- Resolves the upstream folder of a package by name (ONLR's built-in/first-party first, then the user's packages folder).
local function packageSource(name)
  if type(name) ~= "string" or name == "onlr" or not name:match("^[%w_]+$") then
    return nil
  end
  if fs.info(home() .. "packages/" .. name .. "/manifest.lua") then
    return home() .. "packages/" .. name
  end
  local user = userPackagesFolder()
  if user and fs.info(user .. name .. "/manifest.lua") then
    return user .. name
  end
end

-- Offers to copy ONLR packages declared in manifest.packages when their folders are missing from packages/, e.g. in a freshly cloned git repo.
local function restoreMissingPackages(folder)
  local manifestText = format.readFile(folder .. "manifest.lua")
  local okRead, manifest = pcall(format.read, manifestText or "", folder .. "manifest.lua")
  if not okRead or type(manifest) ~= "table" or type(manifest.packages) ~= "table" then
    return
  end
  local missing = {}
  for _, name in ipairs(manifest.packages) do
    if type(name) == "string" and name ~= "onlr" and not fs.info(folder .. "packages/" .. name .. "/manifest.lua") and packageSource(name) then
      missing[#missing + 1] = name
    end
  end
  if #missing == 0 then
    return
  end
  local answer = ecs.dialog.showMessage("Restore packages",
    ("The project lists %s in manifest.lua, which %s missing from packages/. Restore from ONLR?"):format(
      table.concat(missing, ", "), #missing == 1 and "is" or "are"),
    { "Restore", "Skip" })
  if answer ~= 1 then
    return
  end
  local restored = {}
  for _, name in ipairs(missing) do
    local src = assert(packageSource(name))
    local ok, why = copyFolder(src, folder .. "packages/" .. name)
    if not ok then
      ecs.dialog.showMessage("Restore packages",
        ("The package %s could not be copied: %s"):format(name, tostring(why)), { "OK" })
    else
      restored[#restored + 1] = name
    end
  end
  if #restored > 0 then
    cache.say(("Restored ONLR's %s in packages/."):format(table.concat(restored, ", ")))
  end
end

-- The manifest's packages, with the names of adds put in and those of removes taken out (DESIGN 3.2).
---@param adds string[]
---@param removes string[]
---@return boolean changed
local function syncManifestPackages(adds, removes)
  local file = getFile("manifest.lua")
  if not (file and file.data) then
    return false
  end
  local list, has, gone = {}, {}, {}
  for _, name in ipairs(removes) do
    gone[name] = true
  end
  for _, name in ipairs(type(file.data.packages) == "table" and file.data.packages or {}) do
    if name ~= "onlr" and not gone[name] and not has[name] then
      has[name] = true
      list[#list + 1] = name
    end
  end
  for _, name in ipairs(adds) do
    if name ~= "onlr" and not has[name] then
      has[name] = true
      list[#list + 1] = name
    end
  end
  table.sort(list)
  local nextList = #list > 0 and list or nil
  if format.same(file.data.packages, nextList) then
    return false
  end
  file.data.packages = nextList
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

-- A package's manifest, read as data, or nil.
local function packageManifest(folder)
  local text = format.readFile(folder .. "manifest.lua")
  local ok, data = pcall(format.read, text or "", "manifest.lua")
  return ok and type(data) == "table" and data or nil
end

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
-- the project's is older than ONLR's, and the component types that the project's holds.
---@return { name: string, group: "builtin"|"firstParty"|"user", ours: table?, user: table?, theirs: table?, older: boolean, types: string[] }[]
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
      byName[name] = { name = name, older = false, group = "user" }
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
  if cache.P then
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
    if entry.ours then
      entry.group = type(entry.ours.library) == "table" and "firstParty" or "builtin"
    else
      entry.group = "user"
    end
    entry.older = upstream ~= nil and entry.theirs ~= nil and older(entry.theirs.version, upstream.version)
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
  local src = packageSource(name)
  if not src then
    return false, ("ONLR has no package %s; it is the project's own."):format(name)
  end
  local done, why = replaceFolder(src, absolute("packages/" .. name))
  if not done then
    return false, ("%s could not be copied, so the project keeps its own: %s"):format(name, tostring(why))
  end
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
