-- The calls that a graph's list offers (DESIGN 6.8, 13.9), from the annotations that annotations.lua reads: LÖVE's
-- definitions, which ONLR ships, read once; the engine's tree, Node and Component, and its components' methods, from the
-- project's own engine; each package's definitions and its component types' methods; and the project's modules in shared/,
-- its component types' methods and its ira-scripts' Messages, read each time the list opens, as the user changes them. The
-- project's own and the packages' functions are listed when a --- comment documents them (DESIGN 6.8).

local ecs = require("ecs")
local fs = require("fs")
local format = require("format")
local project = require("project")
local annotations = require("annotations")

local calls = {}

-- The functions that the engine calls in a component (DESIGN 6.3, 7.1), which are a type's events, not calls: the event
-- family's, and those that take a function or give values to the engine.
local EVENTS = {
  load = true, enable = true, start = true, fixedUpdate = true, update = true, lateUpdate = true, draw = true,
  drawTree = true, disable = true, destroy = true, nodePaused = true, nodeResumed = true, loadEditor = true, updateEditor = true, drawEditor = true,
  drawMarks = true, drawTreeEditor = true, bounds = true,
}
do
  local ok, blocks = pcall(dofile, ecs.plugin.folder .. "../../packages/onlr/library/blocks/event.lua")
  for _, t in ipairs(ok and blocks or {}) do
    if t.event and t.event ~= "message" and t.event ~= "every" then
      EVENTS[t.event] = true
    end
  end
end

-- LÖVE's calls and its classes and aliases, read once: { entries, classes, aliases }.
local love

