-- Bringing in a map from outside (DESIGN 13.10): a map that Tiled saves, as JSON (.tmj) or XML (.tmx), or exports as Lua, becomes a node
-- file of nodes/, a node for each layer, whose layers of tiles are nodes with onlr.grid and whose objects are nodes; its tilesets become
-- tilesets of tilesets/, and the images that they name are copied into images/ (DESIGN 11.7). The game reads no JSON or XML: the editor
-- turns them at once, with OpenECS-std's parse. import.read gives the table that Tiled's Lua export writes, one form for the three.

local parse = require("parse")
local fs = require("fs")
local paths = require("paths")
local project = require("project")
local format = require("format")
local nodeview = require("nodeview")

local import = { functions = {} }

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

-- A path without the . and .. that it passes through, with / between its folders, also where a map made on Windows has \.
local normal = paths.normal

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
-- the map is read, and bringIn makes it a path of the project, as an object's node, which makes it an instance (DESIGN 13.10).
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
    error(("%s: the layer %s is of an infinite map, which a grid does not hold"):format(where, l.name), 0)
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
      error(("%s: the layer %s is of an infinite map, which a grid does not hold"):format(where, l.name), 0)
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
    -- Tiled's export, read without the check of ONLR's format, which it does not have
    map, why = format.read(t, path, true)
    if type(map) ~= "table" then
      error(tostring(why), 0)
    end
    if type(map.orientation) ~= "string" or type(map.layers) ~= "table" then
      error(path .. ": not a map of Tiled's", 0)
    end
    for _, ts in ipairs(map.tilesets or {}) do
      if ts.filename then
        error(("%s: the tileset %s is a file of its own; Tiled's export option Embed tilesets embeds it"):format(path, ts.filename), 0)
      end
    end
    -- Lua's export keeps no property's kind, so only an object's node, which makes it an instance, is taken for a file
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
    error(path .. " is an infinite map, which a grid does not hold: Tiled's Map Properties, Infinite, off, gives it a size", 0)
  end
  map.infinite = nil
  map.luaversion = "5.1"
  map.compressionlevel = nil
  return map
end

-- Turning a map into a node file and tilesets

-- A free path in the project: the same file there already, by its bytes, is taken as it is.
-- A name that a map gives, such as a tileset's, as a file's name in a folder of the project: without the characters that would
-- lead elsewhere or that a system refuses, so an import never writes outside the project (DESIGN 11.7).
local function fileName(text, fallback)
  local name = tostring(text or ""):gsub("[%c/\\:*?\"<>|]", "_"):gsub("^[%s.]+", ""):gsub("[%s.]+$", "")
  return name ~= "" and name or fallback
end

local function freePath(to, bytes, planned)
  -- every path that an import writes is in a folder of the project, its name made by fileName
  assert(not to:find("^/") and not to:find("^%a:") and fs.isInside(project.folder() .. to, project.folder()), "a path outside the project")
  local base, ending = to:match("^(.-)(%.[^./]*)$")
  base, ending = base or to, ending or ""
  local n = 1
  while fs.info(project.folder() .. to) or (planned and planned[to] ~= nil) do
    local existing = planned and planned[to] or (bytes and format.readFile(project.folder() .. to) or nil)
    if bytes and existing == bytes then
      return to, true
    end
    n = n + 1
    to = ("%s %d%s"):format(base, n, ending)
  end
  return to, false
end

-- Tiled's flags in the top bits of a gid: flipped across, down, along the diagonal, and turned by 120 degrees, which hexagonal
-- maps alone use.
local FLIP_H, FLIP_V, FLIP_D, ROTATE = 2 ^ 31, 2 ^ 30, 2 ^ 29, 2 ^ 28

---A gid's tile and its flips, as letters of a grid's cell (DESIGN 11.7).
---@return integer gid without its flags
---@return string flips
local function decode(gid)
  local flips = ""
  if gid >= FLIP_H then
    flips, gid = flips .. "h", gid - FLIP_H
  end
  if gid >= FLIP_V then
    flips, gid = flips .. "v", gid - FLIP_V
  end
  if gid >= FLIP_D then
    flips, gid = flips .. "d", gid - FLIP_D
  end
  if gid >= ROTATE then
    gid = gid - ROTATE
  end
  return gid, flips
