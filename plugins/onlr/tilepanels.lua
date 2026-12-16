-- The tile tools' panels of ui (DESIGN 13.10): the Tiles bar over the node view, with the tools, the stamp's flips and turn, and the
-- grid that they paint; the Tileset bar over the palette, which chooses the palette's tileset and makes one; and the inspector's part,
-- which shows the palette's tileset, its image and its tiles' size, and the properties of the tiles chosen in the palette.
-- palette.lua holds the palette, tile.lua the state and the edits, and nodeview.lua the tools' pointer.

local ecs = require("ecs")
local ui = require("ui")
local fs = require("fs")
local project = require("project")
local fields = require("fields")
local tile = require("tile")

local STYLES = ui.styles()
local BAR = { style = STYLES.bar, gap = 8, align = "center", wrap = true, grow = 1 }

local part = { functions = {} }

-- The functions of the tools and the stamp, which the Tiles bar's keys and the node view's call (DESIGN 13.10)
for _, t in ipairs(tile.TOOLS) do
  part.functions["tile" .. t.label] = { sig = "void()", doc = "Choose the tile tool " .. t.label .. ", which paints the chosen grid", fn = function()
    tile.setTool(t.id)
  end }
end
part.functions.flipStampX = { sig = "void()", doc = "Flip the stamp across, as Tiled's X", fn = function()
  tile.transformStamp("x")
end }
part.functions.flipStampY = { sig = "void()", doc = "Flip the stamp down, as Tiled's Y", fn = function()
  tile.transformStamp("y")
end }
part.functions.turnStamp = { sig = "void()", doc = "Turn the stamp a quarter clockwise, as Tiled's Z", fn = function()
  tile.transformStamp("turn")
end }

-- The Tiles bar

local TilesBar = {}
TilesBar.__index = TilesBar

function TilesBar.create(panel)
  return setmetatable({ panel = panel }, TilesBar)
end

function TilesBar:view()
  local selected, choices, tooltips, keys = 0, {}, {}, {}
  for i, t in ipairs(tile.TOOLS) do
    choices[i] = { ui.icon(t.icon) }
    tooltips[i], keys[i] = t.tooltip, t.key
    if t.id == tile.tool() then
      selected = i
    end
  end
  local stamp = tile.stamp()
  local grid = tile.chosenGrid()
  local note
  if not grid then
    note = "Choose a node with onlr › grid to paint on it"
  elseif not stamp then
    note = "No stamp: choose tiles in the palette"
  else
    note = ("Stamp %d × %d on %s"):format(stamp.width, stamp.height, grid.node.name or "the grid")
  end
  return ui.row(BAR, {
    ui.selector(selected, choices, {
      id = "tool", keys = keys, tooltips = tooltips,
      onChange = function(choice)
        tile.setTool(tile.TOOLS[choice].id)
      end,
    }),
    ui.button("Flip X", { id = "flipX", keys = "X", disabled = not stamp, tooltip = "Flip the stamp across", onClick = function()
      tile.transformStamp("x")
    end }),
    ui.button("Flip Y", { id = "flipY", keys = "Y", disabled = not stamp, tooltip = "Flip the stamp down", onClick = function()
      tile.transformStamp("y")
    end }),
    ui.button({ ui.icon("turn") }, { id = "turn", width = 28, keys = "Z", disabled = not stamp, tooltip = "Turn the stamp a quarter clockwise", onClick = function()
      tile.transformStamp("turn")
    end }),
    ui.text(note, { id = "stamp", style = STYLES.note, width = 0, grow = 1 }),
  })
end

function TilesBar:saveState()
  -- not read back; a test finds the tools here
  return { tool = ui.rect(self.panel, "tool") }
end

ecs.panel.registerType(ui.panelType({
  name = "tiletools",
  title = "Tiles",
  category = "Tiles",
  open = "onlr.showTileTools",
  redrawOn = { "onlr.tile", "onlr.tool", "onlr.chosen", "onlr.changed", "onlr.opened", "onlr.closed" },
  create = TilesBar.create, view = TilesBar.view, saveState = TilesBar.saveState,
}))

for _, t in ipairs(tile.TOOLS) do
  ecs.key.bind("onlr.tiletools", t.key, "onlr.tile" .. t.label)
