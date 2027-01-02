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
local shared = require("shared")

local STYLES = ui.styles()

local part = { functions = {} }

-- The functions of the tools and the stamp, which the Tiles bar's keys and the node view's call (DESIGN 13.10)
for _, t in ipairs(tile.TOOLS) do
  part.functions["tile" .. t.label] = { sig = "void()", doc = t.label .. " tool, for painting tiles", fn = function()
    tile.setTool(t.id)
  end }
end
part.functions.flipStampX = { sig = "void()", doc = "Flip the stamp left to right", fn = function()
  tile.transformStamp("x")
end }
part.functions.flipStampY = { sig = "void()", doc = "Flip the stamp upside down", fn = function()
  tile.transformStamp("y")
end }
part.functions.turnStamp = { sig = "void()", doc = "Rotate the stamp 90 degrees clockwise", fn = function()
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
    tooltips[i], keys[i] = t.tooltip, "{onlr.tile" .. t.label .. "}"
    if t.id == tile.tool() then
      selected = i
    end
  end
  local stamp = tile.stamp()
  local grids = tile.chosenGrids()
  local note
  if #grids == 0 then
    note = "Select a node with onlr.grid to paint on it"
  elseif not stamp then
    note = "No stamp: choose tiles in the palette"
  elseif #grids == 1 then
    note = ("Stamp %d × %d on %s"):format(stamp.width, stamp.height, grids[1].node.name or "the grid")
  else
    note = ("Stamp %d × %d on %d grids"):format(stamp.width, stamp.height, #grids)
  end
  return fields.bar({
    ui.selector(selected, choices, {
      id = "tool", keys = keys, tooltips = tooltips,
      onChange = function(choice)
        tile.setTool(tile.TOOLS[choice].id)
      end,
    }),
    ui.button("Flip X", { id = "flipX", keys = "{onlr.flipStampX}", disabled = not stamp, tooltip = "Flip stamp horizontally", onClick = function()
      tile.transformStamp("x")
    end }),
    ui.button("Flip Y", { id = "flipY", keys = "{onlr.flipStampY}", disabled = not stamp, tooltip = "Flip stamp vertically", onClick = function()
      tile.transformStamp("y")
    end }),
    ui.button({ ui.icon("turn") }, { id = "turn", width = 28, keys = "{onlr.turnStamp}", disabled = not stamp, tooltip = "Rotate stamp 90 degrees clockwise", onClick = function()
      tile.transformStamp("turn")
    end }),
    ui.text(note, { id = "stamp", style = STYLES.note, width = 0, grow = 1 }),
  })
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1)
function TilesBar:testState()
  -- not read back; a test finds the tools here
  return { tool = ui.rect(self.panel, "tool") }
end

ecs.panel.registerType(ui.panelType({
  name = "tiletools",
  title = "Tiles",
  category = "Tiles",
  open = "onlr.showTileTools",
  redrawOn = { "onlr.tile", "onlr.tool", "onlr.chosen", "onlr.changed", "onlr.opened", "onlr.closed" },
  create = TilesBar.create, view = TilesBar.view, testState = TilesBar.testState,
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
local IMAGES = { "png", "jpg", "jpeg", "bmp", "tga", "aseprite", "ase" }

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
  local function image()
    return form.image ~= "" and form.image or nil
  end
  local function number(id, label, key, min)
    return ui.property(label, nil, {
      ui.number(tonumber(form[key]) or 0, { id = id, min = min, step = 1, unit = "px", onChange = function(value)
        form[key] = value
      end }),
    })
  end
  fields.form(panel, {
    anchor = anchor, width = 380, height = 290, edit = "name", heading = "New tileset", confirm = "Add",
    disabled = function()
      return not image()
    end,
    rows = function(redraw, submit)
      local chosen = image()
      return {
        ui.property("Image", nil, {
          fields.reference(panel, "image", form.image, { kind = "image", none = false, set = function(path)
            form.image = path
            redraw()
          end }),
        }),
        number("tileWidth", "Tile width", "tileWidth", 1),
        number("tileHeight", "Tile height", "tileHeight", 1),
        number("margin", "Margin", "margin", 0),
        number("spacing", "Spacing", "spacing", 0),
        ui.property("Name", nil, {
          ui.field(form.name or "", { id = "name", placeholder = chosen and chosen:match("([^/]*)%.[^.]*$") or "", onChange = function(text)
            form.name = text ~= "" and text or nil
          end, onSubmit = submit }),
        }),
      }
    end,
    submit = function()
      local chosen = image()
      local path = freeTileset(form.name or (chosen and chosen:match("([^/]*)%.[^.]*$")) or "tiles")
      local ok, message = project.newTileset(path, { image = chosen, tileWidth = form.tileWidth, tileHeight = form.tileHeight,
        margin = form.margin, spacing = form.spacing })
      if not ok then
        return message or "The tileset cannot be made."
      end
      tile.setPaletteTileset(path)
    end,
  })
end

local TilesetBar = {}
TilesetBar.__index = TilesetBar

function TilesetBar.create(panel)
  return setmetatable({ panel = panel }, TilesetBar)
end

function TilesetBar:view()
  local paths = fields.filesOfKind("tileset")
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
  return fields.bar({
    #paths > 0 and ui.dropdown(at, labels, { id = "tileset", width = 0, grow = 1, placeholder = "The selected grid's tileset",
      tooltip = "Tileset displayed in the palette", onChange = function(choice)
        tile.setPaletteTileset(paths[choice])
      end }) or ui.text(project.folder() == "" and "No project is open." or "The project has no tileset", { style = STYLES.note, grow = 1, width = 0 }),
    ui.button({ ui.icon("fileImage"), " New tileset" }, { id = "newTileset", disabled = project.folder() == "",
      tooltip = "Create a tileset from a project image", onClick = function()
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
  -- what a test reads of the bar, which no session keeps (OpenECS DESIGN 4.1)
  testState = function(self)
    return { newTileset = ui.rect(self.panel, "newTileset"), tileset = ui.rect(self.panel, "tileset") }
  end,
}))

-- The inspector's part

-- What Add property makes, after the properties that the project's packages read (DESIGN 11.2).
-- Collision is edited in the Collision card above rather than duplicated as a collidable property.
local KINDS = {
  { value = "", label = "A text" },
  { value = 0, label = "A number" },
  { value = false, label = "On or off" },
}
local KIND_WORDS = { string = "a text", number = "a number", boolean = "on or off" }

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
-- offers the ones that the packages read first. propsList holds each chosen tile's properties table, so differing values show empty
-- or as a mixed dash as the node inspector does (DESIGN 13.4, 13.10). set(fn, label) changes the properties of every chosen tile.
local function propertyRows(out, id, propsList, set)
  local all, names = {}, {}
  for _, props in ipairs(propsList) do
    for name in pairs(props) do
      if name ~= "collidable" and not all[name] then
        all[name] = true
        names[#names + 1] = name
      end
    end
  end
  table.sort(names)
  local rows = {}
  for _, name in ipairs(names) do
    local firstVal = propsList[1][name]
    local mixed, kind = false, nil
    for i = 1, #propsList do
      local v = propsList[i][name]
      if v ~= firstVal then
        mixed = true
      end
      if v ~= nil then
        local t = type(v)
        if kind == nil then
          kind = t
        elseif kind ~= t then
          kind = "string"
        end
      end
    end
    local control
    if kind == "boolean" then
      control = ui.toggle(not mixed and firstVal == true, {
        id = id .. ":v:" .. name, mixed = mixed,
        tooltip = (mixed and "Selected tiles differ. " or "") .. "Toggle on/off",
        onChange = function(on)
          set(function(p)
            p[name] = on
          end, "Set property")
        end,
      })
    elseif kind == "number" then
      control = ui.number(not mixed and firstVal or nil, {
        id = id .. ":v:" .. name, width = 110,
        tooltip = mixed and "Selected tiles differ. Type a number and press Enter to set all"
          or "Enter confirms, Up/Down steps, drag to scrub",
        onSubmit = function(n)
          set(function(p)
            p[name] = n
          end, "Set property")
        end,
      })
    else
      control = ui.field(not mixed and tostring(firstVal) or "", {
        id = id .. ":v:" .. name, width = 110,
        tooltip = mixed and "Selected tiles differ. Press Enter to set all" or "Press Enter to apply",
        onSubmit = function(text)
          set(function(p)
            p[name] = text
          end, "Set property")
        end,
      })
    end
    rows[#rows + 1] = ui.row({ gap = 6, align = "center" }, {
      ui.field(name, { id = id .. ":n:" .. name, width = 0, grow = 1, tooltip = "Property name",
        onSubmit = function(text)
          if text ~= "" and text ~= name and text ~= "collidable" then
            set(function(p)
              if p[name] ~= nil then
                p[text], p[name] = p[name], nil
              end
            end, "Rename property")
          end
        end }),
      control,
      ui.button("\u{00D7}", { id = id .. ":x:" .. name, width = 28, tooltip = "Remove property", onClick = function()
        set(function(p)
          p[name] = nil
        end, "Remove property")
      end }),
    })
  end
  local choices, adds, tooltip = {}, {}, "Scripts can read any property of a tile"
  for _, read in ipairs(project.declared("tileProperties")) do
    local word = KIND_WORDS[type(read.value)]
    if word and not all[read.name] then
      choices[#choices + 1], adds[#choices + 1] = ("%s: %s"):format(read.name, word), read
      tooltip = type(read.doc) == "string" and ("%s\n%s: %s"):format(tooltip, read.name, read.doc) or tooltip
    end
  end
  for _, k in ipairs(KINDS) do
    choices[#choices + 1], adds[#choices + 1] = k.label, { name = nil, value = k.value }
  end
  rows[#rows + 1] = ui.dropdown(0, choices, { id = id .. ":add", placeholder = "Add property", width = 200,
    tooltip = tooltip,
    onChange = function(choice)
      local add = adds[choice]
      local newName = add.name or freeName(all, "property")
      set(function(p)
        p[newName] = add.value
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
        if not data.tiles[i].properties and not data.tiles[i].animation and not data.tiles[i].shapes then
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
    out[#out + 1] = ui.text("Select or create a tileset to edit its settings and tile properties.",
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
    ui.property("Image", { tooltip = "Tileset source image" }, {
      fields.reference(inspector.panel, "tile:image", data.image, { kind = "image", none = false, valid = known, set = setImage }),
    }),
    ui.property("Tile size", { tooltip = "Tile width and height in pixels" }, {
      ui.row({ gap = 4, grow = 1, align = "center" }, {
        ui.number(tileW, { id = "tile:tileWidth", grow = 1, min = 1, step = 1, unit = "px",
          tooltip = "Tile width in pixels", onSubmit = function(value)
            if tileSizeLinked then
              local newH = fields.scalePartner(tileW, tileH, value, 1, true)
              tile.resizeTileset(path, { tileWidth = value, tileHeight = newH }, nil, "Change tile size")
            else
              tile.resizeTileset(path, "tileWidth", value, "Change tile width")
            end
          end }),
        ui.text("\u{00d7}", {}),
        ui.number(tileH, { id = "tile:tileHeight", grow = 1, min = 1, step = 1, unit = "px",
          tooltip = "Tile height in pixels", onSubmit = function(value)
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
    numberRow("tile:margin", "Margin", tonumber(data.margin) or 0, 0, resizeField("margin", "Change margin"), "Outer margin in pixels"),
    numberRow("tile:spacing", "Spacing", tonumber(data.spacing) or 0, 0, resizeField("spacing", "Change spacing"), "Spacing between tiles in pixels"),
    ts and ui.property("Tiles", nil, { ui.text(("%d, in %d columns"):format(ts.count, ts.columns), { style = STYLES.note }) })
      or ui.notice("warning", tostring(why)),
  })
  if path ~= tile.paletteTileset() then
    out[#out + 1] = ui.row({ gap = 6, align = "center" }, {
      ui.text("Another tileset is in the palette.", { style = STYLES.note, grow = 1, wrap = true }),
      ui.button("Show in palette", { id = "tile:showInPalette", tooltip = "Show this tileset in the Palette", onClick = function()
        shared.openFile(path)
      end }),
    })
    return
  end
  local ids = tile.chosenTiles()
  if #ids == 0 then
    out[#out + 1] = ui.text("Select tiles in the Palette to edit their properties.", { style = STYLES.note, wrap = true })
    return
  end
  out[#out + 1] = ui.text(#ids == 1 and ("Tile %d"):format(ids[1]) or ("%d tiles"):format(#ids), { style = STYLES.title })
  -- each chosen tile's properties, shown mixed where tiles differ and written to all chosen tiles on edit (DESIGN 13.4, 13.10)
  local first = tile.entry(data, ids[1])
  local propsList = {}
  for i = 1, #ids do
    local entry = tile.entry(data, ids[i])
    propsList[i] = entry and entry.properties or {}
  end
  -- Collision shape preset dropdown (DESIGN 11.7, 13.10)
  local presetLabels = {}
  for i, p in ipairs(tile.COLLISION_PRESETS) do
    presetLabels[i] = p.label
  end
  local chosenPreset = tile.collisionPreset(first, tileW, tileH)
  local collisionMixed = false
  for i = 2, #ids do
    if tile.collisionPreset(tile.entry(data, ids[i]), tileW, tileH) ~= chosenPreset then
      collisionMixed = true
      break
    end
  end
  local customShapes = not collisionMixed and chosenPreset == 0 and first and first.shapes or nil
  local collisionPlaceholder
  if collisionMixed then
    collisionPlaceholder = "Mixed"
  elseif customShapes then
    collisionPlaceholder = #customShapes == 1 and ("Custom (%s)"):format(customShapes[1].kind or "shape")
      or ("Custom (%d shapes)"):format(#customShapes)
  end
  local collisionRows = {
    ui.property("Shape", { tooltip = "The part of the tile that blocks bodies and paths" }, {
      ui.dropdown(collisionMixed and 0 or chosenPreset, presetLabels, {
        id = "tile:collision", placeholder = collisionPlaceholder, width = 0, grow = 1,
        tooltip = "Pick a collision shape preset (custom Tiled shapes stay until replaced)",
        onChange = function(choice)
          local preset = tile.COLLISION_PRESETS[choice]
          if preset then
            tile.setTileCollision(path, ids, preset.id)
          end
        end,
      }),
    }),
  }
  if customShapes then
    local kinds = {}
    for i, s in ipairs(customShapes) do
      kinds[i] = tostring(s.kind or "shape")
    end
    collisionRows[#collisionRows + 1] = ui.text(("Custom shapes (%s), edited in the tileset file or imported from Tiled."):format(
      table.concat(kinds, ", ")), { style = STYLES.note, wrap = true })
  end
  out[#out + 1] = ui.section("Collision", { id = "tile:tiles:collision", icon = "rect", fold = false }, collisionRows)
  propertyRows(out, "tile:tiles", propsList, setter(path, ids))
  -- Animation editor section (DESIGN 11.7, 13.10)
  local animRows = {}
  if #ids > 1 then
    local shown = {}
    for i = 1, math.min(#ids, 8) do
      shown[i] = tostring(ids[i])
    end
    local listText = table.concat(shown, ", ") .. (#ids > 8 and ", ..." or "")
    animRows[#animRows + 1] = ui.text(("%d tiles selected (%s)."):format(#ids, listText), { style = STYLES.note, wrap = true })
    if first and type(first.animation) == "table" and #first.animation > 0 then
      animRows[#animRows + 1] = ui.text(("Replaces Tile %d's current %d-frame animation."):format(ids[1], #first.animation), { style = STYLES.note, wrap = true })
    end
    animRows[#animRows + 1] = ui.button(("Animate on tile %d"):format(ids[1]), {
      id = "tile:anim:fromSelection",
      tooltip = ("Create an animation on tile %d from the %d selected tiles"):format(ids[1], #ids),
      onClick = function()
        tile.animateTiles(path, ids)
      end,
    })
  else
    local tileId = ids[1]
    local maxTile = ts and ts.count or 9999
    local frames = first and type(first.animation) == "table" and first.animation or {}
    local function copyFrames()
      local c = {}
      for i, f in ipairs(frames) do
        c[i] = { tile = f.tile, duration = f.duration }
      end
      return c
    end
    if #frames == 0 then
      animRows[#animRows + 1] = ui.text("No animation frames yet.", { style = STYLES.note })
    else
      local total = 0
      for _, f in ipairs(frames) do
        total = total + (tonumber(f.duration) or 0)
      end
      animRows[#animRows + 1] = ui.text(("%d %s, %.2fs total"):format(#frames, #frames == 1 and "frame" or "frames", total), { style = STYLES.note })
      local animListId = "tile:anim:" .. path .. ":" .. tileId
      local function moveFrame(fromIdx, toIdx, where)
        local dest = where == "after" and toIdx + 1 or toIdx
        if fromIdx < dest then
          dest = dest - 1
        end
        if dest == fromIdx or dest < 1 or dest > #frames then
          return
        end
        local nextFrames = copyFrames()
        local moved = table.remove(nextFrames, fromIdx)
        table.insert(nextFrames, dest, moved)
        tile.setTileAnimation(path, tileId, nextFrames, "Move animation frame")
      end
      for i, frame in ipairs(frames) do
        local rowChildren = {}
        if #frames > 1 then
          rowChildren[#rowChildren + 1] = ui.row({
            id = "tile:anim:drag:" .. i, padding = 2, tooltip = "Drag to reorder frame",
            onDrag = function()
              return "onlr.listItem", { listId = animListId, index = i }
            end,
          }, { ui.icon("onlr.grip", { color = "textDim" }) })
        end
        local thumb = tile.thumb(ts, tonumber(frame.tile) or 0, 20)
        if thumb then
          rowChildren[#rowChildren + 1] = ui.image(thumb, { width = 20, height = 20 })
        end
        rowChildren[#rowChildren + 1] = ui.number(tonumber(frame.tile) or 1, {
          id = "tile:anim:tile:" .. i, min = 1, max = maxTile, step = 1, width = 56,
          tooltip = "Frame tile number",
          onSubmit = function(n)
            local nextFrames = copyFrames()
            nextFrames[i].tile = math.max(1, math.min(maxTile, math.floor(n + 0.5)))
            tile.setTileAnimation(path, tileId, nextFrames, "Change animation frame")
          end,
        })
        rowChildren[#rowChildren + 1] = ui.number(tonumber(frame.duration) or tile.DEFAULT_FRAME_DURATION, {
          id = "tile:anim:dur:" .. i, min = 0.01, step = 0.01, unit = "s", width = 0, grow = 1,
          tooltip = "Frame duration in seconds",
          onSubmit = function(d)
            local nextFrames = copyFrames()
            nextFrames[i].duration = math.max(0.01, d)
            tile.setTileAnimation(path, tileId, nextFrames, "Change frame duration")
          end,
        })
        rowChildren[#rowChildren + 1] = ui.button("\u{00D7}", {
          id = "tile:anim:rm:" .. i, width = 24,
          tooltip = "Remove frame",
          onClick = function()
            local nextFrames = copyFrames()
            table.remove(nextFrames, i)
            tile.setTileAnimation(path, tileId, nextFrames, "Remove animation frame")
          end,
        })
        animRows[#animRows + 1] = ui.row({
          id = "tile:anim:row:" .. i, gap = 4, align = "center",
          dropBeside = #frames > 1,
          onDragOver = #frames > 1 and function(dataType, value, _, _, where)
            return dataType == "onlr.listItem" and type(value) == "table" and value.listId == animListId
              and value.index ~= i and value.index ~= (where == "before" and i - 1 or i + 1)
          end or nil,
          onDrop = #frames > 1 and function(_, value, _, _, where)
            if type(value) == "table" and value.listId == animListId then
              moveFrame(value.index, i, where)
            end
          end or nil,
          onMenu = #frames > 1 and function()
            inspector.panel:openMenu({
              { label = "Move up", enabled = i > 1, onClick = function() moveFrame(i, i - 1, "before") end },
              { label = "Move down", enabled = i < #frames, onClick = function() moveFrame(i, i + 1, "after") end },
            })
          end or nil,
        }, rowChildren)
      end
    end
    local picking = tile.pickingAnimation()
    local isPicking = picking ~= nil and picking.path == path and picking.tile == tileId
    local actions = {
      ui.button("+ Add frame", {
        id = "tile:anim:add",
        tooltip = "Append a frame (defaults to the next tile in the sheet)",
        onClick = function()
          tile.addAnimationFrame(path, tileId)
        end,
      }),
      ui.button(isPicking and "Done picking" or "Pick frames", {
        id = "tile:anim:pick",
        color = isPicking and "accent" or nil,
        tooltip = isPicking and "Stop picking frames from the Palette (Esc)" or "Click tiles in the Palette to append animation frames",
        onClick = function()
          if isPicking then
            tile.setPickingAnimation(nil)
          else
            tile.setPickingAnimation(path, tileId)
          end
        end,
      }),
    }
    if #frames > 0 then
      actions[#actions + 1] = ui.button("Clear", {
        id = "tile:anim:clear",
        tooltip = "Remove all animation frames from this tile",
        onClick = function()
          tile.setTileAnimation(path, tileId, nil, "Clear tile animation")
        end,
      })
    end
    animRows[#animRows + 1] = ui.row({ gap = 6, align = "center", wrap = true }, actions)
    if isPicking then
      animRows[#animRows + 1] = ui.text("Click tiles in Palette to add frames (Esc to finish).", { style = STYLES.note, wrap = true })
    end
  end
  out[#out + 1] = ui.section("Animation", { id = "tile:tiles:animation", icon = "play", fold = false }, animRows)
end

return part
