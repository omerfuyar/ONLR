-- The Start panel (DESIGN 13.2): shown while no project is open, where the node view is. It holds New project, a form of the game's
-- name, the folder it goes in, its window and its packages, then Open project… and the projects opened last.

local ecs = require("ecs")
local ui = require("ui")
local fs = require("fs")
local project = require("project")
local shared = require("shared")

local STYLES = ui.styles()

-- A folder's name made of a game's name: small letters, digits and dashes, so it is a path on every system.
local function folderName(name)
  local slug = name:lower():gsub("[^%w%-_]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
  return slug ~= "" and slug or "game"
end

-- Where a new project goes at first: beside the project opened last, else the home folder.
local function firstLocation()
  local last = project.recent()[1]
  local beside = last and last:match("^(.*)[/\\][^/\\]+[/\\]?$")
  return beside or os.getenv("HOME") or os.getenv("USERPROFILE") or ""
end

-- The places of the elements with these ids, for a test.
local function rectsOf(panel, ids)
  local found = {}
  for _, id in ipairs(ids) do
    local r = ui.rect(panel, id)
    found[id] = r and { x = r.x, y = r.y, width = r.width, height = r.height }
  end
  return found
end

---@class onlr.editor.Start
---@field panel ecs.Panel
---@field form { name: string, location: string, width: integer, height: integer, pixelArt: boolean, packages: table<string, boolean> }
---@field message string? why the last Create was refused
local Start = {}
Start.__index = Start

function Start.create(panel)
  local packages = {}
  for _, entry in ipairs(project.packages()) do
    if entry.ours then
      packages[entry.name] = true
    end
  end
  return setmetatable({
    panel = panel,
    form = { name = "My game", location = firstLocation(), width = 1280, height = 720, pixelArt = true, packages = packages },
  }, Start)
end

function Start:target()
  local location = self.form.location:gsub("[/\\]+$", "")
  return location .. "/" .. folderName(self.form.name) .. "/"
end

function Start:createProject()
  local form = self.form
  local target = self:target()
  local list = fs.list(target, "")
  if list and #list > 0 then
    self.message = target .. " is not empty. Choose another name or folder."
    return
  end
  local names = {}
  for name, on in pairs(form.packages) do
    if on then
      names[#names + 1] = name
    end
  end
  table.sort(names)
  if not project.create(target, { name = form.name, width = form.width, height = form.height, pixelArt = form.pixelArt, packages = names }) then
    self.message = "The project could not be made in " .. target .. "."
  else
    self.message = nil
  end
end

function Start:newProject()
  local form = self.form
  local packages, count, all = {}, 0, 0
  for _, entry in ipairs(project.packages()) do
    if entry.ours then
      all = all + 1
      count = count + (form.packages[entry.name] and 1 or 0)
      packages[#packages + 1] = ui.toggle(form.packages[entry.name] == true, { id = "package:" .. entry.name, label = entry.name,
        tooltip = entry.ours.description, onChange = function(on)
          form.packages[entry.name] = on
        end })
    end
  end
  -- four packages to a row, so the form fits beside the Create button
  local rows = {}
  for i = 1, #packages, 4 do
    local cells = {}
    for j = i, math.min(i + 3, #packages) do
      cells[#cells + 1] = ui.row({ grow = 1, width = 0 }, { packages[j] })
    end
    for _ = #cells + 1, 4 do
      cells[#cells + 1] = ui.space({ grow = 1, width = 0 })
    end
    rows[#rows + 1] = ui.row({ gap = 8 }, cells)
  end
  local function setAll(on)
    for name in pairs(form.packages) do
      form.packages[name] = on
    end
  end
  return ui.section("New project", { id = "new", fold = false, icon = "folder" }, {
    ui.property("Name", { tooltip = "The game's name, which the window's title shows" }, {
      ui.field(form.name, { id = "name", onChange = function(text)
        form.name = text
        self.message = nil
      end }),
    }),
    ui.property("Location", { tooltip = "The folder that the project's folder goes in" }, {
      ui.field(form.location, { id = "location", onChange = function(text)
        form.location = text
        self.message = nil
      end }),
    }),
    ui.row({ gap = 8 }, {
      ui.text("The project: " .. self:target(), { style = STYLES.note, grow = 1, width = 0 }),
      ui.button("Choose folder\u{2026}", { id = "browse", tooltip = "Choose the folder that the project's folder goes in", onClick = function()
        ecs.dialog.show({ type = "openFolder", location = form.location ~= "" and form.location or nil }, function(files)
          if files and files[1] then
            form.location = files[1]
            self.panel:redraw()
          end
        end)
      end }),
    }),
    ui.property("Window", { tooltip = "The window's size in pixels; Project settings changes it later" }, {
      ui.row({ gap = 4 }, {
        ui.number(form.width, { id = "width", width = 80, min = 1, step = 1, unit = "px", onChange = function(value)
          form.width = math.floor(value)
        end }),
        ui.text("\u{00d7}", {}),
        ui.number(form.height, { id = "height", width = 80, min = 1, step = 1, unit = "px", onChange = function(value)
          form.height = math.floor(value)
        end }),
      }),
    }),
    ui.property("Pixel art", { tooltip = "Scale images without smoothing, so pixels stay sharp: the nearest filter" }, {
      ui.toggle(form.pixelArt, { id = "pixelArt", look = "switch", onChange = function(on)
        form.pixelArt = on
      end }),
    }),
    ui.section(("Packages, %d of %d"):format(count, all), { id = "packages", icon = "folderPackage" }, {
      ui.row({ gap = 8 }, {
        ui.button("All", { id = "all", onClick = function()
          setAll(true)
        end }),
        ui.button("None", { id = "none", onClick = function()
          setAll(false)
        end }),
      }),
      table.unpack(rows),
    }),
    ui.notice("info", "Every package adds to the exported game's size. Remove the ones that the game does not use, in the Packages panel."),
    self.message and ui.notice("error", self.message) or false,
    ui.row({ gap = 8 }, {
      ui.space({}),
      ui.button("Create", { id = "create", disabled = form.name == "" or form.location == "", onClick = function()
        self:createProject()
      end }),
    }),
  })
end

function Start:view()
  local out = {}
  if project.folder() ~= "" then
    out[#out + 1] = require("fields").empty("A project is open: " .. project.folder())
    return ui.scroll({ id = "start", padding = 8, gap = 8 }, out)
  end
  out[#out + 1] = self:newProject()
  local open = {
    ui.button("Open project\u{2026}", { id = "open", onClick = function()
      project.openProject()
    end }),
  }
  for i, folder in ipairs(project.recent()) do
    open[#open + 1] = ui.button(folder, { id = "recent" .. i, stretch = true, align = "start", tooltip = "Open this project again",
      onClick = function()
        project.open(folder)
      end })
  end
  out[#out + 1] = ui.section("Open", { id = "openSection", fold = false, icon = "folder" }, open)
  return ui.scroll({ id = "start", padding = 8, gap = 8 }, out)
end

function Start:saveState()
  local ids = { "name", "location", "width", "height", "pixelArt", "all", "none", "create", "open" }
  for name in pairs(self.form.packages) do
    ids[#ids + 1] = "package:" .. name
  end
  return { rects = rectsOf(self.panel, ids), message = self.message }
end

ecs.panel.registerType(ui.panelType({
  name = "start",
  title = "Start",
  open = "onlr.showStart",
  redrawOn = { "onlr.opened", "onlr.closed" },
  create = Start.create,
  view = Start.view,
  saveState = Start.saveState,
}))

-- Shows the Start panel where the node view is, in the workspace that is shown, while no project is open; one that is open goes when
-- a project opens.
local function show()
  if project.folder() ~= "" then
    return
  end
  local panel = ecs.layout.findByType("onlr.start")
  local here = ecs.workspace.getCurrent()
  if panel and panel.workspace == here then
    ecs.layout.focus(panel)
    return
  end
  local view = ecs.layout.findByType("onlr.view")
  if view and view.workspace == here then
    ecs.layout.open("onlr.start", nil, view, "center")
  else
    shared.show("onlr.start")
  end
end

ecs.event.subscribe("onlr.closed", show)
ecs.event.subscribe("onlr.opened", function()
  for _ = 1, 10 do
    local panel = ecs.layout.findByType("onlr.start")
    if not panel then
      break
    end
    ecs.layout.close(panel)
  end
end)
-- the editor that starts with no project shows it
ecs.timer.start(0, false, show)

return {
  functions = {
    showStart = { sig = "void()", doc = "Show the Start panel, which makes and opens projects", fn = show },
    -- File's New project closes the open project, after asking about unsaved work, and shows the Start panel's form
    newProject = { sig = "void()", doc = "New project", fn = function()
      if project.close() then
        show()
      end
    end },
  },
}
