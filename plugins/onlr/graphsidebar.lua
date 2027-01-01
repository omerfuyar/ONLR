-- The graph panel's left sidebar, functions, properties, value fields and code export actions (DESIGN 6.8, 13.9).

local ecs = require("ecs")
local ui = require("ui")
local fs = require("fs")
local format = require("format")
local project = require("project")
local runners = require("runners")
local console = require("console")
local shared = require("shared")
local fields = require("fields")
local links = require("links")
local paths = require("paths")
local model = require("graphmodel")

local STYLES = ui.styles()
local wires = model.wires
local hex, unhex = fields.hex, fields.rgba

local sidebar = {}

-- Value fields

-- A curve's field, as the inspector shapes it, from the y at its bottom to the y at its top, range's min and max, 0 and 1 when left out;
-- with setRange, two numbers under it set them, and setRange gets the points too, each kept between the new two (DESIGN 13.9).
local function curveField(id, value, set, width, range, setRange)
  local points = type(value) == "table" and value or { { x = 0, y = 0 }, { x = 1, y = 1 } }
  range = type(range) == "table" and range or {}
  local min, max = tonumber(range.min) or 0, tonumber(range.max) or 1
  local function setBoth(low, high)
    if low >= high then
      return
    end
    local kept = {}
    for i, point in ipairs(points) do
      kept[i] = format.copy(point)
      kept[i].y = math.max(low, math.min(high, tonumber(point.y) or 0))
    end
    setRange(low, high, kept)
  end
  return ui.column({ gap = 4 }, {
    ui.curve(points, { id = id, smooth = true, width = math.max(width or 160, 160), height = 64, grow = 0, min = min, max = max,
      onSubmit = set }),
    setRange and ui.row({ gap = 4, align = "center" }, {
      ui.text("y from", { style = STYLES.note }),
      ui.number(min, { id = id .. ":min", width = 52, tooltip = "Minimum Y value", onSubmit = function(n)
        setBoth(n, max)
      end }),
      ui.text("to", { style = STYLES.note }),
      ui.number(max, { id = id .. ":max", width = 52, tooltip = "Maximum Y value", onSubmit = function(n)
        setBoth(min, n)
      end }),
    }) or false,
  })
end

-- A field for a value of a kind, which gives a new value to set (DESIGN 13.9): a toggle, numbers, a text or a colour; a number's kept
-- in range, its min and max, and a curve's from range to range, which setRange sets (curveField).
function sidebar.valueField(id, kind, value, set, width, choices, range, setRange)
  if type(choices) == "table" then
    -- a call's text of an alias, as love.FilterMode's: a dropdown of its texts, and an empty one for a value that may be left out
    local selected = 0
    for i, choice in ipairs(choices) do
      if choice == value then
        selected = i
      end
    end
    return ui.dropdown(selected, choices, { id = id, width = width or 96, placeholder = "(none)", onChange = function(i)
      set(choices[i])
    end })
  elseif kind == "bool" then
    return ui.toggle(value == true, { id = id, onChange = set })
  elseif kind == "string" then
    return ui.field(tostring(value or ""), { id = id, width = width or 96, onSubmit = set })
  elseif kind == "vector" or kind == "vector3" then
    local v = type(value) == "table" and value or {}
    local fill = type(value) == "number" and value or 0
    local parts = {}
    local axes = kind == "vector" and { "x", "y" } or { "x", "y", "z" }
    for i, axis in ipairs(axes) do
      parts[i] = ui.number(tonumber(v[axis]) or fill, { id = id .. ":" .. axis, width = 48, tooltip = axis:upper(), onSubmit = function(n)
        local new = format.copy(v)
        new[axis] = n
        for _, other in ipairs(axes) do
          new[other] = new[other] or fill
        end
        set(new)
      end })
    end
    return ui.row({ gap = 4 }, parts)
  elseif kind == "color" then
    -- as wide as the other fields where a width is given, the swatch taking what the code leaves; else at its own width
    local rgba = type(value) == "table" and value
      or type(value) == "number" and { value, value, value, value }
      or { 1, 1, 1, 1 }
    return ui.color(hex(rgba), { id = id, alpha = true, width = width, onChange = function(text)
      set(unhex(text))
    end })
  elseif kind == "gradient" then
    -- a ramp, as the inspector edits it (DESIGN 13.9): a Gradient block's own, or a property's default
    return fields.gradient(id, type(value) == "table" and value or nil, function(new, live)
      if not live then
        set(new)
      end
    end, { width = math.max(width or 200, 160), grow = 0 })
  elseif kind == "curve" then
    -- a curve, as the inspector shapes it (DESIGN 13.9): a Curve block's own, or a property's default; the release gives it
    return curveField(id, value, set, width, range, setRange)
  elseif kind ~= "number" and kind ~= "integer" then
    -- an image, a node, an object of a class or a call's value of no kind: only a wire gives it
    return nil
  end
  range = type(range) == "table" and range or {}
  return ui.number(tonumber(value) or 0, { id = id, width = width or 64, step = kind == "integer" and 1 or nil, min = tonumber(range.min),
    max = tonumber(range.max), onSubmit = set })
end

-- The field of a property's default, which a component starts with, as the properties' list and a Get Property block show it, the two
-- alike (DESIGN 13.9): a gradient's ramp, a curve with its range, which the property's options keep, as a script's min and max, an
-- image's file of the project, as the inspector picks one, and else the field of its kind.
---@param self onlr.editor.Graph
function sidebar.defaultField(self, index, p, id, width)
  if not model.hasDefault(self.kind, p.kind) then
    return nil
  elseif p.kind == "gradient" then
    return fields.gradient(id, p.default, function(value, live)
      if not live then
        self:setProperty(index, "default", value)
      end
    end, width and { width = width, grow = 0 } or nil)
  elseif p.kind == "image" then
    return fields.reference(self.panel, id, p.default, { kind = "image", tooltip = "Default image used if no value is passed",
      set = function(path)
        self:setProperty(index, "default", path ~= "" and path or nil)
      end })
  end
  return sidebar.valueField(id, p.kind, model.shownDefault(p), function(value)
    self:setProperty(index, "default", value)
  end, width, wires.choices(p), p.options, function(min, max, points)
    self:change("Change Property", function(d)
      local q = d.properties and d.properties[index]
      if q then
        q.options = type(q.options) == "table" and q.options or {}
        q.options.min, q.options.max, q.default = min, max, points
      end
    end)
  end)
