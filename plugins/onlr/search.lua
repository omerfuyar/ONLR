-- The search over everything (DESIGN 13.8): one key opens it, and it finds the project's nodes, files, component types, the
-- blocks of its graphs and the functions that its scripts define, and the editor's functions (similar to Unity's search), then the texts inside
-- the project's files (searchtext.lua). Return opens what is chosen. It shows in two places: the palette, a popup below the title bar's box, and
-- the Search panel, which stays open; both show the same results, and what was opened last before anything is typed.

local ecs = require("ecs")
local ui = require("ui")
local draw = require("draw")
local format = require("format")
local project = require("project")
local console = require("console")
local files = require("files")
local shared = require("shared")
local fields = require("fields")
local usedby = require("usedby")
local searchtext = require("searchtext")

local STYLES = ui.styles()
local LIMIT = 200 -- the most results that show, so a short query in a big project stays quick
local RECENT = 10 -- the most results that the search remembers as opened last
local PALETTE_WIDTH, PALETTE_HEIGHT = 640, 420 -- the palette's size, in layout units
local KIND_WIDTH, GAP, BAR = 70, 8, 12 -- the width of a result's kind, the room between the parts of its row, and the list's scroll bar's
local AFTER = 12 -- how many characters of a long line show at least after the first word found in it

---What the search finds.
---@class onlr.editor.Found
---@field kind string Node, File, Type, Function, Block, Command or Text
---@field label string what it is called, or the line that holds what is typed
---@field detail string where it is, which the search matches too
---@field place onlr.editor.Use? where it is, which Return goes to
---@field open fun()? what Return does, for one without a place

local searches = {} ---@type table<ecs.Panel|ecs.Popup, onlr.editor.Search> every open search, by its panel or the palette's popup
local index ---@type onlr.editor.Found[]? every item but the texts inside the files, made again when the project changes
local paths = {} ---@type string[] the project's files, in the index's order
local target -- the panel that had the focus when the search was opened, for a command that acts on a panel