end
for key, name in pairs({ X = "onlr.flipStampX", Y = "onlr.flipStampY", Z = "onlr.turnStamp" }) do
  ecs.key.bind("onlr.tiletools", key, name)
  ecs.key.bind("onlr.palette", key, name)
end

-- The Tileset bar

-- The image files of the project, which a tileset is made from.
local IMAGES = { "png", "jpg", "jpeg", "bmp", "tga" }

-- A free path in tilesets/ for a name.
local function freeTileset(name)
  local path, n = "tilesets/" .. name .. ".lua", 1
  while project.file(path) and not project.file(path).missing do
    n = n + 1
    path = ("tilesets/%s %d.lua"):format(name, n)
  end
  return path
end

-- The New tileset dialog (DESIGN 13.10): an image (chosen from the project or copied in), the tiles' size, which the chosen grid's
-- tileset's fills first, the margin and the spacing, and the name, which the image's gives first. The palette shows the new tileset.
local function newTileset(panel, anchor)
  local images = project.filesEnding(IMAGES)
  local now = tile.tileset(tile.paletteTileset())
  local form = { image = images[1] or "", tileWidth = now and now.tileWidth or 16, tileHeight = now and now.tileHeight or 16, margin = 0, spacing = 0, name = nil }
  local why
  local popup
  local function number(id, label, key, min)
    return ui.property(label, nil, {
      ui.number(tonumber(form[key]) or 0, { id = id, width = 90, min = min, step = 1, unit = "px", onChange = function(value)
        form[key] = value
      end }),
    })
  end
  popup = ui.popup(panel, {
    anchor = anchor, width = 380, height = 270, edit = "name",
    view = function()
      local image = form.image ~= "" and form.image or nil
      return ui.column({ padding = 12, gap = 8 }, {
        ui.text("New tileset", { style = STYLES.title }),
        ui.property("Image", nil, {
          fields.reference(panel, "image", form.image, {
            kind = "image",
            none = false,
            set = function(path)
              form.image = path
              if popup then
                popup:redraw()
              end
            end,
          }),
        }),
        number("tileWidth", "Tile width", "tileWidth", 1),
        number("tileHeight", "Tile height", "tileHeight", 1),
        number("margin", "Margin", "margin", 0),
        number("spacing", "Spacing", "spacing", 0),
        ui.property("Name", nil, {
          ui.field(form.name or "", { id = "name", width = 200, placeholder = image and image:match("([^/]*)%.[^.]*$") or "",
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
          ui.button("Add", { id = "add", disabled = not image, onClick = function()
            local path = freeTileset(form.name or (image and image:match("([^/]*)%.[^.]*$")) or "tiles")
            local ok, message = project.newTileset(path, { image = image, tileWidth = form.tileWidth, tileHeight = form.tileHeight,
              margin = form.margin, spacing = form.spacing })
            if ok then
              tile.setPaletteTileset(path)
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
  local paths = require("fields").filesOfKind("tileset")
  local current = tile.paletteTileset()
  -- the shown tileset's changes that are not saved mark the bar, so OpenECS asks before it closes (DESIGN 13.6)
  local file = current and project.file(current)
  self.shown = current
  self.panel.unsaved = file ~= nil and file.dirty == true
  -- one list, without a submenu for tilesets/, where the project's tilesets all are: theirs by name, a package's by its path
  local at, labels = 0, {}
  for i, path in ipairs(paths) do
    if path == current then
      at = i
    end
    labels[i] = path:match("^tilesets/(.*)$") or path
  end
  return ui.row(BAR, {
    #paths > 0 and ui.dropdown(at, labels, { id = "tileset", width = 0, grow = 1, placeholder = "The chosen grid's tileset",
      tooltip = "The tileset that the palette shows", onChange = function(choice)
        tile.setPaletteTileset(paths[choice])
      end }) or ui.text("The project has no tileset", { style = STYLES.note, grow = 1, width = 0 }),
    ui.button({ ui.icon("fileImage"), " New tileset" }, { id = "newTileset", disabled = project.folder() == "",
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
  category = "Tiles",
  open = "onlr.showTilesets",
  redrawOn = { "onlr.tile", "onlr.chosen", "onlr.changed", "onlr.opened", "onlr.closed", "onlr.disk", "onlr.saved" },
  create = TilesetBar.create,
  -- Save, and Discard when it closes still unsaved, as a node view's (DESIGN 13.6)
  save = function(self)
    if self.shown and not project.saveFile(self.shown) then
      return nil, self.shown .. " is not saved"
    end
    return true
  end,
  destroy = function(self)
    local file = self.shown and project.file(self.shown)
    if self.panel.unsaved and file and file.dirty then
      project.discard(self.shown)
    end
  end,
  view = function(self, surface)
    self.scale = surface.scale
    return TilesetBar.view(self)
  end,
  saveState = function(self)
    return { newTileset = ui.rect(self.panel, "newTileset"), tileset = ui.rect(self.panel, "tileset") }
  end,
}))

-- The inspector's part

-- The properties that the packages read, which Add property offers first (DESIGN 11.7, 11.18).
local SUGGESTED = {
  { name = "collidable", value = true, label = "collidable: on or off", tooltip = "bump.body and physics.collider make the tile solid, and astar.finder goes round it" },
  { name = "cost", value = 1, label = "cost: a number", tooltip = "astar.finder's cost of a step into the tile" },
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

-- The rows of the tiles' properties, each its name, its value by its kind and a button that takes it away, and Add property, which
-- offers the ones that the packages read first. set(fn, label) changes the properties of every chosen tile.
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
    tooltip = "collidable and cost are what bump, physics and astar read; a script reads any with grid:getProperties",
    onChange = function(choice)
      local add = adds[choice]
      set(function(p)
        p[add.name or freeName(p, "property")] = add.value
      end, "Add property")
    end })
  out[#out + 1] = ui.section("Properties", { id = id .. ":props", icon = "fileData", fold = false }, rows)
end

local function card(title, icon, children)
  return ui.section(title, { id = "tile:" .. title, icon = icon, fold = false }, children)
end

local function numberRow(id, label, value, min, onSubmit, tooltip)
  return ui.property(label, { tooltip = tooltip }, {
    ui.number(value, { id = id, width = 110, min = min, step = 1, unit = "px", onSubmit = onSubmit }),
  })
end

-- Changes the properties of each chosen tile of a tileset, as one change: fn gets each tile's properties, made when it has none, and an
-- entry with nothing left goes, so the file lists only the tiles that have something of their own (DESIGN 11.7).
local function setter(path, ids)
  return function(fn, label)
    tile.editTileset(path, label, function(data)
      data.tiles = type(data.tiles) == "table" and data.tiles or {}
      for _, n in ipairs(ids) do
        local entry = tile.entry(data, n)
        if not entry then
          entry = { tile = n }
          data.tiles[#data.tiles + 1] = entry
        end
        entry.properties = type(entry.properties) == "table" and entry.properties or {}
        fn(entry.properties)
        if next(entry.properties) == nil then
          entry.properties = nil
        end
      end
      for i = #data.tiles, 1, -1 do
        if not data.tiles[i].properties and not data.tiles[i].animation then
          table.remove(data.tiles, i)
        end
      end
      table.sort(data.tiles, function(a, b)
        return (a.tile or 0) < (b.tile or 0)
      end)
    end)
  end
end

---Fills the inspector for a tileset: its image and its tiles' size, and, when it is the palette's tileset, the properties of
---the tiles chosen in the palette, which a change sets on each of them (DESIGN 13.10).
---@param out ui.Element[]
---@param inspector onlr.editor.Inspector
---@param path string?
function part.inspect(out, inspector, path)
  path = path or tile.paletteTileset()
  if not path then
    out[#out + 1] = ui.text("Choose a tileset, or make one in the Tile workspace, to edit its image and tile properties.",
      { style = STYLES.note, wrap = true })
    return
  end
  local file = project.file(path)
  local data = file and file.data
  if not data then
    out[#out + 1] = ui.notice("error", file and file.error or (path .. " cannot be read."))
    return
  end
  local function setField(key, label)
    return function(value)
      tile.editTileset(path, label, function(t)
        t[key] = (key == "margin" or key == "spacing") and value == 0 and nil or value
      end, key)
    end
  end
  local function resizeField(key, label)
    return function(value)
      tile.resizeTileset(path, key, value, label)
    end
  end
  local known = type(data.image) ~= "string" or data.image == "" or fs.info(project.folder() .. data.image) ~= nil
  local setImage = setField("image", "Change image")
  if inspector and inspector.drops then
    local endings = {}
    for ending in fields.PATTERNS.image:gmatch("[^;]+") do
      endings[#endings + 1] = ending
    end
    inspector.drops[#inspector.drops + 1] = { id = "tile:image", type = "file-list", extensions = endings, set = setImage }
  end
  local ts, why = tile.tileset(path)
  out[#out + 1] = ui.text(path:match("([^/]*)%.lua$") or path, { style = STYLES.title })
  local tileW = tonumber(data.tileWidth) or 16
  local tileH = tonumber(data.tileHeight) or 16
  local tileSizeLinked = inspector and inspector.links and inspector.links["tile:size"] == true
  out[#out + 1] = card("Tileset", "fileImage", {
    ui.property("Image", { tooltip = "The picture whose tiles the grids draw" }, {
      fields.reference(inspector.panel, "tile:image", data.image, { kind = "image", none = false, valid = known, set = setImage }),
    }),
    ui.property("Tile size", { tooltip = "A tile's width and height in pixels, which is a grid's cell's" }, {
      ui.row({ gap = 4, grow = 1, align = "center" }, {
        ui.number(tileW, { id = "tile:tileWidth", grow = 1, min = 1, step = 1, unit = "px",
          tooltip = "A tile's width in the image, which is a grid's cell's", onSubmit = function(value)
            if tileSizeLinked then
              local newH = fields.scalePartner(tileW, tileH, value, 1, true)
              tile.resizeTileset(path, { tileWidth = value, tileHeight = newH }, nil, "Change tile size")
            else
              tile.resizeTileset(path, "tileWidth", value, "Change tile width")
            end
          end }),
        ui.text("\u{00d7}", {}),
        ui.number(tileH, { id = "tile:tileHeight", grow = 1, min = 1, step = 1, unit = "px",
          tooltip = "A tile's height in the image, which is a grid's cell's", onSubmit = function(value)
            if tileSizeLinked then
              local newW = fields.scalePartner(tileH, tileW, value, 1, true)
              tile.resizeTileset(path, { tileWidth = newW, tileHeight = value }, nil, "Change tile size")
            else
              tile.resizeTileset(path, "tileHeight", value, "Change tile height")
            end
          end }),
        fields.linkButton("tile:sizeLink", tileSizeLinked, function()
          if inspector then
            inspector.links = inspector.links or {}
            inspector.links["tile:size"] = not tileSizeLinked
            inspector.panel:redraw()
          end
        end),
      }),
    }),
    numberRow("tile:margin", "Margin", tonumber(data.margin) or 0, 0, resizeField("margin", "Change margin"), "The pixels around the tiles, at the image's edges"),
    numberRow("tile:spacing", "Spacing", tonumber(data.spacing) or 0, 0, resizeField("spacing", "Change spacing"), "The pixels between the tiles"),
    ts and ui.property("Tiles", nil, { ui.text(("%d, in %d columns"):format(ts.count, ts.columns), { style = STYLES.note }) })
      or ui.notice("warning", tostring(why)),
  })
  if path ~= tile.paletteTileset() then
    out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
      ui.text("Another tileset is in the palette.", { style = STYLES.note, grow = 1, wrap = true }),
      ui.button("Show in palette", { id = "tile:showInPalette", tooltip = "Show this tileset in the Tile workspace's palette", onClick = function()
        require("shared").openFile(path)
      end }),
    })
    return
  end
  local ids = tile.chosenTiles()
  if #ids == 0 then
    out[#out + 1] = ui.text("Choose tiles in the palette to give them properties, such as collidable and cost.", { style = STYLES.note, wrap = true })
    return
  end
  out[#out + 1] = ui.text(#ids == 1 and ("Tile %d"):format(ids[1]) or ("%d tiles"):format(#ids), { style = STYLES.title })
  -- the properties of the first tile, which a change sets on every chosen tile
  local first = tile.entry(data, ids[1])
  local props = first and first.properties or {}
  local differ = false
  for i = 2, #ids do
    local other = tile.entry(data, ids[i])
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
  propertyRows(out, "tile:tiles", props, setter(path, ids))
  if first and type(first.animation) == "table" and #first.animation > 0 then
    out[#out + 1] = ui.text(("Animation: %d frames, which the tileset's file lists"):format(#first.animation), { style = STYLES.note })
  end
end

return part
