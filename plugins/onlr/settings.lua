-- The project settings panel: the fields of the project's manifest (DESIGN 3.2), and under Editor the editor's settings of the
-- project (DESIGN 13.2). With no project open, it offers New Project, Open Project and the projects opened last (DESIGN 13.2).

local ecs = require("ecs")
local ui = require("ui")
local project = require("project")
local shared = require("shared")

local STYLES = ui.styles()
local FILTERS = { "linear", "nearest" }
local ORIENTATIONS = { "Landscape", "Portrait", "Follow the phone" } -- the manifest's orientation: landscape, portrait, any
-- The editor's numbers of the project under Editor, kept in .onlr/editor.lua (DESIGN 13.3).
local EDITOR = {
  { setting = "grid", title = "Grid", default = 32, min = 1, tooltip = "The grid's size in pixels, which Move and Shape snap to" },
  { setting = "gridX", title = "X multiplier", default = 1, min = 0.01, step = 0.01, tooltip = "The grid's cell is its size times this across" },
  { setting = "gridY", title = "Y multiplier", default = 1, min = 0.01, step = 0.01,
    tooltip = "The grid's cell is its size times this down: 0.5 makes a grid of 32 into cells of 32 by 16" },
  { setting = "turnStep", title = "Turn step", default = 15, min = 1, step = 1, tooltip = "The angle in degrees that Turn snaps to" },
  { setting = "scaleStep", title = "Scale step", default = 0.1, min = 0.01, step = 0.01, tooltip = "The step that Scale snaps a scale to" },
}

local function label(text)
  return ui.text(text, { width = 110 })
end

---A panel of the project settings.
---@class onlr.editor.Settings
---@field panel ecs.Panel
local Settings = {}
Settings.__index = Settings

function Settings.create(panel)
  return setmetatable({ panel = panel }, Settings)
end