local function text(path)
  -- a package without definitions, as physics, which wraps LÖVE's own (DESIGN 11.2), has no file to read
  if not fs.info(path) then
    return nil
  end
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
  for _, entry in ipairs(format.list(root .. "love")) do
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
        -- LÖVE's wiki names a page after the function, love.graphics.draw, or the method, Source:play, which Go to Function
        -- opens (DESIGN 13.9)
        entry.call.wiki = entry.call.method and entry.call.label or entry.call.code
        if file.place[2] or name:match("^get%u") or name:match("^set%u") or name:match("^has%u") or name:match("^is%u") then
          love.entries[#love.entries + 1] = entry
        end
      end
    end
  end
  return love
end

-- The Lua files of a folder of the project, and of its folders, each with its name as require or a type's name gives it,
-- shared/maths.lua as maths, components/enemies/bat.lua as enemies.bat.
local function luaFiles(folder, dir, prefix, out)
  out = out or {}
  local entries = format.list(folder .. dir)
  table.sort(entries, function(a, b)
    return a.name < b.name
  end)
  for _, entry in ipairs(entries) do
    local name = entry.name:match("^(.*)%.lua$")
    if entry.type ~= "folder" and name and format.isName(name) then
      out[#out + 1] = { path = dir .. "/" .. entry.name, name = prefix .. name }
    elseif entry.type == "folder" and format.isName(entry.name) then
      if fs.info(folder .. dir .. "/" .. entry.name .. "/init.lua") then
        out[#out + 1] = { path = dir .. "/" .. entry.name .. "/init.lua", name = prefix .. entry.name }
      else
        luaFiles(folder, dir .. "/" .. entry.name, prefix .. entry.name .. ".", out)
      end
    end
  end
  return out
end

-- An ira-script's Messages, each a method of its type, as a script's function Door:open() is (DESIGN 6.8): its arguments
-- are inputs of no kind of a graph's.
local function messages(folder, file, place)
  local t = format.read(text(folder .. file.path) or "", file.path)
  local out = {}
  for _, block in ipairs(type(t) == "table" and type(t.blocks) == "table" and t.blocks or {}) do
    local values = type(block) == "table" and block.values or {}
    if block.type == "event.message" and format.isName(values.name) then
      local short = file.name:match("([%w_]+)$")
      local inputs = { { name = short, kind = file.name } }
      for name in tostring(values.arguments or ""):gmatch("[^,%s]+") do
        if format.isName(name) then
          inputs[#inputs + 1] = { name = name, kind = "value", optional = true }
        end
      end
      out[#out + 1] = { call = { code = values.name, label = short .. ":" .. values.name, method = true, inputs = inputs,
        outputs = {} }, place = place }
    end
  end
  table.sort(out, function(a, b)
    return a.call.label < b.call.label
  end)
  return out
end

-- The GLSL files of a folder of the project, and of its folders: shared/noise.glsl.
local function glslFiles(folder, dir, out)
  out = out or {}
  local entries = format.list(folder .. dir)
  table.sort(entries, function(a, b)
    return a.name < b.name
  end)
  for _, entry in ipairs(entries) do
    if entry.type ~= "folder" and entry.name:match("^[%w_]+%.glsl$") then
      out[#out + 1] = dir .. "/" .. entry.name
    elseif entry.type == "folder" and format.isName(entry.name) then
      glslFiles(folder, dir .. "/" .. entry.name, out)
    end
  end
  return out
end

---The calls that an ira-shader's list offers: the GLSL functions of the project's shared/, each under My code and its file,
---My code › shared/noise (DESIGN 6.8).
---@return onlr.CallEntry[]
local function shaderEntries()
  local folder = project.folder()
  local out = {}
  for _, path in ipairs(folder ~= "" and fs.info(folder .. "shared") and glslFiles(folder, "shared") or {}) do
    local code = text(folder .. path)
    if code then
      for _, entry in ipairs(annotations.glsl(code, { file = path, place = { "My code", (path:gsub("%.glsl$", "")) } })) do
        entry.call.source = path
        out[#out + 1] = entry
      end
    end
  end
  return out
end

---Every call that a graph's list offers, each with its place in the list's submenus: in an ira-script LÖVE's, the engine's,
---the packages' and the project's, and in an ira-shader the GLSL functions of shared/ (DESIGN 6.8).
---@param kind "script"|"shader"|nil
---@return onlr.CallEntry[]
function calls.entries(kind)
  if kind == "shader" then
    return shaderEntries()
  end
  local base = loveCalls()
  local classes, aliases = {}, {}
  for k, v in pairs(base.classes) do
    classes[k] = v
  end
  for k, v in pairs(base.aliases) do
    aliases[k] = v
  end
  local folder = project.folder()
  local engine = "packages/onlr/"
  -- the engine's tree, as onlr.tree, its Node's methods and its Component's, from the project's engine, which the game runs
  local files = {
    { path = engine .. "library/tree.lua", module = "onlr.tree", place = { "Engine", "tree" } },
    { path = engine .. "library/node.lua", place = { "Engine" } },
    { path = engine .. "library/component.lua", place = { "Engine" } },
  }
  local function types(dir, prefix, place, documented)
    for _, file in ipairs(luaFiles(folder, dir, "", {})) do
      local sub = {}
      for i, part in ipairs(place) do
        sub[i] = part
      end
      -- a type in a folder is in a submenu of its folder, Engine › camera › view, as Add component lists it (DESIGN 13.9)
      for part in file.name:gmatch("[^%.]+") do
        sub[#sub + 1] = part
      end
      files[#files + 1] = { path = file.path, class = prefix .. file.name, place = sub, documented = documented,
        skip = EVENTS }
    end
  end
  -- the engine's own components, as the camera's methods (DESIGN 10)
  types(engine .. "components", "onlr.", { "Engine" }, true)
  -- each package's definitions, called as require("bump").newWorld, and its component types (DESIGN 11.2)
  local packages = folder ~= "" and format.list(folder .. "packages") or {}
  local graphs = {}
  table.sort(packages, function(a, b)
    return a.name < b.name
  end)
  for _, entry in ipairs(packages) do
    local name = entry.name
    if entry.type == "folder" and name ~= "onlr" and format.isName(name) then
      files[#files + 1] = { path = ("packages/%s/%s.lua"):format(name, name), module = ('require("%s")'):format(name),
        package = name, place = { "Packages", name }, documented = true }
      types(("packages/%s/components"):format(name), name .. ".", { "Packages", name }, true)
      -- its ira-scripts, types of its names beside its scripts, whose Messages are listed with its calls (DESIGN 11.2)
      local dir = ("packages/%s/ira-scripts"):format(name)
      for _, file in ipairs(fs.info(folder .. dir) and luaFiles(folder, dir, name .. ".", {}) or {}) do
        graphs[#graphs + 1] = { file = file, place = { "Packages", name } }
      end
    end
  end
  -- the project's modules in shared/, each as require gives it, and its component types
  for _, file in ipairs(folder ~= "" and fs.info(folder .. "shared") and luaFiles(folder, "shared", "", {}) or {}) do
    files[#files + 1] = { path = file.path, module = ('require("shared.%s")'):format(file.name),
      place = { "My code", "shared/" .. file.name:gsub("%.", "/") }, documented = true }
  end
  for _, file in ipairs(folder ~= "" and fs.info(folder .. "components") and luaFiles(folder, "components", "", {}) or {}) do
    files[#files + 1] = { path = file.path, class = file.name, place = { "My code", "components/" .. file.name:gsub("%.", "/") },
      documented = true, skip = EVENTS }
  end
  for _, file in ipairs(files) do
    file.text = folder ~= "" and text(folder .. file.path) or nil
    if file.text then
      annotations.scan(file.text, classes, aliases)
    end
    -- a component type is a class of its own, which comes from onlr.Component, whatever its file names its table
    if file.class then
      classes[file.class] = classes[file.class] or { "onlr.Component" }
    end
  end
  local out = {}
  for _, entry in ipairs(base.entries) do
    out[#out + 1] = entry
  end
  for _, file in ipairs(files) do
    if file.text then
      for _, entry in ipairs(annotations.read(file.text, { module = file.module, package = file.package, place = file.place,
        classes = classes, aliases = aliases, documented = file.documented, class = file.class, skip = file.skip })) do
        entry.call.source = file.path
        out[#out + 1] = entry
      end
    end
  end
  -- the ira-scripts' Messages, methods of their types
  for _, file in ipairs(folder ~= "" and fs.info(folder .. "ira-scripts") and luaFiles(folder, "ira-scripts", "", {}) or {}) do
    for _, entry in ipairs(messages(folder, file, { "My code", "ira-scripts/" .. file.name:gsub("%.", "/") })) do
      out[#out + 1] = entry
    end
  end
  for _, graph in ipairs(graphs) do
    for _, entry in ipairs(messages(folder, graph.file, graph.place)) do
      out[#out + 1] = entry
    end
  end
  return out
end

-- A message's label, from its name: contactEnd gives Contact End.
local function labelOf(name)
  local words = name:gsub("(%l)(%u)", "%1 %2")
  return (words:gsub("^%l", string.upper))
end

---The messages that the project's packages send to their nodes, as their manifests list them (DESIGN 6.8, 11.3), each a Message
---block that a graph's Event list offers under its package, Event › physics › Contact; the engine's under Engine. Read each time
---the list opens, as the project's packages change.
---@return {name: string, arguments: string, doc: string?, label: string, place: string}[]
function calls.messages()
  local folder = project.folder()
  local out = {}
  local entries = folder ~= "" and format.list(folder .. "packages") or {}
  table.sort(entries, function(a, b)
    return a.name < b.name
  end)
  for _, entry in ipairs(entries) do
    local path = folder .. "packages/" .. entry.name .. "/manifest.lua"
    local ok, manifest = pcall(format.read, entry.type == "folder" and text(path) or "", path)
    for _, m in ipairs(ok and type(manifest) == "table" and type(manifest.messages) == "table" and manifest.messages or {}) do
      if type(m) == "table" and type(m.name) == "string" and format.isName(m.name) then
        out[#out + 1] = { name = m.name, arguments = type(m.arguments) == "string" and m.arguments or "",
          doc = type(m.doc) == "string" and m.doc or nil, label = labelOf(m.name),
          place = entry.name == "onlr" and "Engine" or entry.name }
      end
    end
  end
  return out
end

return calls
