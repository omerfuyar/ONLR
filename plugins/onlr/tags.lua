-- Tags in the inspector (DESIGN 5, 13.4): a node's, a chip for each, whose × takes it off, and Add; and a property's whose pick is "tag"
-- (DESIGN 6.2), a dropdown. Both open one core menu: New tag, which makes one named by the menu's search, as Add component's New Lua
-- script does, then the tags that the project's node files use.

local ecs = require("ecs")
local ui = require("ui")
local project = require("project")

local tags = {}

-- The tags of a list of nodes: those that every node has, by their names, and those that only some have.
---@param nodes { tags: string[]? }[]
---@return { name: string, all: boolean }[]
local function held(nodes)
  local count, names = {}, {}
  for _, node in ipairs(nodes) do
    local seen = {}
    for _, tag in ipairs(node.tags or {}) do
      if not seen[tag] then
        seen[tag] = true
        if not count[tag] then
          names[#names + 1] = tag
        end
        count[tag] = (count[tag] or 0) + 1
      end
    end
  end
  table.sort(names)
  local out = {}
  for i, name in ipairs(names) do
    out[i] = { name = name, all = count[name] == #nodes }
  end
  return out
end

---The tags that the project's nodes use, by their names: their own, and those that their components' properties hold whose pick is
---"tag", which a script may give to nodes.
---@return string[]
function tags.used()
  local seen, names = {}, {}
  local function add(tag)
    if type(tag) == "string" and tag ~= "" and not seen[tag] then
      seen[tag] = true
      names[#names + 1] = tag
    end
  end
  -- a property's value, its default when the node file gives none, and those inside a group or a list
  local function value(decl, held)
    if held == nil then
      held = decl.default
    end
    if decl.kind == "string" then
      if decl.options and decl.options.pick == "tag" then
        add(held)
      end
    elseif decl.kind == "group" then
      for _, field in ipairs(decl.fields or {}) do
        value(field, type(held) == "table" and held[field.name] or nil)
      end
    elseif decl.kind == "list" and decl.item then
      for _, one in ipairs(type(held) == "table" and held or {}) do
        value(decl.item, one)
      end
    end
  end
  for _, path in ipairs(project.nodeFiles()) do
    for _, node in ipairs(project.tree(path).order or {}) do
      for _, tag in ipairs(node.tags or {}) do
        add(tag)
      end
      for typeName, component in pairs(node.components) do
        local info = project.typeInfo(typeName)
        for _, decl in ipairs(info and info.properties or {}) do
          value(decl, component.values[decl.name])
        end
      end
    end
  end
  table.sort(names)
  return names
end

---A node's tags with one more, or without one, as a list by their names, so the same tags are always the same list.
---@param node { tags: string[]? }
---@param tag string
---@param on boolean
---@return string[]
function tags.with(node, tag, on)
  local seen, out = { [tag] = true }, on and { tag } or {}
  for _, one in ipairs(node.tags or {}) do
    if not seen[one] then
      seen[one] = true
      out[#out + 1] = one
    end
  end
  table.sort(out)
  return out
end

---The menu of the project's tags: New tag, named by the menu's search, None when a tag may be none, and the tags.
---@param choose fun(tag: string) gets an empty text for None
---@param options { tooltip: string, current: string?, none: boolean?, skip: table<string, boolean>? } New tag's tooltip, the tag that is
---chosen, whether None stands in it, and the tags that it leaves out
---@return ecs.MenuEntry[]
function tags.menu(choose, options)
  local entries = {
    { label = "New tag", named = true, tooltip = options.tooltip, onClick = function()
      local name = (ecs.menu.search() or ""):match("^%s*(.-)%s*$")
      if name == "" then
        ecs.log.warn("Type the new tag's name into the menu's search.")
        return
      end
      choose(name)
    end },
  }
  if options.none then
    entries[2] = { label = "None", checked = options.current == "", onClick = function()
      choose("")
    end }
  end
  local first = true
  for _, name in ipairs(tags.used()) do
    if not (options.skip and options.skip[name]) then
      if first then
        entries[#entries + 1] = { line = true }
        first = false
      end
      entries[#entries + 1] = { label = name, checked = options.current and name == options.current or nil, onClick = function()
        choose(name)
      end }
    end
  end
  return entries
end

---The control of a text whose pick is "tag" (DESIGN 6.2): a dropdown of the project's tags, which shows its tag.
---@param panel ecs.Panel
---@param id string
---@param value string? the tag, an empty text for none, or nil when the chosen nodes' differ
---@param set fun(tag: string)
---@param required boolean? whether it needs a tag
---@return ui.Element
function tags.pick(panel, id, value, set, required)
  local missing = required == true and value == ""
  return ui.dropdown((missing or value and value ~= "") and 1 or 0, { missing and "None" or value or "" }, { id = id, grow = 1,
    placeholder = value == "" and "None" or nil,
    color = missing and "error" or nil,
    tooltip = value == nil and "Selected nodes differ. Choose a tag" or missing and "Required: choose a tag" or "Choose a tag",
    onOpen = function(x, y)
      panel:openMenuAt(tags.menu(set, { tooltip = "Make a tag, named as you type, and choose it", current = value, none = true }), x, y)
    end })
end

---The control of the Tags row: the chips and Add, on as many lines as they need.
---@param panel ecs.Panel
---@param id string
---@param nodes { tags: string[]? }[] the chosen nodes
---@param set fun(tag: string, on: boolean) gives a tag to every chosen node, or takes it off
---@return ui.Element
function tags.control(panel, id, nodes, set)
  local shown = held(nodes)
  local row, everywhere = {}, {}
  for _, tag in ipairs(shown) do
    everywhere[tag.name] = tag.all
    row[#row + 1] = ui.button({ { text = tag.name, color = not tag.all and "textDim" or nil }, { text = " ×", color = "textDim" } }, {
      id = id .. ":" .. tag.name,
      tooltip = tag.all and ("Remove tag " .. tag.name) or ("On some of the selected nodes. Remove tag " .. tag.name),
      onClick = function()
        set(tag.name, false)
      end,
    })
  end
  row[#row + 1] = ui.button("+", { id = id .. ":add", tooltip = "Add a tag", onClick = function()
    panel:openMenu(tags.menu(function(name)
      set(name, true)
    end, { tooltip = "Make a tag, named as you type, and add it", skip = everywhere }))
  end })
  return ui.column({ grow = 1 }, { ui.row({ gap = 4, align = "center", wrap = true }, row) })
end

return tags
