-- Bringing in a map from outside (DESIGN 13.10): a map that Tiled saves, as JSON (.tmj) or XML (.tmx), or exports as Lua, becomes a map
-- of the project in maps/, the table that Tiled's Lua export writes, which sti.map reads. Its tilesets in files of their own (.tsj and
-- .tsx) are embedded, and the images that it names are copied beside it. The game reads no JSON or XML: the editor turns them at once,
-- with OpenECS-std's parse.

local parse = require("parse")
local fs = require("fs")
local project = require("project")
local format = require("format")

local import = {}

local function readText(path)
  local text = format.readFile(path)
  if not text then
    error(path .. " cannot be read", 0)
  end
  return text
end

local function folderOf(path)
  return path:match("^(.*/)") or ""
end

-- A path without the . and .. that it passes through.
local function normal(path)
  local lead = path:match("^/") or path:match("^%a:/") or ""
  local parts = {}
  for part in path:sub(#lead + 1):gmatch("[^/]+") do
    if part == ".." and #parts > 0 and parts[#parts] ~= ".." then
      parts[#parts] = nil
    elseif part ~= "." then
      parts[#parts + 1] = part
    end
  end
  return lead .. table.concat(parts, "/")
end

-- Base64, as Tiled writes a layer's data, without compression: the gids, four bytes each, little-endian.
local B64 = {}
for i, c in ipairs({ ("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"):byte(1, -1) }) do
  B64[c] = i - 1
end
local function base64Gids(text, compression, where)
  if compression and compression ~= "" then
    error(("%s: its data is compressed with %s, which the import does not read; Tiled's layer format CSV or Base64 (uncompressed) does"):format(where, compression), 0)
  end
  local bytes, bits, value = {}, 0, 0
  for c in text:gmatch("[%w+/]") do
    value = value * 64 + B64[c:byte()]
    bits = bits + 6
    if bits >= 8 then
      bits = bits - 8
      local byte = math.floor(value / 2 ^ bits)
      bytes[#bytes + 1] = byte
      value = value - byte * 2 ^ bits
    end
  end
  local gids = {}
  for i = 1, #bytes - 3, 4 do
    gids[#gids + 1] = bytes[i] + bytes[i + 1] * 256 + bytes[i + 2] * 65536 + bytes[i + 3] * 16777216
  end
  return gids
end

-- Tiled's properties of the kind file, which Tiled writes from the file that holds them, as it writes images: each is marked while
-- the map is read, and bringIn writes it from the map's new place, as sti.objects reads an object's node (DESIGN 11.7, 13.10).
local FILE = {}

local function fileValue(value)
  return setmetatable({ path = value }, FILE)
end

-- Calls fn with each marked file of a table and the tables in it, and puts what it returns in its place.
local function eachFile(t, fn, seen)
  seen = seen or {}
  if seen[t] then
    return
  end
  seen[t] = true
  for k, v in pairs(t) do
    if type(v) == "table" then
      if getmetatable(v) == FILE then
        t[k] = fn(v.path)
      else
        eachFile(v, fn, seen)
      end
    end
  end
end

-- JSON

-- Tiled's custom properties as Lua's export writes them, by name: a class's value is its members, as a table by name.
local function jsonProperties(list)
  local out = {}
  for _, p in ipairs(type(list) == "table" and list or {}) do
    out[p.name] = p.type == "file" and type(p.value) == "string" and fileValue(p.value) or p.value
  end
  return out
end

local function jsonObject(o)
  o.properties = jsonProperties(o.properties)
  o.name, o.type = o.name or "", o.type or o.class or ""
  o.class = nil
  o.rotation, o.visible = o.rotation or 0, o.visible ~= false
  o.width, o.height = o.width or 0, o.height or 0
  if o.point then
    o.shape = "point"
  elseif o.ellipse then
    o.shape = "ellipse"
  elseif o.polygon then
    o.shape = "polygon"
  elseif o.polyline then
    o.shape = "polyline"
  elseif o.text then
    o.shape = "text"
  else
    o.shape = "rectangle"
  end
  o.point, o.ellipse = nil, nil
  return o
end

local function jsonLayer(l, where)
  l.properties = jsonProperties(l.properties)
  l.class = l.class or ""
  l.offsetx, l.offsety = l.offsetx or 0, l.offsety or 0
  l.parallaxx, l.parallaxy = l.parallaxx or 1, l.parallaxy or 1
  l.opacity, l.visible = l.opacity or 1, l.visible ~= false
  if l.chunks then
    error(("%s: the layer %s is of an infinite map, which sti does not read"):format(where, l.name), 0)
  end
  if l.type == "tilelayer" then
    if l.encoding == "base64" then
      l.data = base64Gids(l.data, l.compression, where .. ", layer " .. tostring(l.name))
    end
    l.encoding, l.compression = "lua", nil
  elseif l.type == "objectgroup" then
    -- Tiled's JSON gives an object layer a place, which is always 0 and which its Lua export leaves out
    l.x, l.y = nil, nil
    for _, o in ipairs(l.objects or {}) do
      jsonObject(o)
    end
  elseif l.type == "group" then
    for _, inner in ipairs(l.layers or {}) do
      jsonLayer(inner, where)
    end
  end
  return l
end

local function jsonTileset(ts)
  ts.properties = jsonProperties(ts.properties)
  ts.class = ts.class or ""
  ts.tileoffset = ts.tileoffset or { x = 0, y = 0 }
  ts.spacing, ts.margin = ts.spacing or 0, ts.margin or 0
  ts.type, ts.version, ts.tiledversion = nil, nil, nil
  for _, t in ipairs(ts.tiles or {}) do
    t.properties = jsonProperties(t.properties)
    if next(t.properties) == nil then
      t.properties = nil
    end
    if t.objectgroup then
      t.objectGroup, t.objectgroup = jsonLayer(t.objectgroup, ts.name), nil
    end
  end
  ts.tiles = ts.tiles or {}
  return ts
end

-- XML

-- A number when the text is one, as Tiled writes numbers in its attributes.
local function value(text)
  return tonumber(text) or text
end

local function children(e, name)
  local out = {}
  for _, child in ipairs(e.children or {}) do
    if type(child) == "table" and (not name or child.name == name) then
      out[#out + 1] = child
    end
  end
  return out
end

local function child(e, name)
  return children(e, name)[1]
end

local function text(e)
  local parts = {}
  for _, c in ipairs(e.children or {}) do
    if type(c) == "string" then
      parts[#parts + 1] = c
    end
  end
  return table.concat(parts)
end

local function xmlProperties(e)
  local out = {}
  for _, p in ipairs(e and children(e, "property") or {}) do
    local a = p.attributes
    local kind = a.type or "string"
    local v = a.value or text(p) ---@type any
    if kind == "int" or kind == "float" then
      v = tonumber(v) or 0
    elseif kind == "bool" then
      v = v == "true"
    elseif kind == "class" then
      v = xmlProperties(child(p, "properties"))
    elseif kind == "object" then
      v = tonumber(v) or 0
    elseif kind == "file" then
      v = fileValue(v)
    end
    out[a.name] = v
  end
  return out
end

-- Copies an element's attributes into a table, numbers as numbers.
local function attributes(e, into)
  into = into or {}
  for k, v in pairs(e.attributes or {}) do
    into[k] = value(v)
  end
  return into
end

local function points(text)
  local out = {}
  for x, y in tostring(text):gmatch("([-%d.e]+),([-%d.e]+)") do
    out[#out + 1] = { x = tonumber(x), y = tonumber(y) }
  end
  return out
end

local function xmlObject(e)
  local o = attributes(e)
  o.name, o.type = o.name or "", o.type or o.class or ""
  o.class = nil
  o.x, o.y, o.width, o.height, o.rotation = o.x or 0, o.y or 0, o.width or 0, o.height or 0, o.rotation or 0
  o.visible = o.visible ~= 0
  o.properties = xmlProperties(child(e, "properties"))
  o.shape = "rectangle"
  if child(e, "ellipse") then
    o.shape = "ellipse"
  elseif child(e, "point") then
    o.shape = "point"
  elseif child(e, "polygon") then
    o.shape, o.polygon = "polygon", points(child(e, "polygon").attributes.points)
  elseif child(e, "polyline") then
    o.shape, o.polyline = "polyline", points(child(e, "polyline").attributes.points)
  elseif child(e, "text") then
    o.shape, o.text = "text", text(child(e, "text"))
  end
  return o
end

local KINDS = { layer = "tilelayer", objectgroup = "objectgroup", imagelayer = "imagelayer", group = "group" }

local xmlLayers

local function xmlLayer(e, where)
  local l = attributes(e)
  l.type = KINDS[e.name]
  l.class = l.class or ""
  l.visible = l.visible ~= 0
  l.opacity, l.offsetx, l.offsety = l.opacity or 1, l.offsetx or 0, l.offsety or 0
  l.parallaxx, l.parallaxy = l.parallaxx or 1, l.parallaxy or 1
  l.properties = xmlProperties(child(e, "properties"))
  if e.name == "layer" then
    l.x, l.y = l.x or 0, l.y or 0
    local data = child(e, "data")
    if data and child(data, "chunk") then
      error(("%s: the layer %s is of an infinite map, which sti does not read"):format(where, l.name), 0)
    end
    local encoding = data and data.attributes.encoding
    local gids = {}
    if encoding == "csv" then
      for n in text(data):gmatch("%d+") do
        gids[#gids + 1] = tonumber(n)
      end
    elseif encoding == "base64" then
      gids = base64Gids(text(data), data.attributes.compression, where .. ", layer " .. tostring(l.name))
    else
      for _, t in ipairs(data and children(data, "tile") or {}) do
        gids[#gids + 1] = tonumber(t.attributes.gid) or 0
      end
    end
    l.encoding, l.data = "lua", gids
  elseif e.name == "objectgroup" then
    l.draworder = l.draworder or "topdown"
    l.objects = {}
    for _, o in ipairs(children(e, "object")) do
      l.objects[#l.objects + 1] = xmlObject(o)
    end
  elseif e.name == "imagelayer" then
    local image = child(e, "image")
    l.image = image and image.attributes.source or ""
  elseif e.name == "group" then
    l.layers = xmlLayers(e, where)
  end
  return l
end

function xmlLayers(e, where)
  local out = {}
  for _, c in ipairs(children(e)) do
    if KINDS[c.name] then
      out[#out + 1] = xmlLayer(c, where)
    end
  end
  return out
end

local function xmlTileset(e)
  local ts = attributes(e)
  ts.class = ts.class or ""
  ts.spacing, ts.margin = ts.spacing or 0, ts.margin or 0
  ts.version, ts.tiledversion = nil, nil
  local offset = child(e, "tileoffset")
  ts.tileoffset = offset and attributes(offset) or { x = 0, y = 0 }
  local grid = child(e, "grid")
  ts.grid = grid and attributes(grid) or nil
  local image = child(e, "image")
  if image then
    ts.image, ts.imagewidth, ts.imageheight = image.attributes.source, tonumber(image.attributes.width), tonumber(image.attributes.height)
  end
  ts.properties = xmlProperties(child(e, "properties"))
  ts.tiles = {}
  for _, t in ipairs(children(e, "tile")) do
    local entry = { id = tonumber(t.attributes.id), type = t.attributes.type or t.attributes.class }
    local props = child(t, "properties")
    if props then
      entry.properties = xmlProperties(props)
    end
    local timage = child(t, "image")
    if timage then
      entry.image, entry.width, entry.height = timage.attributes.source, tonumber(timage.attributes.width), tonumber(timage.attributes.height)
    end
    local group = child(t, "objectgroup")
    if group then
      entry.objectGroup = xmlLayer(group, ts.name or "")
    end
    local animation = child(t, "animation")
    if animation then
      entry.animation = {}
      for _, f in ipairs(children(animation, "frame")) do
        entry.animation[#entry.animation + 1] = { tileid = tonumber(f.attributes.tileid), duration = tonumber(f.attributes.duration) }
      end
    end
    ts.tiles[#ts.tiles + 1] = entry
  end
  return ts
end

-- Reading

-- A tileset in a file of its own, .tsj or .tsx, as the map's own table holds one.
local function readTileset(path)
  local t = readText(path)
  if path:lower():match("%.tsx$") then
    local root, why = parse.xml.read(t)
    if not root then
      error(path .. ": " .. tostring(why), 0)
    end
    return xmlTileset(root)
  end
  local data, why = parse.json.read(t)
  if type(data) ~= "table" then
    error(path .. ": " .. tostring(why or "not a tileset of Tiled's"), 0)
  end
  return jsonTileset(data)
end

---Reads a map of Tiled's, .tmj, .tmx or .lua, into the table that Tiled's Lua export writes, with its tilesets embedded; their images
---and the image layers' are still named from the map's folder.
---@param path string an absolute path
---@return table
function import.read(path)
  local ending = (path:match("%.(%w+)$") or ""):lower()
  local t = readText(path)
  local map
  if ending == "tmx" then
    local root, why = parse.xml.read(t)
    if not root then
      error(path .. ": " .. tostring(why), 0)
    end
    if root.name ~= "map" then
      error(path .. ": not a map of Tiled's", 0)
    end
    map = attributes(root)
    -- the versions are texts, as Tiled writes them, not numbers
    map.version, map.tiledversion = root.attributes.version, root.attributes.tiledversion
    map.properties = xmlProperties(child(root, "properties"))
    map.tilesets = {}
    for _, e in ipairs(children(root, "tileset")) do
      local ts
      if e.attributes.source then
        ts = readTileset(normal(folderOf(path) .. e.attributes.source))
        eachFile(ts, function(file)
          return fileValue(normal(folderOf(e.attributes.source) .. file))
        end)
        ts.image = ts.image and normal(folderOf(e.attributes.source) .. ts.image)
        for _, entry in ipairs(ts.tiles) do
          entry.image = entry.image and normal(folderOf(e.attributes.source) .. entry.image)
        end
      else
        ts = xmlTileset(e)
      end
      ts.firstgid = tonumber(e.attributes.firstgid)
      map.tilesets[#map.tilesets + 1] = ts
    end
    map.layers = xmlLayers(root, path)
  elseif ending == "tmj" or ending == "json" then
    local why
    map, why = parse.json.read(t)
    if type(map) ~= "table" or map.type ~= "map" then
      error(path .. ": " .. tostring(why or "not a map of Tiled's JSON"), 0)
    end
    map.type = nil
    map.properties = jsonProperties(map.properties)
    for i, ts in ipairs(map.tilesets or {}) do
      if ts.source then
        local firstgid, source = ts.firstgid, ts.source
        ts = readTileset(normal(folderOf(path) .. source))
        eachFile(ts, function(file)
          return fileValue(normal(folderOf(source) .. file))
        end)
        ts.image = ts.image and normal(folderOf(source) .. ts.image)
        for _, entry in ipairs(ts.tiles) do
          entry.image = entry.image and normal(folderOf(source) .. entry.image)
        end
        ts.firstgid = firstgid
        map.tilesets[i] = ts
      else
        jsonTileset(ts)
      end
    end
    for _, l in ipairs(map.layers or {}) do
      jsonLayer(l, path)
    end
  elseif ending == "lua" then
    local why
    -- a map from outside, which is not in maps/, is read without the check of ONLR's format too
    local as = "maps/" .. (path:match("[^/]*$") or "map.lua")
    map, why = format.read(t, as)
    if type(map) ~= "table" then
      error(path .. tostring(why):sub(#as + 1), 0)
    end
    for _, ts in ipairs(map.tilesets or {}) do
      if ts.filename then
        error(("%s: the tileset %s is a file of its own; Tiled's export option Embed tilesets embeds it"):format(path, ts.filename), 0)
      end
    end
    -- Lua's export keeps no property's kind, so only an object's node, which sti.objects reads as a file, is taken for one
    local function objects(list)
      for _, l in ipairs(list or {}) do
        for _, o in ipairs(l.type == "objectgroup" and l.objects or {}) do
          if type(o.properties) == "table" and type(o.properties.node) == "string" then
            o.properties.node = fileValue(o.properties.node)
          end
        end
        objects(l.type == "group" and l.layers)
      end
    end
    objects(map.layers)
  else
    error(path .. " is not a map of Tiled's: a .tmj, a .tmx or a .lua", 0)
  end
  if map.infinite == true or map.infinite == 1 then
    error(path .. " is an infinite map, which sti does not read", 0)
  end
  map.infinite = nil
  map.luaversion = "5.1"
  map.compressionlevel = nil
  return map
end

-- A free path in the project: the same file there already is taken as it is.
local function freePath(to, bytes)
  local base, ending = to:match("^(.-)(%.[^./]*)$")
  base, ending = base or to, ending or ""
  local n = 1
  while fs.info(project.folder() .. to) do
    if bytes and format.readFile(project.folder() .. to) == bytes then
      return to, true
    end
    n = n + 1
    to = ("%s %d%s"):format(base, n, ending)
  end
  return to, false
end

---Brings a map in: reads it, copies its images beside it in maps/, and writes it as maps/<name>.lua, with the sti package when the
---project lacks it. A map in the project already is read from where it is, and its images stay.
---@param path string an absolute path
---@return string? path the map's path in the project, or nil
---@return string? message why not
function import.bringIn(path)
  path = normal(path:gsub("\\", "/"))
  local ok, map = pcall(import.read, path)
  if not ok then
    return nil, tostring(map)
  end
  local added, why = project.addPackage("sti")
  if not added then
    return nil, why
  end
  local name = path:match("([^/]*)%.%w+$") or "map"
  local to = freePath("maps/" .. name .. ".lua")
  local folder = normal(project.folder())
  -- each image is copied beside the map, under its own name, unless it is in the project already, and named from the map
  local copied = {}
  local function bring(image)
    if not image or image == "" then
      return image
    end
    local from = normal(folderOf(path) .. image)
    if copied[from] then
      return copied[from]
    end
    local inside
    if from:sub(1, #folder + 1) == folder .. "/" then
      inside = from:sub(#folder + 2)
    else
      local bytes = format.readFile(from)
      if not bytes then
        error(("%s names the image %s, which is not there"):format(path, from), 0)
      end
      local same
      inside, same = freePath("maps/" .. from:match("[^/]*$"), bytes)
      if not same then
        fs.makeFolder(project.folder() .. "maps")
        local done, why2 = fs.copy(from, project.folder() .. inside)
        if not done then
          error(("%s could not be copied: %s"):format(from, tostring(why2)), 0)
        end
      end
    end
    copied[from] = require("tile").relative(to, inside)
    return copied[from]
  end
  local placed, err = pcall(function()
    for _, ts in ipairs(map.tilesets or {}) do
      ts.image = bring(ts.image)
      for _, entry in ipairs(ts.tiles or {}) do
        entry.image = bring(entry.image)
      end
    end
    local function layers(list)
      for _, l in ipairs(list or {}) do
        if l.type == "imagelayer" then
          l.image = bring(l.image)
        elseif l.type == "group" then
          layers(l.layers)
        end
      end
    end
    layers(map.layers)
    -- a file's property is written from the map's new place when the file is in the project, and kept as it is when it is not
    eachFile(map, function(file)
      local from = normal(folderOf(path) .. file)
      if from:sub(1, #folder + 1) == folder .. "/" then
        return require("tile").relative(to, from:sub(#folder + 2))
      end
      return file
    end)
  end)
  if not placed then
    return nil, tostring(err)
  end
  fs.makeFolder(project.folder() .. "maps")
  format.writeFile(project.folder() .. to, format.write(map, "map"))
  project.added(to)
  return to
end

return import