end

-- Functions (DESIGN 6.8, 13.9): blocks that one block of the graph stands for, kept in the graph's file, which the panel shows the
-- blocks of in place of the graph's, with a path above them, as Blender shows a node group's.

---Goes into a function: the panel shows its blocks, until Escape or the path above them goes back out.
---@param self onlr.editor.Graph
---@param id string the function's
function sidebar.enter(self, id)
  local data = self.file and project.file(self.file)
  if not (data and data.data and model.functionOf(data.data, id)) then
    return
  end
  self.inside = self.inside or {}
  self.inside[#self.inside + 1] = id
  self.chosen = {}
  self:dropPictures()
  self.panel:redraw()
  ui.fit(self.panel, "board", nil)
end

---Goes back out of functions: to the graph itself with 0, else to the function of that depth.
---@param self onlr.editor.Graph
---@param depth integer
function sidebar.leave(self, depth)
  if depth < 0 or not (self.inside and #self.inside > depth) then
    return false
  end
  local left = self.inside[depth + 1]
  for i = #self.inside, depth + 1, -1 do
    self.inside[i] = nil
  end
  self.chosen = {}
  self.panel:redraw()
  -- the block that uses the function that was left is chosen, so the view shows where it was
  local data = self:graph()
  local around = {}
  for _, block in ipairs(data and data.blocks or {}) do
    if block.type == "function." .. left then
      around[#around + 1] = block.id
    end
  end
  self:choose(around)
  ui.fit(self.panel, "board", around[1] and around or nil)
  return true
end

---Shows a block where it is, chosen and in the middle of the view: one of a function in that function, as if the user went into it, and one
---of the graph itself out of every function (DESIGN 13.9).
---@param self onlr.editor.Graph
---@param id string the block's; an error in a function names the block that uses it too, before the function's own: c4k8wd_b3x9mz (DESIGN 6.8)
function sidebar.showBlock(self, id)
  local file = self.file and project.file(self.file)
  if not (file and file.data) then
    return
  end
  id = id:match("[^_]+$") or id
  local holder
  for _, f in ipairs(file.data.functions or {}) do
    holder = holder or model.blockOf(f, id) and f.id or nil
  end
  if holder ~= (self.inside and self.inside[#self.inside]) then
    self.inside = holder and { holder } or nil
    self:dropPictures()
  end
  self:choose({ id })
  ui.fit(self.panel, "board", { id })
end

---Adds a function to the graph, of no pins, with its Inputs and Outputs, and goes into it (DESIGN 13.9).
---@param self onlr.editor.Graph
---@param name string?
function sidebar.addFunction(self, name)
  local data, kind = self:graph()
  if not data then
    return
  end
  local made
  self:change("Add Function", function(d)
    local root = d.root or d
    local taken = model.idsOf(d)
    local id = format.newId(taken)
    taken[id] = true
    local entry = format.newId(taken)
    taken[entry] = true
    local exit = format.newId(taken)
    root.functions = root.functions or {}
    made = { id = id, name = name and name ~= "" and name or "Function", flow = kind == "script" or nil, blocks = {
      { id = entry, type = "function.in", x = 0, y = 0 },
      { id = exit, type = "function.out", x = 480, y = 0 },
    } }
    if made.flow then
      made.blocks[1].flow = { out = exit }
    end
    table.sort(made.blocks, function(a, b)
      return a.id < b.id
    end)
    root.functions[#root.functions + 1] = made
  end)
  if made then
    self:enter(made.id)
  end
end

---Takes a function away, with the blocks that use it, as one change that Undo brings back (DESIGN 13.9).
---@param self onlr.editor.Graph
---@param id string
function sidebar.removeFunction(self, id)
  self:change("Delete Function", function(d)
    local root = d.root or d
    local _, i = model.functionOf(root, id)
    if not i then
      return
    end
    local ids = {}
    for _, use in ipairs(model.usesOf(root, id)) do
      ids[use.block.id] = true
    end
    table.remove(root.functions, i)
    if not root.functions[1] then
      root.functions = nil
    end
    model.removeBlocks(root, ids)
    for _, f in ipairs(root.functions or {}) do
      model.removeBlocks(f, ids)
    end
  end)
end

---Makes the chosen blocks a function, as one change (DESIGN 13.9): they go into it, with an Inputs block that gives what fed
---them from the rest of the graph and an Outputs block that takes what the rest read of them, and one block that uses it takes
---their place, wired as they were. A flow may enter them at one block and leave them to one, as a function has one flow in and
---one out. The menu's search names it, as a named entry's does.
---@param self onlr.editor.Graph
---@param name string?
function sidebar.makeFunction(self, name)
  local data, kind, types = self:graph()
  if not data then
    return
  end
  ---@cast kind string
  ---@cast types table
  local chosen = self:chosenBlocks(data)
  if not chosen[1] then
    return
  end
  local inSet = {}
  for _, block in ipairs(chosen) do
    local t = types[block.type]
    if t and t.event then
      console.add(("%s cannot go in a function: a function holds no events"):format(t.label), "warn", nil, "onlr")
      return
    end
    inSet[block.id] = true
  end
  local kinds = model.pinKinds(data, kind, types)
  local function kindOf(ref)
    local source, output = ref:match("^([^.]*)%.(.*)$")
    local b = source and model.blockOf(data, source)
    local t = b and wires.typeOf(types, b)
    for _, pin in ipairs(t and t.outputs or {}) do
      if pin.name == output then
        local k = pin.kind
        if k == "any" or k == "property" then
          k = kinds[source] and kinds[source].any or (k == "property" and kinds[source] and kinds[source].property) or "value"
        end
        return type(k) == "string" and k or "value"
      end
    end
    return "value"
  end
  -- the flow into the chosen blocks and out of them: each at one block at most
  local starts, ends, flowIn, flowOut = {}, {}, nil, nil
  for _, block in ipairs(data.blocks) do
    for _, to in pairs(block.flow or {}) do
      if inSet[to] and not inSet[block.id] then
        starts[to] = true
        flowIn = to
      elseif inSet[block.id] and not inSet[to] then
        ends[to] = true
        flowOut = to
      end
    end
  end
  if next(starts, next(starts)) then
    console.add("Make Function: the flow enters the selected blocks at more than one block, and a function has one flow in", "warn",
      nil, "onlr")
    return
  elseif next(ends, next(ends)) then
    console.add("Make Function: the flow leaves the selected blocks to more than one block, and a function has one flow out", "warn",
      nil, "onlr")
    return
  end
  local flow = false
  for _, block in ipairs(chosen) do
    local t = types[block.type]
    flow = flow or (t ~= nil and (t.flowIn == true or t.flowOuts ~= nil))
  end
  flow = flow and kind == "script"
  if not flowIn and flow then
    -- no flow enters them: their first flow block that no other of them leads into runs first
    local led = {}
    for _, block in ipairs(chosen) do
      for _, to in pairs(block.flow or {}) do
        led[to] = true
      end
    end
    for _, block in ipairs(chosen) do
      local t = types[block.type]
      if t and t.flowIn and not led[block.id] and not flowIn then
        flowIn = block.id
      end
    end
  end
  local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
  for _, block in ipairs(chosen) do
    left, top = math.min(left, block.x or 0), math.min(top, block.y or 0)
    right, bottom = math.max(right, block.x or 0), math.max(bottom, block.y or 0)
  end
  local made, use
  self:change("Make Function", function(d)
    local root = d.root or d
    local taken = model.idsOf(d)
    local function newId()
      local id = format.newId(taken)
      taken[id] = true
      return id
    end
    local f = { id = newId(), name = name and name ~= "" and name or "Function", inputs = {}, outputs = {}, flow = flow or nil,
      blocks = {} }
    local entry = { id = newId(), type = "function.in", x = left - 280, y = math.floor((top + bottom) / 2) }
    local exit = { id = newId(), type = "function.out", x = right + 280, y = math.floor((top + bottom) / 2) }
    use = { id = newId(), type = "function." .. f.id, x = left, y = top }
    -- what fed the chosen blocks from the rest is an input of the function, one for each output that fed them
    local inputOf = {}
    for _, block in ipairs(d.blocks) do
      if inSet[block.id] then
        for input, ref in pairs(block.inputs or {}) do
          local source = ref:match("^([^.]*)%.")
          if source and not inSet[source] then
            if not inputOf[ref] then
              local pinName = model.freeName(f.inputs, ref:match("%.(.*)$") or "value")
              f.inputs[#f.inputs + 1] = { name = pinName, kind = kindOf(ref) }
              inputOf[ref] = pinName
              use.inputs = use.inputs or {}
              use.inputs[pinName] = ref
            end
            block.inputs[input] = entry.id .. "." .. inputOf[ref]
          end
        end
      end
    end
    -- what the rest read of them is an output, one for each of their outputs that is read
    local outputOf = {}
    for _, block in ipairs(d.blocks) do
      if not inSet[block.id] then
        for input, ref in pairs(block.inputs or {}) do
          local source = ref:match("^([^.]*)%.")
          if source and inSet[source] then
            if not outputOf[ref] then
              local pinName = model.freeName(f.outputs, ref:match("%.(.*)$") or "value")
              f.outputs[#f.outputs + 1] = { name = pinName, kind = kindOf(ref) }
              outputOf[ref] = pinName
              exit.inputs = exit.inputs or {}
              exit.inputs[pinName] = ref
            end
            block.inputs[input] = use.id .. "." .. outputOf[ref]
          end
        end
      end
    end
    -- the flow: into the use, and on from it, as it entered and left them
    if flow then
      entry.flow = { out = flowIn or exit.id }
      for _, block in ipairs(d.blocks) do
        for out, to in pairs(block.flow or {}) do
          if inSet[to] and not inSet[block.id] then
            block.flow[out] = use.id
          elseif inSet[block.id] and not inSet[to] then
            block.flow[out] = exit.id
          end
        end
      end
      use.flow = flowOut and { out = flowOut } or nil
    end
    for i = #d.blocks, 1, -1 do
      if inSet[d.blocks[i].id] then
        table.insert(f.blocks, 1, table.remove(d.blocks, i))
      end
    end
    f.blocks[#f.blocks + 1] = entry
    f.blocks[#f.blocks + 1] = exit
    table.sort(f.blocks, function(a, b)
      return a.id < b.id
    end)
    if not f.inputs[1] then
      f.inputs = nil
    end
    if not f.outputs[1] then
      f.outputs = nil
    end
    root.functions = root.functions or {}
    root.functions[#root.functions + 1] = f
    d.blocks[#d.blocks + 1] = use
    model.sortBlocks(d)
    made = f
  end)
  if use then
    self:choose({ use.id })
  end
  return made
end

-- The panel's left list inside a function (DESIGN 13.9): its name, whether it runs in a flow, and its inputs and outputs, each a
-- name and a kind, which its Inputs and Outputs blocks and the blocks that use it follow.
---@param self onlr.editor.Graph
function sidebar.functionList(self, data, kind)
  local f = data.inside
  local kinds = wires.KINDS[kind] or wires.KINDS.script
  local rows = {}
  local head = {
    ui.field(f.name or "", { id = "function:name", stretch = true, tooltip = "The function's name, which its blocks' titles show",
      onSubmit = function(name)
        if name ~= "" then
          self:change("Rename Function", function(d)
            local g = model.functionOf(d.root or d, f.id)
            if g then
              g.name = name
            end
          end)
        end
      end }),
  }
  if kind == "script" then
    head[#head + 1] = ui.toggle(f.flow == true, { id = "function:flow", label = "Runs in a flow",
      tooltip = "Has a flow in and out, so it runs between other blocks; else it only gives values", onChange = function(on)
        self:change("Change Function", function(d)
          local r = d.root or d
          local g = model.functionOf(r, f.id)
          if g then
            model.setFlow(r, g, on)
            if on then
              for _, block in ipairs(g.blocks or {}) do
                if block.type == "function.in" then
                  local exit
                  for _, b in ipairs(g.blocks) do
                    exit = b.type == "function.out" and b or exit
                  end
                  block.flow = exit and { out = exit.id } or nil
                end
              end
            end
          end
        end)
      end })
  end
  rows[1] = ui.section("Function", { id = "function" }, head)
  for _, side in ipairs({ "inputs", "outputs" }) do
    local list = {}
    for i, pin in ipairs(f[side] or {}) do
      local pid = side .. ":" .. i
      local selected = 0
      for k, name in ipairs(kinds) do
        if name == pin.kind then
          selected = k
        end
      end
      list[#list + 1] = ui.column({ id = pid, gap = 4, padding = 4, background = "hover" }, {
        ui.row({ gap = 4, align = "center" }, {
          ui.field(pin.name, { id = pid .. ":name", grow = 1, tooltip = side == "inputs" and "Input name" or "Output name",
            onSubmit = function(name)
              if not wires.isName(name) or name == pin.name then
                return
              end
              self:change("Rename Pin", function(d)
                local r = d.root or d
                local g = model.functionOf(r, f.id)
                local pins = g and g[side]
                local p = pins and pins[i]
                if g and pins and p then
                  local new = model.freeName(pins, name, p)
                  model.renamePin(r, g, side, p.name, new)
                  p.name = new
                end
              end)
            end }),
          ui.button("×", { id = pid .. ":remove", tooltip = side == "inputs" and "Remove input" or "Remove output",
            onClick = function()
              self:change("Remove Pin", function(d)
                local r = d.root or d
                local g = model.functionOf(r, f.id)
                local pins = g and g[side]
                local p = pins and pins[i]
                if g and pins and p then
                  model.renamePin(r, g, side, p.name, nil)
                  table.remove(pins, i)
                  if not pins[1] then
                    g[side] = nil
                  end
                end
              end)
            end }),
        }),
        ui.row({ gap = 4, align = "center" }, {
          ui.text("Kind", { style = STYLES.note, width = model.LABEL_WIDTH }),
          ui.dropdown(selected, kinds, { id = pid .. ":kind", grow = 1, onChange = function(k)
            self:change("Change Pin", function(d)
              local g = model.functionOf(d.root or d, f.id)
              local p = g and g[side] and g[side][i]
              if p then
                p.kind = kinds[k]
                p.default = nil
              end
            end)
          end }),
        }),
      })
    end
    list[#list + 1] = ui.button(side == "inputs" and "Add input" or "Add output", { id = side .. ":add", stretch = true,
      tooltip = side == "inputs" and "Add a value that the function is given" or "Add a value that the function gives",
      onClick = function()
        self:change(side == "inputs" and "Add Input" or "Add Output", function(d)
          local g = model.functionOf(d.root or d, f.id)
          if g then
            g[side] = g[side] or {}
            g[side][#g[side] + 1] = { name = model.freeName(g[side], side == "inputs" and "input" or "output"), kind = "number" }
          end
        end)
      end })
    rows[#rows + 1] = ui.section(side == "inputs" and "Inputs" or "Outputs", { id = side }, list)
  end
  return rows
end

-- The path above a function's blocks (DESIGN 13.9): the graph's file, then each function that the panel went into, each a button
-- that goes back to it, as the files panel's path does.
---@param self onlr.editor.Graph
function sidebar.pathBar(self, data)
  local parts = {}
  local root = data.root or data
  parts[1] = ui.button(tostring(self.file):match("([^/]+)$") or "", { id = "path:0", tooltip = "Back to the graph", keys = "{onlr.leaveFunction}",
    onClick = function()
      self:leave(0)
    end })
  for i, id in ipairs(self.inside or {}) do
    local f = model.functionOf(root, id)
    parts[#parts + 1] = ui.text("›", { style = STYLES.note })
    parts[#parts + 1] = ui.button(f and f.name or id, { id = "path:" .. i, disabled = i >= #self.inside,
      tooltip = i < #self.inside and "Back to this function" or nil, onClick = function()
        self:leave(i)
      end })
  end
  return ui.row({ id = "path", gap = 4, padding = 4, align = "center" }, parts)
end

-- Properties (DESIGN 6.8, 13.9)

---@param self onlr.editor.Graph
function sidebar.addProperty(self)
  local data = self:graph()
  if not data then
    return
  end
  local taken = {}
  for _, p in ipairs(data.properties or {}) do
    taken[p.name] = true
  end
  local n = 1
  while taken["value" .. n] do
    n = n + 1
  end
  self:change("Add Property", function(d)
    d.properties = d.properties or {}
    d.properties[#d.properties + 1] = { name = "value" .. n, kind = "number", default = 0 }
  end)
end

-- Renames a property, and every block that names it, in the graph and in its functions (DESIGN 6.8). A name that the graph's kind or another property takes is refused,
-- and the console says why (DESIGN 13.9).
---@param self onlr.editor.Graph
function sidebar.renameProperty(self, index, name)
  local data, kind, types = self:graph()
  local properties = data and data.properties or {}
  local p = properties[index]
  if not p or not kind or name == p.name then
    return
  end
  local why = wires.propertyProblem(name, kind, p.kind)
  for _, other in ipairs(properties) do
    if other.name == name then
      why = why or ("another property has the name %s"):format(name)
    end
  end
  -- the engine calls an event's function by its name, where a property's default would stand (DESIGN 6.2)
  for _, t in pairs(kind == "script" and types or {}) do
    if t.event == name then
      why = why or ("%s is the function of the event %s"):format(name, t.label)
    end
  end
  if why then
    console.add(("The property %s is not renamed: %s"):format(p.name, why), "warn", nil, "onlr")
    self.panel:redraw()
    return
  end
  local old = p.name
  self:change("Rename Property", function(d)
    d.properties[index].name = name
    for _, holder in ipairs(model.holders(d)) do
      for _, block in ipairs(holder.blocks or {}) do
        -- a block that a component is wired to names a property of that component's type
        local other = block.inputs and block.inputs.component
        if block.type:match("^property%.") and not other and block.values and block.values.name == old then
          block.values.name = name
        end
      end
    end
  end)
  if self.openDescriptions[old] then
    self.openDescriptions[name] = true
    self.openDescriptions[old] = nil
  end
end

---@param self onlr.editor.Graph
function sidebar.setDescription(self, text)
  local trimmed = (text or ""):match("^%s*(.-)%s*$")
  self:change("Change Description", function(d)
    d.description = trimmed ~= "" and trimmed or nil
  end, "description")
end

---@param self onlr.editor.Graph
function sidebar.setPropertyDescription(self, index, text)
  local trimmed = (text or ""):match("^%s*(.-)%s*$")
  self:change("Change Property Description", function(d)
    local p = d.properties and d.properties[index]
    if p then
      if trimmed ~= "" then
        p.options = type(p.options) == "table" and p.options or {}
        p.options.description = trimmed
      elseif type(p.options) == "table" then
        p.options.description = nil
        if next(p.options) == nil then
          p.options = nil
        end
      end
    end
  end, "property" .. index .. ".description")
end

-- The kinds whose values a range, the options min and max, keeps between them (DESIGN 6.2); a curve's range is its field's (curveField).
local RANGED = { number = true, integer = true }

-- A number inside a range, the options min and max, each of which may be missing.
local function within(n, options)
  return math.max(tonumber(options.min) or -math.huge, math.min(tonumber(options.max) or math.huge, n))
end

-- The options that a property keeps when its kind changes, those that the new kind takes too: its description and its condition, and
-- between a number and an integer its range, whole for an integer; nil for none.
local function keptOptions(options, from, to)
  options = type(options) == "table" and options or {}
  local kept = { description = options.description, when = options.when, choices = to == "choice" and model.newWords() or nil }
  if RANGED[from] and RANGED[to] then
    local min, max = tonumber(options.min), tonumber(options.max)
    if to == "integer" then
      min, max = min and math.ceil(min), max and math.floor(max)
    end
    if not (min and max and min >= max) then
      kept.min, kept.max = min, max
    end
  end
  return next(kept) ~= nil and kept or nil
end

---@param self onlr.editor.Graph
function sidebar.setProperty(self, index, field, value)
  self:change("Change Property", function(d)
    local p = d.properties and d.properties[index]
    if p then
      if field == "kind" then
        p.options = value ~= p.kind and keptOptions(p.options, p.kind, value) or p.options
        p.default = model.defaultOf(value)
        if p.options and RANGED[value] then
          p.default = within(p.default, p.options)
        end
        -- a list's rows start as numbers
        p.item = value == "list" and "number" or nil
      end
      p[field] = value
    end
  end, "property" .. index .. "." .. field)
end

-- Changes a choice's words (DESIGN 13.9): the one at a place, a new one after the last, or none, which takes it out. The default follows,
-- and so does each block of the graph that sets the property to the word.
---@param self onlr.editor.Graph
---@param at integer
---@param word string? nil to take it out
function sidebar.setWord(self, index, at, word)
  local data = self:graph()
  local p = data and data.properties and data.properties[index]
  local words = p and wires.choices(p)
  if not p or not words then
    return
  end
  local old = words[at]
  if word == old then
    return
  end
  for i, other in ipairs(words) do
    if word == "" or i ~= at and other == word then
      console.add(("The choice %s is not changed: %s"):format(p.name, word == "" and "a word has at least one letter"
        or word .. " is there already"), "warn", nil, "onlr")
      self.panel:redraw()
      return
    end
  end
  self:change(not old and "Add Choice" or word and "Rename Choice" or "Remove Choice", function(d)
    local q = d.properties[index]
    if word then
      q.options.choices[at] = word
    else
      table.remove(q.options.choices, at)
    end
    if old and q.default == old then
      q.default = word
    end
    for _, holder in ipairs(word and old and model.holders(d) or {}) do
      for _, block in ipairs(holder.blocks or {}) do
        local own = block.type == "property.set" and not (block.inputs and block.inputs.component) and block.values
        if own and own.name == q.name and own.value == old then
          own.value = word
        end
      end
    end
  end)
end

-- Sets a number's least or most value, its option min or max, nil for no limit; the default stays between the two (DESIGN 13.9).
---@param self onlr.editor.Graph
---@param side "min"|"max"
---@param n number?
function sidebar.setRange(self, index, side, n)
  local data = self:graph()
  local p = data and data.properties and data.properties[index]
  if not p then
    return
  end
  local options = type(p.options) == "table" and p.options or {}
  local range = { min = tonumber(options.min), max = tonumber(options.max) }
  if range[side] == n then
    return
  end
  range[side] = n
  if range.min and range.max and range.min >= range.max then
    console.add(("The range of %s is not changed: %s is not below %s"):format(p.name, range.min, range.max), "warn", nil, "onlr")
    self.panel:redraw()
    return
  end
  self:change("Change Range", function(d)
    local q = d.properties[index]
    q.options = type(q.options) == "table" and q.options or {}
    q.options.min, q.options.max = range.min, range.max
    q.default = within(tonumber(q.default) or 0, range)
    if next(q.options) == nil then
      q.options = nil
    end
  end, "property" .. index .. "." .. side)
end

---@param self onlr.editor.Graph
function sidebar.removeProperty(self, index)
  local data = self:graph()
  local removed = data and data.properties and data.properties[index]
  self:change("Remove Property", function(d)
    if d.properties then
      table.remove(d.properties, index)
    end
  end)
  if removed and removed.name then
    self.openDescriptions[removed.name] = nil
  end
end

-- The row of a list property's item kind, Of, in the properties' list (DESIGN 13.9).
---@param self onlr.editor.Graph
function sidebar.itemKindRow(self, index, p, pid)
  local selected = 0
  for k, name in ipairs(model.ITEM_KINDS) do
    if name == (p.item or "number") then
      selected = k
    end
  end
  return ui.row({ gap = 4, align = "center", tooltip = "What each row of the list holds; add the rows in the Inspector" }, {
    ui.text("Of", { style = STYLES.note, width = model.LABEL_WIDTH }),
    ui.dropdown(selected, model.kindLabels(model.ITEM_KINDS), { id = pid .. ":item", grow = 1, onChange = function(k)
      self:setProperty(index, "item", model.ITEM_KINDS[k])
    end }),
  })
end

-- The rows of a choice's words, under its kind, as the owner chose on 2026-12-31 (DESIGN 13.9): each a field with a × beside it, and a +,
-- as the inspector's lists have them.
---@param self onlr.editor.Graph
local function wordRows(self, index, p, pid)
  local words = wires.choices(p) or {}
  local rows = {}
  for i, word in ipairs(words) do
    local id = pid .. ":word" .. i
    rows[i] = ui.row({ gap = 4, align = "center" }, {
      ui.text(i == 1 and "Choices" or "", { style = STYLES.note, width = model.LABEL_WIDTH }),
      ui.field(word, { id = id, grow = 1, tooltip = "One of the words that the Inspector offers", onSubmit = function(new)
        self:setWord(index, i, new:match("^%s*(.-)%s*$"))
      end }),
      fields.listButton(id .. ":remove", "\u{00D7}", #words == 1 and "A choice has at least one word" or "Remove", function()
        self:setWord(index, i, nil)
      end, #words == 1),
    })
  end
  rows[#rows + 1] = ui.row({ gap = 4 }, { ui.space({ grow = 1 }), fields.listButton(pid .. ":word:add", "+", "Add a word", function()
    -- a word that the choice does not have yet, which the author then names
    local taken, n = {}, #words + 1
    for _, word in ipairs(words) do
      taken[word] = true
    end
    while taken["choice" .. n] do
      n = n + 1
    end
    self:setWord(index, #words + 1, "choice" .. n)
  end) })
  return ui.column({ gap = 4 }, rows)
end

-- The row of a number's range, which its info button opens above its description, as the owner chose on 2026-12-31 (DESIGN 13.9): an
-- empty field is no limit.
---@param self onlr.editor.Graph
local function rangeRow(self, index, p, pid)
  local options = type(p.options) == "table" and p.options or {}
  local function side(name, tooltip)
    return ui.number(tonumber(options[name]), { id = pid .. ":" .. name, grow = 1, optional = true, placeholder = "none", tooltip = tooltip,
      step = p.kind == "integer" and 1 or nil, onSubmit = function(n)
        self:setRange(index, name, n)
      end })
  end
  return ui.row({ gap = 4, align = "center" }, {
    ui.text("Range", { style = STYLES.note, width = model.LABEL_WIDTH }),
    side("min", "The least value; empty for no limit. With both, the Inspector shows a slider"),
    ui.text("to", { style = STYLES.note }),
    side("max", "The most value; empty for no limit. With both, the Inspector shows a slider"),
  })
end

-- The properties' list at the panel's left (DESIGN 13.9): each one's name, kind and default, and a button that adds one. A property
-- dragged onto the board makes a block that gets it.
---@param self onlr.editor.Graph
function sidebar.propertiesList(self, data, kind)
  local rows, properties = {}, {}
  local kinds = model.PROPERTY_KINDS[kind] or model.PROPERTY_KINDS.script
  for i, p in ipairs(data.properties or {}) do
    local pid = "property:" .. i
    local selected = 0
    for k, name in ipairs(kinds) do
      if name == p.kind then
        selected = k
      end
    end
    local desc = type(p.options) == "table" and type(p.options.description) == "string" and p.options.description or ""
    local hasDesc, ranged = desc ~= "", RANGED[p.kind] == true
    local hasRange = ranged and type(p.options) == "table" and (p.options.min or p.options.max) ~= nil
    local descOpen = self.openDescriptions[p.name] == true
    properties[#properties + 1] = ui.column({ id = pid, gap = 4, padding = 4, background = "hover",
      tooltip = kind == "script" and "Drag onto the graph to get (hold Alt to set)"
        or "Drag onto the graph to get",
      onDrag = function()
        return model.PROPERTY, p.name
      end }, {
      ui.row({ gap = 4, align = "center" }, {
        ui.field(p.name, { id = pid .. ":name", grow = 1, tooltip = "Property name",
          onSubmit = function(name)
            self:renameProperty(i, name)
          end }),
        ui.button({ { icon = "info", color = (hasDesc or hasRange) and "accent" or "textDim" } }, {
          id = pid .. ":descToggle",
          tooltip = hasDesc and (desc .. " (click to edit)") or ranged and "Set the range and the description shown in Inspector"
            or "Add description shown in Inspector tooltip",
          onClick = function()
            self.openDescriptions[p.name] = not self.openDescriptions[p.name] or nil
            self.panel:redraw()
          end,
        }),
        ui.button("×", { id = pid .. ":remove", tooltip = "Remove property", onClick = function()
          self:removeProperty(i)
        end }),
      }),
      ui.row({ gap = 4, align = "center" }, {
        ui.text("Kind", { style = STYLES.note, width = model.LABEL_WIDTH }),
        ui.dropdown(selected, model.kindLabels(kinds), { id = pid .. ":kind", grow = 1, onChange = function(k)
          self:setProperty(i, "kind", kinds[k])
        end }),
      }),
      p.kind == "choice" and wordRows(self, i, p, pid) or false,
      -- its default, what a new component of the type starts with, which the inspector changes for each node, as a Lua script's
      -- type gives its defaults, as the owner chose on 2026-12-22 (DESIGN 13.9)
      -- a list has no default: the kind of its rows, which the inspector fills for each node (DESIGN 6.2), nor has an ira-script's file or node
      p.kind == "list" and self:itemKindRow(i, p, pid) or model.hasDefault(kind, p.kind) and ui.row({ gap = 4, align = "center", tooltip = "What a new component starts with; the Inspector sets each node's own" }, {
        ui.text("Default", { style = STYLES.note, width = model.LABEL_WIDTH }),
        not model.UNDER[p.kind] and sidebar.valueField(pid .. ":default", p.kind, model.shownDefault(p), function(value)
          self:setProperty(i, "default", value)
        end, model.CARD_WIDTH - model.LABEL_WIDTH - 4, wires.choices(p), p.options) or false,
      }) or ui.text("Set it on each node, in the Inspector", { style = STYLES.note, wrap = true }),
      -- a colour's, a gradient's, a curve's and an image's default is under its label, as wide as the list, as it does not fit beside it
      model.UNDER[p.kind] and model.hasDefault(kind, p.kind) and self:defaultField(i, p, pid .. ":default", model.CARD_WIDTH) or false,
      descOpen and ui.column({ gap = 4 }, {
        ranged and rangeRow(self, i, p, pid) or false,
        ui.text("Description", { style = STYLES.note }),
        ui.field(desc, { id = pid .. ":desc", stretch = true, wrap = true, placeholder = "Inspector tooltip",
          tooltip = "Shown in the Inspector tooltip for this property",
          onSubmit = function(value)
            self:setPropertyDescription(i, value)
          end }),
      }) or false,
    })
  end
  properties[#properties + 1] = ui.button("Add property", { id = "property:add", stretch = true, tooltip = "Add a property shown in the Inspector",
    onClick = function()
      self:addProperty()
    end })
  -- inside a function, its own list first, then the graph's properties, which its blocks get and set too (DESIGN 13.9)
  if data.inside then
    rows = self:functionList(data, kind)
    rows[#rows + 1] = ui.section("Properties", { id = "properties" }, properties)
    return ui.scroll({ id = "list", width = model.LIST_WIDTH, grow = 0, padding = 8, gap = 8 }, rows)
  end
  -- type/shader description, folded while empty so the sidebar stays compact (DESIGN 6.8, 13.9)
  do
    local typeDesc = type(data.description) == "string" and data.description or ""
    local descOpen = self.descOpen
    if descOpen == nil then
      descOpen = typeDesc ~= ""
    end
    local placeholder = kind == "script" and "Short summary shown in Inspector" or "Short summary for this shader"
    local tip = kind == "script" and "Shown in the Inspector heading tooltip" or "Saved as a comment in Copy as GLSL"
    rows[#rows + 1] = ui.section("Description", { id = "description", open = descOpen,
      onChange = function(open)
        self.descOpen = open
        self.panel:redraw()
      end }, {
      ui.field(typeDesc, { id = "description:text", stretch = true, wrap = true, placeholder = placeholder,
        tooltip = tip,
        onSubmit = function(value)
          self:setDescription(value)
        end }),
    })
  end
  rows[#rows + 1] = ui.section("Properties", { id = "properties" }, properties)
  -- the graph's functions, each a button that goes into it, and one that adds one (DESIGN 13.9)
  local functions = {}
  for i, f in ipairs(data.functions or {}) do
    functions[#functions + 1] = ui.row({ id = "function:" .. i, gap = 4, align = "center" }, {
      ui.button(f.name or "Function", { id = "function:" .. i .. ":open", grow = 1, tooltip = "Edit its blocks",
        onClick = function()
          self:enter(f.id)
        end }),
      ui.button("×", { id = "function:" .. i .. ":remove", tooltip = "Delete the function and the blocks that use it",
        onClick = function()
          self:removeFunction(f.id)
        end }),
    })
  end
  functions[#functions + 1] = ui.button("Add function", { id = "function:add", stretch = true,
    tooltip = "Add a function: blocks that one block stands for, used as often as you like", onClick = function()
      self:addFunction()
    end })
  rows[#rows + 1] = ui.section("Functions", { id = "functions" }, functions)
  -- an ira-script's needs, the types that its component needs on its node, as a script's (DESIGN 6.6, 13.9): the inspector adds
  -- them with it, and keeps them while it is there
  if kind == "script" then
    local needs = {}
    for i, need in ipairs(data.needs or {}) do
      needs[#needs + 1] = ui.row({ id = "need:" .. i, gap = 4, align = "center" }, {
        ui.text(tostring(need), { grow = 1 }),
        ui.button("×", { id = "need:" .. i .. ":remove", tooltip = "Remove required component " .. tostring(need), onClick = function()
          self:change("Remove Need", function(d)
            table.remove(d.needs or {}, i)
            if d.needs and not d.needs[1] then
              d.needs = nil
            end
          end)
        end }),
      })
    end
    needs[#needs + 1] = ui.button("Add need", { id = "need:add", stretch = true,
      tooltip = "Add a required component",
      onClick = function()
        local own = self.file and project.graphType(self.file)
        local offered = {}
        for _, name in ipairs(project.typeNames()) do
          local taken = name == own
          for _, need in ipairs(data.needs or {}) do
            taken = taken or need == name
          end
          if not taken then
            offered[#offered + 1] = name
          end
        end
        self.panel:openMenu(shared.componentMenu(offered, function(name)
          self:change("Add Need", function(d)
            d.needs = d.needs or {}
            d.needs[#d.needs + 1] = name
          end)
        end))
      end })
    rows[#rows + 1] = ui.section("Needs", { id = "needs" }, needs)
  end
  if kind == "shader" then
    rows[#rows + 1] = ui.button("Copy as GLSL", { id = "copyGlsl", stretch = true,
      tooltip = "Export generated GLSL code to a separate file (keeps this graph)",
      onClick = function()
        self:copyAsGlsl()
      end })
  else
    rows[#rows + 1] = ui.button("Copy as Lua script", { id = "copyLua", stretch = true,
      tooltip = "Export generated Lua code to components/ (keeps this graph)",
      onClick = function()
        self:copyAsLua()
      end })
    rows[#rows + 1] = ui.button("Convert to script", { id = "convertLua", stretch = true,
      tooltip = "Replace this graph with a Lua script in components/",
      onClick = function()
        self:convertToScript()
      end })
  end
  return ui.scroll({ id = "list", width = model.LIST_WIDTH, grow = 0, padding = 8, gap = 8 }, rows)
end

-- Code export and conversion (DESIGN 13.9)

-- The file that the system's dialog answered with, written in one way on every system, with the ending that the user left out.
local function chosenFile(files, ending)
  local target = files and files[1] and paths.normal(files[1])
  return target and (target:sub(-#ending) == ending and target or target .. ending) or nil
end

-- Creates parent folders above a file path before writing a generated script.
local function ensureParent(target)
  local dir = target:match("^(.*)/[^/]*$")
  if dir and dir ~= "" then
    fs.makeFolder(dir)
  end
end

-- Writes a copy of a graph's code, and says in the console where it went, or why not.
local function writeCopy(what, target, text)
  ensureParent(target)
  local wrote, problem = fs.write(target, text)
  if wrote then
    links.say("Wrote " .. target, "info", { { written = target } }, "onlr")
  else
    console.add(("%s cannot write %s: %s"):format(what, target, tostring(problem)), "error", nil, "onlr")
  end
end

---Copy as GLSL (DESIGN 13.9): asks the preview for the ira-shader's whole built code, then for a file's name, a .glsl beside the
---graph unless the user chooses another, and writes the code there, which the user then owns. The graph stays as it is.
---@param self onlr.editor.Graph
function sidebar.copyAsGlsl(self)
  local path = self.file
  if not path or self.kind ~= "shader" then
    return
  end
  runners.askBuild(path, function(answer)
    if not answer.code then
      local problem = answer.error or {}
      self.problem = { block = problem.block, message = tostring(problem.message) }
      console.add(path .. " cannot be built: " .. tostring(problem.message), "error", nil, "onlr")
      self:redrawOpen()
      return
    end
    local code = answer.code
    ecs.dialog.show({ type = "saveFile", filters = { { name = "GLSL", pattern = "glsl" } },
      location = project.folder() .. path:gsub("%.lua$", ".glsl") }, function(files)
      local target = chosenFile(files, ".glsl")
      if target then
        writeCopy("Copy as GLSL", target,
          "// Copied from " .. path .. " by Copy as GLSL: this file is yours now, and the graph does not change it\n" .. code .. "\n")
      end
    end)
  end)
end

-- Asks the preview for an ira-script's built Lua, and gives it to done; a graph that cannot be built is marked, and said in the console.
---@param self onlr.editor.Graph
function sidebar.builtLua(self, done)
  local path = self.file
  if not path or self.kind ~= "script" then
    return
  end
  runners.askBuild(path, function(answer)
    if not answer.code then
      local problem = answer.error or {}
      self.problem = { block = problem.block, message = tostring(problem.message) }
      console.add(path .. " cannot be built: " .. tostring(problem.message), "error", nil, "onlr")
      self:redrawOpen()
      return
    end
    done(answer.code)
  end)
end

---Copy as Lua script (DESIGN 13.9): asks for a file's name, components/<name>_generated.lua unless the user chooses another, and writes
---the ira-script's built Lua there, which the user then owns. The graph stays as it is. A name that the graph's type has is refused, as
---a script and an ira-script of one name stop the project loading (DESIGN 6.1): Convert to script replaces the graph instead.
---@param self onlr.editor.Graph
function sidebar.copyAsLua(self)
  local path = self.file
  if not path then
    return
  end
  self:builtLua(function(code)
    local rel = path:match("^ira%-scripts/(.+)%.lua$") or path:match("([^/]*)%.lua$")
    local typeName = rel:gsub("/", ".")
    local folder = project.folder()
    ecs.dialog.show({ type = "saveFile", filters = { { name = "Lua", pattern = "lua" } },
      location = folder .. "components/" .. rel .. "_generated.lua" }, function(files)
      local target = chosenFile(files, ".lua")
      if not target then
        return
      end
      local relative = fs.isInside(target, folder) and target:sub(#folder + 1) or nil
      local targetRel = relative and (relative:match("^components/(.+)/init%.lua$") or relative:match("^components/(.+)%.lua$"))
      if targetRel == rel then
        console.add(("Copy as Lua script does not write %s: a script and the ira-script %s would both be the type %s, and the project would not load. Choose another name, or use Convert to script, which replaces the graph"):format(relative, path, typeName), "warn", nil, "onlr")
        return
      end
      writeCopy("Copy as Lua script", target, table.concat({
        "-- Copied from ", path, " by Copy as Lua script: this file is yours now, and the graph does not change it.\n",
        "-- Do not rename it to ", rel, ".lua while the graph is there: a script and an ira-script of one name stop the project loading.\n",
        code, "\n",
      }))
    end)
  end)
end

---Convert to script (DESIGN 13.9): after asking, writes the ira-script's built Lua into components/<path>.lua, a script of the graph's
---type's name, so the nodes that use the graph use the script, and moves the graph to the system's trash, so a mistake can be undone
---there. It refuses when that script is there already.
---@param self onlr.editor.Graph
---@param closePath fun(path: string)
function sidebar.convertToScript(self, closePath)
  local path = self.file
  if not path or self.kind ~= "script" then
    return
  end
  local rel = path:match("^ira%-scripts/(.+)%.lua$") or path:match("([^/]*)%.lua$")
  local relative = "components/" .. rel .. ".lua"
  local folder = project.folder()
  if fs.info(folder .. relative) or fs.info(folder .. "components/" .. rel .. "/init.lua") then
    console.add(("Convert to script does not replace %s: %s is there already"):format(path, relative), "warn", nil, "onlr")
    return
  end
  local answer = ecs.dialog.showMessage("Convert to script",
    ("Replace the ira-script %s with the script %s? Its nodes then use the script, and the graph goes to the trash."):format(path, relative),
    { "Convert", "Cancel" })
  if answer ~= 1 then
    return
  end
  self:builtLua(function(code)
    ensureParent(folder .. relative)
    local wrote, problem = fs.write(folder .. relative, "-- Converted from the ira-script " .. path .. " by Convert to script.\n" .. code .. "\n")
    if not wrote then
      console.add(("Convert to script cannot write %s: %s"):format(relative, tostring(problem)), "error", nil, "onlr")
      return
    end
    -- the graph is saved first, so the editor holds no change of a file that is gone
    project.saveFile(path)
    local ok, why = fs.trash(folder .. path)
    if not ok then
      console.add(("Wrote %s, but %s could not go to the trash: %s. Delete it, as a script and an ira-script of one name stop the project loading"):format(relative, path, tostring(why)), "error", nil, "onlr")
      return
    end
    closePath(path)
    links.say(("Converted %s into %s"):format(path, relative), "info", { { written = folder .. relative } }, "onlr")
  end)
end

return sidebar
