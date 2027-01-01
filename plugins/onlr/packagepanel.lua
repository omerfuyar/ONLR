-- The Packages panel (DESIGN 11.2, 13.11): ONLR's packages beside the project's, each a row with a tick that says whether the
-- project holds it, its version and Update, marked unused when nothing uses it. Ticks change nothing until Apply, which adds and
-- removes them all at once; a package that anything uses keeps its tick. The chosen one's details say how many places use it,
-- and Show uses lists them in a menu (usedby.lua).

local ecs = require("ecs")
local ui = require("ui")
local console = require("console")
local project = require("project")
local packaging = require("projectpackages")
local fields = require("fields")
local shared = require("shared")
local usedby = require("usedby")

local STYLES = ui.styles()

---@class onlr.editor.Packages
---@field panel ecs.Panel
---@field chosen string? the chosen package's name
---@field want table<string, boolean> the ticks that differ from the project, by package: true adds it, false removes it
---@field message string? why the last action was refused

local Packages = {}
Packages.__index = Packages

-- What uses each of the project's packages, found when the panel first shows, and forgotten at a change of the project's files.
---@type table<string, onlr.editor.Use[]>?
local usesCache

-- the open Packages panels, which a package's manifest, opened, chooses its package in
local shown = setmetatable({}, { __mode = "k" })

function Packages.create(panel, saved)
  local state = setmetatable({ panel = panel, chosen = type(saved) == "table" and saved.chosen or nil, want = {} }, Packages)
  shown[state] = true
  return state
end

