-- The component type sti.objects: Tiled's objects become nodes (DESIGN 11.7). Each object of the map whose property node
-- names a node file from the map's folder, as Tiled writes a file's property, such as ../nodes/coin.lua, is an instance of that file under the map's node, at the object's
-- place, turned as the object, and named as it when it has a name. A rectangle sizes the instance's rectangle onlr.shape, and
-- the object's other properties set its components' properties, by their types and names, such as coin.worth. So the author
-- places coins and enemies in Tiled, and makes each in ONLR's editor.
local onlr = require("onlr")
local solid = require("sti.solid")

---Tiled's objects become nodes.
---@class sti.objects : onlr.Component
---@field private spawned onlr.Node[]
local Objects = {}

Objects.needs = { "sti.map" }

Objects.layers = onlr.property.list(onlr.property.string(""), {
  description = "The object layers whose objects become nodes, by their names in Tiled. Empty takes every object layer",
})

-- The object layers to take, by the property layers.
local function chosen(map, names)
  if #names == 0 then
    local all = {}
    for _, layer in ipairs(map.layers) do
      if layer.type == "objectgroup" then
        all[#all + 1] = layer
      end
    end
    return all
  end
  local list = {}
  for i, name in ipairs(names) do
    local layer = map.layers[name]
    if not layer or layer.type ~= "objectgroup" then
      error(("sti.objects: the map has no object layer %s"):format(name), 0)
    end
    list[i] = layer
  end
  return list
end

-- The component of a node that a Tiled property names, and the path of fields in it: onlr.sprite.origin.x is the sprite's
-- origin's x. The longest type that the node has is taken, as a type's name has dots too.
local function target(node, parts)
  for i = #parts - 1, 1, -1 do
    local c = node.components
    for j = 1, i do
      -- rawget: the components' table fails on a type that is not loaded
      c = type(c) == "table" and rawget(c, parts[j]) or nil
    end
    if type(c) == "table" and c.node == node then
      local path = {}
      for j = i + 1, #parts do
        path[#path + 1] = parts[j]
      end
      return c, path
    end
  end
end

-- A colour as Tiled writes it, #aarrggbb or #rrggbb, as LÖVE takes it.
local function color(text)
  local hex = text:match("^#(%x+)$")
  if not hex or (#hex ~= 6 and #hex ~= 8) then
    return nil
  end
  local a = #hex == 8 and tonumber(hex:sub(1, 2), 16) / 255 or 1
  hex = hex:sub(-6)
  return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, a }
end

-- Sets the property of an instance's component that a Tiled property names, as an instance's change sets it (DESIGN 11.7).
-- A class of Tiled's, a table, names its members' properties: a class coin with a member worth is coin.worth.
local function set(node, object, name, value)
  if type(value) == "table" then
    for k, v in pairs(value) do
      set(node, object, name .. "." .. k, v)
    end
    return
  end
  local function fail(why)
    error(("sti.objects: the object %s's property %s %s"):format(object.name ~= "" and object.name or "#" .. object.id, name, why), 0)
  end
  local parts = {}
  for part in name:gmatch("[^.]+") do
    parts[#parts + 1] = part
  end
  local c, path = target(node, parts)
  if not c then
    fail(("names no component of %s"):format(node.name))
  end
  local holder = c
  for i = 1, #path - 1 do
    holder = holder[path[i]]
    if type(holder) ~= "table" then
      fail("names no property")
    end
  end
  local key = path[#path]
  local now = holder[key]
  if now == nil then
    fail("names no property")
  elseif type(now) == type(value) and type(now) ~= "table" then
    holder[key] = value
  elseif type(now) == "table" and type(value) == "string" and color(value) and #now == 4 then
    holder[key] = color(value)
  else
    fail(("is a %s, and the property a %s"):format(type(value), type(now)))
  end
end

-- A file's path in the project from the map's folder, as Tiled writes a property of the kind file: maps/level.lua and
-- ../nodes/coin.lua give nodes/coin.lua (DESIGN 11.7).
local function fromMap(mapPath, path)
  local parts = {}
  for part in ((mapPath:match("^(.*/)") or "") .. path):gmatch("[^/]+") do
    if part == ".." and #parts > 0 and parts[#parts] ~= ".." then
      parts[#parts] = nil
    elseif part ~= "." then
      parts[#parts + 1] = part
    end
  end
  return table.concat(parts, "/")
end

-- What an object gives its instance, beside its place, turn and name: a rectangle's size, then its properties.
local function give(node, object)
  local shape = node.components.onlr and node.components.onlr.shape
  if object.shape == "rectangle" and not object.gid and shape and shape.kind == "rectangle" then
    shape.width, shape.height = object.width, object.height
  end
  for name, value in pairs(object.properties) do
    if name ~= "node" then
      set(node, object, name, value)
    end
  end
end

-- Once, as the map loads: the instances, in the order of the layers and of their objects.
function Objects:load()
  local map = solid.mapOf(self.node, "sti.objects")
  local mapPath = (self.node.components.sti.map --[[@as sti.map]]).map
  self.spawned = {}
  for _, layer in ipairs(chosen(map, self.layers)) do
    for _, object in ipairs(layer.objects) do
      local path = object.properties.node
      if type(path) == "string" and path ~= "" then
        -- a tile object's place is its bottom left corner in Tiled; a node's is where its file puts its origin
        local x = object.x + (map.offsetx or 0) + (layer.offsetx or 0)
        local y = object.y + (map.offsety or 0) + (layer.offsety or 0)
        local node = onlr.tree.spawn(fromMap(mapPath, path), x, y, self.node)
        node.rot = math.rad(object.rotation or 0)
        if object.name and object.name ~= "" then
          node.name = object.name
        end
        give(node, object)
        self.spawned[#self.spawned + 1] = node
      end
    end
  end
end

-- The map's node was told that a script loaded another map: the old map's instances go, and the new map's objects
-- become nodes.
function Objects:mapLoaded()
  for _, node in ipairs(self.spawned) do
    if not node:isDestroyed() then
      node:destroy()
    end
  end
  self:load()
end

-- Not called by the engine: scripts call it. The nodes that the objects became, in the order of the layers and their objects.
---@return onlr.Node[]
function Objects:getNodes()
  return self.spawned
end

return Objects
