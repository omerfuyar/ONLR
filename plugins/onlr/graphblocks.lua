-- The graph panel's block builder, call-pin refresher and shader block preview pictures (DESIGN 6.8, 13.9).

local ui = require("ui")
local draw = require("draw")
local ffi = require("ffi")
local buffer = require("string.buffer")
local format = require("format")
local project = require("project")
local calls = require("calls")
local runners = require("runners")
local console = require("console")
local shared = require("shared")
local model = require("graphmodel")
local sidebar = require("graphsidebar")

local STYLES = ui.styles()
local wires = model.wires
local gblocks = {}

-- A clear square, which keeps a block's picture's place until the preview sends it.
local blank
local function blankPicture()
  blank = blank or draw.newImage(1, 1, "")
  return blank
end

-- The properties that a property's block may name: the graph's own, or, when a wire gives it another component, that component's type's,
-- as the preview answered them (DESIGN 6.8).
local function propertiesOf(data, kinds, block)
  local other = block.inputs and block.inputs.component
  if not other then
    return data.properties or {}
  end
  local from, output = wires.parse(other)
  local typeName = from and kinds[from] and kinds[from].outputs[output]
  local info = typeName and project.typeInfo(typeName)
  return info and info.properties or {}
end

---@param self onlr.editor.Graph
function gblocks.pinRow(self, data, kind, types, kinds, block, t, side, pin)
  local id = model.pinId(block.id, side, pin and pin.name or nil)
  local isFlow = side == "flow" or side == "flowIn"
  local known = kinds[block.id] and kinds[block.id][side == "in" and "inputs" or "outputs"]
  local pinKind = not isFlow and known and known[pin.name] or (pin and pin.kind) or "any"
  local wired = side == "in" and block.inputs and block.inputs[pin.name] ~= nil
  -- a call's pin says what it is, as its function's annotations do
  local doc = not isFlow and model.pinDoc(self.liveCalls and self.liveCalls[block.id], side, pin.name) or nil
  local element = ui.pin(id, {
    side = (side == "in" or side == "flowIn") and "in" or "out",
    shape = isFlow and "triangle" or "dot",
    color = isFlow and model.FLOW or model.kindColor(pinKind),
    tooltip = isFlow and "Execution flow; drag to connect to another block" or (pin.name .. ": " .. pinKind .. (doc and "\n" .. doc or "")),
    onDrag = function()
      return model.PIN, id
    end,
    -- a pin that cannot take the wire says why by the pointer (OpenECS-std's onDragOver), as the console says after a drop
    onDragOver = function(dataType, value)
      if dataType ~= model.PIN then
        return false
      end
      local can, why = model.canJoin(data, kind, types, value, id)
      if not can then
        return false, why and (why:sub(1, 1):upper() .. why:sub(2)) or nil
      end
      return true
    end,
    onDrop = function(_, value)
      self:change("Wire", function(d)
        model.join(d, value, id)
      end)
    end,
    -- a right click takes its wires off (DESIGN 13.9)
    onMenu = function()
      self:change("Unwire", function(d)
        model.unwire(d, id)
      end)
    end,
  })
  if side == "flowIn" then
    return ui.row({ gap = 6, align = "center" }, { element, ui.space({ grow = 1 }) })
  elseif side == "in" then
    -- a property's declaration, the graph's own, or that of the component that a wire gives the block
    local function declOf(one)
      for _, p in ipairs(propertiesOf(data, kinds, one)) do
        if one.values and p.name == one.values.name then
          return p
        end
      end
    end
    -- a curve's range is in the block's values beside it, curveRange (DESIGN 13.9)
    local rangeKey = pin.name .. "Range"
    local rawValue = block.values and block.values[pin.name]
    if rawValue == nil then
      rawValue = pin.default
    end
    local field = not wired and sidebar.valueField(block.id .. ":value:" .. pin.name, pinKind == "any" and "number" or pinKind,
      rawValue, function(value)
        self:change("Change " .. pin.name, function(d)
          local b = model.blockOf(d, block.id)
          if b then
            b.values = b.values or {}
            b.values[pin.name] = value
          end
        end, block.id .. "." .. pin.name)
      end, nil, pin.choices or model.wordsFor(data, types, block, pin, declOf), block.values and block.values[rangeKey], function(min, max, points)
        self:change("Change " .. pin.name .. "'s range", function(d)
          local b = model.blockOf(d, block.id)
          if b then
            b.values = b.values or {}
            b.values[rangeKey], b.values[pin.name] = { min = min, max = max }, points
          end
        end)
      end) or nil
    -- a node, or a component, that no wire gives is the component's own (DESIGN 6.8); an input that its type gives when no wire
    -- feeds it, as a pattern's UV, names what it is
    -- a fixed input, as a Value block's, is only its field: no wire feeds it (blocks/value.lua)
    if pin.fixed then
      return ui.row({ gap = 6, align = "center" }, { field or false })
    elseif not wired and pin.givenLabel then
      field = ui.text(pin.givenLabel, { style = STYLES.note })
    elseif not wired and not field and (pinKind == "node" or pinKind == "onlr.Component") then
      field = ui.text("its own", { style = STYLES.note })
    end
    return ui.row({ gap = 6, align = "center" }, { element, ui.text(pin.name), field or false })
  end
  return ui.row({ gap = 6, align = "center" }, { ui.space({ grow = 1 }), ui.text(pin and pin.name or ""), element })
end

-- Gives each call's block of the open graph and its functions its function's pins as the annotations give them now, as one change that
-- can be undone, whose wires to pins that are gone drop, and says in the console which blocks changed; a block whose function
-- is gone is red, with why (DESIGN 6.8, 13.9). A block takes them when its graph opens and when its function changes since then, so
-- one whose new pins Undo took away keeps the old ones when a file is saved.
---@param self onlr.editor.Graph
function gblocks.refreshCalls(self)
  local data, kind, types = self:graph()
  if not data then
    return
  end
  ---@cast types table
  self.followed = self.file
  local uses = {}
  for _, holder in ipairs(model.holders(data)) do
    for _, block in ipairs(holder.blocks or {}) do
      uses[#uses + 1] = block.type == "call.function" and block or nil
    end
  end
  self.gone, self.liveCalls = {}, {}
  if not uses[1] then
    return
  end
  local ok, entries = pcall(calls.entries, kind)
  if not ok then
    return
  end
  local byKey = {}
  for _, entry in ipairs(entries) do
    byKey[model.callKey(entry.call)] = byKey[model.callKey(entry.call)] or entry.call
  end
  local changed, any = {}, false
  local seen = self.seenCalls or {}
  self.seenCalls = seen
  for _, block in ipairs(uses) do
    local now = byKey[model.callKey(block.call)]
    local kept = now and model.kept(now)
    -- what only the editor shows of the call, its doc and its file's line, for the block's tooltip and Go to Function
    self.liveCalls[block.id] = now
    if not now then
      self.gone[block.id] = ("%s is no longer a function that a graph can call: its annotations, or its file, are gone")
        :format(tostring(type(block.call) == "table" and block.call.label))
    elseif not format.same(kept, block.call) and not format.same(kept, seen[block.id]) then
      changed[block.id] = now
      any = true
    end
    seen[block.id] = kept
  end
  if not any then
    return
  end
  local said = {}
  self:change("Refresh Calls", function(d)
    for _, holder in ipairs(model.holders(d)) do
      for _, b in ipairs(holder.blocks or {}) do
        if changed[b.id] then
          b.call = model.kept(changed[b.id])
          -- a form that the function no longer has is its first again
          local formOk = false
          for _, f in ipairs(type(b.call.forms) == "table" and b.call.forms or {}) do
            formOk = formOk or (b.values and b.values.form == f.label)
          end
          if b.values and not formOk then
            b.values.form = nil
          end
          said[#said + 1] = { id = b.id, label = b.call.label, dropped = model.dropStale(holder, b, types) }
        end
      end
    end
  end)
  for _, s in ipairs(said) do
    console.add(("%s: %s changed, and its block %s takes its new pins%s"):format(self.file, s.label, s.id,
      s.dropped[1] and ("; the wires of " .. table.concat(s.dropped, ", ") .. " were taken off") or ""), "info", nil, "onlr")
  end
end

---Whether a block's picture is folded: as its eye left it, else when its value is the same for every pixel, as Time's, whose
---picture would be one colour (DESIGN 13.9).
---@param self onlr.editor.Graph
function gblocks.isFolded(self, data, types, block)
  if self.folded[block.id] ~= nil then
    return self.folded[block.id]
  end
  return not model.varies(data, types, model.blocksById(data), block, {})
end

-- A block of the board: its title in its family's colour, the flow into it, its inputs with their fields, and its outputs.
---@param self onlr.editor.Graph
function gblocks.blockElement(self, data, kind, types, kinds, block)
  local t = wires.typeOf(types, block)
  local rows = {}
  if not t then
    rows[1] = ui.notice("error", "The engine has no type " .. tostring(block.type) .. ".", { width = 180 })
    return ui.block({ id = block.id, x = block.x or 0, y = block.y or 0, title = tostring(block.type), color = model.familyColor(nil) }, rows)
  end
  if t.flowIn then
    rows[#rows + 1] = self:pinRow(data, kind, types, kinds, block, t, "flowIn", nil)
  end
  for _, name in ipairs(t.flowOuts or {}) do
    rows[#rows + 1] = self:pinRow(data, kind, types, kinds, block, t, "flow", { name = name })
  end
  -- its options: values that no pin carries, a choice as a dropdown and else a field of its kind, such as Message's name (DESIGN 13.9)
  for _, option in ipairs(t.options or {}) do
    local value = block.values and block.values[option.name]
    if value == nil then
      value = option.default -- what the engine builds with while the block holds none
    end
    local function set(new)
      self:change("Change " .. option.name, function(d)
        local b = model.blockOf(d, block.id)
        if b then
          b.values = b.values or {}
          b.values[option.name] = new
          -- an option that gives the block's pins, as an expression's text: the wires and values of pins that it no longer
          -- gives go, on the block and on the blocks that its outputs fed (DESIGN 13.9)
          if t.pinsOf then
            model.dropStale(d, b, types)
          end
        end
      end, block.id .. "." .. option.name)
    end
    local id = block.id .. ":option:" .. option.name
    local control
    -- an option of a component type, as Get Component's, opens a menu of the project's types by where each comes from, as Add
    -- component's (DESIGN 13.9)
    local choices = option.choices
    if option.types then
      control = ui.dropdown(value and value ~= "" and 1 or 0, { value or "" }, { id = id, width = 120, placeholder = "Type",
        tooltip = value and value ~= "" and ("Component type: " .. value) or "Component type", onOpen = function(x, y)
          self.panel:openMenuAt(shared.componentMenu(project.typeNames(), set), x, y)
        end })
    elseif type(choices) == "table" then
      local selected = 0
      for i, choice in ipairs(choices) do
        if choice == value then
          selected = i
        end
      end
      control = ui.dropdown(selected, choices, { id = id, width = 120, placeholder = option.types and "Type" or nil,
        onChange = function(i)
          set(choices[i])
        end })
    else
      control = sidebar.valueField(id, option.kind or "string", value, set, t.pinsOf and 180 or 120)
    end
    rows[#rows + 1] = ui.row({ gap = 6, align = "center" }, { ui.text(option.name), control or false })
  end
  for _, input in ipairs(t.inputs or {}) do
    rows[#rows + 1] = self:pinRow(data, kind, types, kinds, block, t, "in", input)
  end
  -- a block that gets a property names it in a dropdown of the graph's properties, or, when a wire gives it another component, of
  -- that component's type's, whose kind it keeps, as the engine knows no other type's properties (DESIGN 6.8)
  if t.property then
    local names, decls, selected = {}, {}, 0
    local other = block.inputs and block.inputs.component
    for _, p in ipairs(propertiesOf(data, kinds, block)) do
      names[#names + 1] = p.name
      decls[#names] = p
      if block.values and p.name == block.values.name then
        selected = #names
      end
    end
    rows[#rows + 1] = ui.dropdown(selected, names, { id = block.id .. ":property", width = 120, placeholder = "Property",
      onChange = function(i)
        self:change("Change Property", function(d)
          local b = model.blockOf(d, block.id)
          if b then
            b.values = b.values or {}
            b.values.name = names[i]
            b.values.kind = other and decls[i].kind or nil
            -- a choice is set to one of its words, its default at first
            local words = block.type == "property.set" and wires.choices(decls[i])
            if words and (b.values.value == nil or wires.strange(decls[i], { values = b.values })) then
              b.values.value = model.shownDefault(decls[i])
            end
          end
        end)
      end })
    -- a property of the graph's own shows its default under its name on Get Property, as the properties' list does, and either edits it (DESIGN 13.9)
    local index = block.type == "property.get" and not other and block.values and block.values.name
    for i, p in ipairs(index and data.properties or {}) do
      if p.name == index then
        rows[#rows + 1] = self:defaultField(i, p, block.id .. ":default", 160) or false
      end
    end
  end
  for _, output in ipairs(t.outputs or {}) do
    rows[#rows + 1] = self:pinRow(data, kind, types, kinds, block, t, "out", output)
  end
  -- an ira-shader's block shows a picture of its value as wide as the block, which the eye at its title's end hides (DESIGN 13.9); until
  -- the preview sends it, a blank square of the same size keeps its place
  if kind == "shader" then
    local folded = self:isFolded(data, types, block)
    if not folded then
      rows[#rows + 1] = ui.image(self.pictures[block.id] or blankPicture(), { id = block.id .. ":picture", fill = true })
    end
    rows[#rows + 1] = ui.button({ ui.icon(folded and "eyeClosed" or "eye") }, { id = block.id .. ":fold", slot = "title",
      tooltip = folded and "Show preview" or "Hide preview",
      onClick = function()
        self.folded[block.id] = not folded
        self.panel:redraw()
      end })
  end
  -- a block that the graph's error names is red, with the error as its tooltip (DESIGN 13.9)
  -- a problem inside a function's use names the use, then the block, c4k8wd_b3x9mz: shown on each of them (DESIGN 6.8)
  local problem = self.problem and self.problem.block
    and ("_" .. self.problem.block .. "_"):find("_" .. block.id .. "_", 1, true) and self.problem.message
    or self.gone and self.gone[block.id]
  local warning = not problem and self.warnings and self.warnings[block.id]
  -- a Message of a package's message says when it is sent, as its entry in the list does (DESIGN 6.8, 13.9)
  local doc = (self.liveCalls and self.liveCalls[block.id] or {}).doc
  if block.type == "event.message" and block.values and block.values.name then
    doc = self:messageDocs()[block.values.name]
  end
  return ui.block({ id = block.id, x = block.x or 0, y = block.y or 0, title = t.label or block.type,
    color = problem and "error" or warning and "warning" or model.familyColor(t.family),
    tooltip = problem or warning and ("%s\n%s"):format(warning, doc or t.doc or "") or doc or t.doc or nil }, rows)
end

-- Lets go of the blocks' pictures, and of the preview's view of them.
---@param self onlr.editor.Graph
function gblocks.dropPictures(self)
  for id, picture in pairs(self.pictures) do
    draw.freeImage(picture)
    self.pictures[id] = nil
  end
  if self.pictureView then
    runners.setShaderView(self.pictureView, nil)
    self.pictureView, self.asked = nil, nil
  end
end

-- What the preview says of the blocks' pictures: a frame of them, one under another in the order asked, or the graph's error.
---@param self onlr.editor.Graph
function gblocks.onPictures(self, kind, message, block, size)
  if kind == "error" then
    self.problem = message.message and { block = message.block, message = message.message } or nil
    self.panel:redraw()
    return
  end
  local ids, w, h = message.blocks or {}, message.width, message.height
  if not block or #ids == 0 or type(w) ~= "number" or type(h) ~= "number" or size ~= w * h * 4 then
    return
  end
  local each = h / #ids
  local bytes = w * each * 4
  local from = ffi.cast("uint8_t*", block)
  local keep = {}
  for i, id in ipairs(ids) do
    local sb = buffer.new()
    sb:set(from + (i - 1) * bytes, bytes)
    local picture = self.pictures[id]
    local pw, ph = 0, 0
    if picture then
      pw, ph = draw.imageSize(picture)
    end
    if picture and pw == w and ph == each then
      draw.setImagePixels(picture, sb)
    else
      if picture then
        draw.freeImage(picture)
      end
      self.pictures[id] = draw.newImage(w, each, sb)
    end
    keep[id] = true
  end
  for id, picture in pairs(self.pictures) do
    if not keep[id] then
      draw.freeImage(picture)
      self.pictures[id] = nil
    end
  end
  self.panel:redraw()
end

-- Asks the preview for the pictures of an ira-shader's blocks that the view shows and that are not folded, at the surface's
-- pixels, when they differ from what it asked last (DESIGN 13.9). A block that the board does not show yet is asked too.
---@param self onlr.editor.Graph
function gblocks.askPictures(self, data, kind, types)
  -- a function's blocks have no pictures: what they are given is each use's (DESIGN 13.9)
  if kind ~= "shader" or data.inside then
    self:dropPictures()
    return
  end
  local width, height = self.width or 0, self.height or 0
  local list = {}
  for _, block in ipairs(data.blocks or {}) do
    local r = ui.rect(self.panel, block.id)
    local shown = not r or (r.x < width and r.y < height and r.x + r.width > 0 and r.y + r.height > 0)
    if types[block.type] and not self:isFolded(data, types, block) and shown then
      list[#list + 1] = block.id
    end
  end
  local size = math.floor(model.PICTURE * self.scale + 0.5)
  local key = self.file .. "|" .. size .. "|" .. table.concat(list, ",")
  if key == self.asked then
    return
  end
  self.asked = key
  self.pictureView = self.pictureView or runners.newShaderView()
  runners.setShaderView(self.pictureView, { kind = "blocks", path = self.file, width = size, height = size, blocks = list },
    function(what, message, block, bytes)
      self:onPictures(what, message, block, bytes)
    end)
end

return gblocks
