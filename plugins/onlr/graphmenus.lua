-- The graph panel's menus: block menu, frame menu, find-block menu and the add-block menu (DESIGN 6.8, 13.9).

local ecs = require("ecs")
local ui = require("ui")
local format = require("format")
local project = require("project")
local calls = require("calls")
local console = require("console")
local shared = require("shared")
local model = require("graphmodel")

local wires = model.wires
local menus = {}

---The menu of a right click on a block (DESIGN 13.9): about the chosen blocks, which the click chose when it was on a block that
---was not chosen, as the node hierarchy's; and about the block itself, its picture and the function that it calls.
---@param self onlr.editor.Graph
---@param id string
function menus.blockMenu(self, id)
  local data, _, types = self:graph()
  local block = data and model.blockOf(data, id)
  if not block then
    return
  end
  if not self.chosen[id] then
    self:choose({ id })
  end
  local call = self.liveCalls and self.liveCalls[id]
  local entries = {
    { label = "Duplicate", keys = "Ctrl+D", onClick = function() self:duplicateChosen() end },
    { label = "Copy", keys = "Ctrl+C", onClick = function() self:copyChosen() end },
    { label = "Delete", keys = "{onlr.deleteChosen}", onClick = function() self:deleteChosen() end },
    { label = "Disconnect", tooltip = "Disconnect all wires from selected blocks", onClick = function()
      local ids = self.chosen
      self:change("Disconnect", function(d)
        model.disconnect(d, ids)
      end)
    end },
    { label = "Add Frame", tooltip = "Put a frame around the selected blocks", onClick = function()
      self:addFrame()
    end },
    -- typing names it, as a named entry takes the menu's search (OpenECS DESIGN 4.7)
    { label = "Make Function", named = true, tooltip = "Turn the selected blocks into a function, used by one block in their place",
      onClick = function()
        self:makeFunction(ecs.menu.search())
      end },
  }
  -- a block that uses a function goes into it (DESIGN 13.9)
  local used = types and types[block.type]
  if used and used.func then
    entries[#entries + 1] = { line = true }
    entries[#entries + 1] = { label = "Open Function", tooltip = "Edit the function's blocks", onClick = function()
      self:enter(used.func)
    end }
  end
  -- a block that names a component type, as Get Component, opens the type's file, as the inspector's Open does (DESIGN 13.4)
  local t = types and types[block.type]
  for _, option in ipairs(t and t.options or {}) do
    local name = option.types and block.values and block.values[option.name]
    local path = type(name) == "string" and name ~= "" and project.typeFile(name) or ""
    if path ~= "" then
      entries[#entries + 1] = { line = true }
      entries[#entries + 1] = { label = "Go to Type", tooltip = "Open " .. path, onClick = function()
        shared.openFile(path)
      end }
    end
  end
  if call and (call.source or call.wiki) then
    entries[#entries + 1] = { line = true }
    entries[#entries + 1] = { label = "Go to Function", tooltip = call.source and ("Open " .. call.source .. " at the function")
      or ("Open LÖVE's wiki at " .. call.wiki), onClick = function()
      if call.source then
        console.open(project.folder() .. call.source, call.line or 1)
      else
        model.openWiki(call.wiki)
      end
    end }
  end
  self.panel:openMenu(entries)
end

---The docs of the messages that the project's packages send, by their names (DESIGN 6.8), read again each time the list of
---blocks opens, as the project's packages change; the first package's, when two send one name.
---@param self onlr.editor.Graph
---@param fresh boolean?
---@return table<string, string>
function menus.messageDocs(self, fresh)
  if fresh or not self.messages then
    self.messages = {}
    local ok, messages = pcall(calls.messages)
    for _, m in ipairs(ok and messages or {}) do
      self.messages[m.name] = self.messages[m.name] or m.doc
    end
  end
  return self.messages
end

---Ctrl+F (DESIGN 13.9): a core menu of the graph's blocks, which typing searches, by shared.blockLabel; the chosen one is chosen and the
---view centres on it, as a console's link to a block does.
---@param self onlr.editor.Graph
function menus.findBlock(self)
  local data, _, types = self:graph()
  if not data then
    return
  end
  local entries = {}
  for _, block in ipairs(data.blocks or {}) do
    local id = block.id
    entries[#entries + 1] = { label = shared.blockLabel(block, types), onClick = function()
      self:choose({ id })
      ui.fit(self.panel, "board", { id })
      self.panel:redraw()
    end }
  end
  table.sort(entries, function(a, b)
    return a.label:lower() < b.label:lower()
  end)
  if not entries[1] then
    entries[1] = { label = "The graph has no blocks", enabled = false }
  end
  self.panel:openMenu(entries)
end

---Adds a frame (DESIGN 13.9): around the chosen blocks, with a grid's step of room, else of a size of its own at a place of the
---board; it is chosen, as a new block is.
---@param self onlr.editor.Graph
---@param bx number?
---@param by number?
function menus.addFrame(self, bx, by)
  local data = self:graph()
  if not data then
    return
  end
  local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
  local rects = self:rects()
  local board = rects.board
  -- the board's zoom, from two points of the panel that ui.boardPoint gives as the board's
  local x1 = ui.boardPoint(self.panel, "board", 0, 0)
  local x2 = ui.boardPoint(self.panel, "board", 100, 0)
  local zoom = x1 and x2 and x2 ~= x1 and 100 / (x2 - x1) or 1
  for _, block in ipairs(self:chosenBlocks(data)) do
    local r = rects[block.id]
    if r and board then
      -- a block's size in the board's units, from its rectangle in the panel's
      left, top = math.min(left, block.x), math.min(top, block.y)
      right, bottom = math.max(right, block.x + r.width / zoom), math.max(bottom, block.y + r.height / zoom)
    end
  end
  local x, y, width, height
  if left <= right then
    x, y = math.floor((left - 32) / 16) * 16, math.floor((top - 48) / 16) * 16
    width, height = math.ceil((right + 32) / 16) * 16 - x, math.ceil((bottom + 32) / 16) * 16 - y
  else
    x, y, width, height = math.floor((bx or 0) / 16 + 0.5) * 16, math.floor((by or 0) / 16 + 0.5) * 16, 320, 192
  end
  local made
  self:change("Add Frame", function(d)
    d.frames = d.frames or {}
    made = { id = format.newId(model.idsOf(d)), x = x, y = y, width = width, height = height, title = "Frame" }
    d.frames[#d.frames + 1] = made
  end)
  if made then
    self:choose({ made.id })
  end
end

---A frame's menu (DESIGN 13.9): Rename, by what is typed into the menu's search, its colour, and Delete, which leaves its blocks.
---@param self onlr.editor.Graph
---@param id string
function menus.frameMenu(self, id)
  local data = self:graph()
  local frame = data and model.frameOf(data, id)
  if not frame then
    return
  end
  if not self.chosen[id] then
    self:choose({ id })
  end
  local colors = {}
  for _, pair in ipairs(model.FRAME_COLORS) do
    colors[#colors + 1] = { label = pair[1], checked = frame.color == pair[2], onClick = function()
      self:change("Color Frame", function(d)
        local f = model.frameOf(d, id)
        if f then
          f.color = pair[2]
        end
      end)
    end }
  end
  self.panel:openMenu({
    -- typing names it, as a named entry takes the menu's search (OpenECS DESIGN 6.8)
    { label = "Rename to", named = true, tooltip = "Type the frame's new title, then choose this", onClick = function()
      local title = ecs.menu.search()
      if title ~= "" then
        self:change("Rename Frame", function(d)
          local f = model.frameOf(d, id)
          if f then
            f.title = title
          end
        end)
      end
    end },
    { label = "Color", entries = colors },
    { line = true },
    { label = "Delete", keys = "{onlr.deleteChosen}", tooltip = "Delete the frame; its blocks stay", onClick = function()
      self:change("Delete Frame", function(d)
        local _, i = model.frameOf(d, id)
        if i then
          table.remove(d.frames, i)
          if not d.frames[1] then
            d.frames = nil
          end
        end
      end)
      self.chosen = {}
    end },
  })
end

-- What the list of blocks offers (DESIGN 13.9): each type that the graph's kind offers, and in an ira-script each call of the
-- annotations (calls.lua), as a call's block, with its place in the submenus. Each is { name, t, call, place }.
---@param kind string script or shader
function menus.offersOf(kind, types)
  local list = {}
  for name, t in pairs(types) do
    local fits = false
    for _, g in ipairs(t.graphs or {}) do
      fits = fits or g == kind
    end
    if fits and t.listed ~= false then
      list[#list + 1] = { name = name, t = t, label = t.label or name }
    end
  end
  -- the messages that the project's packages send, each a Message of its name and arguments, under its package (DESIGN 6.8)
  local messageType = types["event.message"]
  if messageType and kind == "script" then
    local ok, messages = pcall(calls.messages)
    for _, m in ipairs(ok and messages or {}) do
      list[#list + 1] = { name = "event.message", t = messageType, label = m.label, group = m.place, tooltip = m.doc,
        values = { name = m.name, arguments = m.arguments } }
    end
  end
  local callType = types["call.function"]
  if callType then
    local ok, entries = pcall(calls.entries, kind)
    for _, entry in ipairs(ok and entries or {}) do
      list[#list + 1] = { name = "call.function", t = callType, call = entry.call, place = entry.place, label = entry.call.label }
    end
  end
  return list
end

-- What the list of blocks offers, with the messages read again, as the packages may have changed.
---@param self onlr.editor.Graph
function menus.offers(self, kind, types)
  self.messages = nil
  return menus.offersOf(kind, types)
end

-- Adds a block of an offer at a place of the board, joined to the pin that a dropped wire came from, through the new block's pin
-- given, as ":in:value"; refuses, with why, a second block of an event (DESIGN 6.8).
---@param self onlr.editor.Graph
function menus.addOffer(self, data, kind, types, offer, bx, by, fromPin, pin)
  local can, why = model.canAdd(data, kind, types, offer.name, offer.values)
  if not can then
    console.add(("%s cannot be added: %s"):format(offer.label, tostring(why)), "warn", nil, "onlr")
    return
  end
  local made
  self:change(offer.newProperty and "Add Property" or "Add Block", function(d)
    if offer.newProperty then
      d.properties = d.properties or {}
      d.properties[#d.properties + 1] = format.copy(offer.newProperty)
    end
    made = model.newBlock(d, offer.name, offer.t, bx, by, offer.call)
    for k, v in pairs(offer.values or {}) do
      made.values = made.values or {}
      made.values[k] = v
    end
    if offer.property then
      made.values = made.values or {}
      made.values.name = offer.property
    end
    if fromPin and pin and pin ~= "" then
      model.join(d, fromPin, made.id .. pin)
    end
  end)
  if made then
    self:choose({ made.id })
  end
end

-- The pin of a new block of an offer that a dropped wire's pin can join, as ":in:value", "" for no wire, or nil when none can. A
-- type is tried on a copy of the graph that holds the block; a call, of which there are many, by its pins' kinds alone, as
-- wires.meet weighs them, and the join itself checks the rest.
local function pinFor(data, kind, types, kinds, offer, fromPin, bx, by)
  if not fromPin then
    return ""
  end
  if offer.call then
    local id, side, name = model.parsePin(fromPin)
    local k = kinds[id] or { inputs = {}, outputs = {} }
    local call = offer.call
    if side == "out" then
      for _, input in ipairs(call.inputs) do
        if wires.meet(k.outputs[name] or "any", input.kind, kind) then
          return ":in:" .. input.name
        end
      end
    elseif side == "in" then
      for _, output in ipairs(call.outputs) do
        if wires.meet(output.kind, k.inputs[name] or "any", kind) then
          return ":out:" .. output.name
        end
      end
    elseif side == "flow" then
      return not call.pure and ":flowIn" or nil
    elseif side == "flowIn" then
      return not call.pure and ":flow:out" or nil
    end
    return nil
  end
  local copy = format.copy(data)
  if offer.newProperty then
    copy.properties = copy.properties or {}
    copy.properties[#copy.properties + 1] = offer.newProperty
  end
  local made = model.newBlock(copy, offer.name, offer.t, bx, by)
  for k, v in pairs(offer.values or {}) do
    made.values = made.values or {}
    made.values[k] = v
  end
  if offer.property then
    made.values = made.values or {}
    made.values.name = offer.property
  end
  local t = wires.typeOf({ [offer.name] = offer.t }, made) --[[@as onlr.BlockType]]
  local sides = {}
  for _, input in ipairs(t.inputs or {}) do
    sides[#sides + 1] = model.pinId(made.id, "in", input.name)
  end
  for _, output in ipairs(t.outputs or {}) do
    sides[#sides + 1] = model.pinId(made.id, "out", output.name)
  end
  if t.flowIn then
    sides[#sides + 1] = model.pinId(made.id, "flowIn")
  end
  for _, out in ipairs(t.flowOuts or {}) do
    sides[#sides + 1] = model.pinId(made.id, "flow", out)
  end
  for _, candidate in ipairs(sides) do
    if model.canJoin(copy, kind, types, fromPin, candidate) then
      return (candidate:gsub("^[^:]+", ""))
    end
  end
end

-- The list of blocks, as a right click opens it on empty space (DESIGN 13.9): one of the core's menus, as a panel's tab has, with
-- Search first, a submenu for each family of blocks, and in an ira-script Calls, whose submenus are where each comes from,
-- Calls › LÖVE › audio › Source.
---@param self onlr.editor.Graph
function menus.openList(self, _, _, bx, by, fromPin)
  local data, kind, types = self:graph()
  if not data then
    return
  end
  ---@cast types table
  -- with a wire dropped on empty space, only the blocks that can join it, each with the pin that it joins (pinFor)
  local offers = {}
  local kinds = fromPin and model.pinKinds(data, kind, types) or {}
  for _, offer in ipairs(self:offers(kind, types)) do
    offer.pin = pinFor(data, kind, types, kinds, offer, fromPin, bx, by)
    if offer.pin then
      offers[#offers + 1] = offer
    end
  end
  -- a wire dropped on empty space is offered each property that it can carry, as Get and its name, else a new property of its kind,
  -- since only a property gives some kinds, such as an image or a gradient (DESIGN 13.9)
  local properties = {}
  local getType = fromPin and types["property.get"]
  if getType then
    for _, p in ipairs(data.properties or {}) do
      local offer = { name = "property.get", t = getType, label = "Get " .. p.name, property = p.name }
      offer.pin = pinFor(data, kind, types, kinds, offer, fromPin, bx, by)
      if offer.pin then
        properties[#properties + 1] = offer
      end
    end
    local id, _, name = model.parsePin(fromPin)
    local pinKind = kinds[id] and kinds[id].inputs[name]
    if not properties[1] and pinKind then
      for _, propertyKind in ipairs(model.PROPERTY_KINDS[kind] or {}) do
        -- the first kind that gives such a pin, as a sound a love.Source's; a text's is a string, before a choice and a node file
        if not properties[1] and wires.propertyKind(propertyKind, kind) == pinKind then
          local new = model.newProperty(data, propertyKind)
          local offer = { name = "property.get", t = getType, label = ("New %s property"):format(model.kindLabel(propertyKind)),
            property = new.name, newProperty = new }
          offer.pin = pinFor(data, kind, types, kinds, offer, fromPin, bx, by)
          if offer.pin then
            properties[1] = offer
          end
        end
      end
    end
  end
  table.sort(offers, function(a, b)
    if (a.t.order or 0) ~= (b.t.order or 0) then
      return (a.t.order or 0) < (b.t.order or 0)
    end
    return a.label:lower() < b.label:lower()
  end)
  local basic = {}
  for _, k in ipairs(wires.KINDS.script) do
    basic[k] = true
  end
  -- a call that gives an object of a class, as body:get gives a love.Body, says so last in its tooltip, so the list's search,
  -- which reads tooltips, finds it by the class, Body (DESIGN 13.9)
  local function givesOf(call)
    local classes = {}
    for _, out in ipairs(call and call.outputs or {}) do
      if not basic[out.kind] and out.kind ~= "value" and out.kind ~= "any" then
        classes[#classes + 1] = out.kind
      end
    end
    return classes[1] and ("Gives " .. table.concat(classes, ", ")) or nil
  end
  local function entryOf(offer)
    -- its tooltip says what the block does, as the block's own does (DESIGN 13.9)
    local tooltip = offer.tooltip or offer.t.doc or (offer.call and offer.call.doc) or nil
    local gives = offer.call and givesOf(offer.call)
    if gives then
      tooltip = tooltip and (tooltip .. "\n" .. gives) or gives
    end
    return { label = offer.label, tooltip = tooltip, onClick = function()
      self:addOffer(assert(data), kind, types, offer, bx, by, fromPin, offer.pin)
    end }
  end
  local entries = {}
  -- on empty space, New property first: a submenu of the graph's kinds of property, each of which adds one of its kind and a Get
  -- Property block of it where the click was, as a wire dropped there offers one of the wire's kind (DESIGN 13.9)
  if not fromPin and types["property.get"] then
    local newEntries = {}
    for _, propertyKind in ipairs(model.PROPERTY_KINDS[kind] or {}) do
      local new = model.newProperty(data, propertyKind)
      newEntries[#newEntries + 1] = entryOf({ name = "property.get", t = types["property.get"], label = model.kindLabel(propertyKind),
        property = new.name, newProperty = new, pin = "",
        tooltip = ("Create %s property %s and add a Get block"):format(model.kindLabel(propertyKind), new.name) })
    end
    entries[#entries + 1] = { label = "New property", entries = newEntries }
    entries[#entries + 1] = { label = "New frame", tooltip = "Add a frame here, a titled box that groups blocks", onClick = function()
      self:addFrame(bx, by)
    end }
    entries[#entries + 1] = { line = true }
  end
  -- the properties first, each a block of its own
  for _, offer in ipairs(properties) do
    entries[#entries + 1] = entryOf(offer)
  end
  if properties[1] and offers[1] then
    entries[#entries + 1] = { line = true }
  end
  -- the families' submenus and Calls, of a list of offers, added to entries
  local function addMenus(list)
    local start = #entries
    local families, callsMenu = {}, nil
    for _, offer in ipairs(list) do
      if offer.call then
        -- the calls' submenus, by their places, in the order that they first come; each submenu's calls after its own submenus
        callsMenu = callsMenu or { label = "Calls", entries = {}, menus = {} }
        local at = callsMenu
        for _, part in ipairs(offer.place) do
          if not at.menus[part] then
            at.menus[part] = { label = part, entries = {}, menus = {}, calls = {} }
            at.entries[#at.entries + 1] = at.menus[part]
          end
          at = at.menus[part]
        end
        at.calls[#at.calls + 1] = entryOf(offer)
      else
        local family = offer.t.family or "other"
        if not families[family] then
          families[family] = { label = family:sub(1, 1):upper() .. family:sub(2), entries = {}, groups = {}, loose = {} }
          entries[#entries + 1] = families[family]
        end
        -- a type of a group, as an event's Keyboard, is in its family's submenu of that group, in the engine's order
        local menu = families[family]
        local group = offer.group or offer.t.group
        if group then
          if not menu.groups[group] then
            menu.groups[group] = { label = group, entries = {} }
            menu.entries[#menu.entries + 1] = menu.groups[group]
          end
          local groupList = menu.groups[group].entries
          groupList[#groupList + 1] = entryOf(offer)
        else
          menu.loose[#menu.loose + 1] = entryOf(offer)
        end
      end
    end
    -- a submenu holds its submenus, then its calls; the core's menu reads only label and entries
    local function finish(menu)
      for _, sub in ipairs(menu.entries) do
        finish(sub)
      end
      table.sort(menu.entries, function(a, b)
        return a.label:lower() < b.label:lower()
      end)
      table.sort(menu.calls or {}, function(a, b)
        return a.label:lower() < b.label:lower()
      end)
      if menu.calls and menu.calls[1] and menu.entries[1] then
        menu.entries[#menu.entries + 1] = { line = true }
      end
      for _, call in ipairs(menu.calls or {}) do
        menu.entries[#menu.entries + 1] = call
      end
      menu.menus, menu.calls = nil, nil
    end
    -- a family's groups, then its types of none, after a line
    for _, menu in pairs(families) do
      if menu.entries[1] and menu.loose[1] then
        menu.entries[#menu.entries + 1] = { line = true }
      end
      for _, entry in ipairs(menu.loose) do
        menu.entries[#menu.entries + 1] = entry
      end
      menu.groups, menu.loose = nil, nil
    end
    if callsMenu then
      finish(callsMenu)
      if #entries > start then
        entries[#entries + 1] = { line = true }
      end
      entries[#entries + 1] = callsMenu
    end
  end
  -- a dropped wire's offers that join it only through a pin that takes any value, as Print's, after the others under a heading of
  -- their own, so a value's own blocks come first (DESIGN 13.9)
  local exact, loose = {}, {}
  for _, offer in ipairs(offers) do
    if fromPin and model.takesAny(offer) and model.knownKind(kinds, fromPin) then
      loose[#loose + 1] = offer
    else
      exact[#exact + 1] = offer
    end
  end
  addMenus(exact)
  if loose[1] then
    if entries[1] then
      entries[#entries + 1] = { line = true }
    end
    entries[#entries + 1] = { label = "Takes any value", heading = true }
    addMenus(loose)
  end
  if not entries[1] then
    entries[1] = { label = "No block can join this wire", enabled = false }
  end
  self.panel:openMenu(entries)
end

return menus
