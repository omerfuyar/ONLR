-- The project settings panel: the fields of the project's manifest (DESIGN 3.2) in sections, and under Editor the editor's settings of
-- the project (DESIGN 13.2). With no project open, it lists the projects opened last (DESIGN 13.2).

local ecs = require("ecs")
local console = require("console")
local ui = require("ui")
local agents = require("agents")
local project = require("project")
local shared = require("shared")
local fields = require("fields")
local layerrows = require("layerrows")

local STYLES = ui.styles()
local FILTERS = { "linear", "nearest" }
local ORIENTATIONS = { "Landscape", "Portrait", "Follow the phone" } -- the manifest's orientation: landscape, portrait, any
-- The editor's numbers of the project under Editor, kept in .onlr/editor.lua (DESIGN 13.3).
local EDITOR = {
  { setting = "grid", title = "Grid", default = 32, min = 1, unit = "px", tooltip = "Grid snap size in pixels" },
  { setting = "gridX", title = "X multiplier", default = 1, min = 0.01, step = 0.01, tooltip = "Horizontal grid scale multiplier" },
  { setting = "gridY", title = "Y multiplier", default = 1, min = 0.01, step = 0.01,
    tooltip = "Vertical grid scale multiplier (such as 0.5 to halve cell height)" },
  { setting = "turnStep", title = "Rotate step", default = 15, min = 1, step = 1, unit = "°", tooltip = "Rotation snap step in degrees" },
  { setting = "scaleStep", title = "Scale step", default = 0.1, min = 0.01, step = 0.01, tooltip = "Scale snap step" },
}

-- What the section AI agents says, by whether the project is ready for one (DESIGN 13.15).
local AGENTS = {
  no = "An AI agent, such as Claude Code, can work on this project with ONLR's tools: change nodes, check, play, take pictures and export.",
  old = "This project was set up with another ONLR, or ONLR was moved since.",
  yes = "An AI agent that starts in this project's folder gets ONLR's tools.",
}

---A panel of the project settings.
---@class onlr.editor.Settings
---@field panel ecs.Panel
---@field windowLinked boolean? whether the window's width and height change together
---@field typedLayer { id: string, text: string, refused: string? }? the name of a layer that is typed, and why it was refused
---@field newLayer string? the folder of the project that a new layer's name is typed for
---@field ids string[]? the shown elements', for a test
local Settings = {}
Settings.__index = Settings

function Settings.create(panel)
  return setmetatable({ panel = panel }, Settings)
end

