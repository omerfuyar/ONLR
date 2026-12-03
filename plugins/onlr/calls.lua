-- The calls that a graph's list offers (DESIGN 6.8, 13.9), from the annotations that annotations.lua reads: LÖVE's
-- definitions, which ONLR ships, read once; the engine's tree and Node, from the project's own engine; and the project's
-- modules in shared/, read each time the list opens, as the user changes them.

local ecs = require("ecs")
local fs = require("fs")
local project = require("project")

-- The engine's file that reads annotations, which the editor runs as it does wires.lua.
local annotations = assert(loadfile(ecs.plugin.folder .. "../../packages/onlr/library/annotations.lua"))()

local calls = {}

-- LÖVE's calls and its classes and aliases, read once: { entries, classes, aliases }.
local love

local function text(path)
  local ok, contents = pcall(fs.read, path)
  return ok and type(contents) == "string" and contents or nil
end

-- LÖVE's definitions: love.lua and a file for each module, as love/audio.lua, each with its module's place.
local function loveCalls()
  if love then
    return love
  end
  love = { entries = {}, classes = {}, aliases = {} }
  local root = project.home() .. "dependencies/love2d/library/"
  local files = { { path = root .. "love.lua", place = { "LÖVE" } } }
  local listed = {}
  for _, entry in ipairs(fs.list(root .. "love", "") or {}) do
    if entry.type ~= "folder" and entry.name:match("%.lua$") then
      listed[#listed + 1] = entry.name
    end
  end
  table.sort(listed)
  for _, name in ipairs(listed) do
    files[#files + 1] = { path = root .. "love/" .. name, place = { "LÖVE", (name:gsub("%.lua$", "")) } }
  end
  for _, file in ipairs(files) do
    file.text = text(file.path)
    if file.text then
      annotations.scan(file.text, love.classes, love.aliases)
    end
  end
  for _, file in ipairs(files) do
    if file.text then
      for _, entry in ipairs(annotations.read(file.text, { place = file.place, classes = love.classes, aliases = love.aliases,
        love = true })) do
        -- love.lua's functions are LÖVE's callbacks, love.draw and the rest, which a game gives and does not call, but for
        -- getVersion and its like
        local name = entry.call.code:match("^love%.(%a+)$") or ""
        if file.place[2] or name:match("^get%u") or name:match("^set%u") or name:match("^has%u") or name:match("^is%u") then
          love.entries[#love.entries + 1] = entry
        end
      end
    end
  end
  return love
end

---Every call that an ira-script's list offers, each with its place in the list's submenus: LÖVE's, the engine's and the
---project's shared/ modules' (DESIGN 6.8).
---@return onlr.CallEntry[]
function calls.entries()
  local base = loveCalls()
  local classes, aliases = {}, {}
  for k, v in pairs(base.classes) do
    classes[k] = v
  end
  for k, v in pairs(base.aliases) do
    aliases[k] = v
  end
  local folder = project.folder()
  -- the engine's tree, as onlr.tree, and its Node's methods, from the project's engine, which the game runs
  local files = {
    { path = folder .. "packages/onlr/library/tree.lua", module = "onlr.tree", place = { "Engine", "tree" } },
    { path = folder .. "packages/onlr/library/node.lua", place = { "Engine" } },
  }
  -- the project's modules in shared/, each as require gives it
  local shared = {}
  local hasShared = folder ~= "" and fs.info(folder .. "shared")
  for _, entry in ipairs(hasShared and fs.list(folder .. "shared", "") or {}) do
    if entry.type ~= "folder" and entry.name:match("^[%a_][%w_]*%.lua$") then
      shared[#shared + 1] = entry.name:gsub("%.lua$", "")
    end
  end
  table.sort(shared)
  for _, name in ipairs(shared) do
    files[#files + 1] = { path = folder .. "shared/" .. name .. ".lua", module = ('require("shared.%s")'):format(name),
      place = { "My code", "shared/" .. name } }
  end
  for _, file in ipairs(files) do
    file.text = folder ~= "" and text(file.path) or nil
    if file.text then
      annotations.scan(file.text, classes, aliases)
    end
  end
  local out = {}
  for _, entry in ipairs(base.entries) do
    out[#out + 1] = entry
  end
  for _, file in ipairs(files) do
    if file.text then
      for _, entry in ipairs(annotations.read(file.text, { module = file.module, place = file.place, classes = classes,
        aliases = aliases })) do
        out[#out + 1] = entry
      end
    end
  end
  return out
end

return calls
