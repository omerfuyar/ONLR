-- Swaps a file that the engine loaded, such as an image, while the game plays (DESIGN 12.7): it is loaded again, and the components'
-- properties that hold what was loaded of it hold the new one. An image of the same size takes the new pixels itself, so whatever else holds
-- it shows them too. A node file changes no node that is there: the nodes made after it are as the file is now.
-- Languages (through the registered translator) and tables read with onlr.readData are swapped here too: a readData table is updated in
-- place with the same "what stays" rule as a script's module table.

local data = require("onlr.library.data")
local life = require("onlr.library.life")

local assets = {}

-- What the picture of one onlr.readData table copies at most, as runner/swap.lua caps its module notes (DESIGN 12.7).
local MOST = 20000
-- Pictures made by pictureOf, to tell a picture from a value in layData.
local isPicture = setmetatable({}, { __mode = "k" })
-- Live tables returned by onlr.readData, weakly keyed so tables the game drops are collected.
---@type table<table, { path: string, text: string, note: table }>
local readData = setmetatable({}, { __mode = "k" })
local pauseRead = false

local function pictureOf(value)
  local pictures, count = {}, 0
  local function take(v)
    if type(v) ~= "table" then
      return v
    elseif pictures[v] then
      return pictures[v]
    end
    local made = { of = {} }
    pictures[v], isPicture[made] = made, true
    for k, item in next, v do
      count = count + 1
      if count <= MOST then
        made.of[k] = take(item)
      else
        made.cut = true
      end
    end
    local meta = debug.getmetatable(v)
    made.meta = type(meta) == "table" and take(meta) or nil
    return made
  end
  return take(value)
end

-- Lays a freshly read data table into a live table that a script holds, keeping what the game changed unless the file itself changed it.
local function layData(rootNow, rootFresh, rootBefore)
  local moved = {}
  local layTable

  local function chosen(now, value, before)
    if rawequal(now, value) then
      return now
    elseif type(value) == "table" then
      if moved[value] then
        return moved[value]
      elseif not isPicture[before] then
        return value
      elseif type(now) == "table" then
        layTable(now, value, before)
        return now
      end
      -- the game put something else in the place of the file's table, or took it out
      return now
    end
    if value == before then
      return now
    end
    return value
  end

  function layTable(now, value, before)
    moved[value] = now
    local was = before and before.of or {}
    for k, v in next, value do
      local held = rawget(now, k)
      if not (before and before.cut and was[k] == nil and held ~= nil) then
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
    elseif meta == nil and before and before.meta ~= nil and type(metaNow) == "table" then
      debug.setmetatable(now, nil)
    end
  end

  layTable(rootNow, rootFresh, rootBefore)
end

local function onRead(path, value, text)
  if pauseRead or type(value) ~= "table" then
    return
  end
  readData[value] = { path = path, text = text, note = pictureOf(value) }
end

---Notes the tables that scripts read with onlr.readData, so their files can be swapped while the game plays (DESIGN 12.7).
function assets.start()
  data.onRead = onRead
end

---Stops noting onlr.readData tables and clears the noted ones, for tests.
function assets.stop()
  if data.onRead == onRead then
    data.onRead = nil
  end
  for k in pairs(readData) do
    readData[k] = nil
  end
end

-- Gives an image the pixels of its file as it is now; false when it needs another image, as of another size or format.
local function repaint(image, path)
  local ok, pixels = pcall(love.image.newImageData, path)
  if not ok or image:isCompressed() or image:getTextureType() ~= "2d" then
    return false
  end
  local w, h = image:getPixelDimensions()
  if w ~= pixels:getWidth() or h ~= pixels:getHeight() or image:getFormat() ~= pixels:getFormat() then
    return false
  end
  return (pcall(image.replacePixels, image, pixels))
end

-- A sound's copy in the place of an old one, with all that a script or a component set of it. What played goes on in the new sound at the
-- same time, which a loop starts over when it is shorter now.
local function resound(old, source)
  local new = source:clone()
  new:setVolume(old:getVolume())
  new:setPitch(old:getPitch())
  new:setLooping(old:isLooping())
  new:setVolumeLimits(old:getVolumeLimits())
  if new:getChannelCount() == 1 and old:getChannelCount() == 1 then
    new:setRelative(old:isRelative())
    new:setPosition(old:getPosition())
    new:setVelocity(old:getVelocity())
    new:setDirection(old:getDirection())
    new:setCone(old:getCone())
    new:setAttenuationDistances(old:getAttenuationDistances())
    new:setRolloff(old:getRolloff())
    new:setAirAbsorption(old:getAirAbsorption())
  end
  for _, name in ipairs(old:getActiveEffects()) do
    pcall(new.setEffect, new, name, old:getEffect(name) or true)
  end
  local filter = old:getFilter()
  if filter then
    new:setFilter(filter)
  end
  local at, length, plays = old:tell(), new:getDuration(), old:isPlaying()
  if length > 0 and at >= length then
    at = new:isLooping() and at % length or nil
  end
  if at and at > 0 then
    new:seek(at)
  end
  old:stop()
  if plays and at then
    new:play()
  end
  return new
end

