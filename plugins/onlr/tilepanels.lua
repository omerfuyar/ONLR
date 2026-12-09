-- The Tile workspace's panels of ui (DESIGN 13.10): the Tools bar over the map view, the Tileset bar over the palette, the layers of the
-- map, and the inspector's part, which shows the map, the chosen layer or the chosen tiles, with Tiled's own properties of each.
-- mapview.lua holds the drawn panels, and tile.lua the state and the edits.

local ecs = require("ecs")
local ui = require("ui")
local project = require("project")
local tile = require("tile")
local console = require("console")

local STYLES = ui.styles()
local BAR = { style = STYLES.bar, gap = 8, align = "center", wrap = true, grow = 1 }

local part = { functions = {} }

-- The Tools bar

local ToolsBar = {}
ToolsBar.__index = ToolsBar

function ToolsBar.create(panel)
  return setmetatable({ panel = panel }, ToolsBar)
end

function ToolsBar:view()
  local selected, choices, tooltips, keys = 1, {}, {}, {}
  -- an object layer's tools, Select and Place, or a tile layer's (DESIGN 13.10)
  local tools = tile.tools()
  for i, t in ipairs(tools) do
    choices[i] = { ui.icon(t.icon) }
    tooltips[i], keys[i] = t.tooltip, t.key
    if t.id == tile.tool() then
      selected = i
    end
  end
  local stamp = tile.stamp()
  return ui.row(BAR, {
    ui.selector(selected, choices, {
      id = "tool", keys = keys, tooltips = tooltips,
      onChange = function(choice)
        tile.setTool(tools[choice].id)
      end,
    }),
    tile.onObjects() and ui.text(tile.node() and ("Node %s"):format(tile.node()) or "No node: choose one in the palette's Nodes tab",
      { id = "stamp", style = STYLES.note, width = 0, grow = 1 })
      or ui.text(stamp and ("Stamp %d × %d"):format(stamp.width, stamp.height) or "No stamp: choose tiles in the palette",
      { id = "stamp", style = STYLES.note, width = 0, grow = 1 }),
  })
end

function ToolsBar:saveState()
  -- not read back; a test finds the tools here
  return { tool = ui.rect(self.panel, "tool") }
end

ecs.panel.registerType(ui.panelType({
  name = "tiletools",
  title = "Tools",
  open = "onlr.showTileTools",
  redrawOn = { "onlr.tile", "onlr.opened", "onlr.closed" },
  create = ToolsBar.create, view = ToolsBar.view, saveState = ToolsBar.saveState,
}))