function Settings:view()
  local out = {}
  local manifest = project.folder() ~= "" and project.manifest()
  out[#out + 1] = ui.row({ gap = 8 }, {
    ui.button("New project", { id = "new", tooltip = "Make a project in an empty folder", onClick = project.newProject }),
    ui.button("Open project", { id = "open", tooltip = "Open a project's folder", onClick = project.openProject }),
  })
  if not manifest then
    if project.folder() ~= "" then
      out[#out + 1] = ui.text(project.file("manifest.lua").error or "The manifest does not load.", { color = "error", wrap = true })
    end
    out[#out + 1] = ui.text("Opened last", { style = STYLES.heading })
    for i, folder in ipairs(project.recent()) do
      out[#out + 1] = ui.button(folder, { id = "recent" .. i, tooltip = "Open this project again", onClick = function()
        project.open(folder)
      end })
    end
  else
    local function text(field, title)
      out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
        label(title),
        ui.field(tostring(manifest[field] or ""), { id = field, grow = 1, tooltip = "Return writes it to the manifest", onSubmit = function(new)
          project.setManifest(field, new)
        end }),
      })
    end
    local function number(field, title, value, least)
      out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
        label(title),
        ui.number(value, { id = field, grow = 1, min = least, step = 1, tooltip = "Return writes it to the manifest", onSubmit = function(new)
          project.setManifest(field, new)
        end }),
      })
    end
    out[#out + 1] = ui.text(project.folder(), { style = STYLES.note })
    text("name", "Name")
    text("id", "Id")
    text("gameVersion", "Game version")
    -- Any node file can be the start node (DESIGN 13.3).
    local files = project.nodeFiles()
    local function nodeFile(field, title, none)
      local choices, selected = {}, 0
      -- "(none)" is chosen only when the field is empty, so a file that is gone shows nothing chosen, and "(none)" clears it
      if none then
        choices[1] = "(none)"
        selected = manifest[field] == nil and 1 or 0
      end
      for _, path in ipairs(files) do
        choices[#choices + 1] = path
        if path == manifest[field] then
          selected = #choices
        end
      end
      out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
        label(title),
        ui.dropdown(selected, choices, { id = field, grow = 1, tooltip = "A node file of the project", onChange = function(choice)
          local path = choices[choice]
          project.setManifest(field, path ~= "(none)" and path or nil)
        end }),
      })
    end
    nodeFile("startNode", "Start node", false)
    nodeFile("topNode", "Top node", true)
    local window = type(manifest.window) == "table" and manifest.window or {}
    number("window.width", "Window width", window.width or 800, 1)
    number("window.height", "Window height", window.height or 600, 1)
    for _, field in ipairs({ "resizable", "fullscreen" }) do
      out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
        label(shared.words(field)),
        ui.toggle(window[field] == true, { id = "window." .. field, tooltip = "LÖVE's window setting of this name", onChange = function(on)
          project.setManifest("window." .. field, on or nil)
        end }),
      })
    end
    -- LÖVE's window icon, which the window and the taskbar show, and the Windows build's executable (DESIGN 14.2). A game reads only
    -- its own folder, so a file outside it is copied in first, after asking, as the inspector's fields do (DESIGN 13.4).
    out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
      label("Window icon"),
      ui.path(type(window.icon) == "string" and window.icon or "", { id = "window.icon", grow = 1, dialog = "openFile",
        pattern = "png;jpg;jpeg;bmp;tga", tooltip = "An image of the project, which the window, the taskbar and the Windows build show",
        onSubmit = function(new)
          local path = new == "" and "" or project.bringIn(new)
          if path then
            project.setManifest("window.icon", path ~= "" and path or nil)
          end
        end }),
    })
    -- which side a phone shows the game on, the manifest's orientation, which only a phone's build reads (DESIGN 14.3)
    local orientation = manifest.orientation == "portrait" and 2 or manifest.orientation == "any" and 3 or 1
    out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
      label("Phone faces"),
      ui.dropdown(orientation, ORIENTATIONS, { id = "orientation", grow = 1,
        tooltip = "How a phone shows the game: on its side, upright, or turning with the phone, which calls resize", onChange = function(choice)
          project.setManifest("orientation", ({ nil, "portrait", "any" })[choice])
        end }),
    })
    -- LÖVE's t.audio.mic: the game records the microphone, which a phone asks the player to allow; an Android build is then
    -- love-android's variant that records (DESIGN 14.3)
    local audio = type(manifest.audio) == "table" and manifest.audio or {}
    out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
      label("Microphone"),
      ui.toggle(audio.mic == true, { id = "audio.mic", tooltip = "LÖVE's t.audio.mic: the game records sound, which a phone asks the player to allow",
        onChange = function(on)
          project.setManifest("audio.mic", on or nil)
        end }),
    })
    -- LÖVE draws a game at its own pixels from the window's top left, so a window that grows shows empty space: a push.screen on the
    -- top node scales the game to it (DESIGN 11.10), which one click sets up.
    local top = type(manifest.topNode) == "string" and project.file(manifest.topNode) and project.tree(manifest.topNode).first
    if top and top.components["push.screen"] then
      out[#out + 1] = ui.text("The top node's screen scales the game to the window.", { style = STYLES.note, wrap = true })
    else
      out[#out + 1] = ui.text("The game draws at its own pixels from the top left, so a larger or full screen window shows empty space "
        .. "around it. A screen on the top node scales the game to the window.", { style = STYLES.note, wrap = true })
      out[#out + 1] = ui.button("Scale to the window", { id = "scaleToWindow",
        tooltip = "Add a push.screen of the window's size to the top node, with the push package and a top node if the project lacks them",
        onClick = project.scaleToWindow })
    end
    local filter = manifest.defaultFilter == "nearest" and 2 or 1
    out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
      label("Default filter"),
      ui.dropdown(filter, FILTERS, { id = "defaultFilter", grow = 1, tooltip = "How images are scaled: smooth, or nearest for pixel art", onChange = function(choice)
        project.setManifest("defaultFilter", choice == 2 and "nearest" or nil)
      end }),
    })
    number("fixedRate", "Fixed rate", manifest.fixedRate or 60, 1)
    -- The editor's own settings of the project, kept in .onlr/editor.lua, not in the manifest: snapping and its steps (DESIGN 13.2,
    -- 13.3).
    out[#out + 1] = ui.text("Editor", { style = STYLES.heading })
    out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
      label("Snap"),
      ui.toggle(project.setting("snap") == true, { id = "editor.snap", tooltip = "Whether a drag keeps to the chosen tool's step; Ctrl held in a drag flips it",
        onChange = function(on)
          project.setSetting("snap", on)
        end }),
    })
    for _, each in ipairs(EDITOR) do
      out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
        label(each.title),
        ui.number(project.setting(each.setting) or each.default, { id = "editor." .. each.setting, grow = 1, min = each.min, step = each.step,
          tooltip = each.tooltip, onSubmit = function(new)
            project.setSetting(each.setting, new)
          end }),
      })
    end
  end
  return ui.scroll({ id = "settings", padding = 8, gap = 6 }, out)
end

ecs.panel.registerType(ui.panelType({
  name = "settings",
  title = "Project",
  redrawOn = { "onlr.opened", "onlr.closed", "onlr.changed", "onlr.saved", "onlr.settings" },
  create = Settings.create,
  view = Settings.view,
}))

-- The editor that starts with no project shows the Project panel, which lists the projects opened last (DESIGN 13.2).
ecs.timer.start(0, false, function()
  if project.folder() == "" then
    shared.show("onlr.settings")
  end
end)

return {
  functions = {
    showProjectSettings = { sig = "void()", doc = "Show the Project panel, the project's settings", fn = function()
      shared.show("onlr.settings")
    end },
  },
}