end

-- The tileset that holds a gid: the one with the largest firstgid that is not more than it.
local function tilesetOf(map, gid)
  local found
  for _, ts in ipairs(map.tilesets or {}) do
    if ts.firstgid <= gid and (not found or ts.firstgid > found.firstgid) then
      found = ts
    end
  end
  return found
end

local function names(t)
  local out = {}
  for k in pairs(t or {}) do
    out[#out + 1] = tostring(k)
  end
  table.sort(out)
  return table.concat(out, ", ")
end

local function capital(text)
  return text:sub(1, 1):upper() .. text:sub(2)
end

-- Tile collision shapes from Tiled's collision editor (DESIGN 11.7, 13.10)

local function cleanNum(v)
  if math.abs(v) < 1e-9 then
    return 0
  end
  local rounded = math.floor(v * 1e6 + 0.5) / 1e6
  return rounded == 0 and 0 or rounded
end

local function rotPoint(ox, oy, dx, dy, rad)
  if rad == 0 then
    return cleanNum(ox + dx), cleanNum(oy + dy)
  end
  local c, s = math.cos(rad), math.sin(rad)
  return cleanNum(ox + dx * c - dy * s), cleanNum(oy + dx * s + dy * c)
end

local function cross2(a, b, c)
  return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
end

local function signedArea(pts)
  local area = 0
  local n = #pts
  for i = 1, n do
    local p, q = pts[i], pts[i % n + 1]
    area = area + (p.x * q.y - q.x * p.y)
  end
  return area * 0.5
end

local function isConvex(pts)
  local n = #pts
  if n < 3 or math.abs(signedArea(pts)) < 1e-6 then
    return false
  end
  local sign = 0
  for i = 1, n do
    local c = cross2(pts[i], pts[i % n + 1], pts[(i + 1) % n + 1])
    if math.abs(c) > 1e-6 then
      if sign == 0 then
        sign = c > 0 and 1 or -1
      elseif (c > 0 and 1 or -1) ~= sign then
        return false
      end
    end
  end
  return sign ~= 0
end

local function pointInTriangle(p, a, b, c)
  local c1 = cross2(a, b, p)
  local c2 = cross2(b, c, p)
  local c3 = cross2(c, a, p)
  return (c1 >= -1e-9 and c2 >= -1e-9 and c3 >= -1e-9) or (c1 <= 1e-9 and c2 <= 1e-9 and c3 <= 1e-9)
end

-- Ear-clipping triangulation for concave or >8-vertex Tiled collision polygons so Box2D accepts every polygon cleanly.
local function triangulate(pts)
  local verts = {}
  for i, p in ipairs(pts) do
    verts[i] = { x = p.x, y = p.y }
  end
  if signedArea(verts) < 0 then
    for i = 1, math.floor(#verts / 2) do
      verts[i], verts[#verts - i + 1] = verts[#verts - i + 1], verts[i]
    end
  end
  local tris = {}
  local guard = #verts * #verts + 8
  while #verts > 3 and guard > 0 do
    guard = guard - 1
    local clipped = false
    local n = #verts
    for i = 1, n do
      local prev = verts[(i - 2) % n + 1]
      local cur = verts[i]
      local next = verts[i % n + 1]
      if cross2(prev, cur, next) > 1e-6 then
        local inside = false
        for j = 1, n do
          local v = verts[j]
          if v ~= prev and v ~= cur and v ~= next and pointInTriangle(v, prev, cur, next) then
            inside = true
            break
          end
        end
        if not inside then
          tris[#tris + 1] = { prev, cur, next }
          table.remove(verts, i)
          clipped = true
          break
        end
      end
    end
    if not clipped then
      break
    end
  end
  if #verts == 3 and math.abs(signedArea(verts)) > 1e-6 then
    tris[#tris + 1] = { verts[1], verts[2], verts[3] }
  end
  return tris
end

-- Converts Tiled collision editor objects on one tile into onlr.TileShape entries (DESIGN 11.7).
local function convertTileShapes(entry, tsName, leave)
  local group = entry.objectGroup
  local objects = group and group.objects
  if not objects or #objects == 0 then
    return nil
  end
  local out = {}
  for _, o in ipairs(objects) do
    if o.visible ~= false then
      local ox, oy = o.x or 0, o.y or 0
      local rad = math.rad(o.rotation or 0)
      if o.shape == "rectangle" and (o.width or 0) > 0 and (o.height or 0) > 0 then
        if rad == 0 then
          out[#out + 1] = {
            kind = "rectangle", x = cleanNum(ox), y = cleanNum(oy),
            width = cleanNum(o.width), height = cleanNum(o.height),
          }
        else
          local w, h = o.width, o.height
          local x1, y1 = rotPoint(ox, oy, 0, 0, rad)
          local x2, y2 = rotPoint(ox, oy, w, 0, rad)
          local x3, y3 = rotPoint(ox, oy, w, h, rad)
          local x4, y4 = rotPoint(ox, oy, 0, h, rad)
          out[#out + 1] = {
            kind = "polygon",
            points = { { x = x1, y = y1 }, { x = x2, y = y2 }, { x = x3, y = y3 }, { x = x4, y = y4 } },
          }
        end
      elseif o.shape == "ellipse" and (o.width or 0) > 0 and (o.height or 0) > 0 then
        if math.abs(o.width - o.height) < 1e-6 then
          local cx, cy = rotPoint(ox, oy, o.width / 2, o.height / 2, rad)
          out[#out + 1] = { kind = "circle", x = cx, y = cy, radius = cleanNum(o.width / 2) }
        else
          -- 8 vertices fits Box2D's polygon limit directly
          local pts = {}
          for i = 0, 7 do
            local a = i / 8 * 2 * math.pi
            local px, py = rotPoint(ox, oy, o.width / 2 * (1 + math.cos(a)), o.height / 2 * (1 + math.sin(a)), rad)
            pts[i + 1] = { x = px, y = py }
          end
          out[#out + 1] = { kind = "polygon", points = pts }
        end
      elseif o.shape == "polygon" and type(o.polygon) == "table" and #o.polygon >= 3 then
        local pts = {}
        for _, p in ipairs(o.polygon) do
          local px, py = rotPoint(ox, oy, p.x or 0, p.y or 0, rad)
          local prev = pts[#pts]
          if not prev or math.abs(prev.x - px) > 1e-6 or math.abs(prev.y - py) > 1e-6 then
            pts[#pts + 1] = { x = px, y = py }
          end
        end
        if #pts >= 3 and math.abs(pts[1].x - pts[#pts].x) <= 1e-6 and math.abs(pts[1].y - pts[#pts].y) <= 1e-6 then
          pts[#pts] = nil
        end
        if #pts >= 3 and #pts <= 8 and isConvex(pts) then
          out[#out + 1] = { kind = "polygon", points = pts }
        elseif #pts >= 3 then
          local tris = triangulate(pts)
          if #tris > 0 then
            for _, tri in ipairs(tris) do
              out[#out + 1] = { kind = "polygon", points = tri }
            end
          else
            leave("tile %d of tileset %s has a degenerate polygon collision shape, which is skipped", entry.id + 1, tostring(tsName))
          end
        end
      elseif o.shape == "polyline" and type(o.polyline) == "table" and #o.polyline >= 2 then
        local pts = {}
        for i, p in ipairs(o.polyline) do
          local px, py = rotPoint(ox, oy, p.x or 0, p.y or 0, rad)
          pts[i] = { x = px, y = py }
        end
        out[#out + 1] = { kind = "line", points = pts }
      else
        leave("tile %d of tileset %s has a collision object of kind %s, which is skipped", entry.id + 1, tostring(tsName), tostring(o.shape))
      end
    end
  end
  return #out > 0 and out or nil
end

---Brings a map in (DESIGN 13.10): reads it, makes its tilesets tilesets of tilesets/ and copies their images into images/, and writes
---it as a node file of nodes/, whose layers are nodes: a layer of tiles a node with onlr.grid for each tileset that it paints, an object
---layer a node of its objects, a group a node of its layers, and an image layer a node with onlr.sprite. An object whose property node
---names a node file of the project is an instance of it; a tile is a node with onlr.sprite, and a shape one with onlr.shape. A file in
---the project already stays where it is, and a tileset or an image with the same bytes as one of the project's is that one.
---@param path string an absolute path
---@return string? path the node file's path in the project, or nil
---@return string|string[] message why not, or what of the map a node file does not hold, each a line for the console
function import.bringIn(path)
  path = normal(path:gsub("\\", "/"))
  local ok, map = pcall(import.read, path)
  if not ok then
    return nil, tostring(map)
  end
  if map.orientation and map.orientation ~= "orthogonal" then
    return nil, ("%s is a map of the orientation %s; a grid is orthogonal, so it does not come in (DESIGN 11.7)"):format(path,
      tostring(map.orientation))
  end
  local folder = normal(project.folder())
  local name = fileName(path:match("([^/]*)%.%w+$"), "map")
  local left = {} ---@type string[]
  local function leave(text, ...)
    left[#left + 1] = text:format(...)
  end

  -- a file of the map's, by its path from the map, as a path of the project, copied into a folder of the project when it is outside
  local copied = {}
  local function bring(file, into)
    if not file or file == "" then
      return nil
    end
    file = file:gsub("\\", "/")
    local from = (file:match("^/") or file:match("^%a:/")) and normal(file) or normal(folderOf(path) .. file)
    if copied[from] then
      return copied[from]
    end
    local inside
    if fs.isInside(from, folder) then
      inside = from:sub(#folder + 2)
    else
      local bytes = format.readFile(from)
      if not bytes then
        error(("%s names the file %s, which is not there"):format(path, from), 0)
      end
      local same
      inside, same = freePath(into .. fileName(from:match("[^/]*$"), "file"), bytes)
      if not same then
        fs.makeFolder(project.folder() .. into)
        local done, why = fs.copy(from, project.folder() .. inside)
        if not done then
          error(("%s could not be copied: %s"):format(from, tostring(why)), 0)
        end
      end
    end
    copied[from] = inside
    return inside
  end

  -- a property of Tiled's as a value of the project: a file is its path in the project, or is left when it is outside
  local function valueOf(v)
    if getmetatable(v) == FILE then
      local from = normal(folderOf(path) .. v.path)
      return fs.isInside(from, folder) and from:sub(#folder + 2) or v.path
    elseif type(v) == "table" then
      local out = {}
      for k, inner in pairs(v) do
        out[k] = valueOf(inner)
      end
      return out
    end
    return v
  end

  -- Tilesets, collected when a layer or an object first uses them and written with the node file in one undoable edit (DESIGN 13.6, 13.10)
  local made = {} ---@type table<table, string>
  local planned = {} ---@type table<string, string>
  local newTilesets = {} ---@type { path: string, text: string }[]
  local function tilesetFile(ts)
    if made[ts] then
      return made[ts]
    end
    if not ts.image then
      error(("%s: the tileset %s is a collection of images, which a grid does not paint: Tiled's tileset of one image does (DESIGN 11.7)")
        :format(path, tostring(ts.name)), 0)
    end
    local out = { format = 1, image = bring(ts.image, "images/"), tileWidth = ts.tilewidth, tileHeight = ts.tileheight }
    if (ts.margin or 0) ~= 0 then
      out.margin = ts.margin
    end
    if (ts.spacing or 0) ~= 0 then
      out.spacing = ts.spacing
    end
    if next(ts.properties or {}) then
      leave("the tileset %s's own properties, %s, are left: a tileset's tiles have properties, the tileset none (DESIGN 11.7)",
        tostring(ts.name), names(ts.properties))
    end
    local tiles = {}
    for _, entry in ipairs(ts.tiles or {}) do
      local tile = { tile = entry.id + 1 }
      if entry.properties and next(entry.properties) then
        tile.properties = valueOf(entry.properties)
      end
      if entry.animation and #entry.animation > 0 then
        tile.animation = {}
        for i, frame in ipairs(entry.animation) do
          tile.animation[i] = { tile = frame.tileid + 1, duration = (frame.duration or 100) / 1000 }
        end
      end
      local shapes = convertTileShapes(entry, ts.name, leave)
      if shapes then
        tile.shapes = shapes
      end
      if tile.properties or tile.animation or tile.shapes then
        tiles[#tiles + 1] = tile
      end
    end
    table.sort(tiles, function(a, b)
      return a.tile < b.tile
    end)
    if #tiles > 0 then
      out.tiles = tiles
    end
    local text = format.write(out, "tileset")
    local to, same = freePath("tilesets/" .. fileName(ts.name, name) .. ".lua", text, planned)
    if not same then
      planned[to] = text
      newTilesets[#newTilesets + 1] = { path = to, text = text }
    end
    made[ts] = to
    return to
  end

  local taken = {}
  local function newId()
    local id = format.newId(taken)
    taken[id] = true
    return id
  end

  -- a layer's place, look and whether it shows, which every layer's node has
  local function layerNode(l)
    local node = { id = newId(), name = l.name ~= nil and tostring(l.name) ~= "" and tostring(l.name) or "Layer" }
    if (l.offsetx or 0) ~= 0 then
      node.posX = l.offsetx
    end
    if (l.offsety or 0) ~= 0 then
      node.posY = l.offsety
    end
    if l.visible == false then
      node.active = false
    end
    if (l.parallaxx or 1) ~= 1 or (l.parallaxy or 1) ~= 1 then
      local parallax = { factor = { x = l.parallaxx or 1, y = l.parallaxy or 1 } }
      local ox, oy = map.parallaxoriginx or 0, map.parallaxoriginy or 0
      if ox ~= 0 or oy ~= 0 then
        parallax.origin = { x = ox, y = oy }
      end
      node.components = { onlr = { parallax = parallax } }
    end
    if l.type ~= "tilelayer" and next(l.properties or {}) then
      leave("the properties of the layer %s, %s, are left: only tile layers hold grid properties (DESIGN 11.7)", node.name,
        names(l.properties))
    end
    return node
  end

  -- the tint of a layer, by its opacity, as a grid's colour
  local function tint(l)
    if (l.opacity or 1) ~= 1 then
      return { 1, 1, 1, l.opacity }
    end
  end

  -- the base of an instance: its first node's id, and whether it has a rectangle, which an object's size sizes
  local function baseOf(file)
    local text = format.readFile(project.folder() .. file)
    local t = text and format.read(text, file)
    if type(t) ~= "table" or type(t.id) ~= "string" then
      return nil
    end
    local shape = type(t.components) == "table" and type(t.components.onlr) == "table" and t.components.onlr.shape
    return t.id, type(shape) == "table" and (shape.kind == nil or shape.kind == "rectangle")
  end

  -- puts a value at a path of names, as a property of Tiled's that names a component's property, such as coin.worth
  local function put(t, dotted, v)
    local parts = {}
    for part in dotted:gmatch("[^.]+") do
      parts[#parts + 1] = part
    end
    for i = 1, #parts - 1 do
      t[parts[i]] = type(t[parts[i]]) == "table" and t[parts[i]] or {}
      t = t[parts[i]]
    end
    if type(v) == "table" and type(t[parts[#parts]]) == "table" then
      for k, inner in pairs(v) do
        t[parts[#parts]][k] = inner
      end
    else
      t[parts[#parts]] = v
    end
  end

  local function object(o, layerName)
    local node = { id = newId(), name = o.name ~= "" and o.name or o.type ~= "" and o.type or "Object" }
    local where = ("the object %s of the layer %s"):format(node.name, layerName)
    if o.template then
      leave("%s is a template's, which Import does not read: Tiled's Detach Template keeps it", where)
    end
    node.posX, node.posY = o.x ~= 0 and o.x or nil, o.y ~= 0 and o.y or nil
    node.rot = (o.rotation or 0) ~= 0 and math.rad(o.rotation) or nil
    if o.visible == false then
      node.active = false
    end
    local properties = {}
    for k, v in pairs(o.properties or {}) do
      properties[k] = v
    end
    local file = properties.node
    properties.node = nil
    if getmetatable(file) == FILE then
      file = valueOf(file)
      local id, rectangle = baseOf(file)
      if id and file:match("^nodes/.+%.lua$") then
        local change = { posX = node.posX, posY = node.posY, rot = node.rot, active = node.active }
        if o.name ~= "" then
          change.name = o.name
        end
        local components = {}
        if rectangle and o.width > 0 and o.height > 0 and o.shape == "rectangle" and not o.gid then
          components.onlr = { shape = { width = o.width, height = o.height } }
        end
        for k, v in pairs(properties) do
          put(components, k, valueOf(v))
        end
        if next(components) then
          change.components = components
        end
        return { id = node.id, instance = { base = file, changes = next(change) and { [id] = change } or nil } }
      end
      leave("%s names %s, which is not a node file of the project, so it is an empty node", where, tostring(file))
    end
    if next(properties) then
      leave("the properties of %s, %s, are left: an instance's are its node's (DESIGN 13.10)", where, names(properties))
    end
    if o.gid then
      local gid, flips = decode(o.gid)
      local ts = tilesetOf(map, gid)
      if not ts then
        leave("%s is a tile of no tileset, so it is an empty node", where)
        return node
      end
      local id = gid - ts.firstgid
      local sprite, w, h
      if ts.image then
        local columns = ts.columns or 1
        local x, y = id % columns, math.floor(id / columns)
        w, h = ts.tilewidth, ts.tileheight
        sprite = {
          image = bring(ts.image, "images/"),
          quad = { x = ts.margin + x * (w + ts.spacing), y = ts.margin + y * (h + ts.spacing), width = w, height = h },
        }
      else
        local entry
        for _, e in ipairs(ts.tiles or {}) do
          if e.id == id then
            entry = e
          end
        end
        if not (entry and entry.image) then
          leave("%s is a tile that its tileset %s lacks, so it is an empty node", where, tostring(ts.name))
          return node
        end
        w, h = entry.width or o.width, entry.height or o.height
        sprite = { image = bring(entry.image, "images/") }
      end
      if flips:find("d") then
        leave("%s is turned by its diagonal flip, which a sprite has not: it is drawn without it", where)
      end
      -- Tiled puts a tile object by its bottom left corner, and flips it where it is
      local fh, fv = flips:find("h") ~= nil, flips:find("v") ~= nil
      sprite.origin = { x = fh and w or 0, y = fv and 0 or h }
      local sx, sy = (o.width > 0 and o.width or w) / w, (o.height > 0 and o.height or h) / h
      node.sclX = (fh and -sx or sx) ~= 1 and (fh and -sx or sx) or nil
      node.sclY = (fv and -sy or sy) ~= 1 and (fv and -sy or sy) or nil
      node.components = { onlr = { sprite = sprite } }
    elseif o.shape == "rectangle" and o.width > 0 and o.height > 0 then
      node.components = { onlr = { shape = { width = o.width, height = o.height } } }
    elseif o.shape == "ellipse" and o.width > 0 and o.height > 0 then
      if o.width == o.height then
        local r = o.width / 2
        node.components = { onlr = { shape = { kind = "circle", radius = r, origin = { x = -r, y = -r } } } }
      else
        local points = {}
        for i = 0, 31 do
          local a = i / 32 * 2 * math.pi
          points[#points + 1] = { x = o.width / 2 * (1 + math.cos(a)), y = o.height / 2 * (1 + math.sin(a)) }
        end
        node.components = { onlr = { shape = { kind = "polygon", points = points } } }
      end
    elseif o.shape == "polygon" or o.shape == "polyline" then
      local points = {}
      for i, p in ipairs(o.polygon or o.polyline or {}) do
        points[i] = { x = p.x, y = p.y }
      end
      node.components = { onlr = { shape = { kind = o.shape == "polygon" and "polygon" or "line", points = points } } }
    elseif o.shape == "text" then
      node.components = { onlr = { text = { text = type(o.text) == "table" and tostring(o.text.text or "") or tostring(o.text or ""),
        width = o.width } } }
    end
    return node
  end

  -- Converts Tiled tile-layer properties into onlr.grid's properties list (sorted by name for deterministic output) (DESIGN 11.7, 13.10).
  local function gridProperties(raw, layerName)
    if not (type(raw) == "table" and next(raw)) then
      return nil
    end
    local keys = {}
    for k in pairs(raw) do
      keys[#keys + 1] = k
    end
    table.sort(keys)
    local out, skipped = {}, {}
    for _, k in ipairs(keys) do
      local v = valueOf(raw[k])
      local vt = type(v)
      if vt == "string" then
        out[#out + 1] = { name = k, kind = "string", text = v }
      elseif vt == "number" then
        out[#out + 1] = { name = k, kind = "number", number = v }
      elseif vt == "boolean" then
        out[#out + 1] = { name = k, kind = "bool", flag = v }
      else
        skipped[k] = true
      end
    end
    if next(skipped) then
      leave("some properties of the layer %s, %s, are left: grid properties hold strings, numbers, or booleans (DESIGN 11.7)",
        layerName, names(skipped))
    end
    return #out > 0 and out or nil
  end

  local layers
  local function layer(l)
    local node = layerNode(l)
    if l.type == "tilelayer" then
      -- a grid for each tileset that the layer paints, which is the layer's node when it paints with one
      local width, height = l.width or map.width, l.height or map.height
      local rows, order = {}, {}
      for i, raw in ipairs(l.data or {}) do
        if raw ~= 0 then
          local gid, flips = decode(raw)
          local ts = tilesetOf(map, gid)
          if not ts then
            error(("%s: the layer %s names the tile %d, of no tileset"):format(path, node.name, gid), 0)
          end
          if not rows[ts] then
            rows[ts] = {}
            for r = 1, height do
              local row = {}
              for c = 1, width do
                row[c] = "0"
              end
              rows[ts][r] = row
            end
            order[#order + 1] = ts
          end
          local r, c = math.floor((i - 1) / width) + 1, (i - 1) % width + 1
          rows[ts][r][c] = (gid - ts.firstgid + 1) .. flips
        end
      end
      if #order == 0 then
        local first = (map.tilesets or {})[1]
        if not (first and first.image) then
          if next(l.properties or {}) then
            leave("the properties of the empty layer %s, %s, are left: the map has no tileset for a grid (DESIGN 11.7)",
              node.name, names(l.properties))
          end
          return node
        end
        order[1], rows[first] = first, {}
      end
      table.sort(order, function(a, b)
        return a.firstgid < b.firstgid
      end)
      local layerProps = gridProperties(l.properties, node.name)
      local grids = {}
      for _, ts in ipairs(order) do
        if ts.tilewidth ~= map.tilewidth or ts.tileheight ~= map.tileheight then
          error(("%s: the tileset %s has tiles of %d by %d, in a map of cells of %d by %d; a grid's cells are its tiles' size, so Tiled's Tileset Properties make them one (DESIGN 11.7)")
            :format(path, tostring(ts.name), ts.tilewidth, ts.tileheight, map.tilewidth, map.tileheight), 0)
        end
        local cells = {}
        for r, row in ipairs(rows[ts]) do
          cells[r] = table.concat(row, " ")
        end
        local grid = { tileset = tilesetFile(ts), columns = width, rows = height, cells = cells, color = tint(l), properties = layerProps }
        local offset = ts.tileoffset or {}
        grids[#grids + 1] = { grid = grid, x = offset.x ~= 0 and offset.x or nil, y = offset.y ~= 0 and offset.y or nil, ts = ts }
      end
      if #grids == 1 and not grids[1].x and not grids[1].y then
        node.components = node.components or {}
        node.components.onlr = node.components.onlr or {}
        node.components.onlr.grid = grids[1].grid
      else
        node.children = {}
        for i, g in ipairs(grids) do
          node.children[i] = { id = newId(), name = capital(tostring(g.ts.name or "tiles")), posX = g.x, posY = g.y,
            components = { onlr = { grid = g.grid } } }
        end
      end
    elseif l.type == "objectgroup" then
      node.children = {}
      for _, o in ipairs(l.objects or {}) do
        node.children[#node.children + 1] = object(o, node.name)
      end
    elseif l.type == "imagelayer" then
      local image = bring(l.image, "images/")
      if image then
        node.components = node.components or {}
        node.components.onlr = node.components.onlr or {}
        node.components.onlr.sprite = { image = image, color = tint(l) }
      end
    elseif l.type == "group" then
      node.children = layers(l.layers)
    end
    if node.children and #node.children == 0 then
      node.children = nil
    end
    return node
  end
  function layers(list)
    local out = {}
    for _, l in ipairs(list or {}) do
      out[#out + 1] = layer(l)
    end
    return out
  end

  local made2, result = pcall(function()
    if next(map.properties or {}) then
      leave("the map's properties, %s, are left: a node file has none, so a script of its first node holds them", names(map.properties))
    end
    local root = { format = format.FORMAT, id = newId(), name = capital(name), children = layers(map.layers) }
    -- the layers draw in Tiled's order, the first lowest: each layer's node a z above the one before it
    for i, child in ipairs(root.children) do
      if i > 1 then
        child.z = i - 1
      end
    end
    if #root.children == 0 then
      root.children = nil
    end
    local to = freePath("nodes/" .. name .. ".lua", nil, planned)
    local nodeText = format.write(root, "node")
    project.edit("Import map " .. name, function(_, _, make)
      local okNode, errNode = make(to, nodeText)
      if not okNode then
        error(tostring(errNode or (to .. " could not be written")), 0)
      end
      for _, tsFile in ipairs(newTilesets) do
        local okTs, errTs = make(tsFile.path, tsFile.text)
        if not okTs then
          error(tostring(errTs or (tsFile.path .. " could not be written")), 0)
        end
      end
    end)
    return to
  end)
  if not made2 then
    return nil, tostring(result)
  end
  return result, left
end

-- File's Import map… (DESIGN 13.10)

local function say(text, level)
  require("console").add(text, level or "info", nil, "onlr")
end

---Brings a map from outside in, as a node file and tilesets, and opens the node file in the Node workspace, or says why not. What of the map the node
---file does not hold is a warning each.
---@param path string
---@return string? path
function import.importMap(path)
  local to, notes = import.bringIn(path)
  if not to then
    say(type(notes) == "string" and notes or (path .. " is not brought in."), "error")
    return nil
  end
  for _, note in ipairs(type(notes) == "table" and notes or {}) do
    say(path .. ": " .. note, "warn")
  end
  say(("%s is brought in as %s"):format(path, to))
  nodeview.openFile(to)
  return to
end

import.functions.importMap = { sig = "void()", doc = "Bring in a map that Tiled saved, a .tmj, a .tmx or a .lua, as a node file of grids and tilesets", fn = function()
  if project.folder() == "" then
    say("Open a project first: a map is brought into it.", "warn")
    return
  end
  require("ecs").dialog.show({ filters = { { name = "Maps of Tiled", pattern = "tmj;tmx;lua;json" } } }, function(files)
    if files and files[1] then
      import.importMap(files[1])
    end
  end)
end }
import.functions.importMapFile = { sig = "string(string path)", doc = "Bring in a map that Tiled saved, by its path; gives the node file's path in the project, or an empty text", fn = function(path)
  return import.importMap(path) or ""
end }

return import
