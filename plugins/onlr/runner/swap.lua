-- Swaps a script's code while the game plays (DESIGN 12.7): the changed file runs once more, and its functions take the place of the old
-- ones in the table that the game already holds, so the nodes, their components and whatever required the file go on with them.
-- What a file gives beside its functions, a field such as score.coins or a local variable, stays as the game has it, unless the file
-- itself says another value than it did. So a file is noted as it loads: what its table and its functions' local variables held then.

local swap = {}

---What a file's module held when the file last ran.
---@class onlr.runner.Note
---@field values onlr.runner.Picture? of its table
---@field locals table<userdata, onlr.runner.Local> the local variables that its functions use, by the box that holds each one
---@field byName table<string, onlr.runner.Local|false> the same by name, false for a name that several have

---@class onlr.runner.Local
---@field fn function a function that uses it, and the number that it has there
---@field index integer
---@field value any the value or, of a table, its picture

---A table as it was, with the pictures of the tables in it.
---@class onlr.runner.Picture
---@field of table<any, any>
---@field meta onlr.runner.Picture?
---@field cut boolean? it leaves some out, as MOST says

-- The project's own files that the game loaded, each with its text and, by the names that scripts required it by, what it held.
---@type table<string, {text: string, notes: table<string, onlr.runner.Note>}>
local files = {}

-- The pictures, to tell one from a table of another module, which a note holds as it is.
local isPicture = setmetatable({}, { __mode = "k" })

-- What the notes of one table copy at most, so a file that holds a great table costs little: what is over it counts as unchanged.
local MOST = 20000

-- The file that require reads for a name, as LÖVE finds it.
local function fileOf(name)
  local path = name:gsub("%.", "/")
  for pattern in love.filesystem.getRequirePath():gmatch("[^;]+") do
    local file = pattern:gsub("%?", function() return path end)
    if love.filesystem.getInfo(file, "file") then
      return file
    end
  end
end

-- Whether a file is the project's own, not a package's, whose files belong together and change together.
local function isOwn(file)
  return file:sub(1, 9) ~= "packages/"
end

-- The tables of other modules, which a file may hold in a local variable or a field and which are not its to change: each module's own
-- table, and the tables in it, a few deep.
local function othersThan(own)
  local others = {}
  local function add(t, depth)
    if type(t) ~= "table" or others[t] or t == own then
      return
    end
    others[t] = true
    if depth > 0 then
      for _, v in next, t do
        add(v, depth - 1)
      end
    end
  end
  for _, module in pairs(package.loaded) do
    add(module, 2)
  end
  return others
end

local function isOf(fn, file)
  return debug.getinfo(fn, "S").source == "@" .. file
end

---Notes what a module holds, right after its file ran.
---@param file string
---@param result any
---@param others table<table, true>
---@return onlr.runner.Note
local function noteOf(file, result, others)
  local note = { locals = {}, byName = {} }
  local pictures, count, seen = {}, 0, {}
  local lookInto

  local function picture(value)
    if type(value) == "function" then
      lookInto(value)
      return value
    elseif type(value) ~= "table" or others[value] then
      return value
    elseif pictures[value] then
      return pictures[value]
    end
    local made = { of = {} }
    pictures[value], isPicture[made] = made, true
    for k, v in next, value do
      count = count + 1
      if count <= MOST then
        made.of[k] = picture(v)
      else
        made.cut = true
      end
    end
    local meta = debug.getmetatable(value)
    made.meta = type(meta) == "table" and not others[meta] and picture(meta) or nil
    return made
  end

  function lookInto(fn)
    if seen[fn] or not isOf(fn, file) then
      return
    end
    seen[fn] = true
    for i = 1, math.huge do
      local name, value = debug.getupvalue(fn, i)
      if not name then
        break
      end
      local box = debug.upvalueid(fn, i)
      if not note.locals[box] then
        local entry = { fn = fn, index = i }
        note.locals[box] = entry
        note.byName[name] = note.byName[name] == nil and entry
        entry.value = picture(value)
      end
    end
  end

  local values = picture(result)
  note.values = type(result) == "table" and values or nil
  return note
end

-- Runs a file's text as a module of that name, and notes what it gave.
local function run(file, name, chunk)
  local result = chunk(name)
  files[file] = files[file] or { notes = {} }
  files[file].notes[name] = noteOf(file, result, othersThan(result))
  return result
