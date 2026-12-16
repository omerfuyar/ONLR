-- The Start panel (DESIGN 13.2): shown while no project is open, where the node view is. It holds New project, a form of the game's
-- name, the folder it goes in, its window and its packages, then Open project… and the projects opened last.

local ecs = require("ecs")
local ui = require("ui")
local fs = require("fs")
local project = require("project")
local shared = require("shared")
local fields = require("fields")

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
---@field form { name: string, location: string, width: integer, height: integer, windowLinked: boolean, packages: table<string, boolean> }
---@field message string? why the last Create was refused
local Start = {}
Start.__index = Start

function Start.create(panel)
  local packages = {}
  for _, entry in ipairs(project.packages()) do
    if entry.ours or entry.user then
      packages[entry.name] = entry.group == "builtin"
    end
  end
  return setmetatable({
    panel = panel,
    form = { name = "My game", location = firstLocation(), width = 1280, height = 720, windowLinked = false, packages = packages },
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
  if not project.create(target, { name = form.name, width = form.width, height = form.height, packages = names }) then
    self.message = "The project could not be made in " .. target .. "."
  else
    self.message = nil
  end
end

function Start:newProject()
  local form = self.form
  local groups = { builtin = {}, firstParty = {}, user = {} }
  local count, all = 0, 0
  for _, entry in ipairs(project.packages()) do
    local manifest = entry.ours or entry.user
    if manifest then
      all = all + 1
      if form.packages[entry.name] == nil then
        form.packages[entry.name] = entry.group == "builtin"
      end
      count = count + (form.packages[entry.name] and 1 or 0)
      local desc = manifest.description or ""
      local list = groups[entry.group] or groups.firstParty
      list[#list + 1] = ui.column({
        width = 200,
        padding = 8,
        gap = 4,
        background = "panel",
        border = "frame",
        tooltip = desc ~= "" and desc or entry.name,
      }, {
        ui.toggle(form.packages[entry.name] == true, {
          id = "package:" .. entry.name,
          label = entry.name,
          onChange = function(on)
            form.packages[entry.name] = on
          end,
        }),
        desc ~= "" and ui.text(desc, { style = STYLES.note, wrap = true, maxLines = 2 }) or false,
      })
    end
  end
  local packageSections = {
    ui.row({ gap = 8 }, {
      ui.button("All", { id = "all", onClick = function()
        for name in pairs(form.packages) do
          form.packages[name] = true
        end
      end }),
      ui.button("None", { id = "none", onClick = function()
        for name in pairs(form.packages) do
          form.packages[name] = false
        end
      end }),
    }),
    ui.notice("info", "Every package adds to the exported game's size. Remove the ones that the game does not use, in the Packages panel."),
  }
  for _, spec in ipairs({
    { key = "builtin", title = "Built-in (LÖVE)", list = groups.builtin },
    { key = "firstParty", title = "First-party", list = groups.firstParty },
    { key = "user", title = "User's", list = groups.user },
  }) do
    if #spec.list > 0 then
      packageSections[#packageSections + 1] = ui.section(spec.title, { id = "packages:" .. spec.key, fold = false }, {
        ui.row({ wrap = true, gap = 8, stretch = true, align = "start" }, spec.list),
      })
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
      ui.row({ gap = 4, align = "center" }, {
        ui.number(form.width, { id = "width", width = 80, min = 1, step = 1, unit = "px", onChange = function(value)
          local nextW = math.max(1, math.floor(value + 0.5))
          if form.windowLinked then
            form.height = fields.scalePartner(form.width, form.height, nextW, 1, true)
          end
          form.width = nextW
        end }),
        ui.text("\u{00d7}", {}),
        ui.number(form.height, { id = "height", width = 80, min = 1, step = 1, unit = "px", onChange = function(value)
          local nextH = math.max(1, math.floor(value + 0.5))
          if form.windowLinked then
            form.width = fields.scalePartner(form.height, form.width, nextH, 1, true)
          end
          form.height = nextH
        end }),
        fields.linkButton("windowLink", form.windowLinked == true, function()
          form.windowLinked = not form.windowLinked
          self.panel:redraw()
        end),
      }),
    }),
    ui.section(("Packages, %d of %d"):format(count, all), { id = "packages", icon = "folderPackage" }, packageSections),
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
  local ids = { "name", "location", "width", "height", "windowLink", "all", "none", "create", "open", "recent1",
    "packages:builtin", "packages:firstParty", "packages:user" }
  for name in pairs(self.form.packages) do
    ids[#ids + 1] = "package:" .. name
  end
  return {
    rects = rectsOf(self.panel, ids),
    message = self.message,
    width = self.form.width,
    height = self.form.height,
    packages = self.form.packages,
  }
end

ecs.panel.registerType(ui.panelType({
  name = "start",
  title = "Start",
  category = "Project",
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
