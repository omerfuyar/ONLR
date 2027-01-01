-- The game (DESIGN 12.1 and 12.6): the game, as an exported game runs it, with the link beside it.
-- The editor stops, pauses and steps it, watches its running tree, and changes a running value.

local part = ...
local link = part("link")
local treeview = part("treeview")
local records = part("records")
local phones = part("phones")
local phone = part("phone")
local overlay = part("overlay")
local swap = part("swap")
local assets = part("assets")
local sounds = part("sounds")
local ffi = require("ffi")

local data = require("onlr.library.data")
local life = require("onlr.library.life")
local checks = require("onlr.library.checks")
local property = require("onlr.library.property")
local nodes = require("onlr.library.node")

local game = {}

local onlr
-- What the engine's loop reads and says of each turn (onlr.loop._runner).
local state = { paused = false, step = false, ran = false, updateTime = 0, drawTime = 0 }

-- A running node has no id of a file, so each gets a number for the link.
local numbers = setmetatable({}, { __mode = "k" })
local byNumber = setmetatable({}, { __mode = "v" })
local count = 0

local function numberOf(node)
  local n = numbers[node]
  if not n then
    count = count + 1
    n = count
    numbers[node] = n
    byNumber[n] = node
  end
  return n
end

local watchTree = false
---@type integer[]
local watched = {}
local lastTree, treeTime, valuesTime = nil, 0, 0
-- life's version and each node's name when the tree was sent last, so the tree is made only when it changed
local sentVersion
local sentNames = setmetatable({}, { __mode = "k" })
-- when the stats were sent last, and at first the time of the first turn: before it, however long the game loaded, no frame ran to tell of
local statsTime
-- the time of update and of draw in each of the last frames that the game ran, in milliseconds, the oldest first, and how many of them the
-- editor does not have yet (DESIGN 12.6)
local FRAMES = 240
local updates, draws, unsent, framesTime = {}, {}, 0, 0
-- the number of the editor's last change that was made here, which the values name, so the editor knows which of its own they lack
local made = 0

