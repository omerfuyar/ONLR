-- The title bar's menus and its search box, which the plugin registers, as every OpenECS plugin does (DESIGN 13.2, OpenECS DESIGN
-- 4.7): File, Edit and Game hold what acts on the whole project, and the preset names them in its `menus`. history adds Undo and Redo
-- to Edit itself, and the core gives Quit, Panel and Window.

local ecs = require("ecs")
local project = require("project")
local runners = require("runners")

---@param name string a bool setting that the editor sets for the run
---@return fun(): boolean
local function setting(name)
  return function()
    return ecs.setting.get(name) == true
  end
end

---@param what "play"|"pause"|"step"|"stop"
---@return fun(): boolean|string whether the game's function can run now, or why not, as the entry's tooltip says it
local function can(what)
  return function()
    local why = runners.can(what)
    return why == true or (why:gsub("^%l", string.upper) .. ".")
  end
end

---@param menu string
---@param group string
---@param items ecs.MenuItem[]
local function add(menu, group, items)
  for i, item in ipairs(items) do
    item.group = group
    -- after history's Undo and Redo, which take 1 and 2, and before the core's Quit, 1000
    item.order = 100 + i * 10
    ecs.menu.add(menu, item)
  end
end

add("File", "project", {
  { "onlr.newProject" },
  { "onlr.openProject" },
  -- the projects opened last, as they are when the menu opens; the Project settings panel lists them too (DESIGN 13.2)
  { label = "Open recent", entries = function()
    -- each by its folder's name, and by its parent's too when two share a name, so they are told apart; the tooltip is the whole path
    local entries, folders, count = {}, project.recent() or {}, {}
    local function name(folder, parts)
      return folder:gsub("/$", ""):match(parts == 2 and "[^/]*/[^/]*$" or "[^/]*$")
    end
    for _, folder in ipairs(folders) do
      count[name(folder)] = (count[name(folder)] or 0) + 1
    end
    for _, folder in ipairs(folders) do
      entries[#entries + 1] = { label = name(folder, count[name(folder)] > 1 and 2 or 1), tooltip = folder, onClick = function()
        project.openPath(folder)
      end }
    end
    if #entries == 0 then
      entries[1] = { label = "No project opened yet", enabled = false }
    end
    return entries
  end },
  { "onlr.save" },
})
-- a map of Tiled's from outside the project, which comes in as a node file of grids and tilesets (DESIGN 13.10)
add("File", "import", { { "onlr.importMap", label = "Import map…" } })
add("Edit", "clipboard", {
  { "onlr.copyChosen", label = "Copy" }, { "onlr.pasteChosen", label = "Paste" },
  { "onlr.duplicateChosen", label = "Duplicate" }, { "onlr.deleteChosen", label = "Delete" },
})
add("Edit", "select", {
  { "onlr.selectAll", label = "Select all" }, { "onlr.selectWithChildren", label = "Select children" },
})
add("Edit", "search", { { "onlr.palette", label = "Search" } })
add("Game", "play", {
  { "onlr.play", label = "Play", checked = setting("onlr.playing"), enabled = can("play") },
  { "onlr.playFile", label = "Play this node", enabled = can("play") },
  { "onlr.pause", label = "Pause", checked = setting("onlr.paused"), enabled = can("pause") },
  { "onlr.step", label = "Step", enabled = can("step") },
  { "onlr.stop", label = "Stop", enabled = can("stop") },
})
add("Game", "preview", { { "onlr.restart", label = "Restart LÖVE link" } })

-- the search's box at the right of the title bar, with its keys, which opens the palette below it (DESIGN 13.8)
ecs.menu.add("ecs.titleBar", { "onlr.palette", label = "Search everything", side = "right", look = "field", width = 260 })
