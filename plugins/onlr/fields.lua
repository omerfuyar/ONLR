-- ONLR's own elements, made of ui's (DESIGN 13.1): what every panel of ONLR shows alike that ui, which knows nothing of a project, does not
-- give. A reference to a file of the project, as the inspector, the Project settings panel and Export show it (DESIGN 13.4), and a panel's empty
-- state.

local ui = require("ui")
local fs = require("fs")
local project = require("project")

local fields = {}

local STYLES = ui.styles()

-- The endings that the system's dialog shows for a kind of file, as LÖVE reads them.
local PATTERNS = {
  image = "png;jpg;jpeg;bmp;tga;hdr;pic;exr;dds;ktx",
  sound = "wav;ogg;oga;ogv;mp3;flac;abc;mod;s3m;xm;it",
  font = "ttf;otf;fnt",
  nodeFile = "lua",
  -- a GLSL file, or an ira-shader, a graph in ira-shaders/ (DESIGN 6.7)
  shader = "glsl;lua",
}
fields.PATTERNS = PATTERNS

-- The folder that the dialog of a kind of file starts in, when the field holds no file, as the project keeps that kind (DESIGN 13.4).
local START_FOLDERS = { image = "images/", sound = "sounds/", font = "fonts/", nodeFile = "nodes/", shader = "shaders/" }

-- Where the dialog of a file's field starts: at the file that the field holds, else in the folder of its kind, else in the project's folder.
local function dialogStart(value, kind)
  local folder = project.folder()
  if folder == "" then
    return nil
  elseif type(value) == "string" and value ~= "" and fs.info(folder .. value) then
    return folder .. value
  elseif START_FOLDERS[kind] and fs.info(folder .. START_FOLDERS[kind]) then
    return folder .. START_FOLDERS[kind]
  end
  return folder
end