local allTools = {}
for _, list in ipairs({ tile.TOOLS, tile.OBJECT_TOOLS }) do
  for _, t in ipairs(list) do
    allTools[#allTools + 1] = t
  end
end
for _, t in ipairs(allTools) do
  local name = "tile" .. t.label
  part.functions[name] = { sig = "void()", doc = "Choose the Tile workspace's tool " .. t.label, fn = function()
    tile.setTool(t.id)
  end }
  ecs.key.bind("onlr.tiletools", t.key, "onlr." .. name)
  ecs.key.bind("onlr.map", t.key, "onlr." .. name)
end

-- The Tileset bar

-- The image files of the project, which a tileset is made from.
local IMAGES = { "png", "jpg", "jpeg", "bmp", "tga" }

-- The New tileset dialog (DESIGN 13.10): an image of the project, the tiles' size, which the map's fills first, the margin and the
-- spacing, and the name, which the image's gives first.
local function newTileset(panel, anchor)
  local path = tile.map()
  local data = tile.data(path)
  if not data then
    return
  end
  local images = project.filesEnding(IMAGES)
  local form = { image = 1, tilewidth = data.tilewidth, tileheight = data.tileheight, margin = 0, spacing = 0, name = nil }
  local why
  local popup
  local function number(id, label, key, min)
    return ui.property(label, nil, {
      ui.number(form[key], { id = id, width = 90, min = min, step = 1, unit = "px", onChange = function(value)
        form[key] = value
      end }),
    })
  end
  popup = ui.popup(panel, {
    anchor = anchor, width = 340, height = 270, edit = "name",
    view = function()
      return ui.column({ padding = 12, gap = 8 }, {
        ui.text("New tileset", { style = STYLES.title }),
        #images == 0 and ui.notice("warning", "The project has no image. A picture of tiles goes in it first, such as in images/.") or false,
        ui.property("Image", nil, {
          ui.dropdown(form.image, #images > 0 and images or { "No image" }, { id = "image", width = 200, folders = "/", onChange = function(choice)
            form.image = choice
          end }),
        }),
        number("tilewidth", "Tile width", "tilewidth", 1),
        number("tileheight", "Tile height", "tileheight", 1),
        number("margin", "Margin", "margin", 0),
        number("spacing", "Spacing", "spacing", 0),
        ui.property("Name", nil, {
          ui.field(form.name or "", { id = "name", width = 200, placeholder = images[form.image] and images[form.image]:match("([^/]*)%.[^.]*$") or "",
            onChange = function(text)
              form.name = text ~= "" and text or nil
            end }),
        }),
        why and ui.notice("error", why) or false,
        ui.row({ gap = 8, align = "end" }, {
          ui.space({}),
          ui.button("Cancel", { id = "cancel", onClick = function()
            popup:close()
          end }),
          ui.button("Add", { id = "add", disabled = #images == 0, onClick = function()
            local ok, message = tile.addTileset(assert(path), images[form.image], form)
            if ok then
              popup:close()
            else
              why = message
            end
          end }),
        }),
      })
    end,
  })
end

local TilesetBar = {}
TilesetBar.__index = TilesetBar

function TilesetBar.create(panel)
  return setmetatable({ panel = panel }, TilesetBar)
end

function TilesetBar:view()
  local path = tile.map()
  local data = tile.data(path)
  local names = {}
  for i, ts in ipairs(data and data.tilesets or {}) do
    names[i] = ts.name
  end
  local tab = ui.selector(tile.paletteTab() == "nodes" and 2 or 1, { { "Tiles" }, { "Nodes" } }, {
    id = "paletteTab", tooltips = { "The tileset's tiles, which the tools of a tile layer put", "The project's node files, which Place puts on an object layer" },
    onChange = function(choice)
      tile.setPaletteTab(choice == 2 and "nodes" or "tiles")
    end,
  })
  if tile.paletteTab() == "nodes" then
    return ui.row(BAR, {
      tab,
      ui.text(tile.node() and tile.node() or "Click a node file to place it", { style = STYLES.note, grow = 1, width = 0 }),
    })
  end
  return ui.row(BAR, {
    tab,
    #names > 0 and ui.dropdown(tile.tilesetIndex(path) or 1, names, { id = "tileset", width = 0, grow = 1, tooltip = "The tileset that the palette shows",
      onChange = function(choice)
        tile.setTileset(assert(path), choice)
      end }) or ui.text(data and "No tileset" or "No map", { style = STYLES.note, grow = 1, width = 0 }),
    ui.button({ ui.icon("fileImage"), " New tileset" }, { id = "newTileset", disabled = data == nil,
      tooltip = "Make a tileset from an image of the project", onClick = function()
        -- the dialog opens below the bar, from its left, so it stays inside the column
        local r = ui.rect(self.panel, "newTileset")
        newTileset(self.panel, r and { x = 0, y = r.y * self.scale, height = r.height * self.scale } or nil)
      end }),
  })
end

ecs.panel.registerType(ui.panelType({
  name = "tilesets",
  title = "Tileset",
  open = "onlr.showTilesets",
  redrawOn = { "onlr.tile", "onlr.changed", "onlr.opened", "onlr.closed" },
  create = TilesetBar.create,
  view = function(self, surface)
    self.scale = surface.scale
    return TilesetBar.view(self)
  end,
  saveState = function(self)
    return { newTileset = ui.rect(self.panel, "newTileset"), paletteTab = ui.rect(self.panel, "paletteTab") }
  end,
}))