-- With no project, it says so: the Start panel makes and opens projects (DESIGN 13.2).
local function noProject(out)
  out[#out + 1] = fields.noProject()
end

-- The manifest's fields in sections by what they are about, each a property row whose control is at the row's right edge, then the
-- editor's own settings of the project under Editor (DESIGN 13.2). ui keeps which sections are closed.
function Settings:view()
  local out = {}
  -- the manifest's changes that are not saved mark the panel, so OpenECS asks before it closes (DESIGN 13.6)
  local file = project.folder() ~= "" and project.file("manifest.lua") or nil
  self.panel.unsaved = file ~= nil and file.dirty == true
  if project.folder() == "" then
    noProject(out)
    return ui.scroll({ id = "settings", padding = 8, gap = 8 }, out)
  end
  local manifest = project.manifest()
  out[#out + 1] = ui.text(project.folder(), { style = STYLES.note })
  if not manifest then
    out[#out + 1] = ui.notice("error", project.file("manifest.lua").error or "The manifest does not load.")
    return ui.scroll({ id = "settings", padding = 8, gap = 8 }, out)
  end
  local function write(field)
    return function(new)
      project.setManifest(field, new)
    end
  end
  -- a row whose value differs from its default shows its name in the accent and a reset at its end, which leaves the field out of the
  -- manifest, so its default holds again, as the inspector's rows do (DESIGN 13.2, 13.4)
  local function row(id, title, tooltip, control, changed, reset)
    return ui.property(changed and { { text = title, color = "accent" } } or title, { tooltip = tooltip }, {
      control, changed and fields.reset(id, "Reset to default", reset) or false,
    })
  end
  local function unset(field)
    return function()
      project.setManifest(field, nil)
    end
  end
  local function text(field, title, tooltip)
    return ui.property(title, { tooltip = tooltip }, {
      ui.field(tostring(manifest[field] or ""), { id = field, tooltip = "Press Enter to save to manifest", onSubmit = write(field) }),
    })
  end
  local function number(field, title, value, default, least, tooltip)
    return row(field, title, tooltip, ui.number(value or default, { id = field, min = least, step = 1, tooltip = "Press Enter to save to manifest", onSubmit = write(field) }),
      value ~= nil and value ~= default, unset(field))
  end
  local function switch(field, title, on, tooltip)
    return row(field, title, tooltip, ui.toggle(on, { id = field, onChange = function(new)
      project.setManifest(field, new or nil)
    end }), on, unset(field))
  end
  -- a node file of the project, as the inspector's references are (DESIGN 13.4): its path, the dialog and a list by folder; the top
  -- node may be none, which the list's None and an empty path give
  -- the top node, which may be none, resets to none; the start node has no default, as a game needs one
  local function nodeFile(field, title, none, tooltip)
    local reference = fields.reference(self.panel, field, type(manifest[field]) == "string" and manifest[field] or nil, {
      kind = "nodeFile", none = none, valid = manifest[field] == nil or project.file(manifest[field]) ~= nil,
      set = function(path)
        project.setManifest(field, path ~= "" and path or nil)
      end,
    })
    return row(field, title, tooltip, reference, none and manifest[field] ~= nil, unset(field))
  end

  out[#out + 1] = ui.section("Game", { id = "game" }, {
    text("name", "Name", "Game title shown in the window bar"),
    text("id", "Id", "Save folder identifier (plain name or reverse domain)"),
    text("gameVersion", "Game version", "Game version string included in exports"),
  })

  -- Any node file can be the start node (DESIGN 13.3).
  out[#out + 1] = ui.section("Nodes", { id = "nodes" }, {
    nodeFile("startNode", "Start node", false, "Initial node file loaded when the game starts"),
    nodeFile("topNode", "Top node", true, "Node file that stays loaded while the root node changes"),
  })

  local window = type(manifest.window) == "table" and manifest.window or {}
  local size = project.windowSize()
  local wVal, hVal = size.width, size.height
  local windowChanged = window.width ~= nil or window.height ~= nil
  local sizeLinked = self.windowLinked == true
  local function setWindowDim(which, value)
    if sizeLinked then
      local partner = which == "width" and fields.scalePartner(wVal, hVal, value, 1, true)
        or fields.scalePartner(hVal, wVal, value, 1, true)
      project.setManifestFields({
        ["window.width"] = which == "width" and value or partner,
        ["window.height"] = which == "height" and value or partner,
      }, "Change window size")
    else
      project.setManifest("window." .. which, value)
    end
  end
  local windowRows = {
    row("window.width", "Size", "Window size in pixels (default 800 × 600)",
      ui.row({ gap = 4, grow = 1, align = "center" }, {
        ui.number(wVal, { id = "window.width", grow = 1, min = 1, step = 1, unit = "px", tooltip = "Window width in pixels",
          onSubmit = function(v)
            setWindowDim("width", v)
          end }),
        ui.text("\u{00d7}", {}),
        ui.number(hVal, { id = "window.height", grow = 1, min = 1, step = 1, unit = "px", tooltip = "Window height in pixels",
          onSubmit = function(v)
            setWindowDim("height", v)
          end }),
        fields.linkButton("window.size:link", sizeLinked, function()
          self.windowLinked = not sizeLinked
          self.panel:redraw()
        end),
      }), windowChanged, function()
        project.setManifestFields({}, "Reset window size", { "window.width", "window.height" })
      end),
    switch("window.resizable", "Resizable", window.resizable == true, "Allow the player to resize the window"),
    switch("window.fullscreen", "Fullscreen", window.fullscreen == true, "Start in fullscreen mode"),
  }
  -- LÖVE draws a game at its own pixels from the window's top left, so a window that grows shows empty space: an onlr.screen on the
  -- top node scales the game to it (DESIGN 11.10), which one click sets up; placed right beside Resizable/Fullscreen, before Icon.
  local top = type(manifest.topNode) == "string" and project.file(manifest.topNode) and project.tree(manifest.topNode).first
  if top and top.components["onlr.screen"] then
    windowRows[#windowRows + 1] = ui.notice("done", "Top node screen scales the game to the window.")
  else
    windowRows[#windowRows + 1] = ui.notice("info", "Add a Screen to the top node to scale the game when the window is resized or fullscreen.", nil, {
        ui.button("Scale to the window", { id = "scaleToWindow",
          tooltip = "Add a Screen of the window's size to the top node",
          onClick = project.scaleToWindow }),
      })
  end
  -- LÖVE's window icon, which the window and the taskbar show, and the Windows build's executable (DESIGN 14.2). A game reads only
  -- its own folder, so a file outside it is copied in first, after asking, as the inspector's fields do (DESIGN 13.4).
  windowRows[#windowRows + 1] = (function()
    local icon = fields.reference(self.panel, "window.icon", type(window.icon) == "string" and window.icon or nil, { kind = "image", set = function(path)
      project.setManifest("window.icon", path ~= "" and path or nil)
    end })
    return row("window.icon", "Icon", "Window, taskbar, and Windows .exe icon", icon, window.icon ~= nil, unset("window.icon"))
  end)()
  out[#out + 1] = ui.section("Window", { id = "window" }, windowRows)

  -- which side a phone shows the game on, the manifest's orientation, and LÖVE's t.audio.mic, which a phone asks the player to allow;
  -- only a phone's build reads them, and a game that records is built with love-android's variant that records (DESIGN 14.3)
  local orientation = manifest.orientation == "portrait" and 2 or manifest.orientation == "any" and 3 or 1
  local audio = type(manifest.audio) == "table" and manifest.audio or {}
  out[#out + 1] = ui.section("Phone", { id = "phone" }, {
    row("orientation", "Faces", "Mobile screen orientation",
      ui.dropdown(orientation, ORIENTATIONS, { id = "orientation", onChange = function(choice)
        project.setManifest("orientation", ({ nil, "portrait", "any" })[choice])
      end }), orientation ~= 1, unset("orientation")),
    switch("audio.mic", "Microphone", audio.mic == true, "Request microphone permission (LÖVE t.audio.mic)"),
  })

  local filter = manifest.defaultFilter == "nearest" and 2 or 1
  out[#out + 1] = ui.section("Graphics", { id = "graphics" }, {
    row("defaultFilter", "Default filter", "Texture scaling filter (linear for smooth, nearest for pixel art)",
      ui.dropdown(filter, FILTERS, { id = "defaultFilter", onChange = function(choice)
        project.setManifest("defaultFilter", choice == 2 and "nearest" or nil)
      end }), filter ~= 1, unset("defaultFilter")),
  })

  out[#out + 1] = ui.section("Logic", { id = "logic" }, {
    number("fixedRate", "Fixed rate", manifest.fixedRate, 50, 1, "fixedUpdate steps per second"),
  })

  layerrows.sections(self, out)

  -- The editor's own settings of the project, kept in .onlr/editor.lua, not in the manifest: snapping and its steps (DESIGN 13.2,
  -- 13.3). Each resets to the editor's default, as the manifest's fields do.
  local function toggle(setting, title, tooltip, default)
    local on = project.setting(setting) == true
    return row("editor." .. setting, title, tooltip, ui.toggle(on, { id = "editor." .. setting, onChange = function(new)
      project.setSetting(setting, new)
    end }), on ~= default, function()
      project.setSetting(setting, default)
    end)
  end
  local editor = {
    toggle("snap", "Snap", "Snap transforms in Node view (hold Ctrl to toggle while dragging)", false),
    toggle("lines", "Line up", "While you drag a node, its edges and middle line up with those of other nodes and of the screen", true),
  }
  for _, each in ipairs(EDITOR) do
    local value = project.setting(each.setting) or each.default
    editor[#editor + 1] = row("editor." .. each.setting, each.title, each.tooltip,
      ui.number(value, { id = "editor." .. each.setting, min = each.min, step = each.step, unit = each.unit,
        onSubmit = function(new)
          project.setSetting(each.setting, new)
        end }), value ~= each.default, function()
        project.setSetting(each.setting, each.default)
      end)
  end
  out[#out + 1] = ui.section("Editor", { id = "editor" }, editor)
  -- an agent finds nothing in a project until its button is pressed (DESIGN 13.15)
  local ready = agents.state()
  out[#out + 1] = ui.section("AI agents", { id = "agents" }, {
    ui.text(AGENTS[ready], { style = STYLES.note, wrap = true }),
    ui.row({ gap = 4 }, {
      ui.button(ready == "old" and "Set up again" or "Set up for AI agents", {
        id = "agents.setUp", disabled = ready == "yes", tooltip = "Write .mcp.json and AGENTS.md, and keep what else they hold",
        onClick = function()
          local done, why = agents.setUp()
          console.add(done and "Agents that start in the project's folder now get ONLR's tools. .mcp.json holds the path of ONLR on this computer."
            or tostring(why), done and "info" or "warn", nil, "onlr")
          self.panel:redraw()
        end,
      }),
    }),
  })
  local shown = ui.scroll({ id = "settings", padding = 8, gap = 8 }, out)
  self.ids = fields.ids(shown)
  return shown