---The list of what a reference takes, as Unity's object picker (DESIGN 13.4): None, then the nodes of a node file, by their places in the
---tree, or the project's files that it takes, in submenus by folder. It is a core menu, so typing searches it.
---@param current string? what the reference holds
---@param choose fun(path: string?) gets the node's path or the file's path, or nil for None
---@param items ecs.MenuEntry[]
---@param none boolean? false leaves None out, for a reference that must hold something
---@return ecs.MenuEntry[]
function fields.pickEntries(current, choose, items, none)
  local entries = {}
  if none ~= false then
    entries[1] = { label = "None", checked = current == nil, onClick = function()
      choose(nil)
    end }
    entries[2] = { line = true }
  end
  for _, item in ipairs(items) do
    entries[#entries + 1] = item
  end
  if #items == 0 then
    entries[#entries + 1] = { label = "Nothing in the project fits", enabled = false }
  end
  return entries
end

---The nodes of a tree, each indented by its depth; one without the component that needs names is dimmed.
---@return ecs.MenuEntry[]
function fields.nodeItems(tree, needs, current, choose)
  local items, depths = {}, {}
  for _, node in ipairs(tree.order or {}) do
    local depth = node.parent and (depths[node.parent] or 0) + 1 or 0
    depths[node] = depth
    local fits = not needs or node.components[needs] ~= nil
    items[#items + 1] = { label = ("   "):rep(depth) .. (node.name or node.path), checked = node.path == current, enabled = fits,
      tooltip = fits and node.path or ("It has no component " .. needs), onClick = function()
        choose(node.path)
      end }
  end
  return items
end

---Files in submenus by folder.
---@param files string[] the paths, in order
---@param strip string? a folder left out of the submenus, as nodes/ of node files
---@return ecs.MenuEntry[]
function fields.fileItems(files, current, choose, strip)
  local root, subs = {}, {}
  for _, path in ipairs(files) do
    local shown = strip and path:sub(#strip + 1) or path
    local menu, at = root, ""
    for part in (shown:match("^(.*)/[^/]+$") or ""):gmatch("[^/]+") do
      at = at .. "/" .. part
      if not subs[at] then
        subs[at] = { label = part, entries = {} }
        menu[#menu + 1] = subs[at]
      end
      menu = subs[at].entries
    end
    menu[#menu + 1] = { label = shown:match("[^/]+$"), tooltip = path, checked = path == current, onClick = function()
      choose(path)
    end }
  end
  return root
end

---The project's files that a kind takes, for a reference's list: an image's, a sound's and a font's endings, a node file of nodes/, a
---shader of GLSL or an ira-shader, or a file of the endings given.
---@param kind string
---@param extensions string[]?
---@return string[]
function fields.filesOfKind(kind, extensions)
  if kind == "nodeFile" then
    return project.nodeFiles()
  end
  local endings = {}
  for ending in (PATTERNS[kind] or table.concat(extensions or {}, ";")):gmatch("[^;]+") do
    endings[#endings + 1] = ending
  end
  local files = {}
  for _, path in ipairs(#endings > 0 and project.filesEnding(endings) or {}) do
    if kind ~= "shader" or not path:match("%.lua$") or path:match("^ira%-shaders/") then
      files[#files + 1] = path
    end
  end
  return files
end

---The button that opens the list of what a reference takes, the target as Unity's round button is.
---@param panel ecs.Panel
---@param id string the reference's id; the button's is id .. ":list"
---@param entries fun(): ecs.MenuEntry[]
function fields.pickButton(panel, id, entries)
  return ui.button({ ui.icon("target") }, { id = id .. ":list", tooltip = "Choose from a list of what it takes; typing searches it", onClick = function()
    panel:openMenu(entries())
  end })
end

---A reference to a file of the project (DESIGN 13.4): its path in a field, which takes a typed path at Return, the system's dialog behind
---its button, and the target, a list of the project's files that it takes by folder. A path from outside the project is copied in first,
---after asking, as a game reads only its own folder (DESIGN 3.1); a drop on the row is the panel's.
---@param panel ecs.Panel
---@param id string
---@param value string? the path it holds, from the project's folder
---@param options { kind: string, extensions: string[]?, set: fun(path: string), valid: boolean?, none: boolean?, tooltip: string? }
---none = false leaves None out of the list; set gets "" for None
---@return ui.Element
function fields.reference(panel, id, value, options)
  local kind, set = options.kind, options.set
  local shown = type(value) == "string" and value or ""
  local pattern = PATTERNS[kind] or (options.extensions and table.concat(options.extensions, ";")) or nil
  return ui.row({ gap = 4, grow = 1, align = "center" }, {
    ui.path(shown, { id = id, grow = 1, valid = options.valid, dialog = "openFile", pattern = pattern, location = dialogStart(shown, kind),
      tooltip = options.tooltip or "Return takes a typed path; the button chooses a file of the project", onSubmit = function(new)
        local path = new == "" and "" or project.bringIn(new)
        if path then
          set(path)
        end
      end }),
    fields.pickButton(panel, id, function()
      local current = shown ~= "" and shown or nil
      return fields.pickEntries(current, function(path)
        set(path or "")
      end, fields.fileItems(fields.filesOfKind(kind, options.extensions), current, set, kind == "nodeFile" and "nodes/" or nil), options.none)
    end),
  })
end

---A value's reset, at the end of its row: a value that differs from its default shows one, and its name in the accent, in the inspector
---and in the Project settings panel alike, as OpenECS-std's Settings window does (DESIGN 13.4).
---@param id string the control's id, which the button's adds `:default` to
---@param tooltip string what it puts back, such as "Reset: back to the type's default"
---@param onClick fun()
---@return ui.Element
function fields.reset(id, tooltip, onClick)
  return ui.button({ { icon = "reset" } }, { id = id .. ":default", slot = "end", tooltip = tooltip, onClick = onClick })
end

---A panel's empty state: a sentence, dimmed, at the panel's top, and a button that does what it says, if it has one (DESIGN 13.1).
---@param text string
---@param button { label: string, id: string, tooltip: string?, onClick: fun() }?
---@return ui.Element
function fields.empty(text, button)
  return ui.column({ gap = 8 }, {
    ui.text(text, { style = STYLES.note, wrap = true }),
    button and ui.button(button.label, { id = button.id, tooltip = button.tooltip, onClick = button.onClick }) or false,
  })
end

return fields
