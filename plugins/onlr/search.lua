-- The search over everything (DESIGN 13.8): one key opens it, and it finds the project's nodes, files, component types, the
-- blocks of its graphs and the functions that its scripts define, and the editor's functions (similar to Unity's search). Return opens what is chosen. It shows in two
-- places: the palette, a popup below the title bar's box, and the Search panel, which stays open; both show the same results, and
-- what was opened last before anything is typed.

local ecs = require("ecs")
local ui = require("ui")
local fs = require("fs")
local format = require("format")
local project = require("project")
local nodeview = require("nodeview")
local console = require("console")
local files = require("files")
local shared = require("shared")

local STYLES = ui.styles()
local LIMIT = 200 -- the most results that show, so a short query in a big project stays quick
local RECENT = 10 -- the most results that the search remembers as opened last
local PALETTE_WIDTH, PALETTE_HEIGHT = 640, 420 -- the palette's size, in layout units

---What the search finds.
---@class onlr.editor.Found
---@field kind string Node, File, Type, Function, Block or Command
---@field label string what it is called
---@field detail string where it is, which the search matches too
---@field open fun() what Return does

local searches = {} ---@type table<ecs.Panel|ecs.Popup, onlr.editor.Search> every open search, by its panel or the palette's popup
local index -- every item, made again when the project changes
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
  local whole = fs.read(project.folder() .. path)
  if not whole then
    return
  end
  local line = 0
  for text in (whole .. "\n"):gmatch("([^\r\n]*)\r?\n") do
    line = line + 1
    local name
    for _, definition in ipairs(DEFINITIONS) do
      name = name or text:match(definition)
    end
    if name then
      local at = line
      out[#out + 1] = { kind = "Function", label = name, detail = path .. ":" .. at, open = function()
        files.reveal(path)
        console.open(path, at)
      end }
    end
  end
end

local function build()
  local items = {}
  local folder = project.folder()
  if folder ~= "" then
    local paths = eachFile(folder, "", {})
    table.sort(paths)
    for _, path in ipairs(paths) do
      -- the nodes of every node file, its own ones: an instance's are found in its base's file
      if project.isNodeFile(path) and project.file(path) then
        local tree = project.tree(path)
        for _, node in ipairs(tree.order or {}) do
          if node.own then
            local nodePath = node.path
            local detail = path
            if node.tags and #node.tags > 0 then
              local tagged = {}
              for _, tag in ipairs(node.tags) do
                tagged[#tagged + 1] = "#" .. tag
              end
              detail = path .. "  " .. table.concat(tagged, " ")
            end
            items[#items + 1] = { kind = "Node", label = node.name or "(no name)", detail = detail, open = function()
              nodeview.showNodes(path, { nodePath })
            end }
          end
        end
      end
      -- the functions of the project's own code, not of the engine and the packages, which it holds as copies, nor of the graphs,
      -- whose code is built from their blocks (DESIGN 6.8)
      if path:match("%.lua$") and not path:match("^packages/") and not path:match("^nodes/") and path ~= "manifest.lua"
        and not project.graphKind(path) then
        functionsOf(path, items)
      end
      -- the blocks of every graph, as the graph panel's Ctrl+F finds them, and those of its functions, which open there (DESIGN 13.9)
      for _, block in ipairs(project.graphKind(path) and shared.graphBlocks(path) or {}) do
        items[#items + 1] = { kind = "Block", label = block.label, detail = block.inside and ("%s  %s"):format(path, block.inside) or path, open = function()
          files.reveal(path)
          local show = ecs.service.get("onlr.showBlock")
          if show then
            show(path, block.id)
          end
        end }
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
  for _, item in ipairs(index) do
    byKey[keyOf(item)] = byKey[keyOf(item)] or item
  end
  local items = {}
  for _, key in ipairs(keys) do
    items[#items + 1] = byKey[key]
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
  item.open()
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
    for _, group in ipairs(found) do
      for _, item in ipairs(group) do
        self.items[#self.items + 1] = #self.items < LIMIT and item or nil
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

-- The results' rows, only those in view.
function Search:rows()
  local first, last = ui.range(self.panel, "results", #self.items)
  local rows = {}
  for i = first, last do
    local item = self.items[i]
    rows[#rows + 1] = ui.row({ style = STYLES.item, gap = 8 }, {
      ui.text(item.kind, { style = STYLES.note, width = 70 }),
      ui.text(item.label),
      ui.text(item.detail, { style = STYLES.note, grow = 1 }),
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
      ui.text(self.query == "" and "Type to find nodes, files, types, blocks, functions and commands." or "Nothing matches the search.",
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
  palette = { sig = "void()", doc = "Quick search across nodes, files, types, and commands", fn = search.palette },
  paletteShown = { sig = "value()", doc = "What the palette shows, as a test reads it: its query, each result's kind, name and place, and the chosen one's number; nil when it is closed",
    fn = function()
      local shown = palette()
      return shown and { query = shown.query, shown = shown:shown(), selected = shown.selected }
    end },
}

return search