-- The running tree: each node's number, name, parent and components' types.
local function tree()
  local list = {}
  local function walk(node, parent)
    local types = {}
    for i, r in ipairs(node._records) do
      types[i] = r.type.name
    end
    local n = numberOf(node)
    list[#list + 1] = { n = n, name = node.name, parent = parent, components = types, active = node._active, root = node == onlr.tree.root or nil }
    for _, child in ipairs(node._children) do
      walk(child, n)
    end
  end
  if onlr.tree.top then
    walk(onlr.tree.top, nil)
  end
  return list
end

-- Whether a node's name changed since the tree was sent, which life's version does not tell, as a name is a field.
-- It walks the tree and makes nothing, so it costs little against making and writing the tree.
local function renamed(node)
  if sentNames[node] ~= node.name then
    return true
  end
  local children = node._children
  for i = 1, #children do
    if renamed(children[i]) then
      return true
    end
  end
  return false
end

local function noteNames(node)
  sentNames[node] = node.name
  local children = node._children
  for i = 1, #children do
    noteNames(children[i])
  end
end

-- A property's value as the link carries it: a reference as what it names, and false for a list's item that names nothing, so the items
-- after it keep their numbers (DESIGN 12.6).
local function carried(decl, value)
  local kind = decl.kind
  if value == nil then
    return nil
  elseif kind == "list" then
    local list = {}
    for i, item in ipairs(value) do
      item = carried(decl.item, item)
      list[i] = item ~= nil and item
    end
    return list
  elseif kind == "group" then
    local group = {}
    for field, fieldDecl in pairs(decl.fields) do
      group[field] = carried(fieldDecl, value[field])
    end
    return group
  elseif kind == "values" then
    -- a shader's values, by its names for them, of which an image is a file
    local values = {}
    for name, v in pairs(value) do
      values[name] = type(v) == "userdata" and data.paths[v] or v
    end
    return values
  elseif kind == "image" or kind == "sound" or kind == "font" or kind == "shader" or kind == "tileset" then
    return data.paths[value]
  elseif kind == "node" then
    return nodes.isNode(value) and numberOf(value) or nil
  elseif kind == "component" then
    return type(value) == "table" and nodes.isNode(value.node) and numberOf(value.node) or nil
  end
  return value
end

-- The watched nodes' places and their components' values, with the types in the order that they run in, and for a node that a node file
-- made, that file and the node's path of ids in it, where the inspector's Keep writes a value (DESIGN 12.6).
---@param asked integer[] the nodes' numbers
local function values(asked)
  local list = {}
  for _, n in ipairs(asked) do
    local node = byNumber[n]
    if node and not node._gone then
      local components, order = {}, {}
      for i, r in ipairs(node._records) do
        local held = { enabled = r.enabled }
        for _, p in ipairs(r.type.properties) do
          held[p.name] = carried(p.decl, r.component[p.name])
        end
        components[r.type.name], order[i] = held, r.type.name
      end
      list[#list + 1] = {
        n = n, file = node._from, path = node._path, name = node.name, posX = node.posX, posY = node.posY, rot = node.rot, sclX = node.sclX, sclY = node.sclY,
        z = node._z, active = node._active, tags = node:getTags(), components = components, order = order, anchor = treeview.anchored(node),
      }
    end
  end
  return list
end

-- Whether the editor gave the game's window a size of its list, as a phone's, in place of the manifest's.
local sized = false

-- The phone that the game plays on, as long as its window has the size that the editor gave it for one (DESIGN 14.3).
---@return onlr.Phone?
local function playedOn()
  return sized and phones.of(love.graphics.getDimensions()) or nil
end

-- The node views that show the running game (DESIGN 12.6), by the editor's number for each: their place, zoom, size and chosen
-- nodes, as the preview's views have them.
---@type table<integer, table>
local views = {}
-- How often a view of the running game is drawn, a second at most: a frame goes through the link each time.
local VIEW_RATE = 30

-- A running node as the editor knows it in a node view: its number, as text, as a node file's nodes are known by their paths.
local function idOf(node)
  return tostring(numberOf(node))
end

-- The bounds of a frame, as the editor gets them (DESIGN 12.6), as records of numbers (runner/records.lua) in the message's block,
-- which records and order count: the first frame of a view, or the next after the editor asked them all again, sends every record, as
-- full; the next, only the records that changed or came into the view since the last, then the numbers of all the nodes, in the order
-- of drawing, only when that order changed, as when a node came or went. So a game whose nodes stand still sends next to nothing.
-- The records are written into one of the view's two buffers, and compared with the other, which holds the last frame's. The message's text
-- has the parts of the chosen node's bounds, which the Shape tool's handles are on (DESIGN 13.3), each time: they may change while its record,
-- which holds them all together, stays the same.
local function boundsMessage(view, nodes, extents)
  local count = #nodes
  local current = records.buffer(view.spare, count)
  local data = current.data
  local index, errors = {}, nil
  for i, node in ipairs(nodes) do
    local n, parent, extent = numberOf(node), node._parent, extents[node]
    records.write(data, i - 1, n, parent and numberOf(parent) or -1, extent.place, extent.rect, node, node._errors ~= nil, extent.holds, extent.cuts)
    index[n] = i - 1
    if node._errors then
      errors = errors or {}
      errors[tostring(n)] = node._errors
    end
  end
  local last = view.last
  view.spare, view.last = last and last.buffer, { buffer = current, index = index, count = count }
  local message = { type = "bounds", view = view.id, errors = errors, parts = {} }
  for id in pairs(view.chosen) do
    local node = byNumber[tonumber(id)]
    message.parts[id] = node and not node._gone and treeview.partsOf(node) or nil
  end
  if not last then
    message.full, message.records = true, count
    return message, ffi.string(data, count * records.BYTES)
  end
  -- the changed records, then the order, into a buffer of their own
  local out = records.buffer(view.out, count + math.ceil(count / records.RECORD))
  view.out = out
  local changed, before = 0, last.buffer.data
  for i = 0, count - 1 do
    local j = last.index[data[i * records.RECORD]]
    if not j or not records.same(data, i, before, j) then
      ffi.copy(out.data + changed * records.RECORD, data + i * records.RECORD, records.BYTES)
      changed = changed + 1
    end
  end
  local reordered = count ~= last.count
  for i = 0, reordered and -1 or count - 1 do
    if data[i * records.RECORD] ~= before[i * records.RECORD] then
      reordered = true
      break
    end
  end
  local at = changed * records.RECORD
  if reordered then
    for i = 0, count - 1 do
      out.data[at + i] = data[i * records.RECORD]
    end
  end
  message.records, message.order = changed, reordered and count or nil
  return message, ffi.string(out.data, (at + (reordered and count or 0)) * 8)
end

-- Draws a view of the running tree, and sends its frame and the bounds of the nodes in it, with each frame, as the game moves its
-- nodes. The draw passes over the nodes out of the view, by the bounds worked out for it (DESIGN 12.6).
local function drawView(view, now)
  view.drawn = now
  local root = onlr.tree.top
  local function chosen(node)
    return view.chosen[idOf(node)] == true
  end
  local nodes = root and treeview.boundsInView(view, root, chosen) or {}
  local data = treeview.draw(view, root, nil, chosen)
  local extents = view.extents
  view.extents = nil
  if not data then
    return
  end
  view.inFlight = view.inFlight + 1
  -- with the game's screen as it is now, as the window's size may have changed
  link.sendFrame(view, { type = "frame", view = view.id, width = view.width, height = view.height, x = view.x, y = view.y, zoom = view.zoom,
    background = view.background, screen = treeview.screenOf(playedOn()) }, data)
  -- after the frame, so the editor shows it before it reads them (DESIGN 12.4)
  link.send(boundsMessage(view, nodes, extents or {}))
end

local handlers = {}

-- What holds a game that nobody sees (DESIGN 12.8, runner/held.lua); nil in one that the user plays.
local held ---@type table?
-- What gives a game to the editor's Game panel (DESIGN 12.10, runner/panel.lua); nil in one with a window of its own.
local panel ---@type table?

-- The runner's function that sends an error to the editor (runner/init.lua).
---@type fun(message: any, traceback: string?)
local report

-- Files that changed on disk: from this frame on, the game shows and plays them, and runs their new code (DESIGN 12.7).
function handlers.swap(message)
  local swapped, later = {}, {}
  for _, file in ipairs(message.files) do
    local what, err = assets.file(file)
    local had = "file"
    if not what and not err and file:match("%.lua$") then
      what, err = swap.file(file)
      had = "code"
    end
    if what and what ~= "made" then
      table.insert(what == "swapped" and swapped or later, file)
    elseif err then
      report(("%s\nThe game goes on with the %s that it had."):format(err, had))
    end
  end
  if swapped[1] or later[1] then
    link.send({ type = "swap", swapped = swapped, later = later })
  end
end

-- A node view that shows the running game: its place, zoom, size and chosen nodes, or closed.
function handlers.view(message)
  if message.closed then
    if views[message.id] then
      link.dropMemory(views[message.id])
    end
    views[message.id] = nil
    return
  end
  local view = views[message.id]
    or { id = message.id, running = true, inFlight = 0, drawn = 0, chosen = {}, x = 0, y = 0, zoom = 1, width = 0, height = 0 }
  views[message.id] = view
  view.x, view.y, view.zoom = message.x or view.x, message.y or view.y, message.zoom or view.zoom
  view.width, view.height = math.floor(message.width or view.width), math.floor(message.height or view.height)
  -- what the node view's Overlays bar leaves out of its marks and shaders (DESIGN 13.3); the running game moves whatever Motion says
  view.overlays = message.overlays or view.overlays
  -- the editor lacks some of the nodes' bounds, so the next frame sends them all (DESIGN 12.6)
  if message.fresh then
    view.last = nil
  end
  if message.chosen then
    view.chosen = {}
    for _, id in ipairs(message.chosen) do
      view.chosen[id] = true
    end
  end
end

-- The editor has taken the view's oldest frame on its way, and its slot of memory may be written again.
function handlers.shown(message)
  local view = views[message.id]
  if view then
    view.inFlight = math.max(0, view.inFlight - 1)
  end
end

-- The editor cannot open the memory that the frames lie in: they go through the link from now on (DESIGN 12.4).
function handlers.memory(message)
  if message.ok == false then
    link.memory = false
  end
end

-- What the Game panel says: its size, its keys and its pointer (DESIGN 12.10).
function handlers.panel(message)
  if panel then
    panel.take(message)
  end
end

function handlers.stop()
  love.event.quit(0)
  if held then
    held.over = true
  end
end

function handlers.pause()
  state.paused = true
end

function handlers.resume()
  state.paused = false
end

function handlers.step()
  state.paused = true
  state.step = true
end

-- Which running nodes to send, or none.
function handlers.watch(message)
  watchTree = message.tree and true or false
  watched = message.nodes or {}
  lastTree, sentVersion = nil, nil
  treeTime, valuesTime = 0, 0
end

local PLACE = { name = true, posX = true, posY = true, rot = true, sclX = true, sclY = true }

-- What a shader's value is to change, which knows it by its name alone.
local SHADERS = { kind = "value" }

-- Changes a component's value where a path of names, and of the numbers of a list's items, leads to, such as motion, speed and max: in place,
-- as a script does it, so whatever else holds the group or the list sees it too. With the message's edit, it adds the item or takes it out,
-- which a script does with table.insert and table.remove. A reference stays, and nothing changes where the game has no such value any more, as
-- after a script took the item out of its list.
---@param r onlr.Record
---@param message table
local function change(r, message)
  local decl, holder = { fields = {} }, r.component ---@type table, any
  for _, p in ipairs(r.type.properties) do
    decl.fields[p.name] = p.decl
  end
  local path, edit = message.path, message.edit
  for i, step in ipairs(path) do
    holder = i == 1 and holder or holder[path[i - 1]]
    local inside = decl.fields and decl.fields[step] or decl.item or decl.kind == "values" and SHADERS or nil
    if not inside or type(holder) ~= "table" or decl.item and holder[step] == nil and edit ~= "add" then
      return
    end
    decl = inside
  end
  local last = path[#path]
  -- a value goes from its form in a node file to the component's, as when the engine loads one
  local function value()
    if decl == SHADERS then
      return message.value
    end
    local ctx = { file = "the editor", node = r.node.name, component = r.type.name, holds = r.holds, lenient = true }
    return property.convert(decl, message.value, ctx, tostring(last), function() end)
  end
  if edit == "add" then
    table.insert(holder, math.min(last, #holder + 1), value())
  elseif edit == "remove" then
    table.remove(holder, last)
  elseif not (decl.fields or decl.item or checks.isNone(decl.kind, "")) then
    -- a kind that names a file, a node or a component is one that can name none
    holder[last] = value()
  end
end

-- A new value for a running node, set between two frames, as a script sets a field.
-- A node's active and z and a component's enabled are set through their functions.
function handlers.set(message)
  made = message.number
  local node = byNumber[message.node]
  if not node or node._gone then
    return
  end
  if message.component then
    local c = node._byType[message.component]
    if not c then
      return
    end
    if message.path[1] == "enabled" then
      c:setEnabled(message.value)
    else
      change(life.records[c], message)
    end
  elseif PLACE[message.field] then
    node[message.field] = message.value
  elseif message.field == "z" then
    node:setZ(message.value)
  elseif message.field == "active" then
    node:setActive(message.value)
  elseif message.field == "tags" then
    for _, tag in ipairs(node:getTags()) do
      node:removeTag(tag)
    end
    for _, tag in ipairs(message.value) do
      node:addTag(tag)
    end
  end
end

-- The state machine that the States workspace shows (DESIGN 12.6, 13.13), a component of a type that declares editorStates (6.5): the
-- message that asked for it, the running node that holds it, and what was sent of it last.
local askedMachine, machineNode, sentMachine ---@type table?, table?, string?
local machineTime = 0

function handlers.machine(message)
  askedMachine = (message.node or message.file) and message or nil
  machineNode, sentMachine, machineTime = nil, nil, 0
end

---What a type with editorStates has, as component.lua checked it.
---@class onlr.runner.Machine : onlr.Component
---@field getState fun(self: table): string
---@field getLastChange fun(self: table): string?, string?, string?
---@field can fun(self: table, event: string): boolean
---@field fire fun(self: table, event: string): boolean

---@return onlr.runner.Machine?
---@return string? typeName
local function machineOf(node)
  for _, r in ipairs(node._records) do
    if r.type.states then
      return r.component --[[@as onlr.runner.Machine]], r.type.name
    end
  end
end

-- Whether a running node is made of the asked node of a node file, also through an instance of the file, by the node's own id there, or by
-- the end of its path, which starts with the instance's.
local function madeOf(node, asked)
  local file, path = asked.file, asked.path
  if not (file and path and node._path) then
    return false
  end
  return node._from == file and node._path == path or node._file == file and node._id == path or node._path:sub(-#path - 1) == "/" .. path
end

-- The running node whose machine is shown: the one that the user chose, while it has one, else the first that is made of the file's node.
-- It stays the same as long as it is there.
local function findMachine(asked)
  local function walk(node)
    if madeOf(node, asked) and machineOf(node) then
      return node
    end
    for _, child in ipairs(node._children) do
      local found = walk(child)
      if found then
        return found
      end
    end
  end
  local node = asked.node and byNumber[asked.node]
  if node and not node._gone and machineOf(node) then
    return node
  end
  return onlr.tree.top and walk(onlr.tree.top) or nil
end

-- Sends the shown machine when it changed: its state, and the event that changed it last with the states that it left and entered.
local function sendMachine()
  local node = machineNode
  if not node or node._gone or not machineOf(node) then
    node = findMachine(askedMachine)
    machineNode = node
  end
  local out = { type = "machine" }
  if node then
    local machine, typeName = machineOf(node)
    ---@cast machine -nil
    local event, from, to = machine:getLastChange()
    out.node, out.name, out.component = numberOf(node), node.name, typeName
    out.file, out.path, out.same = node._from, node._path, madeOf(node, askedMachine)
    out.state, out.event, out.from, out.to = machine:getState(), event, from, to
  end
  local text = link.write(out)
  if text ~= sentMachine then
    sentMachine = text
    link.send(out)
  end
end

-- Whether the Sound workspace watches what sounds and the mixer's volumes (DESIGN 12.9), and when they were sent last.
local watchSounds, soundsTime = false, 0

function handlers.sounds(message)
  watchSounds, soundsTime = message.on == true, 0
end

local function sendSounds()
  local playing, mixer = sounds.ofGame(onlr.tree.top)
  link.send({ type = "sounds", playing = playing, master = love.audio and love.audio.getVolume() or 1, node = mixer and values({ numberOf(mixer) })[1] or nil,
    made = made })
end

-- Fires an event of a running machine, as a script does, between two frames; one that cannot be fired any more does nothing.
function handlers.fire(message)
  if held then
    tree() -- a held game's nodes have their numbers also before the editor asked for the tree
  end
  local node = byNumber[message.node]
  local machine = node and not node._gone and machineOf(node)
  local can = machine and machine:can(message.event) or false
  if machine and can then
    machine:fire(message.event)
  end
  if held then
    link.send({ type = "fired", fired = can, state = machine and machine:getState() or nil })
  end
end

-- Keeps the times of the frame that ended; a paused one ran nothing, so the graph of them stands still and can be read.
local function keepTimes()
  if state.ran then
    updates[#updates + 1], draws[#draws + 1] = state.updateTime * 1000, state.drawTime * 1000
    if #updates > FRAMES then
      table.remove(updates, 1)
      table.remove(draws, 1)
    end
    unsent = math.min(unsent + 1, FRAMES)
  end
  state.ran = false
end

-- The mean of the last numbers of a list.
local function mean(list, count)
  local sum = 0
  for i = #list - count + 1, #list do
    sum = sum + list[i]
  end
  return sum / count
end

-- Sets what the editor draws over the game's window at the end of each frame: an image that the game gave the pointer, where no screen shows it,
-- the phone that it plays on, and the times of its frames.
---@param times boolean?
local function setOver(times)
  local hidden = held or panel
  state.over = (sized or times or hidden) and function()
    overlay.draw(playedOn(), times and updates or nil, draws, hidden and part("input").drawPointer or nil)
  end or nil
end

-- Whether the game's window shows the times of its frames, as the editor's setting onlr.frameTimesInGame says (DESIGN 12.6).
function handlers.frameTimes(message)
  setOver(message.shown)
end

-- What the editor asks of a game that it holds (DESIGN 12.8): to go on for some seconds, a picture of its window, and its nodes, or the values of
-- one of them, which answer at once.

function handlers.run(message)
  assert(held).run(message)
end

function handlers.picture()
  assert(held).picture()
end

function handlers.nodes(message)
  local all = tree()
  if not message.node then
    return link.send({ type = "nodes", nodes = all })
  end
  local list = values({ message.node })
  local machine = list[1] and machineOf(byNumber[message.node])
  if machine then
    list[1].state = machine:getState()
  end
  link.send({ type = "nodes", nodes = list })
end

-- Called once in each turn of the engine's loop: reads the link, and sends what the editor watches.
local function frame()
  if held then
    held.turn()
  elseif panel then
    panel.turn()
  end
  keepTimes()
  for _, item in ipairs(link.poll()) do
    local handler = handlers[item[1].type]
    if handler then
      handler(item[1], item[2])
    end
  end
  if link.closed and game.linked then
    -- The editor is gone, so the game ends too.
    love.event.quit(0)
    game.linked = false
  end
  local now = love.timer.getTime()
  -- four times a second, the tree, when it changed
  local top = onlr.tree.top
  local due = watchTree and now - treeTime >= 0.25
  if due then
    treeTime = now
  end
  if due and (life.version ~= sentVersion or (top and renamed(top))) then
    sentVersion = life.version
    if top then
      noteNames(top)
    end
    local list = tree()
    local text = link.write(list)
    if text ~= lastTree then
      lastTree = text
      link.send({ type = "tree", nodes = list })
    end
  end
  -- twice a second, the frames a second, the mean time of update and draw in the frames of about that half second, in milliseconds, and
  -- what the game's memory holds, in bytes (DESIGN 12.6)
  statsTime = statsTime or now
  if now - statsTime >= 0.5 then
    statsTime = now
    local fps = love.timer.getFPS()
    local count = math.min(math.max(1, math.ceil(fps / 2)), #updates)
    link.send({
      type = "stats", fps = fps,
      update = count > 0 and mean(updates, count) or nil, draw = count > 0 and mean(draws, count) or nil,
      memory = math.floor(collectgarbage("count") * 1024),
      images = love.graphics and love.graphics.isActive() and love.graphics.getStats().texturememory or nil,
    })
  end
  -- ten times a second, the times of the frames since the last, update and draw by turns, in whole microseconds, which are short to write
  if unsent > 0 and now - framesTime >= 0.1 then
    local times = {}
    for i = #updates - unsent + 1, #updates do
      times[#times + 1], times[#times + 2] = math.floor(updates[i] * 1000 + 0.5), math.floor(draws[i] * 1000 + 0.5)
    end
    link.send({ type = "frames", times = times })
    framesTime, unsent = now, 0
  end
  -- the views of the running game, each while fewer than two of its frames are on their way, at most VIEW_RATE times a second
  for _, view in pairs(views) do
    if view.inFlight < link.IN_FLIGHT and now - view.drawn >= 1 / VIEW_RATE then
      drawView(view, now)
    end
  end
  if askedMachine and now - machineTime >= 0.1 then
    machineTime = now
    sendMachine()
  end
  if watchSounds and now - soundsTime >= 1 / 20 then
    soundsTime = now
    sendSounds()
  end
  if #watched > 0 and now - valuesTime >= 0.1 then
    valuesTime = now
    link.send({ type = "values", nodes = values(watched), made = made })
  end
end

---Starts the game with the link beside it: called from onlr.start, in main.lua.
---@param engine onlr
---@param options table<string, string> the editor's arguments
---@param sendError fun(message: any, traceback: string?)
function game.start(engine, options, sendError)
  onlr, report = engine, sendError
  game.linked = not link.closed
  if options.start then
    onlr.tree._startNode = options.start
  end
  state.frame = frame
  local width, height = (options.size or ""):match("^(%d+)x(%d+)$")
  sized = width ~= nil and phones.of(tonumber(width), tonumber(height)) ~= nil
  if sized then
    phone.stand()
  end
  onlr.loop._runner = state
  if options.held then
    held = part("held")
    held.start(state)
  elseif options.panel then
    panel = part("panel")
    panel.start()
  end
  setOver(false)
  -- A game with a love.run of its own does not run the engine's loop, so the link is read when its frame ends.
  local endFrame = onlr.loop.endFrame
  onlr.loop.endFrame = function()
    endFrame()
    if not onlr.loop._running then
      frame()
      while held and held.still() do
        frame()
      end
    end
  end
  life.mode = "game"
end

return game
