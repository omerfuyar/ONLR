-- ONLR's own elements, made of ui's (DESIGN 13.1): what every panel of ONLR shows alike that ui, which knows nothing of a project, does not
-- give. A reference to a file of the project, as the inspector, the Project settings panel and Export show it (DESIGN 13.4), a gradient's
-- editor, as the inspector and the graph panel show it (DESIGN 13.4, 13.9), a form in a popup, and a panel's empty state.

local ecs = require("ecs")
local ui = require("ui")
local draw = require("draw")
local fs = require("fs")
local project = require("project")
local shared = require("shared")

local fields = {}

local STYLES = ui.styles()

-- The endings that the system's dialog shows for a kind of file, as LÖVE reads them.
local PATTERNS = {
  image = "png;jpg;jpeg;bmp;tga;hdr;pic;exr;dds;ktx;aseprite;ase",
  -- the window's icon, which LÖVE reads itself, so no Aseprite file (DESIGN 6.9)
  icon = "png;jpg;jpeg;bmp;tga",
  sound = "wav;ogg;oga;ogv;mp3;flac;abc;mod;s3m;xm;it",
  font = "ttf;otf;fnt",
  nodeFile = "lua",
  -- a GLSL file, or an ira-shader, a graph in ira-shaders/ (DESIGN 6.7)
  shader = "glsl;lua",
  -- a tileset, a data file of tilesets/ (DESIGN 11.7)
  tileset = "lua",
}
fields.PATTERNS = PATTERNS

-- The folder that the dialog of a kind of file starts in, when the field holds no file, as the project keeps that kind (DESIGN 13.4).
local START_FOLDERS = { image = "images/", icon = "images/", sound = "sounds/", font = "fonts/", nodeFile = "nodes/", shader = "shaders/" }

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

---How many letters a text has, of one byte or more each.
---@param text string
---@return integer
function fields.letters(text)
  return select(2, text:gsub("[^\128-\191]", ""))
end

---A text of at most limit letters, the last an ellipsis when it has more.
---@param text string
---@param limit integer
---@return string
function fields.cut(text, limit)
  if fields.letters(text) <= limit then
    return text
  end
  local count = 0
  for place in text:gmatch("()[^\128-\191]") do
    count = count + 1
    if count == limit then
      return text:sub(1, place - 1) .. "\u{2026}"
    end
  end
  return text
end

