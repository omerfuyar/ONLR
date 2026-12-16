-- The Packages panel (DESIGN 11.2, 13.11): ONLR's packages beside the project's, each a row with its version and Add or Update, and
-- the chosen one's description, library, component types and what of the project uses it, with Remove, which is refused while
-- anything does; Remove unused takes away every package that nothing uses.

local ecs = require("ecs")
local ui = require("ui")
local fs = require("fs")
local project = require("project")

local STYLES = ui.styles()

---@class onlr.editor.Packages
---@field panel ecs.Panel
---@field chosen string? the chosen package's name
---@field message string? why the last action was refused
-- The places of the elements with these ids, for a test.
local function rectsOf(panel, ids)
  local found = {}
  for _, id in ipairs(ids) do
    local r = ui.rect(panel, id)
    found[id] = r and { x = r.x, y = r.y, width = r.width, height = r.height }
  end
  return found
end

local Packages = {}
Packages.__index = Packages

-- What uses each package, found when it is shown, and forgotten at a change of the project's files.
---@type table<string, { file: string, how: string }[]>
local usesCache = {}

-- the open Packages panels, which a package's manifest, opened, chooses its package in
local shown = setmetatable({}, { __mode = "k" })

function Packages.create(panel, saved)
  local state = setmetatable({ panel = panel, chosen = type(saved) == "table" and saved.chosen or nil }, Packages)
  shown[state] = true
  return state
end

