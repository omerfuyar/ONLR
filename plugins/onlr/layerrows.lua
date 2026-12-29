-- The project's layers in the panels (DESIGN 7.2): the sections of Project settings that hold their names and which of them meet (DESIGN
-- 13.2), and the dropdown of them that a property whose pick is "layer" is in the inspector (DESIGN 13.4).

local ui = require("ui")
local format = require("format")
local project = require("project")
local fields = require("fields")
local layers = require("projectlayers")

local STYLES = ui.styles()
local CELL = 22 -- the width of a grid's column, which holds a box or a number of two digits
local NUMBER = 24 -- the width of a layer's number, with the room between it and the name

local layerrows = {}

---The control of a text whose pick is "layer" (DESIGN 6.2): a dropdown of the project's layers, which shows its layer. One that the manifest
---does not declare, which stops the game, stands first, in red.
---@param id string
---@param value string? the layer, or nil when the chosen nodes' differ
---@param set fun(layer: string)
---@param none boolean? whether None stands in it, an empty text, as for a property whose default is empty
---@return ui.Element
function layerrows.pick(id, value, set, none)
  local names, labels = project.layerNames(), {}
  if none then
    table.insert(names, 1, "")
  end
  local selected = 0
  for i, name in ipairs(names) do
    if name == value then
      selected = i
    end
  end
  local unknown = value ~= nil and selected == 0
  if unknown then
    table.insert(names, 1, value)
    selected = 1
  end
  for i, name in ipairs(names) do
    labels[i] = name == "" and "None" or name
  end
  return ui.dropdown(selected, labels, { id = id, grow = 1, color = unknown and "error" or nil,
    tooltip = value == nil and "Selected nodes differ. Choose a layer"
      or unknown and (value == "" and "Choose a layer" or ("The project has no layer named %s. Choose one, or add it in Project settings"):format(value))
      or "Choose a layer. Project settings holds the project's layers",
    onChange = function(i)
      set(names[i])
    end })
end

-- Whether anything of the project uses layers: its manifest names some, a package reads which of them meet, or a component has one.
local function inUse()
  local manifest = project.manifest()
  if manifest and manifest.layers ~= nil or project.layerMatrices()[1] then
    return true
  end
  local function picks(decl)
    if decl.options and decl.options.pick == "layer" or decl.item and picks(decl.item) then
      return true
    end
    for _, field in ipairs(decl.fields or {}) do
      if picks(field) then
        return true
      end
    end
    return false
  end
  for _, name in ipairs(project.typeNames()) do
    local info = project.typeInfo(name)
    for _, decl in ipairs(info and info.properties or {}) do
      if picks(decl) then
        return true
      end
    end
  end
  return false
end