---The list of what a reference takes (similar to Unity's object picker) (DESIGN 13.4): None, then the nodes of a node file, by their places in the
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
---shader of GLSL or an ira-shader, a tileset of tilesets/, or a file of the endings given.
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
    if kind == "tileset" then
      if (path:match("^packages/[%w_]+/(.*)$") or path):match("^tilesets/") then
        files[#files + 1] = path
      end
    elseif kind ~= "shader" or not path:match("%.lua$") or project.graphKind(path) == "shader" then
      files[#files + 1] = path
    end
  end
  return files
end

---The button that opens the list of what a reference takes, the target (similar to Unity's round button).
---@param panel ecs.Panel
---@param id string the reference's id; the button's is id .. ":list"
---@param entries fun(): ecs.MenuEntry[]
function fields.pickButton(panel, id, entries)
  return ui.button({ ui.icon("target") }, { id = id .. ":list", tooltip = "Pick from matching items", onClick = function()
    panel:openMenu(entries())
  end })
end

-- The icon of each kind of reference that holds no file, as the files panel shows such files (DESIGN 13.4).
local KIND_ICONS = { image = "fileImage", icon = "fileImage", sound = "fileSound", font = "fileFont", shader = "fileShader", nodeFile = "fileNode" }

---The Open button of a reference, after its target (DESIGN 13.4): the icon of the file's kind, as the files panel shows it, which opens the
---file where it is edited, as a double click there does. It is dimmed while the reference holds no file, or one that is missing.
---@param id string the reference's id; the button's is id .. ":open"
---@param path string? the file, from the project's folder
---@param kind string the property's kind, whose icon shows while it holds no file
---@param slot? "heading"|"title"|"start"|"end" where it stands in its parent, such as "heading" in a component's heading
---@return ui.Element
function fields.openButton(id, path, kind, slot)
  local exists = path ~= nil and path ~= "" and project.folder() ~= nil and fs.info(project.folder() .. path) ~= nil
  local info = exists and fs.kindOf(path --[[@as string]]) or nil
  local icon = info and info.icon or KIND_ICONS[kind] or "file"
  local tooltip
  if path == nil or path == "" then
    tooltip = "No file selected"
  elseif not exists then
    tooltip = "Missing file: " .. path
  else
    tooltip = "Open in " .. shared.placeOf(path --[[@as string]])
  end
  return ui.button({ ui.icon(icon, { color = info and info.color or nil }) }, { id = id .. ":open", slot = slot, disabled = not exists, tooltip = tooltip,
    onClick = function()
      -- shared requires the panels that open files, which require this file
      shared.openFile(path --[[@as string]])
    end })
end

---A reference to a file of the project (DESIGN 13.4): its path in a field, which takes a typed path at Return, the system's dialog behind
---its button, the target, a list of the project's files that it takes by folder, and Open, which opens the file where it is edited. A path from outside the project is copied in first,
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
      tooltip = options.tooltip or "Path inside the project", onSubmit = function(new)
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
    fields.openButton(id, shown, kind),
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

---A button that toggles proportional linking between two number fields, such as Scale X/Y or Width/Height.
---@param id string
---@param linked boolean
---@param onToggle fun()
---@return ui.Element
function fields.linkButton(id, linked, onToggle)
  return ui.button({ ui.icon(linked and "onlr.link" or "onlr.unlink", { color = linked and "accent" or "textDim" }) }, {
    id = id,
    tooltip = linked and "Unlink aspect ratio" or "Lock aspect ratio",
    onClick = onToggle,
  })
end

---Computes a partner number in proportion when editing the other member of a linked pair.
---Uses oldB / oldA when both are non-zero, otherwise copies newA (1:1 from zero). Clamps to minVal and rounds if integer.
---@param oldA number
---@param oldB number
---@param newA number
---@param minVal number?
---@param integer boolean?
---@return number
function fields.scalePartner(oldA, oldB, newA, minVal, integer)
  local scaled = (oldA ~= 0 and oldB ~= 0) and (newA * oldB / oldA) or newA
  if integer then
    scaled = math.floor(scaled + 0.5)
  else
    scaled = math.floor(scaled * 1000 + 0.5) / 1000
  end
  if minVal ~= nil and scaled < minVal then
    scaled = minVal
  end
  return scaled
end

---A colour of LÖVE's, four numbers from 0 to 1, as ui's colour takes it: #RRGGBBAA. A part that is missing is 1.
---@param color number[]
---@return string
function fields.hex(color)
  local function byte(v)
    return math.floor(math.max(0, math.min(1, tonumber(v) or 1)) * 255 + 0.5)
  end
  return ("#%02X%02X%02X%02X"):format(byte(color[1]), byte(color[2]), byte(color[3]), byte(color[4]))
end

---A colour as ui's colour gives it, #RRGGBB or #RRGGBBAA, as LÖVE's four numbers; white for a text that is none.
---@param text string
---@return number[]
function fields.rgba(text)
  local r, g, b, a = tostring(text):match("^#(%x%x)(%x%x)(%x%x)(%x?%x?)$")
  if not r then
    return { 1, 1, 1, 1 }
  end
  return { tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255, a ~= "" and tonumber(a, 16) / 255 or 1 }
end

---A list's small square button, × at an item's end and + below its items, alike in size and look in every panel (DESIGN 13.4).
---@param id string
---@param glyph string
---@param tooltip string
---@param onClick fun()
---@param disabled boolean?
---@return ui.Element
function fields.listButton(id, glyph, tooltip, onClick, disabled)
  return ui.button(glyph, { id = id, width = 28, disabled = disabled, tooltip = tooltip, onClick = onClick })
end

---A row of controls that share a property's controls' part, side by side, such as a vector's numbers and a lock (DESIGN 13.4).
---@param children ui.Child[]
---@return ui.Element
function fields.fieldRow(children)
  return ui.row({ gap = 4, grow = 1, align = "center" }, children)
end

---The ids of a built tree of elements, for fields.rects: a panel keeps these, not the elements, which ui uses again after its show.
---@param element table a ui element
---@param into string[]?
---@return string[]
function fields.ids(element, into)
  into = into or {}
  if element.id and not tostring(element.id):match("^root%.") then
    into[#into + 1] = element.id
  end
  for _, child in ipairs(element.children or {}) do
    if type(child) == "table" then
      fields.ids(child, into)
    end
  end
  return into
end

---The rectangles of the elements with these ids, as the panel's last show laid them out, for a test (DESIGN 16).
---@param panel ecs.Panel
---@param ids string[]
---@return table<string, {x: number, y: number, width: number, height: number}>
function fields.rects(panel, ids)
  local found = {}
  for _, id in ipairs(ids) do
    local r = ui.rect(panel, id)
    found[id] = r and { x = r.x, y = r.y, width = r.width, height = r.height }
  end
  return found
end

---A tool's bar (DESIGN 13.1): one row that wraps, so a narrow panel takes the rest to the next line, and a bar docked at a side stands as a
---column. What does not fit the panel's height is cut, as the owner chose on 2026-12-16, and the bar's scrollbar shows that more is
---there, which the wheel reaches; the bar takes room for it only then.
---@param children table
---@param gap number? between the controls, 8 if not given
---@return ui.Element
function fields.bar(children, gap)
  return ui.scroll({ id = "bar" }, { ui.row({ style = STYLES.bar, gap = gap or 8, align = "center", wrap = true, grow = 1 }, children) })
end

---The size of ui's text and of its notes, for a panel that draws its own text on the GPU, as the node view and the palette do, so their
---text is as large as the other panels' (DESIGN 13.1).
---@return number text, number note
function fields.textSizes()
  return ui.textSize(1), ui.textSize(STYLES.note.textScale or 1)
end

---Breaks a text at spaces, so that each line fits a width, for a panel that draws its own text on the GPU, as the node view and the palette
---do: a sentence there is never cut at the panel's edge (DESIGN 13.1). A word wider than the width stays on a line of its own.
---@param text string
---@param size number one of fields.textSizes
---@param width number
---@param scale number the surface's
---@return string text with its breaks, as gpu.text draws it
---@return number height the lines' height
function fields.breakText(text, size, width, scale)
  local font = draw.font("ui")
  local _, lineHeight = font:measure(" ", size, scale)
  local lines = {}
  for own in (text .. "\n"):gmatch("(.-)\n") do
    local line = ""
    for gap, word in own:gmatch("(%s*)(%S+)") do
      if line ~= "" and font:measure(line .. gap .. word, size, scale) > width then
        lines[#lines + 1], line = line, word
      else
        line = line .. gap .. word
      end
    end
    lines[#lines + 1] = line
  end
  return table.concat(lines, "\n"), #lines * lineHeight
end

---How far a step of the wheel scrolls, ui's, for a panel that scrolls itself on the GPU, as the node view and the palette do, so the
---wheel moves every panel alike; a wheel across, which Shift gives with the wheel, is to the right when positive (DESIGN 13.1).
---@return number
function fields.wheelStep()
  return ecs.setting.get("ui.wheelStep") or 48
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

-- What the node view, the node hierarchy and the inspector say while they show the running game (DESIGN 12.6).
fields.RUNNING = "This is the running game: a change here is gone at Stop, unless you keep it."

---The empty state of a panel that shows a part of the project, while none is open (DESIGN 13.1): one sentence for every panel, and a
---button that shows Start, which makes and opens projects (DESIGN 13.2).
---@return ui.Element
function fields.noProject()
  return fields.empty("No project is open.", { label = "Start", id = "start", tooltip = "Make or open a project", onClick = function()
    ecs.service.get("onlr.showStart")()
  end })
end

---@class onlr.editor.Form
---@field anchor table? where the popup opens, as ui.popup takes it
---@field width number
---@field height number
---@field edit string? the field that has the keys when it opens
---@field heading string
---@field confirm string the confirm button's label
---@field disabled (fun(): boolean)? whether the form cannot be confirmed yet
---@field rows fun(redraw: fun(), submit: fun()): ui.Element[] the form's rows, given again at each draw
---@field submit fun(): string? does what the form asks, and gives what is wrong, if anything

---A form in a popup, such as New tileset or a key's password (DESIGN 13.1): its heading, a row for each of its properties, what is
---wrong, and Cancel and its confirm button, at the bottom right. confirm gives what is wrong, which the form shows, or nothing, and the
---popup closes. Enter in a field confirms too. Gives the popup, or nil and why it cannot open.
---@param panel ecs.Panel
---@param options onlr.editor.Form
---@return ecs.Popup?, string?
function fields.form(panel, options)
  local popup, problem ---@type ecs.Popup?, string?
  local function redraw()
    if popup then
      popup:redraw()
    end
  end
  local function close()
    if popup then
      popup:close()
    end
  end
  local function submit()
    if options.disabled and options.disabled() then
      return
    end
    problem = options.submit()
    if problem then
      return redraw()
    end
    close()
  end
  local message
  popup, message = ui.popup(panel, {
    anchor = options.anchor, width = options.width, height = options.height, edit = options.edit,
    view = function()
      local children = { ui.text(options.heading, { style = STYLES.title }) } ---@type (ui.Element|false)[]
      for _, row in ipairs(options.rows(redraw, submit)) do
        children[#children + 1] = row
      end
      children[#children + 1] = problem and ui.notice("error", problem) or false
      children[#children + 1] = ui.row({ gap = 8, align = "center" }, {
        ui.space({}),
        ui.button("Cancel", { id = "form:cancel", onClick = close }),
        ui.button(options.confirm, { id = "form:confirm", disabled = options.disabled and options.disabled() or nil, onClick = submit }),
      })
      return ui.column({ padding = 12, gap = 8 }, children)
    end,
  })
  return popup, message
end

-- A gradient's value, { stops = { { position = , color = { r, g, b, a } } }, blend = }, as ui.gradient's stops, in the same order.
local function uiStops(value)
  local out = {}
  for i, stop in ipairs(type(value) == "table" and type(value.stops) == "table" and value.stops or {}) do
    out[i] = { position = tonumber(stop.position) or 0, color = fields.hex(type(stop.color) == "table" and stop.color or {}) }
  end
  return out
end

-- ui.gradient's stops as a gradient's value, with its blend.
local function valueOf(stops, blend)
  local out = {}
  for i, stop in ipairs(stops) do
    out[i] = { position = stop.position, color = fields.rgba(stop.color) }
  end
  return { stops = out, blend = blend == "steps" and "steps" or "smooth" }
end

---A gradient's editor (DESIGN 13.4, 13.9): OpenECS-std's ramp, whose stops are dragged along it, added by a press on it and taken away by a
---drag off it or Delete, then the chosen stop's colour and place and the blend, smooth or in steps. set gets each new value, with live true
---while a drag gives it, as the inspector's slider does.
---@param id string
---@param value table? the gradient, as a node file keeps it
---@param set fun(value: table, live: boolean?)
---@param options {width: number?, grow: number?, tooltip: string?, onCancel: fun()?}?
---@return ui.Element
function fields.gradient(id, value, set, options)
  options = options or {}
  local stops = uiStops(value)
  if #stops < 2 then
    stops = { { position = 0, color = "#000000FF" }, { position = 1, color = "#FFFFFFFF" } }
  end
  local blend = type(value) == "table" and value.blend == "steps" and "steps" or "smooth"
  -- the chosen stop, which ui.gradient leaves to its caller: ui keeps it in the panel, in the build's scope, and drops it when the editor
  -- goes, so two panels that show the same gradient choose apart (OpenECS-std DESIGN 5)
  local kept = ui.state(id .. ":chosen", {})
  local chosen = kept.index ---@type integer?
  if chosen and not stops[chosen] then
    chosen = nil
  end
  local function give(new, live)
    set(valueOf(new, blend), live)
  end
  local row = {}
  local stop = chosen and stops[chosen]
  if stop then
    row[#row + 1] = ui.color(stop.color, { id = id .. ":color", alpha = true, width = 112, grow = 1, tooltip = "Selected stop color",
      onChange = function(picked)
        local new = uiStops(valueOf(stops, blend))
        new[chosen].color = picked
        give(new)
      end })
    row[#row + 1] = ui.number(stop.position, { id = id .. ":position", width = 56, tooltip = "Selected stop position (0 to 1)",
      onSubmit = function(n)
        local new = uiStops(valueOf(stops, blend))
        new[chosen].position = math.max(0, math.min(1, n))
        give(new)
      end })
  else
    row[#row + 1] = ui.text("Choose a stop", { color = "textDim", grow = 1 })
  end
  row[#row + 1] = ui.selector(blend == "steps" and 2 or 1, { "Smooth", "Steps" }, { id = id .. ":blend",
    tooltips = { "Blend smoothly between stops", "Step colors without blending" },
    onChange = function(choice)
      set(valueOf(stops, choice == 2 and "steps" or "smooth"))
    end })
  return ui.column({ gap = 4, grow = options.grow or 1, width = options.width }, {
    ui.gradient(stops, { id = id, grow = 1, selected = chosen, look = blend == "steps" and "steps" or nil,
      tooltip = options.tooltip or "Click to add a stop, drag to move, drag off or Delete to remove",
      onCancel = options.onCancel,
      onSelect = function(index)
        kept.index = index
      end,
      onChange = function(new, dragging)
        if dragging then
          give(new, true)
        end
      end,
      onSubmit = function(new)
        give(new)
      end }),
    -- in a narrow place, as a graph's block, the blend goes to a line of its own (DESIGN 13.4)
    ui.row({ gap = 4, align = "center", wrap = true }, row),
  })
end

return fields