-- The project's files, apart from what starts with a dot, with their paths from the project's folder.
local function eachFile(folder, prefix, out)
  for _, entry in ipairs(format.list(folder .. prefix)) do
    if entry.name:sub(1, 1) ~= "." then
      if entry.type == "folder" then
        eachFile(folder, prefix .. entry.name .. "/", out)
      else
        out[#out + 1] = prefix .. entry.name
      end
    end
  end
  return out
end

-- Opens a file as a double click in the files panel does: an ira-script in a graph panel, not as its code (shared.openFile).
local function openFile(path)
  files.reveal(path)
  shared.openFile(path)
end

-- The ways to define a function on a line, each with its name.
local DEFINITIONS = {
  "^%s*function%s+([%w_.:]+)%s*%(", "^%s*local%s+function%s+([%w_]+)%s*%(",
  "^%s*([%w_.]+)%s*=%s*function%s*%(", "^%s*local%s+([%w_]+)%s*=%s*function%s*%(",
}

-- The functions that a script defines, such as `function Player:jump(`, `local function step(` and `Player.jump = function(`, with
-- their lines.
local function functionsOf(path, out)
  local texts = searchtext.ofScript(path)
  if not texts then
    return
  end
  local line = 0
  for text in (texts.text .. "\n"):gmatch("(.-)\n") do
    line = line + 1
    local name
    for _, definition in ipairs(DEFINITIONS) do
      name = name or text:match(definition)
    end
    if name then
      out[#out + 1] = { kind = "Function", label = name, detail = path .. ":" .. line, place = { file = path, line = line } }
    end
  end
end

local function build()
  local items = {} ---@type onlr.editor.Found[]
  local folder = project.folder()
  paths = {}
  if folder ~= "" then
    eachFile(folder, "", paths)
    table.sort(paths)
    for _, path in ipairs(paths) do
      -- the nodes of every node file, its own ones: an instance's are found in its base's file
      if project.isNodeFile(path) and project.file(path) then
        local tree = project.tree(path)
        for _, node in ipairs(tree.order or {}) do
          if node.own then
            local detail = path
            if node.tags and #node.tags > 0 then
              local tagged = {}
              for _, tag in ipairs(node.tags) do
                tagged[#tagged + 1] = "#" .. tag
              end
              detail = path .. "  " .. table.concat(tagged, " ")
            end
            items[#items + 1] = { kind = "Node", label = node.name or "(no name)", detail = detail, place = { file = path, node = node.path } }
          end
        end
      end
      -- the functions of the project's own code, not of the engine and the packages, which it holds as copies, nor of the graphs,
      -- whose code is built from their blocks (DESIGN 6.8)
      if path:match("%.lua$") then
        functionsOf(path, items)
      end
      -- the blocks of every graph, as the graph panel's Ctrl+F finds them, and those of its functions, which open there (DESIGN 13.9)
      for _, block in ipairs(project.graphKind(path) and shared.graphBlocks(path) or {}) do
        items[#items + 1] = { kind = "Block", label = block.label, detail = block.place, place = { file = path, block = block.id } }
      end
      items[#items + 1] = { kind = "File", label = path:match("[^/]*$"), detail = path, open = function()
        openFile(path)
      end }
    end
    for _, name in ipairs(project.typeNames()) do
      local file = project.typeFile(name)
      items[#items + 1] = { kind = "Type", label = name, detail = file, open = function()
        if file ~= "" then
          openFile(file)
        end
      end }
    end
  end
  -- the editor's functions, which keys run (similar to Unity's search)
  for _, entry in ipairs(ecs.key.functions()) do
    local name, panel = entry.name, entry.panel
    items[#items + 1] = { kind = "Command", label = entry.description ~= "" and entry.description or name, detail = name, open = function()
      local fn = ecs.service.get(name)
      if fn and panel then
        fn(target)
      elseif fn then
        fn()
      end
    end }
  end
  return items
end

-- What names a result among the others, to remember it as opened: its kind, name and place.
local function keyOf(item)
  return item.kind .. "\n" .. item.label .. "\n" .. item.detail
end

-- The results opened last, newest first, that the project still holds; the project's editor settings remember their keys (13.3).
local function recentItems()
  local keys = project.setting("recentSearch")
  if type(keys) ~= "table" or #keys == 0 then
    return {}
  end
  local byKey = {}
  for _, item in ipairs(index or {}) do
    byKey[keyOf(item)] = byKey[keyOf(item)] or item
  end
  local items = {}
  for _, key in ipairs(keys) do
    local kind, label, detail = key:match("^(.-)\n(.-)\n(.*)$")
    items[#items + 1] = kind == "Text" and searchtext.again(label, detail) or byKey[key]
  end
  return items
end

-- Opens a result, and remembers it first among those opened last.
local function open(item)
  local key = keyOf(item)
  local keys = { key }
  local kept = project.setting("recentSearch")
  for _, other in ipairs(type(kept) == "table" and kept or {}) do
    if other ~= key and #keys < RECENT then
      keys[#keys + 1] = other
    end
  end
  if project.folder() ~= "" then
    project.setSetting("recentSearch", keys)
  end
  if item.open then
    item.open()
    return
  end
  local place = assert(item.place)
  if not place.node then
    files.reveal(place.file)
  end
  usedby.open(place)
end

---A search: the Search panel, or the palette.
---@class onlr.editor.Search
---@field panel ecs.Panel the Search panel, or the palette's popup, which ui takes as a panel
---@field query string
---@field items onlr.editor.Found[] what matches the query
---@field selected integer the chosen result
---@field stale boolean? what the project holds changed since the results were found
---@field popup ecs.Popup? the palette's popup, which a choice closes; nil for the Search panel
local Search = {}
Search.__index = Search

-- How close an item is to what is typed, the closest 1, as the core's menus order what they find (OpenECS DESIGN 6.8): its name is the query, starts
-- with it, holds it, or holds each of its words; else its place and its kind hold the others. nil for one that does not match.
---@param query string in small letters
---@return integer?
local function closeness(query, item)
  local name = item.label:lower()
  local at = name:find(query, 1, true)
  if at then
    return name == query and 1 or at == 1 and 2 or 3
  elseif ui.matches(query, name) then
    return 4
  end
  return ui.matches(query, name .. "\n" .. item.detail .. "\n" .. item.kind) and 5 or nil
end

-- Finds what matches the query again, without drawing: the closest first, and those as close in the index's order.
function Search:find()
  self.stale = false
  index = index or build()
  local query = self.query:lower():match("^%s*(.-)%s*$")
  if query == "" then
    self.items = recentItems()
  else
    local found = { {}, {}, {}, {}, {} } ---@type onlr.editor.Found[][]
    for _, item in ipairs(index) do
      local group = found[closeness(query, item)]
      if group and #group < LIMIT then
        group[#group + 1] = item
      end
    end
    self.items = {}
    local functions = {} -- the places of the functions found, whose lines are not found again as texts
    for _, group in ipairs(found) do
      for _, item in ipairs(group) do
        self.items[#self.items + 1] = #self.items < LIMIT and item or nil
        functions[item.detail] = item.kind == "Function" or nil
      end
    end
    -- the texts inside the files come after every name, as the owner chose on 2026-12-29
    if #self.items < LIMIT then
      for _, item in ipairs(searchtext.find(query, paths, LIMIT - #self.items, functions)) do
        self.items[#self.items + 1] = item
      end
    end
  end
  self.selected = math.min(math.max(self.selected, 1), math.max(#self.items, 1))
end

-- Finds what matches the query again, and draws it.
function Search:refresh()
  self:find()
  self.panel:redraw()
end

-- Opens a result; the palette closes first, so what it opens gets the focus.
function Search:choose(i)
  local item = self.items[i]
  if item then
    if self.popup then
      self.popup:close()
    end
    open(item)
  end
end

-- How wide a text of a result is, and how wide its place is, in a note's size.
---@param text string
---@param note boolean?
---@return number
local function widthOf(text, note)
  local size, small = fields.textSizes()
  return (draw.font("ui"):measure(text, note and small or size, 1))
end

-- A result's name with what is typed in it in bold: the whole of it where the name holds it, else each of its words. A line that is longer than
-- its room starts later, after an ellipsis, when the first of them would not show.
---@param label string
---@param query string
---@param room number
---@return ui.Text
local function marked(label, query, room)
  local lower, marks = label:lower(), {}
  query = query:lower():match("^%s*(.-)%s*$")
  for needle in query:gmatch(lower:find(query, 1, true) and ".+" or "%S+") do
    local at, last = lower:find(needle, 1, true)
    while at and last do
      marks[#marks + 1] = { at = at, last = last }
      at, last = lower:find(needle, last + 1, true)
    end
  end
  if not marks[1] then
    return label
  end
  table.sort(marks, function(a, b)
    return a.at < b.at
  end)
  local from, spans = 1, {}
  local shown = label:sub(1, marks[1].last + AFTER)
  local width = widthOf(shown)
  if width > room and marks[1].at > 1 then
    -- as many characters less as the room lacks, and one for the ellipsis, from where one starts, as one of UTF-8 has several bytes
    from = math.min(marks[1].at, math.ceil((width - room) / width * #shown) + 2)
    while label:byte(from) >= 0x80 and label:byte(from) < 0xC0 do
      from = from - 1
    end
    spans[1] = "\u{2026}"
  end
  for _, mark in ipairs(marks) do
    if mark.last >= from then
      local at = math.max(mark.at, from)
      if at > from then
        spans[#spans + 1] = label:sub(from, at - 1)
      end
      spans[#spans + 1] = { text = label:sub(at, mark.last), bold = true }
      from = mark.last + 1
    end
  end
  spans[#spans + 1] = from <= #label and label:sub(from) or nil
  return spans
end

-- A result's place in at most half of its row, without its first folders when it is longer, so the name and the file's name both show.
---@param text string
---@param room number the width of the row's name and place
---@return string
---@return number width
---@return boolean cut whether it is still wider, so it is cut at its end
local function placed(text, room)
  local shown, width = text, widthOf(text, true)
  while width > room / 2 do
    text = text:match("/(.*)$")
    if not text then
      return shown, room / 2, true
    end
    shown = "\u{2026}/" .. text
    width = widthOf(shown, true)
  end
  return shown, width, false
end

-- The results' rows, only those in view.
function Search:rows()
  local first, last = ui.range(self.panel, "results", #self.items)
  local list = ui.rect(self.panel, "results")
  local room = (list and list.width or PALETTE_WIDTH) - KIND_WIDTH - 2 * GAP - 2 * STYLES.item.padding - BAR
  local rows = {}
  for i = first, last do
    local item = self.items[i]
    local place, width, cut = placed(item.detail, room)
    rows[#rows + 1] = ui.row({ style = STYLES.item, gap = GAP }, {
      ui.text(item.kind, { style = STYLES.note, width = KIND_WIDTH }),
      -- what does not fit shows whole as the tooltip
      ui.text(marked(item.label, self.query, room - width), { grow = 1, tooltip = widthOf(item.label) > room - width and item.label or nil }),
      ui.text(place, { style = STYLES.note, width = cut and width or nil, tooltip = place ~= item.detail and item.detail or nil }),
    })
  end
  return rows, first
end

function Search:view()
  -- what the project holds changed since the last search: found again only now, when the panel shows
  if self.stale then
    self:find()
  end
  local rows, first = self:rows()
  local list
  if #self.items == 0 then
    list = ui.list({ id = "results", grow = 1 }, {
      ui.text(self.query == "" and "Type to find nodes, files, types, blocks, functions, commands, and words in your scripts and nodes." or "Nothing matches the search.",
        { style = STYLES.note, wrap = true, selectable = false }),
    })
  else
    list = ui.list({
      id = "results", grow = 1, selected = self.selected, count = #self.items, first = first,
      onSelect = function(i)
        self.selected = i
      end,
      onClick = function(i)
        self:choose(i)
      end,
    }, rows)
  end
  return ui.column({ padding = 8, gap = 6, grow = 1 }, {
    ui.search(self.query, {
      placeholder = "Search everything",
      results = "results",
      onChange = function(query)
        self.query, self.selected = query, 1
        self:refresh()
      end,
      onSubmit = function()
        self:choose(self.selected)
      end,
    }),
    -- before anything is typed, what was opened last
    self.query == "" and #self.items > 0 and ui.text("Recently opened", { style = STYLES.note }) or nil,
    list,
  })
end

-- What the project holds changed: the index is made again when a panel with a query next draws, not at each change, so a
-- search in a hidden tab costs nothing.
for _, name in ipairs({ "onlr.opened", "onlr.closed", "onlr.changed", "onlr.types", "onlr.disk", "onlr.renamed", "files.changed" }) do
  ecs.event.subscribe(name, function()
    index = nil
    for _, search in pairs(searches) do
      if search.query ~= "" or search.popup then
        search.stale = true
        search.panel:redraw()
      end
    end
  end)
end

function Search.create(panel)
  local self = setmetatable({ panel = panel, query = "", items = {}, selected = 1 }, Search)
  searches[panel] = self
  self:find()
  ui.edit(panel, "search")
  return self
end

-- What the search shows, each result's kind, name and place, which a test reads.
function Search:shown()
  local shown = {}
  for i, item in ipairs(self.items) do
    shown[i] = item.kind .. " " .. item.label .. " " .. item.detail
  end
  return shown
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1)
function Search:testState()
  -- not read back; a test reads what shows
  return { query = self.query, selected = self.selected, shown = self:shown() }
end

function Search:destroy()
  searches[self.panel] = nil
end

-- The palette's open search, or nil.
local function palette()
  for _, search in pairs(searches) do
    if search.popup then
      return search
    end
  end
end

ecs.panel.registerType(ui.panelType({
  name = "search",
  title = "Search",
  category = "Node",
  open = "onlr.search",
  create = Search.create,
  view = Search.view,
  testState = Search.testState,
  destroy = Search.destroy,
}))

local search = {}

-- Opens the Search panel, or gives the open one the focus, with the keys in its field.
function search.open()
  local focus = ecs.layout.getFocus()
  if focus and not searches[focus] then
    target = focus
  end
  for _, other in pairs(searches) do
    if not other.popup then
      ecs.layout.focus(other.panel)
      ui.edit(other.panel, "search")
      return
    end
  end
  local panel, message = ecs.layout.open("onlr.search")
  if not panel then
    console.add(message or "The search cannot open.", "warn", nil, "onlr")
  end
end

-- Opens the palette below the title bar's box, which runs this function, or at the top of the focused panel's window when the title bar
-- does not show the box; with no panel to open it from, the Search panel opens. A call while it is open, such as from another plugin,
-- closes it; the palette holds the keys while it is open, so they do not reach this function then.
function search.palette()
  local shown = palette()
  if shown then
    shown.popup:close()
    return
  end
  local focus = ecs.layout.getFocus()
  if not focus then
    search.open()
    return
  end
  target = focus
  local anchor = focus:findTitleButton("onlr.palette")
  if not anchor then
    -- the middle of the window's top, from the panel's corner, in its surface pixels
    local place = focus.place
    anchor = { x = place.windowWidth / 2 - place.x - PALETTE_WIDTH / 2, y = -place.y, height = 0 }
  end
  local self = setmetatable({ query = "", items = {}, selected = 1 }, Search)
  local popup, message = ui.popup(focus, {
    anchor = { x = anchor.x, y = anchor.y, height = anchor.height },
    width = PALETTE_WIDTH,
    height = PALETTE_HEIGHT,
    edit = "search",
    view = function()
      return self:view()
    end,
    closed = function()
      searches[self.panel] = nil
    end,
  })
  if not popup then
    console.add(message or "The search cannot open.", "warn", nil, "onlr")
    return
  end
  -- ui's functions take the popup in place of a panel (OpenECS-std DESIGN 5)
  self.panel, self.popup = popup --[[@as ecs.Panel]], popup
  searches[popup] = self
  self:find()
end

search.functions = {
  search = { sig = "void()", doc = "Open Search panel", fn = search.open },
  palette = { sig = "void()", doc = "Search everything: names, commands, and words in scripts and nodes", fn = search.palette },
  paletteShown = { sig = "value()", doc = "What the palette shows, as a test reads it: its query, each result's kind, name and place, and the chosen one's number; nil when it is closed",
    fn = function()
      local shown = palette()
      return shown and { query = shown.query, shown = shown:shown(), selected = shown.selected }
    end },
}

return search
