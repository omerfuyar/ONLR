-- A node's tags in the inspector (DESIGN 5, 13.4): a chip for each, whose × takes it off, and Add, which opens a core menu of the tags
-- that the project's node files use, with New tag, which makes one named by the menu's search, as Add component's New Lua script does.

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

---The tags that the project's node files write, by their names.
---@return string[]
function tags.used()
  local seen, names = {}, {}
  local function entry(e)
    for _, tag in ipairs(type(e.tags) == "table" and e.tags or {}) do
      if type(tag) == "string" and not seen[tag] then
        seen[tag] = true
        names[#names + 1] = tag
      end
    end
    for _, child in ipairs(type(e.children) == "table" and e.children or {}) do
      entry(child)
    end
    for _, change in pairs(type(e.instance) == "table" and e.instance.changes or {}) do
      entry(change)
    end
  end
  for _, path in ipairs(project.nodeFiles()) do
    local file = project.file(path)
    if file and file.data then
      entry(file.data)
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
    local entries = {
      { label = "New tag", named = true, tooltip = "Make a tag, named as you type, and add it", onClick = function()
        local name = (ecs.menu.search() or ""):match("^%s*(.-)%s*$")
        if name == "" then
          ecs.log.warn("Type the new tag's name into the menu's search.")
          return
        end
        set(name, true)
      end },
      { line = true },
    }
    for _, name in ipairs(tags.used()) do
      if not everywhere[name] then
        entries[#entries + 1] = { label = name, onClick = function()
          set(name, true)
        end }
      end
    end
    if #entries == 2 then
      entries[2] = nil
    end
    panel:openMenu(entries)
  end })
  return ui.column({ grow = 1 }, { ui.row({ gap = 4, align = "center", wrap = true }, row) })
end

return tags