function Packages:saveState()
  local ids = { "removeUnused", "remove", "section:builtin", "section:firstParty", "section:user",
    "packages:builtin", "packages:firstParty", "packages:user" }
  for _, entry in ipairs(project.folder() ~= "" and project.packages() or {}) do
    ids[#ids + 1] = "Add" .. entry.name
    ids[#ids + 1] = "Update" .. entry.name
  end
  return { chosen = self.chosen, message = self.message, rects = rectsOf(self.panel, ids) }
end

local function usesOf(name)
  if not usesCache[name] then
    usesCache[name] = project.packageUses(name)
  end
  return usesCache[name]
end

-- What a row says of a package: its version, and whether the project holds it, an older one or one of its own.
local function status(entry)
  local upstream = entry.ours or entry.user
  if upstream and not entry.theirs then
    return upstream.version or "", "Add", "Copy it into the project's packages/"
  elseif entry.older then
    return ("%s \u{2192} %s"):format(entry.theirs.version or "?", upstream.version or "?"), "Update",
      "Replace the project's copy with the newer one"
  elseif not entry.ours and not entry.user then
    return (entry.theirs.version or "") .. "  the project's own", nil, nil
  end
  return (entry.theirs.version or "") .. "  in the project", nil, nil
end

-- The question before an update, which replaces the package's folder, so an edit made in it is lost.
local function update(self, name)
  local answer = ecs.dialog.showMessage("Update " .. name,
    ("The project's packages/%s/ is replaced with ONLR's. Changes made to its files are lost."):format(name), { "Update", "Cancel" })
  if answer == 1 then
    local ok, why = project.updatePackage(name)
    self.message = not ok and why or nil
  end
end

local function removeUnused(self)
  local names = project.unusedPackages()
  if #names == 0 then
    self.message = "Every package of the project is used."
    return
  end
  local answer = ecs.dialog.showMessage("Remove unused packages",
    ("Nothing in the project uses %s. Removing them makes the exported game smaller."):format(table.concat(names, ", ")),
    { "Remove", "Cancel" })
  if answer == 1 then
    for _, name in ipairs(names) do
      project.removePackage(name)
    end
    self.message = nil
  end
end

-- The chosen package: its description, version and licence, its library, its component types, and what uses it.
function Packages:details(entry)
  local manifest = entry.theirs or entry.ours or entry.user or {}
  local out = {}
  out[#out + 1] = ui.text(manifest.description or "No description.", { wrap = true })
  out[#out + 1] = ui.property("Version", nil, { ui.text(tostring(manifest.version or "?"), {}) })
  if manifest.license then
    out[#out + 1] = ui.property("Licence", nil, { ui.text(manifest.license, {}) })
  end
  local library = type(manifest.library) == "table" and manifest.library or nil
  if library then
    out[#out + 1] = ui.property("Library", { tooltip = library.source }, {
      ui.text(("%s, %s"):format(tostring(library.version or "?"), tostring(library.license or "?")), {}),
    })
  end
  local folder = entry.theirs and (project.folder() .. "packages/" .. entry.name .. "/components")
  local types = {}
  for _, file in ipairs(folder and fs.list(folder, "") or {}) do
    if file.type == "file" and file.name:match("%.lua$") then
      types[#types + 1] = entry.name .. "." .. file.name:gsub("%.lua$", "")
    end
  end
  if #types > 0 then
    table.sort(types)
    out[#out + 1] = ui.property("Components", nil, { ui.text(table.concat(types, ", "), { wrap = true }) })
  end
  if entry.theirs then
    local uses = usesOf(entry.name)
    local rows = {}
    for i, use in ipairs(uses) do
      rows[#rows + 1] = ui.button({ use.file, ui.text("  " .. use.how, { style = STYLES.note }) }, { id = "use" .. i, stretch = true,
        align = "start", tooltip = "Open it", onClick = function()
          require("shared").openFile(use.file)
        end })
    end
    if #rows == 0 then
      rows[1] = ui.text("Nothing in the project uses it.", { style = STYLES.note })
    end
    out[#out + 1] = ui.section("Used by", { id = "uses", fold = false }, rows)
    out[#out + 1] = ui.row({ gap = 8 }, {
      ui.space({}),
      ui.button("Remove", { id = "remove", disabled = #uses > 0,
        tooltip = #uses > 0 and "Used by the files above: take those uses away first" or "Delete packages/" .. entry.name .. "/",
        onClick = function()
          local ok, why = project.removePackage(entry.name)
          self.message = not ok and why or nil
        end }),
    })
  end
  return ui.section(entry.name, { id = "chosen", fold = false, icon = "folderPackage" }, out)
end

function Packages:view()
  if project.folder() == "" then
    return ui.column({ padding = 8 }, { require("fields").empty("No project is open.") })
  end
  local list = project.packages()
  local groups = { builtin = {}, firstParty = {}, user = {} }
  local groupEntries = { builtin = {}, firstParty = {}, user = {} }
  local chosenEntry, held = nil, 0
  for _, entry in ipairs(list) do
    held = held + (entry.theirs and 1 or 0)
    local version, action, tooltip = status(entry)
    if entry.name == self.chosen then
      chosenEntry = entry
    end
    local bucket = groups[entry.group] or groups.firstParty
    local entries = groupEntries[entry.group] or groupEntries.firstParty
    entries[#entries + 1] = entry
    bucket[#bucket + 1] = ui.row({ gap = 8 }, {
      ui.icon("folderPackage"),
      ui.text(entry.name, { grow = 1, width = 0, style = entry.theirs and nil or STYLES.note }),
      ui.text(version, { style = STYLES.note }),
      action and ui.button(action, { id = action .. entry.name, tooltip = tooltip, onClick = function()
        self.chosen = entry.name
        if action == "Add" then
          local ok, why = project.addPackage(entry.name)
          self.message = not ok and why or nil
        else
          update(self, entry.name)
        end
      end }) or false,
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
  local out = {
    ui.row({ gap = 8 }, {
      ui.text(("%d in the project"):format(held), { style = STYLES.note, grow = 1, width = 0 }),
      ui.button("Remove unused", { id = "removeUnused", tooltip = "Remove every package that nothing in the project uses",
        onClick = function()
          removeUnused(self)
        end }),
    }),
    ui.notice("info", "Every package adds to the exported game. Remove the ones that the game does not use."),
    self.message and ui.notice("warning", self.message) or false,
    ui.scroll({ id = "packages", grow = 1, height = 0 }, sections),
    chosenEntry and self:details(chosenEntry) or false,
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
  saveState = Packages.saveState,
}))

-- what uses a package is found again after any change of the project's files, as a save or a change on disk may add or take one
for _, name in ipairs({ "onlr.packages", "onlr.saved", "onlr.disk", "onlr.opened", "onlr.closed" }) do
  ecs.event.subscribe(name, function()
    usesCache = {}
  end)
end

return {
  ---Shows the Packages panel with a package chosen, as a double click on its manifest does (DESIGN 13.7).
  ---@param name string
  choose = function(name)
    require("shared").show("onlr.packages")
    for state in pairs(shown) do
      state.chosen = name
      state.message = nil
      state.panel:redraw()
    end
  end,
}