-- The layers

local Layers = {}
Layers.__index = Layers

function Layers.create(panel)
  return setmetatable({ panel = panel }, Layers)
end

-- The layers, the top one first, as Tiled lists them; the map lists the top one last.
local function topFirst(data)
  local out = {}
  for i = #(data.layers or {}), 1, -1 do
    out[#out + 1] = data.layers[i]
  end
  return out
end

-- An icon of a layer's kind.
local KIND_ICONS = { tilelayer = "grid", objectgroup = "shape", imagelayer = "fileImage", group = "folder" }

function Layers:view()
  local path = tile.map()
  local data = tile.data(path)
  if not data then
    return ui.column({ style = STYLES.view }, { ui.text("No map is open.", { style = STYLES.note }) })
  end
  path = assert(path)
  local chosen = tile.layer(path)
  local layers = topFirst(data)
  local rows, selected = {}, nil
  local inspected = tile.inspected().kind
  -- the map's own row first, which shows the map in the inspector
  rows[1] = ui.row({ style = STYLES.item, gap = 6, align = "center" }, { ui.icon("fileData"), ui.text(path:match("[^/]*$"), { grow = 1, width = 0 }) })
  if inspected == "map" then
    selected = 1
  end
  for i, layer in ipairs(layers) do
    local hidden = tile.isMarked("hidden", path, layer.id)
    local locked = tile.isMarked("locked", path, layer.id)
    rows[i + 1] = ui.row({ style = STYLES.item, gap = 6, align = "center" }, {
      ui.button({ ui.icon(hidden and "eyeClosed" or "eye", { color = hidden and "textDim" or nil }) }, {
        id = "eye:" .. layer.id, tooltip = hidden and "Hidden in the map view: a click shows it" or "Shown in the map view: a click hides it, here alone",
        onClick = function()
          tile.toggleMark("hidden", path, layer.id)
        end }),
      ui.button({ ui.icon(locked and "lock" or "lockOpen", { color = locked and "accent" or "textDim" }) }, {
        id = "lock:" .. layer.id, tooltip = locked and "Locked: the tools leave it" or "Unlocked: a click locks it against the tools",
        onClick = function()
          tile.toggleMark("locked", path, layer.id)
        end }),
      ui.icon(KIND_ICONS[layer.type] or "file", { color = tile.editable(layer) and nil or "textDim" }),
      ui.text(layer.name, { grow = 1, width = 0, color = layer.visible == false and "textDim" or nil,
        tooltip = layer.visible == false and "Tiled's Visible is off: the game does not draw it unless sti.map's layers names it" or nil }),
    })
    if inspected ~= "map" and chosen == layer then
      selected = i + 1
    end
  end
  local canMove = chosen ~= nil and inspected ~= "map"
  local function moveBy(steps)
    return function()
      if chosen then
        tile.moveLayer(assert(path), chosen.id, steps)
      end
    end
  end
  return ui.column({ grow = 1, stretch = true }, {
    ui.row({ style = STYLES.bar, gap = 4, align = "center", wrap = true, stretch = true }, {
      ui.button("+ Tiles", { id = "addTiles", tooltip = "Add a tile layer above the chosen one", onClick = function()
        tile.addLayer(assert(path), "tilelayer")
      end }),
      ui.button("+ Objects", { id = "addObjects", tooltip = "Add an object layer above the chosen one", onClick = function()
        tile.addLayer(assert(path), "objectgroup")
      end }),
      ui.button("↑", { id = "up", width = 28, disabled = not canMove, tooltip = "Move the layer up: it draws later, over the others", onClick = moveBy(1) }),
      ui.button("↓", { id = "down", width = 28, disabled = not canMove, tooltip = "Move the layer down: it draws earlier, under the others", onClick = moveBy(-1) }),
      ui.button("\u{00D7}", { id = "remove", width = 28, disabled = not canMove, tooltip = "Remove the layer", keys = "Delete", onClick = function()
        if chosen then
          tile.removeLayer(assert(path), chosen.id)
        end
      end }),
    }),
    ui.list({ id = "layers", grow = 1, selected = selected, onSelect = function(item)
      if item == 1 then
        tile.inspect({ kind = "map" })
      elseif layers[item - 1] then
        tile.chooseLayer(assert(path), layers[item - 1].id)
      end
    end }, rows),
  })
end

function Layers:saveState()
  -- not read back; a test finds the buttons and the rows here
  local path = tile.map()
  local data = tile.data(path)
  local state = { addTiles = ui.rect(self.panel, "addTiles"), addObjects = ui.rect(self.panel, "addObjects"), remove = ui.rect(self.panel, "remove"), layers = ui.rect(self.panel, "layers") }
  for _, layer in ipairs(data and data.layers or {}) do
    state["eye:" .. layer.id] = ui.rect(self.panel, "eye:" .. layer.id)
  end
  return state
end

ecs.panel.registerType(ui.panelType({
  name = "layers",
  title = "Layers",
  open = "onlr.showLayers",
  redrawOn = { "onlr.tile", "onlr.changed", "onlr.opened", "onlr.closed", "onlr.settings" },
  create = Layers.create, view = Layers.view, saveState = Layers.saveState,
}))

part.functions.removeLayer = { sig = "void()", doc = "Remove the chosen layer of the Tile workspace's map", fn = function()
  local path = tile.map()
  local layer = path and tile.layer(path)
  if layer and tile.inspected().kind ~= "map" then
    tile.removeLayer(assert(path), layer.id)
  end
end }
part.functions.removeObjects = { sig = "void()", doc = "Delete the chosen objects of the Tile workspace's map", fn = function()
  local path = tile.map()
  local ids = path and tile.chosen(path) or {}
  if #ids > 0 then
    tile.removeObjects(assert(path), ids)
  end
end }
ecs.key.bind("onlr.map", "Delete", "onlr.removeObjects")
ecs.key.bind("onlr.map", "Backspace", "onlr.removeObjects")
ecs.key.bind("onlr.layers", "Delete", "onlr.removeLayer")
ecs.key.bind("onlr.layers", "Backspace", "onlr.removeLayer")

-- The inspector's part

-- The properties that Tiled gives and ONLR's packages read, which Add property suggests first (DESIGN 11.7, 11.18).
local SUGGESTED = {
  { name = "collidable", value = true, label = "collidable: on or off", tooltip = "sti.bump, sti.physics and astar.finder take the tile as solid" },
  { name = "cost", value = 1, label = "cost: a number", tooltip = "astar.finder's cost of a step onto the tile" },
}
local KINDS = {
  { value = "", label = "A text" },
  { value = 0, label = "A number" },
  { value = false, label = "On or off" },
}

-- A free name for a new property.
local function freeName(props, base)
  local name, number = base, 1
  while props[name] ~= nil do
    number = number + 1
    name = ("%s %d"):format(base, number)
  end
  return name
end

-- The rows of a table's custom properties, Tiled's properties, each its name, its value by its kind and a button that takes it away,
-- and Add property, which suggests the ones that the packages read (DESIGN 13.10).
local function propertyRows(out, id, props, set)
  local names = {}
  for name in pairs(props) do
    names[#names + 1] = name
  end
  table.sort(names)
  local rows = {}
  for _, name in ipairs(names) do
    local value = props[name]
    local control
    if type(value) == "boolean" then
      control = ui.toggle(value, { id = id .. ":v:" .. name, onChange = function(on)
        set(function(p)
          p[name] = on
        end, "Set property")
      end })
    elseif type(value) == "number" then
      control = ui.number(value, { id = id .. ":v:" .. name, width = 110, onSubmit = function(n)
        set(function(p)
          p[name] = n
        end, "Set property")
      end })
    else
      control = ui.field(tostring(value), { id = id .. ":v:" .. name, width = 110, onSubmit = function(text)
        set(function(p)
          p[name] = text
        end, "Set property")
      end })
    end
    rows[#rows + 1] = ui.row({ gap = 6, align = "center" }, {
      ui.field(name, { id = id .. ":n:" .. name, width = 0, grow = 1, tooltip = "The property's name; Return renames it",
        onSubmit = function(text)
          if text ~= "" and text ~= name then
            set(function(p)
              p[text], p[name] = p[name], nil
            end, "Rename property")
          end
        end }),
      control,
      ui.button("\u{00D7}", { id = id .. ":x:" .. name, width = 28, tooltip = "Remove the property", onClick = function()
        set(function(p)
          p[name] = nil
        end, "Remove property")
      end }),
    })
  end
  local choices, adds = {}, {}
  for _, s in ipairs(SUGGESTED) do
    if props[s.name] == nil then
      choices[#choices + 1], adds[#choices + 1] = s.label, s
    end
  end
  for _, k in ipairs(KINDS) do
    choices[#choices + 1], adds[#choices + 1] = k.label, { name = nil, value = k.value }
  end
  rows[#rows + 1] = ui.dropdown(0, choices, { id = id .. ":add", placeholder = "Add property", width = 200,
    tooltip = "Tiled's custom properties: collidable and cost are those that sti and astar read",
    onChange = function(choice)
      local add = adds[choice]
      set(function(p)
        p[add.name or freeName(p, "property")] = add.value
      end, "Add property")
    end })
  out[#out + 1] = ui.section("Properties", { id = id .. ":props" }, rows)
end

local function card(title, icon, children)
  return ui.section(title, { id = "tile:" .. title, icon = icon, fold = false }, children)
end

local function numberRow(id, label, value, min, onSubmit, tooltip, unit)
  return ui.property(label, { tooltip = tooltip }, {
    ui.number(value, { id = id, width = 110, min = min, step = 1, unit = unit, onSubmit = onSubmit }),
  })
end

---Fills the inspector of the Tile workspace with what it shows: the map, the chosen layer, or the chosen tiles (DESIGN 13.10).
---@param out ui.Element[]
function part.inspect(out, inspector)
  local path = tile.map()
  local data = tile.data(path)
  if not data then
    out[#out + 1] = ui.text("The inspector shows the map whose view had the focus last, its chosen layer, or the tiles chosen in the palette.",
      { style = STYLES.note, wrap = true })
    return
  end
  path = assert(path)
  local inspected = tile.inspected()
  local function setter(on)
    return function(fn, label, merge)
      tile.setOn(path, on, function(t)
        t.properties = t.properties or {}
        fn(t.properties)
      end, label, merge)
    end
  end
  if inspected.kind == "map" then
    out[#out + 1] = ui.text(path:match("[^/]*$"), { style = STYLES.title })
    out[#out + 1] = card("Map", "grid", {
      ui.property("Orientation", { tooltip = "Tiled's; the Tile workspace edits orthogonal maps" }, { ui.text(tostring(data.orientation), { style = STYLES.note }) }),
      numberRow("tile:width", "Width", data.width, 1, function(v)
        tile.resize(path, v, data.height)
      end, "Its columns: a change adds or takes them at the right", "cells"),
      numberRow("tile:height", "Height", data.height, 1, function(v)
        tile.resize(path, data.width, v)
      end, "Its rows: a change adds or takes them at the bottom", "cells"),
      numberRow("tile:tilewidth", "Tile width", data.tilewidth, 1, function(v)
        tile.setOn(path, inspected, function(t)
          t.tilewidth = math.floor(v)
        end, "Set tile width")
      end, "The width of a cell; the tilesets' tiles keep their own", "px"),
      numberRow("tile:tileheight", "Tile height", data.tileheight, 1, function(v)
        tile.setOn(path, inspected, function(t)
          t.tileheight = math.floor(v)
        end, "Set tile height")
      end, "The height of a cell", "px"),
    })
    propertyRows(out, "tile:map", data.properties or {}, setter(inspected))
  elseif inspected.kind == "layer" then
    local layer = tile.layer(path)
    if not layer then
      return
    end
    out[#out + 1] = ui.text(layer.name, { style = STYLES.title })
    local function setLayer(label, fn)
      tile.setOn(path, inspected, fn, label)
    end
    out[#out + 1] = card(layer.type == "objectgroup" and "Object layer" or layer.type == "tilelayer" and "Tile layer" or "Layer",
      KIND_ICONS[layer.type] or "file", {
        ui.property("Name", { tooltip = "The name that sti.map's layers and a script's map.layers find it by" }, {
          ui.field(layer.name, { id = "tile:name", width = 160, onSubmit = function(text)
            if text ~= "" then
              tile.renameLayer(path, layer.id, text)
            end
          end }),
        }),
        ui.property("Visible", { tooltip = "Tiled's Visible: whether the game draws it, unless sti.map's layers names it. The eye in the layers panel hides it in the map view alone" }, {
          ui.toggle(layer.visible ~= false, { id = "tile:visible", onChange = function(on)
            setLayer("Set visible", function(t)
              t.visible = on
            end)
          end }),
        }),
        ui.property("Opacity", nil, {
          ui.slider(layer.opacity or 1, { id = "tile:opacity", min = 0, max = 1, step = 0.05, width = 160, onSubmit = function(v)
            setLayer("Set opacity", function(t)
              t.opacity = v
            end)
          end }),
        }),
        numberRow("tile:offsetx", "Offset x", layer.offsetx or 0, nil, function(v)
          setLayer("Set offset", function(t)
            t.offsetx = v
          end)
        end, "Where its tiles draw, moved by pixels", "px"),
        numberRow("tile:offsety", "Offset y", layer.offsety or 0, nil, function(v)
          setLayer("Set offset", function(t)
            t.offsety = v
          end)
        end, nil, "px"),
        not tile.editable(layer) and ui.notice("warning", "Its data is not a Lua list, so its tiles cannot be edited here.") or false,
      })
    propertyRows(out, "tile:layer", layer.properties or {}, setter(inspected))
  elseif inspected.kind == "tiles" then
    local ts = data.tilesets[inspected.tileset or 0]
    if not ts then
      return
    end
    local ids = inspected.ids or {}
    out[#out + 1] = ui.text(#ids == 1 and ("%s %d"):format(ts.name, ids[1]) or ("%d tiles of %s"):format(#ids, ts.name), { style = STYLES.title })
    out[#out + 1] = card("Tileset", "fileImage", {
      ui.property("Name", nil, {
        ui.field(ts.name, { id = "tile:tsname", width = 160, onSubmit = function(text)
          if text ~= "" then
            tile.setOn(path, { kind = "map" }, function(t)
              t.tilesets[inspected.tileset].name = text
            end, "Rename tileset")
          end
        end }),
      }),
      ui.property("Image", nil, { ui.text(tile.imagePath(path, ts), { style = STYLES.note }) }),
      ui.property("Tiles", nil, { ui.text(("%d × %d px, %d of them"):format(ts.tilewidth, ts.tileheight, ts.tilecount or 0), { style = STYLES.note }) }),
    })
    -- the properties of the first tile, which a change sets on every chosen tile
    local first = tile.tileEntry(ts, ids[1] or -1)
    local props = first and first.properties or {}
    local differ = false
    for i = 2, #ids do
      local other = tile.tileEntry(ts, ids[i])
      local p = other and other.properties or {}
      for k, v in pairs(props) do
        differ = differ or p[k] ~= v
      end
      for k in pairs(p) do
        differ = differ or props[k] == nil
      end
    end
    if differ then
      out[#out + 1] = ui.notice("info", "The chosen tiles' properties differ: these are the first's, and a change sets it on every one.")
    end
    propertyRows(out, "tile:tiles", props, setter(inspected))
  elseif inspected.kind == "objects" then
    part.inspectObjects(out, inspector, path, data, tile.chosen(path))
  end
end

-- A colour of a node file as Tiled writes one, #aarrggbb.
local function tiledColor(c)
  local function byte(v)
    return math.max(0, math.min(255, math.floor((v or 1) * 255 + 0.5)))
  end
  return ("#%02x%02x%02x%02x"):format(byte(c[4]), byte(c[1]), byte(c[2]), byte(c[3]))
end

-- The kinds of a component's properties that an object's property of Tiled sets, as sti.objects takes them (DESIGN 11.7).
local VALUES = { bool = true, integer = true, number = true, string = true, choice = true, color = true }

---The chosen objects in the inspector (DESIGN 13.10): the object's name, place and size, which Tiled keeps; for an object that names a
---node file, its instance's components, whose values are the node file's until a change keeps them as the object's properties, such as
---coin.worth, as sti.objects reads them; and its other properties, as Tiled lists them.
function part.inspectObjects(out, inspector, path, data, ids)
  local o = tile.objectById(data, ids[1] or -1)
  if not o then
    return
  end
  local function set(label, fn, merge)
    tile.setObjects(path, ids, fn, label, merge)
  end
  local base = tile.nodeOf(path, o)
  out[#out + 1] = ui.text(#ids > 1 and ("%d objects"):format(#ids) or (o.name ~= "" and o.name or base and base:match("([^/]*)%.lua$") or ("Object %d"):format(o.id)),
    { style = STYLES.title })
  if #ids > 1 then
    out[#out + 1] = ui.notice("info", "These are the first's; a change sets it on every one.")
  end
  out[#out + 1] = card("Object", "shape", {
    ui.property("Name", { tooltip = "Tiled's name; an instance takes it as its node's name" }, {
      ui.field(o.name or "", { id = "tile:oname", width = 160, onSubmit = function(text)
        set("Rename object", function(t)
          t.name = text
        end)
      end }),
    }),
    ui.property("Node", { tooltip = "The node file that sti.objects makes an instance of, written from the map's folder as Tiled writes it" }, {
      ui.text(base or "(none)", { style = STYLES.note }),
    }),
    numberRow("tile:ox", "X", o.x, nil, function(v)
      set("Move object", function(t)
        t.x = v
      end)
    end, nil, "px"),
    numberRow("tile:oy", "Y", o.y, nil, function(v)
      set("Move object", function(t)
        t.y = v
      end)
    end, nil, "px"),
    o.shape == "rectangle" and numberRow("tile:ow", "Width", o.width or 0, 0, function(v)
      set("Size object", function(t)
        t.width = v
      end)
    end, "A rectangle sizes its instance's rectangle onlr.shape", "px") or false,
    o.shape == "rectangle" and numberRow("tile:oh", "Height", o.height or 0, 0, function(v)
      set("Size object", function(t)
        t.height = v
      end)
    end, nil, "px") or false,
    numberRow("tile:orot", "Rotation", o.rotation or 0, nil, function(v)
      set("Turn object", function(t)
        t.rotation = v
      end)
    end, "Its turn, in degrees, as Tiled writes it", "°"),
  })
  -- the instance's components: the node file's first node's, by their types, with what the object's properties change
  local file = base and project.file(base)
  local first = file and file.kind == "node" and type(file.data) == "table" and project.tree(base).index[file.data.id]
  local own = {}
  for name in pairs(o.properties or {}) do
    own[name] = true
  end
  own.node = nil
  if first then
    local types = {}
    for typeName in pairs(first.components) do
      types[#types + 1] = typeName
    end
    table.sort(types)
    for _, typeName in ipairs(types) do
      local values = first.components[typeName].values or {}
      local info = project.typeInfo(typeName)
      local body = {}
      for _, decl in ipairs(info and info.properties or {}) do
        local key = typeName .. "." .. decl.name
        own[key] = nil
        local value = values[decl.name]
        if value == nil then
          value = decl.default
        end
        local kept = (o.properties or {})[key]
        if kept ~= nil then
          value = decl.kind == "color" and tile.color(kept) or kept
        end
        if VALUES[decl.kind] and inspector then
          local label = decl.options and decl.options.label or require("shared").words(decl.name)
          body[#body + 1] = ui.property(label, {
            tooltip = kept ~= nil and ("The object's property %s; the cross takes it away, and the node file's value is back"):format(key)
              or ("Kept as the object's property %s when it is changed"):format(key),
          }, {
            inspector:control({ tree = { index = {} } }, "tile:c:" .. key, decl, value, function(new, live)
              if live then
                return
              end
              set("Set property", function(t)
                t.properties = t.properties or {}
                t.properties[key] = decl.kind == "color" and type(new) == "table" and tiledColor(new) or new
              end)
            end),
            kept ~= nil and ui.button("\u{00D7}", { id = "tile:cx:" .. key, width = 28, tooltip = "Give it the node file's value again", onClick = function()
              set("Remove property", function(t)
                t.properties[key] = nil
              end)
            end }) or false,
          })
        end
      end
      if #body > 0 then
        out[#out + 1] = ui.section(inspector.typeHeading(typeName), { id = "tile:c:" .. typeName, tooltip = inspector.typeTooltip(typeName) }, body)
      end
    end
  elseif base then
    out[#out + 1] = ui.notice("warning", ("%s is not a node file of the project."):format(base))
  end
  -- the properties that no component's row shows, as Tiled lists them
  local rest = {}
  for name in pairs(own) do
    rest[name] = o.properties[name]
  end
  propertyRows(out, "tile:object", rest, function(fn, label, merge)
    set(label, function(t)
      t.properties = t.properties or {}
      local view = {}
      for name in pairs(rest) do
        view[name] = t.properties[name]
      end
      fn(view)
      for name in pairs(rest) do
        t.properties[name] = nil
      end
      for name, v in pairs(view) do
        t.properties[name] = v
      end
    end, merge)
  end)
end

part.functions.openMap = { sig = "void(string path)", doc = "Open a map in a map view of the Tile workspace", fn = function(path)
  require("mapview").openFile(path)
end }
part.functions.newMap = { sig = "bool(string path)", doc = "Make a map in maps/, 20 by 15 cells of 16 pixels, and open it", fn = function(path)
  return (part.newMap(path))
end }

---Brings a map from outside into maps/ (DESIGN 13.10), and opens it, or says why not.
---@param path string
---@return string? path
function part.importMap(path)
  local to, why = require("tileimport").bringIn(path)
  if not to then
    part.say(why or (path .. " is not brought in."), "error")
    return nil
  end
  part.say(("%s is brought in as %s"):format(path, to))
  require("mapview").openFile(to)
  return to
end

part.functions.importMap = { sig = "void()", doc = "Bring in a map that Tiled saved: a .tmj, a .tmx or a .lua, as a map of maps/", fn = function()
  if project.folder() == "" then
    part.say("Open a project first: a map is brought into it.", "warn")
    return
  end
  ecs.dialog.show({ filters = { { name = "Maps of Tiled", pattern = "tmj;tmx;lua;json" } } }, function(files)
    if files and files[1] then
      part.importMap(files[1])
    end
  end)
end }
part.functions.importMapFile = { sig = "string(string path)", doc = "Bring in a map that Tiled saved, by its path; gives its path in the project, or an empty text", fn = function(path)
  return part.importMap(path) or ""
end }

-- New maps and Import

---Makes a map from the files panel's New menu, by the name that it was given, and opens it.
---@return boolean ok, string? message
function part.newMap(name)
  local ok, result = tile.newMap(name, 20, 15, 16, 16)
  if not ok then
    return false, result
  end
  require("mapview").openFile(assert(result))
  return true
end

-- A message for the console, about the Tile workspace.
function part.say(text, level)
  console.add(text, level or "info", nil, "onlr")
end

return part