-- what the panel reads back when it opens again (DESIGN 13.1)
function Packages:saveState()
  return { chosen = self.chosen }
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1)
function Packages:testState()
  local ids = { "all", "none", "apply", "cancel", "showUses", "checkUpdates", "showDynamic", "packages", "chosenScroll",
    "section:builtin", "section:firstParty", "section:user",
    "packages:builtin", "packages:firstParty", "packages:user" }
  for _, entry in ipairs(project.folder() ~= "" and project.packages() or {}) do
    ids[#ids + 1] = "tick:" .. entry.name
    ids[#ids + 1] = "Update" .. entry.name
    ids[#ids + 1] = "Open" .. entry.name
  end
  return {
    chosen = self.chosen,
    want = self.want,
    message = self.message,
    status = packaging.remoteStatus(),
    checkingUpdates = packaging.isCheckingUpdates(),
    dynamicRequires = project.folder() ~= "" and packaging.dynamicRequires() or {},
    remoteUpdates = packaging.remoteUpdates(),
    rects = fields.rects(self.panel, ids),
  }
end

local function uses()
  if not usesCache then
    usesCache = project.usesOfPackages()
  end
  return usesCache
end

-- What a row says of a package: its version, or the project's and ONLR's/remote's newer/changed copy with Update/Open, or that it is the project's own.
local function version(entry, remote)
  local upstream = entry.ours or entry.user
  if not entry.theirs then
    return upstream and upstream.version or "", nil
  elseif entry.older then
    return ("%s \u{2192} %s"):format(entry.theirs.version or "?", upstream.version or "?"), "local"
  elseif entry.changed then
    return ("%s · changed"):format(entry.theirs.version or "?"), "local"
  elseif remote and remote.older then
    return ("%s \u{2192} %s"):format(entry.theirs.version or "?", remote.version or "?"), remote.archive and "remote" or "open"
  elseif entry.newer then
    return ("%s · newer than local"):format(entry.theirs.version or "?"), nil
  elseif not upstream then
    return (entry.theirs.version or "") .. "  the project's own", nil
  end
  return entry.theirs.version or "", nil
end

-- Lists dynamic require(...) script lines in a menu, grouped by file, matching usedby.show (DESIGN 13.11).
local function showDynamicMenu(panel, list)
  local entries, file = {}, nil
  for _, item in ipairs(list) do
    if item.file ~= file then
      file = item.file
      entries[#entries + 1] = { label = file, heading = true }
    end
    entries[#entries + 1] = {
      label = "line " .. item.line,
      tooltip = item.text,
      onClick = function()
        console.open(item.file, item.line)
      end,
    }
  end
  panel:openMenu(entries)
end

-- Counts distinct script files in a dynamicRequires() list.
local function dynamicFileCount(list)
  local seen, n = {}, 0
  for _, item in ipairs(list) do
    if not seen[item.file] then
      seen[item.file] = true
      n = n + 1
    end
  end
  return n
end

-- Downloads and replaces a user package from its remote archive after explicit confirmation (DESIGN 11.2, 13.11).
local function updateRemote(self, entry, remote)
  local name = entry.name
  local checkNote = remote.sha256 and "SHA-256 will be verified before unpacking." or "No SHA-256 checksum was provided by the remote manifest."
  local message = ("Download %s %s from %s and replace packages/%s/? Changes made inside packages/%s/ will be lost.\n\n%s"):format(
    name, tostring(remote.version or ""), tostring(remote.archive), name, name, checkNote)
  local answer = ecs.dialog.showMessage("Update " .. name, message, { "Update", "Cancel" })
  if answer == 1 then
    self.message = nil
    packaging.updateRemotePackage(name, function(ok, why)
      if not ok then
        self.message = why
      end
      self.panel:redraw()
    end)
  end
end

-- Human-readable label for a package's recorded source.
local function sourceLabel(entry)
  if entry.source == "onlr" then
    return "ONLR"
  elseif entry.source == "user" then
    return "User's"
  end
  return tostring(entry.source or "local")
end

-- The question before an update, which replaces the package's folder, so an edit made in it is lost.
local function update(self, entry)
  local name = entry.name
  local from = entry.user and "your packages folder" or "ONLR"
  local message = entry.changed
    and ("The files in packages/%s/ differ from %s's copy. Updating replaces the folder, and changes made inside it are lost."):format(name, from)
    or ("The project's packages/%s/ is replaced with %s's. Changes made to its files are lost."):format(name, from)
  local answer = ecs.dialog.showMessage("Update " .. name, message, { "Update", "Cancel" })
  if answer == 1 then
    local ok, why = project.updatePackage(name)
    self.message = not ok and why or nil
  end
end

-- The ticks that differ from the project, as the names to add and to remove, each sorted.
local function pending(self)
  local adds, removes = {}, {}
  for name, on in pairs(self.want) do
    if on then
      adds[#adds + 1] = name
    else
      removes[#removes + 1] = name
    end
  end
  table.sort(adds)
  table.sort(removes)
  return adds, removes
end

-- Apply: every changed tick at once, after asking when packages go, as their folders move to the trash.
local function apply(self)
  local adds, removes = pending(self)
  if #removes > 0 then
    local msg = ("%s will be moved from packages/ to the trash."):format(table.concat(removes, ", "))
    local dynamic = packaging.dynamicRequires()
    if #dynamic > 0 then
      local files = dynamicFileCount(dynamic)
      msg = msg .. ("\n\nNote: %d script%s call%s require(...) dynamically, so unused marks may miss packages loaded that way."):format(
        files, files == 1 and "" or "s", files == 1 and "s" or "")
    end
    local answer = ecs.dialog.showMessage("Remove packages", msg, { "Apply", "Cancel" })
    if answer ~= 1 then
      return
    end
  end
  local ok, why = project.changePackages(adds, removes)
  self.want = {}
  self.message = not ok and why or nil
end

-- All ticks every package that the project can hold; None unticks every one that nothing uses, which keeps its tick.
local function tickAll(self, on)
  local used = uses()
  for _, entry in ipairs(project.packages()) do
    local holds = entry.theirs ~= nil
    if on and not holds and (entry.ours or entry.user) then
      self.want[entry.name] = true
    elseif not on and holds and #(used[entry.name] or {}) == 0 then
      self.want[entry.name] = false
    elseif holds == on then
      self.want[entry.name] = nil
    end
  end
  self.message = nil
end

-- The chosen package: its description, version and licence, its library, its component types, and how many places use it.
function Packages:details(entry)
  local manifest = entry.theirs or entry.ours or entry.user or {}
  local out = {}
  out[#out + 1] = ui.text(manifest.description or "No description.", { wrap = true })
  out[#out + 1] = ui.property("Version", nil, { ui.text(tostring(manifest.version or "?"), {}) })
  out[#out + 1] = ui.property("Source", { tooltip = type(manifest.source) == "string" and manifest.source or nil }, {
    ui.text(type(manifest.source) == "string" and manifest.source or sourceLabel(entry), { wrap = true }),
  })
  local remote = packaging.remoteUpdates()[entry.name]
  if remote and remote.error then
    out[#out + 1] = ui.notice("warning", "Update check failed: " .. remote.error)
  elseif remote and remote.older then
    out[#out + 1] = ui.notice("info", ("Version %s is available from %s."):format(tostring(remote.version), tostring(remote.page or manifest.source)))
  end
  if manifest.license then
    out[#out + 1] = ui.property("Licence", nil, { ui.text(manifest.license, {}) })
  end
  local library = type(manifest.library) == "table" and manifest.library or nil
  if library then
    out[#out + 1] = ui.property("Library", { tooltip = library.source }, {
      ui.text(("%s, %s"):format(tostring(library.version or "?"), tostring(library.license or "?")), {}),
    })
  end
  if #entry.types > 0 then
    out[#out + 1] = ui.property("Components", nil, { ui.text(table.concat(entry.types, ", "), { wrap = true }) })
  end
  if entry.theirs then
    out[#out + 1] = usedby.row(self.panel, "packages/" .. entry.name)
  end
  return ui.section(entry.name, { id = "chosen", fold = false, icon = "folderPackage" }, out)
end

function Packages:view()
  if project.folder() == "" then
    return ui.column({ padding = 8 }, { fields.noProject() })
  end
  local list = project.packages()
  local used = uses()
  local dynamic = packaging.dynamicRequires()
  local remotes = packaging.remoteUpdates()
  local groups = { builtin = {}, firstParty = {}, user = {} }
  local groupEntries = { builtin = {}, firstParty = {}, user = {} }
  local chosenEntry, held = nil, 0
  for _, entry in ipairs(list) do
    local holds = entry.theirs ~= nil
    held = held + (holds and 1 or 0)
    -- a tick that no longer differs from the project, as after an Add component of its package, is no change
    if self.want[entry.name] == holds then
      self.want[entry.name] = nil
    end
    local want = self.want[entry.name]
    local on = want == nil and holds or want
    local count = #(used[entry.name] or {})
    if entry.name == self.chosen then
      chosenEntry = entry
    end
    local remote = remotes[entry.name]
    local text, action = version(entry, remote)
    local updating = packaging.isUpdatingRemote(entry.name)
    local mark = want == true and "to add" or want == false and "to remove" or (holds and count == 0 and "unused") or nil
    local locked = holds and count > 0
    local bucket = groups[entry.group] or groups.firstParty
    local entries = groupEntries[entry.group] or groupEntries.firstParty
    entries[#entries + 1] = entry
    ---@type ui.Element|false
    local actionBtn = false
    if updating then
      actionBtn = ui.button("Updating\u{2026}", { id = "Update" .. entry.name, disabled = true })
    elseif action == "local" then
      actionBtn = ui.button("Update", { id = "Update" .. entry.name,
        tooltip = entry.changed and "Files differ from the source copy; click to replace" or "Replace the project's copy with the newer one",
        onClick = function()
          self.chosen = entry.name
          update(self, entry)
        end })
    elseif action == "remote" then
      actionBtn = ui.button("Update", { id = "Update" .. entry.name,
        tooltip = "Download and replace with version " .. tostring(remote.version or ""),
        onClick = function()
          self.chosen = entry.name
          updateRemote(self, entry, remote)
        end })
    elseif action == "open" then
      actionBtn = ui.button("Open", { id = "Open" .. entry.name,
        tooltip = "Open " .. tostring(remote.page or "") .. " in your browser",
        onClick = function()
          self.chosen = entry.name
          if remote.page then
            ecs.app.openURL(remote.page)
          end
        end })
    end
    bucket[#bucket + 1] = ui.row({ gap = 8 }, {
      ui.toggle(on, { id = "tick:" .. entry.name, disabled = locked,
        tooltip = locked and ("Used in %d place%s; remove those uses first"):format(count, count == 1 and "" or "s")
          or (on and "In the project" or "Not in the project"),
        onChange = function(value)
          self.want[entry.name] = value ~= holds and value or nil
          self.message = nil
        end }),
      ui.icon("folderPackage"),
      ui.text(entry.name, { grow = 1, width = 0, style = on and nil or STYLES.note }),
      mark and ui.text(mark, { style = STYLES.note }) or false,
      ui.text(text, { style = STYLES.note }),
      actionBtn,
    })
  end
  local sections = {}
  for _, spec in ipairs({
    { key = "builtin", title = "Built-in (LÖVE)" },
    { key = "firstParty", title = "First-party" },
    { key = "user", title = "User's" },
  }) do
    local rows = groups[spec.key]
    local entries = groupEntries[spec.key]
    if #rows > 0 then
      local sectionSelected
      for idx, entry in ipairs(entries) do
        if entry.name == self.chosen then
          sectionSelected = idx
        end
      end
      sections[#sections + 1] = ui.section(spec.title, { id = "section:" .. spec.key }, {
        ui.list({ id = "packages:" .. spec.key, selected = sectionSelected, onSelect = function(item)
          self.chosen = entries[item] and entries[item].name
          self.message = nil
        end }, rows),
      })
    end
  end
  local adds, removes = pending(self)
  local changes = #adds + #removes > 0
  local label = "Apply"
  if changes then
    local parts = {}
    if #adds > 0 then
      parts[#parts + 1] = "add " .. #adds
    end
    if #removes > 0 then
      parts[#parts + 1] = "remove " .. #removes
    end
    label = "Apply: " .. table.concat(parts, ", ")
  end
  local checking = packaging.isCheckingUpdates()
  local canCheck = not checking and packaging.hasRemoteSources()
  local remoteStatus = packaging.remoteStatus()
  local dynFiles = #dynamic > 0 and dynamicFileCount(dynamic) or 0
  local out = {
    ui.row({ gap = 8 }, {
      ui.text(("%d in the project"):format(held), { style = STYLES.note, grow = 1, width = 0 }),
      ui.button(checking and "Checking\u{2026}" or "Check updates", {
        id = "checkUpdates",
        disabled = not canCheck,
        tooltip = checking and "Checking user packages for updates"
          or (canCheck and "Check installed user packages with a source URL for newer versions"
            or "No installed user packages declare a remote source URL"),
        onClick = function()
          self.message = nil
          packaging.checkRemoteUpdates()
        end,
      }),
      ui.button("All", { id = "all", tooltip = "Tick every package", onClick = function()
        tickAll(self, true)
      end }),
      ui.button("None", { id = "none", tooltip = "Untick every package that nothing uses", onClick = function()
        tickAll(self, false)
      end }),
    }),
    ui.notice("info", "Each package increases export size; remove unused ones."),
    dynFiles > 0 and ui.notice("warning",
      ("%d script%s call%s require(...) dynamically; unused marks may be incomplete."):format(
        dynFiles, dynFiles == 1 and "" or "s", dynFiles == 1 and "s" or ""), nil, {
        ui.button("Show", { id = "showDynamic", tooltip = "List dynamic require(...) calls to open each line", onClick = function()
          showDynamicMenu(self.panel, dynamic)
        end }),
      }) or false,
    remoteStatus and ui.notice("info", remoteStatus) or false,
    self.message and ui.notice("warning", self.message) or false,
    ui.scroll({ id = "packages", grow = 1, height = 0 }, sections),
    ui.row({ gap = 8 }, {
      ui.button(label, { id = "apply", grow = 1, disabled = not changes,
        tooltip = changes and "Add and remove the ticked packages" or "Tick or untick packages to change them",
        onClick = function()
          apply(self)
        end }),
      ui.button("Cancel", { id = "cancel", disabled = not changes, tooltip = "Put the ticks back as the project is", onClick = function()
        self.want = {}
        self.message = nil
      end }),
    }),
    chosenEntry and ui.scroll({ id = "chosenScroll", height = 230, grow = 0 }, {
      self:details(chosenEntry),
    }) or ui.text("Select a package to see its details.", { id = "chosenScroll", style = STYLES.note }),
  }
  return ui.column({ padding = 8, gap = 8 }, out)
end

ecs.panel.registerType(ui.panelType({
  name = "packages",
  title = "Packages",
  category = "Project",
  open = "onlr.showPackages",
  redrawOn = { "onlr.opened", "onlr.closed", "onlr.packages", "onlr.saved", "onlr.disk" },
  create = Packages.create,
  view = Packages.view,
  saveState = Packages.saveState, testState = Packages.testState,
}))

-- what uses a package is found again after any change of the project's files, as a save or a change on disk may add or take one
for _, name in ipairs({ "onlr.packages", "onlr.saved", "onlr.disk", "onlr.opened", "onlr.closed" }) do
  ecs.event.subscribe(name, function()
    usesCache = nil
  end)
end

return {
  ---Shows the Packages panel with a package chosen, as a double click on its manifest does (DESIGN 13.7).
  ---@param name string
  choose = function(name)
    shared.show("onlr.packages")
    for state in pairs(shown) do
      state.chosen = name
      state.message = nil
      state.panel:redraw()
    end
  end,
}