end

-- Notes the project's own files as the game loads them, as one of Lua's own loaders, before LÖVE's. A file that cannot be read as Lua goes
-- on to LÖVE's, which says so as in an exported game.
function swap.start()
  table.insert(package.loaders, 2, function(name)
    local file = fileOf(name)
    local text = file and isOwn(file) and love.filesystem.read(file) or nil
    local chunk = file and text and loadstring(text, "@" .. file)
    if not file or not chunk then
      return nil
    end
    ---@cast text string
    return function()
      local result = run(file, name, chunk)
      files[file].text = text
      return result
    end
  end)
end

-- Lays what a file gives now into what the game holds of it. note is what the file gave before, or nil when it was not noted.
---@param file string
---@param old table
---@param new table
---@param note onlr.runner.Note?
local function lay(file, old, new, note)
  local others = othersThan(new)
  -- the tables of the new code, each with the one that stands for it, which the game holds
  local moved = {}
  -- the new code's functions that wait for their local variables, each with the old one of its place, if any
  local waiting = {}
  local layTable

  local function later(new, old)
    if isOf(new, file) then
      waiting[#waiting + 1] = { new, type(old) == "function" and isOf(old, file) and old or nil }
    end
  end

  -- What the game holds from now on in a place: what it has, or what the file gives now. before is what the file gave there last.
  local function chosen(now, value, before)
    local kind = type(value)
    if kind == "function" then
      if type(before) == "function" and not rawequal(now, before) then
        -- the game put another function in the place of the file's, or took it out
        return now
      end
      later(value, now)
      return value
    elseif rawequal(now, value) then
      return now
    elseif kind == "table" then
      if moved[value] then
        return moved[value]
      elseif others[value] or note and not isPicture[before] then
        -- another module's table, or one in the place of something that was none of the file's
        return value
      elseif type(now) == "table" then
        layTable(now, value, before)
        return now
      end
      if note then
        -- the game put something else in the place of the file's table, or took it out
        return now
      end
      return value
    elseif kind == "userdata" or kind == "cdata" or kind == "thread" then
      -- each run makes a new one, such as an image, so a changed one is not told from the same
      return now == nil and value or now
    end
    if note and value == before then
      return now
    end
    return value
  end

  function layTable(now, value, before)
    moved[value] = now
    local was = before and before.of or {}
    for k, v in next, value do
      local held = rawget(now, k)
      if not (before and before.cut and was[k] == nil and held ~= nil and type(v) ~= "function") then
        rawset(now, k, chosen(held, v, was[k]))
      end
    end
    for k in next, was do
      if rawget(value, k) == nil then
        rawset(now, k, nil)
      end
    end
    local meta, metaNow = debug.getmetatable(value), debug.getmetatable(now)
    if type(meta) == "table" and meta ~= metaNow then
      debug.setmetatable(now, chosen(metaNow, meta, before and before.meta or nil))
    end
  end

  -- Gives a new function's local variables the values that the game has in the old ones.
  local seen, settled = {}, {}
  local function settle(new, old)
    if seen[new] and (seen[new] ~= true or not old) then
      return
    end
    seen[new] = old or true
    local indexes = {}
    for i = 1, old and math.huge or 0 do
      local name = debug.getupvalue(old, i)
      if not name then
        break
      end
      indexes[name] = i
    end
    for i = 1, math.huge do
      local name, value = debug.getupvalue(new, i)
      if not name then
        break
      end
      local box = debug.upvalueid(new, i)
      local from, index = old, indexes[name]
      if not index then
        -- another function of the file may use a variable of that name
        local entry = note and note.byName[name]
        from, index = entry and entry.fn, entry and entry.index
      end
      if from and index then
        if not settled[box] then
          settled[box] = true
          local _, now = debug.getupvalue(from, index)
          local entry = note and note.locals[debug.upvalueid(from, index)]
          debug.setupvalue(new, i, chosen(now, value, entry and entry.value))
        end
      elseif type(value) == "function" then
        later(value, nil)
      elseif moved[value] then
        debug.setupvalue(new, i, moved[value])
      end
    end
  end

  layTable(old, new, note and note.values)
  local i = 1
  while waiting[i] do
    settle(waiting[i][1], waiting[i][2])
    i = i + 1
  end
end

-- A component's value of a property after its declaration changed: what the component holds, but for a property that is new or of another
-- kind, which starts as in a new component, and the fields that a group got.
local function renewed(now, old, new, fresh)
  local property = require("onlr.library.property")
  if not old or old.kind ~= new.kind then
    return fresh()
  elseif new.kind == "group" and type(now) == "table" then
    for field, decl in pairs(new.fields) do
      now[field] = renewed(now[field], old.fields[field], decl, function() return property.copy(decl.default) end)
    end
  elseif new.kind == "list" and type(now) == "table" then
    for i, item in ipairs(now) do
      now[i] = renewed(item, old.item, new.item, function() return property.copy(new.item.default) end)
    end
  end
  return now
end

-- Gives a component type what its file returns now. An error leaves the type as it was.
---@param info onlr.Type
---@param t any
---@param note onlr.runner.Note?
local function renew(info, t, note)
  local component, life = require("onlr.library.component"), require("onlr.library.life")
  local property, translate = require("onlr.library.property"), require("onlr.library.translate")
  local new = component.read(info.name, info.file, t)
  local before = {}
  for _, p in ipairs(info.properties) do
    before[p.name] = p.decl
  end
  -- the defaults are the new file's, whatever the type's table holds, so they are laid apart
  for _, p in ipairs(new.properties) do
    t[p.name] = nil
  end
  lay(info.file, info.table, t, note)
  info.properties, info.needs, info.conflicts = new.properties, new.needs, new.conflicts
  info.description, info.icon, info.sets = new.description, new.icon, new.sets
  component.fill(info)
  -- which of the frame's functions it has is asked again
  info.walkedVersion = nil
  for c, r in pairs(life.records) do
    if r.type == info then
      for _, p in ipairs(info.properties) do
        local held = rawget(c, p.name)
        if held ~= nil or not before[p.name] or before[p.name].kind ~= p.decl.kind then
          local made = false
          c[p.name] = renewed(held, before[p.name], p.decl, function()
            made = true
            local ctx = { file = info.file, node = r.node.name, component = info.name, holds = r.holds, lenient = true }
            local value, set = property.merge(p.decl, {}, ctx, p.name)
            return set and value or nil
          end)
          if made and translate.has(p.decl) then
            translate.give(c, p.name, p.decl)
          end
        end
      end
    end
  end
  life.dirty()
end

-- The component type of a module's table, or nil.
local function typeOf(test)
  for _, info in pairs(require("onlr.library.component").loaded()) do
    if test(info) then
      return info
    end
  end
end

---Puts the code of a file that changed on disk into the game.
---@param file string
---@return "swapped"|"later"|nil what later when the game has it only at the next Play, and nil when it changes nothing in the game
---@return string? error why the file cannot run, as Lua says it; the game goes on with the code that it had
function swap.file(file)
  if file == "main.lua" or file == "conf.lua" then
    return "later"
  end
  local text = love.filesystem.getInfo(file, "file") and love.filesystem.read(file)
  if not text then
    return nil
  end
  if file:match("^ira%-scripts/") then
    local info = typeOf(function(info) return info.file == file end)
    if not info then
      return nil
    end
    local ok, err = pcall(function()
      renew(info, require("onlr.library.graph").loadScript(file, info.name), nil)
    end)
    return ok and "swapped" or nil, not ok and tostring(err) or nil
  end
  if not isOwn(file) then
    for name in pairs(package.loaded) do
      if type(name) == "string" and fileOf(name) == file then
        return "later"
      end
    end
    return nil
  end
  local entry = files[file]
  if not entry or entry.text == text then
    return nil
  end
  local chunk, err = loadstring(text, "@" .. file)
  if not chunk then
    return nil, err
  end
  local what = "swapped"
  for name, note in pairs(entry.notes) do
    local old = package.loaded[name]
    local info = type(old) == "table" and typeOf(function(info) return info.table == old end) or nil
    local ok, new = pcall(run, file, name, chunk)
    if ok and info then
      ok, new = pcall(renew, info, new, note)
    elseif ok and type(old) == "table" and type(new) == "table" then
      lay(file, old, new, note)
    elseif ok and new ~= nil then
      -- a file that gives a function, say, which the scripts that required it hold as it was
      what = "later"
    end
    if not ok then
      entry.notes[name] = note
      return nil, tostring(new)
    end
  end
  entry.text = text
  return what
end

return swap