end

-- Save, as OpenECS asks before the panel closes with changes that are not saved (DESIGN 13.6).
function Settings:save()
  if project.folder() ~= "" and not project.saveFile("manifest.lua") then
    return nil, "manifest.lua is not saved"
  end
  return true
end

-- A panel that closes with the manifest still unsaved was discarded, as OpenECS asked first (DESIGN 13.6): the editor reads it back.
function Settings:destroy()
  local file = project.folder() ~= "" and project.file("manifest.lua") or nil
  if self.panel.unsaved and file and file.dirty then
    project.discard("manifest.lua")
  end
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1)
function Settings:testState()
  return { rects = fields.rects(self.panel, self.ids or {}) }
end

ecs.panel.registerType(ui.panelType({
  name = "settings",
  title = "Project settings",
  category = "Project",
  open = "onlr.showProjectSettings",
  redrawOn = { "onlr.opened", "onlr.closed", "onlr.changed", "onlr.saved", "onlr.settings", "onlr.types", "onlr.packages", "onlr.disk" },
  create = Settings.create,
  view = Settings.view,
  save = Settings.save,
  destroy = Settings.destroy,
  testState = Settings.testState,
}))

return {
  functions = {
    showProjectSettings = { sig = "void()", doc = "Show the Project settings panel, the project's settings", fn = function()
      shared.show("onlr.settings")
    end },
  },
}