-- A row for a layer's name, and a line below it that says what is wrong with the name while it is typed. Return and leaving the field give
-- a name that can be; another keeps the typing at Return, and is dropped when the user leaves it.
---@param self onlr.editor.Settings
---@param out ui.Child[]
---@param number integer
---@param id string
---@param name string? nil for a new layer
---@param field table what the field shows besides, such as its tooltip
---@param set fun(name: string): boolean, string?
---@param remove ui.Element
local function nameRow(self, out, number, id, name, field, set, remove)
  local typed = ui.focus(self.panel) == id and self.typedLayer or nil
  local problem = typed and typed.id == id and (typed.refused or layers.problem(typed.text, name)) or nil
  field.id, field.grow, field.valid = id, 1, problem == nil
  field.onChange = function(text)
    self.typedLayer = { id = id, text = text }
  end
  field.onSubmit = function(text)
    local ok, why = set(text)
    self.typedLayer = not ok and { id = id, text = text, refused = why } or nil
    self.panel:redraw()
    return ok
  end
  field.onCancel = function()
    self.typedLayer, self.newLayer = nil, nil
    self.panel:redraw()
  end
  out[#out + 1] = ui.row({ align = "center" }, {
    ui.text(tostring(number), { width = NUMBER, color = "textDim" }),
    ui.field(name or "", field),
    ui.space({ width = 6, grow = 0 }),
    remove,
  })
  if problem then
    out[#out + 1] = ui.notice("error", problem)
  end
end

-- The names of the project's layers, each with ×, which is dimmed while a node uses the layer, and + for one more.
---@param self onlr.editor.Settings
---@param names string[]
---@return ui.Element
local function namesSection(self, names)
  local rows = {}
  for i, name in ipairs(names) do
    local id = "layer:" .. i
    local kept = name == layers.DEFAULT
    local why = kept and "New components start on it" or project.whyLayerStays(name)
    nameRow(self, rows, i, id, name, { disabled = kept or nil,
      tooltip = kept and "New components start on it, so it keeps its name" or "Press Enter to rename it in every node" },
      function(new)
        return project.renameLayer(name, new)
      end, fields.listButton(id .. ":remove", "\u{00D7}", why or "Remove", function()
        project.removeLayer(name)
      end, why ~= nil))
  end
  -- a row that another project's settings had open is none of this one's
  local adding = self.newLayer == project.folder()
  if adding then
    nameRow(self, rows, #names + 1, "layer:new", nil, { placeholder = "Name", tooltip = "Press Enter to add it" }, function(new)
      local ok, why = project.addLayer(new)
      if ok then
        self.newLayer = nil
      end
      return ok, why
    end, fields.listButton("layer:new:remove", "\u{00D7}", "Do not add it", function()
      self.typedLayer, self.newLayer = nil, nil
      self.panel:redraw()
    end))
  end
  local full = #names >= layers.MAX
  rows[#rows + 1] = ui.row({ gap = 6 }, { ui.space(), fields.listButton("layer:add", "+",
    full and ("A project has at most %d layers"):format(layers.MAX) or "Add a layer", function()
      self.newLayer = project.folder()
      self.panel:redraw()
      ui.edit(self.panel, "layer:new")
    end, full or adding) })
  return ui.section("Layers", { id = "layers" }, rows)
end

-- A grid of a matrix: a row and a column for each layer, by their numbers, and a box where they cross, ticked while the two meet, whose
-- tooltip says which two and what they do. Of a symmetric one each pair has one box, so the last layer's column comes first and the rows
-- end at the layer itself.
---@param matrix onlr.PackageMatrix
---@param names string[]
---@return ui.Element
local function grid(matrix, names)
  local count, symmetric = #names, matrix.symmetric == true
  local columns = {}
  for i = 1, count do
    columns[i] = symmetric and count + 1 - i or i
  end
  local function row(number, name, cells)
    local children = { ui.text(number, { width = NUMBER, color = "textDim" }), ui.text(name, { grow = 1 }), ui.space({ width = NUMBER, grow = 0 }) }
    for i = 1, count do
      children[#children + 1] = cells(columns[i]) or ui.space({ width = CELL, grow = 0 })
    end
    return ui.row({ align = "center" }, children)
  end
  local rows = { row("", "", function(column)
    return ui.text(tostring(column), { width = CELL, color = "textDim" })
  end) }
  for i, name in ipairs(names) do
    rows[#rows + 1] = row(tostring(i), name, function(column)
      local other = names[column]
      if symmetric and column < i then
        return nil
      end
      local on = project.layersMeet(matrix.name, name, other)
      local what = on and matrix.on or not on and matrix.off or "%s and %s"
      local two = { name, other }
      return ui.toggle(on, { id = ("%s:%d:%d"):format(matrix.name, i, column), width = CELL,
        tooltip = (what:gsub("%%s", function()
          return table.remove(two, 1)
        end)),
        onChange = function(new)
          project.setLayersMeet(matrix.name, name, other, new)
        end })
    end)
  end
  local title = format.words(matrix.name)
  if matrix.rows and matrix.columns and not symmetric then
    title = ("%s (%s \u{2193}  %s \u{2192})"):format(title, matrix.rows, matrix.columns)
  end
  return ui.section(title, { id = matrix.name }, { ui.scroll({ id = matrix.name .. ":grid", horizontal = true }, rows) })
end

---The sections of Project settings on layers (DESIGN 13.2): their names, and a grid for each matrix that a package of the project reads, such
---as Collisions with physics or bump. A project that uses no layers has none.
---@param self onlr.editor.Settings
---@param out ui.Element[]
function layerrows.sections(self, out)
  if not inUse() then
    return
  end
  local names = project.layerNames()
  out[#out + 1] = namesSection(self, names)
  for _, matrix in ipairs(project.layerMatrices()) do
    out[#out + 1] = grid(matrix, names)
  end
end

return layerrows