-- The value of a property with what was loaded anew in the place of the old, in a list's items, a group's fields and a shader's values too.
---@param decl onlr.Declaration
---@param value any
---@param swapped table<any, any> what was loaded before, and the new one
---@param sound (fun(source: love.Source): love.Source)? for a sound's file, a copy in the place of one of its copies
---@return any
local function renewed(decl, value, swapped, sound)
  local kind = decl.kind
  if value == nil then
    return nil
  elseif kind == "list" and type(value) == "table" then
    for i, item in ipairs(value) do
      value[i] = renewed(decl.item, item, swapped, sound)
    end
  elseif kind == "group" and type(value) == "table" then
    for field, fieldDecl in pairs(decl.fields) do
      value[field] = renewed(fieldDecl, value[field], swapped, sound)
    end
  elseif kind == "values" and type(value) == "table" then
    for name, v in pairs(value) do
      value[name] = swapped[v] or v
    end
  elseif kind == "sound" then
    return sound and sound(value) or value
  elseif kind == "image" or kind == "font" or kind == "shader" or kind == "tileset" then
    return swapped[value] or value
  end
  return value
end

-- What data.load is given for a loaded file, from its key: its kind, and the font's size or whether the sound streams.
local function partsOf(key, path)
  local kind, rest = key:match("^(%a+):(.*)$")
  if not kind or rest:sub(1, #path) ~= path then
    return nil
  end
  local option = rest:sub(#path + 1)
  if option == "" then
    return kind, nil
  elseif option == ":stream" and kind == "sound" then
    return kind, true
  elseif kind == "font" and option:match("^:") then
    return kind, tonumber(option:sub(2))
  end
end

---Loads a changed file again, if the game loaded it, and gives it to the components that hold it. A file that cannot be loaded, such as an
---image that a program has written half of, changes nothing.
---@param path string
---@return "swapped"|"made"|nil what made for a node file, of which only the nodes made from now on are; nil when the game has not loaded it
---@return string? error why the file cannot be loaded
function assets.file(path)
  local what = nil
  -- a translation package's language files, such as smiti18n's languages/ (DESIGN 7.4, 11.16, 12.7)
  local translate = require("onlr.library.translate")
  pauseRead = true
  local okReload, handled, reloadErr = pcall(translate.reload, path)
  pauseRead = false
  if not okReload then
    return nil, tostring(handled)
  elseif handled == false then
    return nil, tostring(reloadErr)
  elseif handled == true then
    what = "swapped"
  end
  if not data.exists(path) then
    if what then
      life.dirty()
    end
    return what
  end
  local entries = data.entries()
  local swapped, sounds = {}, {}
  -- loads an entry again; its key stays, and what holds it goes on holding it
  local function again(key, kind, file, option)
    local entry = entries[key]
    entries[key] = nil
    local ok, new = pcall(data.load, kind, file, option)
    local made = entries[key]
    entries[key] = entry
    if not ok then
      return new
    end
    entry.value, swapped[entry.value] = made.value, made.value
    if kind == "sound" then
      sounds[option and "stream" or "static"] = made.value
    end
  end
  local keys = {}
  for key in pairs(entries) do
    keys[#keys + 1] = key
  end
  for _, key in ipairs(keys) do
    local kind, option = partsOf(key, path)
    if kind and not (kind == "image" and repaint(entries[key].value, path)) then
      local err = again(key, kind, path, option)
      if err then
        return nil, tostring(err)
      end
    end
    what = kind and (kind == "node" and "made" or "swapped") or what
  end
  -- what is made of a changed file: a tileset of its image, a shader of its default image, and an ira-shader of the project's GLSL functions
  local shaders = require("onlr.library.shader")
  local another, functions = next(swapped) ~= nil, path:match("^shared/.*%.glsl$") ~= nil
  for _, key in ipairs(keys) do
    local kind, file = key:match("^(%a+):(.*)$")
    local value = entries[key].value
    if kind == "tileset" and swapped[value.image]
      or kind == "shader" and (another and shaders.usesDefaultImage(value, path) or functions and file:match("%.lua$")) then
      local err = again(key, kind, file)
      if err then
        return nil, tostring(err)
      end
      what = "swapped"
    end
  end
  if next(swapped) then
    local function sound(source)
      local from = data.paths[source]
      if (type(from) == "table" and from.path or from) ~= path then
        return source
      end
      local new = sounds[source:getType()]
      if not new then
        return source
      end
      local copy = resound(source, new)
      data.paths[copy] = from
      return copy
    end
    for c, r in pairs(life.records) do
      for _, p in ipairs(r.type.properties) do
        local held = rawget(c, p.name)
        if held ~= nil then
          c[p.name] = renewed(p.decl, held, swapped, next(sounds) and sound or nil)
        end
      end
    end
  end
  -- tables that scripts read with onlr.readData: updated in place with the same "what stays" rule as swap.lua (DESIGN 12.7)
  local targets = {}
  for tbl, entry in pairs(readData) do
    if entry.path == path then
      targets[#targets + 1] = tbl
    end
  end
  if targets[1] then
    local text, readErr = love.filesystem.read(path)
    if not text then
      return nil, tostring(readErr)
    end
    local changed = {}
    for _, tbl in ipairs(targets) do
      if readData[tbl].text ~= text then
        changed[#changed + 1] = tbl
      end
    end
    if changed[1] then
      local okFresh, fresh = pcall(data.run, text, path, true)
      if not okFresh then
        return nil, tostring(fresh)
      end
      local note = pictureOf(fresh)
      for i, tbl in ipairs(changed) do
        local entry = readData[tbl]
        local value = i == 1 and fresh or data.run(text, path, true)
        layData(tbl, value, entry.note)
        entry.text, entry.note = text, note
      end
      what = "swapped"
    end
  end
  if what then
    life.dirty()
  end
  return what
end

return assets
