-- The preview (DESIGN 12.3 to 12.5): it draws views of node files for the editor's node views, and answers
-- what a component type declares. It runs no game: no load, update or event reaches a component.
-- It draws a view only when the editor asked, and while fewer than two of the view's frames are on their way (DESIGN 12.4).
---@diagnostic disable: invisible -- the engine reads the fields of its nodes that a script does not see

local part = ...
local link = part("link")
local treeview = part("treeview")
local shaderview = part("shaderview")
local ordered, mark = treeview.ordered, treeview.mark

local onlr = require("onlr")
local data = require("onlr.library.data")
local life = require("onlr.library.life")
local build = require("onlr.library.build")
local component = require("onlr.library.component")
local shaders = require("onlr.library.shader")
local graph = require("onlr.library.graph")
local save = require("onlr.library.save")
local richtext = require("onlr.library.richtext")

local preview = {}

---A view: a node file as the preview draws it.
---@class onlr.View
---@field id integer the editor's number for it
---@field path string the node file
---@field overlays table? what the editor's node view leaves out: each overlay that is off is false (DESIGN 13.3)
---@field x number the point of the world at the view's top left
---@field y number
---@field zoom number
---@field width integer in pixels
---@field height integer
---@field chosen table<string, boolean> the chosen nodes, by their paths of ids
---@field hidden table<string, boolean> the nodes that the user hid in the node view, which draw nothing there, nor the nodes under them
---@field root onlr.Node? its nodes, or nil when the file did not load
---@field scope onlr.Scope? its nodes by their ids
---@field loaded string? the node file that it was last made from, whether it loaded or not
---@field files table<string, boolean>? the node files that its nodes come from: its own and its instances' bases
---@field dirty boolean it must be drawn again
---@field moved number? when its chosen nodes moved last, or nil when none moves (DESIGN 6.5)
---@field boundsDue boolean? its nodes changed, so all their bounds are sent again
---@field boundsChanged table<onlr.Node, boolean>? the nodes that an edit changed, whose bounds and those under them are sent again
---@field inFlight integer how many of its frames the editor has not taken yet, at most link.IN_FLIGHT (DESIGN 12.4)
---@field memory onlr.memory.region? where its frames' pixels lie, which the editor shares (DESIGN 12.4)
---@field slot integer? the slot of its memory that its last frame went in
---@field canvas love.Canvas?
---@field swapped love.Canvas?
---@field ghost onlr.Node? what a file dragged over the node view makes when it drops, drawn half seen under its first node (DESIGN 13.3)
---@field ghostText string? the node file of the ghost, which the editor sent
---@field ghostCanvas love.Canvas?
---@field keepOrder boolean? set by the preview, so treeview.draw keeps the order of drawing in orders (DESIGN 12.4)
---@field orders table? the kept order of drawing, which the preview drops when the order may have changed
---@field extents table<onlr.Node, table> where each node draws, as a rectangle in the world, so a view draws only the nodes in it;
---the preview drops a node's, and those of the nodes under it, when its place or its values change (DESIGN 12.4)

---@type table<integer, onlr.View>
local views = {}

-- A node of a view by its path of ids, which the editor knows it by.
local function pathOf(node)
  return node._path
end

local function send(message, block)
  link.send(message, block)
end

-- Calls loadEditor on a node's components, in the order that they load, so one finds those that it needs ready (DESIGN 6.5).
-- A loadEditor that fails marks its node, as a drawEditor does, and the others go on.
local function loadEditor(node)
  for _, r in ipairs(node._records) do
    local c = r.component
    if c.loadEditor then
      local ok, err = pcall(c.loadEditor, c)
      if not ok then
        mark(node, tostring(err))
      end
    end
  end
end

-- Drops where a node and the nodes under it draw, which the view's next draw works out again (DESIGN 12.4): after a change of the
-- node's place or values, or a step of its updateEditor.
local function dropExtents(view, node)
  view.extents[node] = nil
  for _, child in ipairs(node._children) do
    dropExtents(view, child)
  end
end

-- Forgets a view's nodes: the engine lets go of their components and of the files that they held, so a long session does not
-- keep every view it ever made (DESIGN 12.3). The preview never called their load, so no destroy is called.
local function forget(view)
  if view.root then
    life.finish(view.root, data)
  end
  -- the kept order of drawing holds the old nodes too (DESIGN 12.4)
  view.root, view.scope, view.files, view.orders = nil, nil, nil, nil
  view.extents = setmetatable({}, { __mode = "k" })
end

-- Makes a view's ghost from the node file that the editor made of the dragged files, as their drop would add them under the view's first
-- node, or forgets it for false (DESIGN 13.3). It is a node file of its own, kept by a name that no file of the project has.
local function setGhost(view, text)
  if (text or nil) == view.ghostText then
    return
  end
  if view.ghost then
    life.finish(view.ghost, data)
  end
  local name = "?ghost/" .. view.id
  view.ghost, view.ghostText = nil, text or nil
  data.texts[name] = text or nil
  data.forget(name)
  if text then
    local ok, root = pcall(build.file, name, true)
    if ok then
      view.ghost = root
      for _, entry in ipairs(ordered(root)) do
        loadEditor(entry.node)
      end
    end
  end
  view.dirty = true
end

-- Makes a view's nodes from its node file, as the editor holds it. A file that does not load leaves the view empty.
-- The old nodes are forgotten after the new ones are made, so the files that both hold are not read again.
local function load(view)
  view.loaded = view.path
  local ok, root, scope = pcall(build.file, view.path, true)
  forget(view)
  if ok then
    view.root, view.scope, view.files = root, scope, {}
    for _, entry in ipairs(ordered(root)) do
      view.files[entry.node._file or view.path] = true
      if entry.node._base then
        -- a base that does not load now may come, or be mended
        view.files[entry.node._base] = true
      end
      loadEditor(entry.node)
    end
  else
    -- the editor names the file and the line itself, so the message has neither
    local message, at = tostring(root), view.path .. ": "
    local file, line, rest = message:match("^([^:\n]+):(%d+): (.*)$")
    if not rest and message:sub(1, #at) == at then
      rest = message:sub(#at + 1)
    end
    send({ type = "error", view = view.id, path = view.path, message = rest or message, file = file or view.path, line = tonumber(line) })
  end
  view.dirty = true
  view.boundsDue = true
end

local function loadAll()
  for _, view in pairs(views) do
    load(view)
  end
end

-- Project-wide preview setup from manifest.topNode (DESIGN 12.3): builds the top node file, calls loadEditor on each of its
-- components (for example, components that register custom rich-text marks), and finishes the tree immediately so no extra resources
-- stay allocated. Re-runs when manifest.lua or the top node file (or any of its instance bases) changes.
local topLoaded = false
---@type table<string, boolean>?
local topFiles

local function loadTop()
  topLoaded = true
  topFiles = { ["manifest.lua"] = true }
  onlr.setScreenSize(nil, nil)
  local okManifest, manifest = pcall(data.read, "manifest.lua")
  local path = okManifest and type(manifest) == "table" and type(manifest.topNode) == "string" and manifest.topNode ~= "" and manifest.topNode or nil
  if not path then
    return
  end
  topFiles[path] = true
  local ok, root = pcall(build.file, path, true)
  if ok then
    -- the size that the game gets from the top node's onlr.screen, which the preview never enables, so a camera's frame shows what the
    -- camera shows (DESIGN 11.10)
    for _, r in ipairs(root._active and root._records or {}) do
      local c = r.component ---@type table
      if r.enabled and r.type.name == "onlr.screen" then
        onlr.setScreenSize(c:getGameSize())
      end
    end
    for _, entry in ipairs(ordered(root)) do
      topFiles[entry.node._file or path] = true
      topFiles[entry.node._base or path] = true
      loadEditor(entry.node)
    end
    life.finish(root, data)
  end
end

local function ensureTop()
  if not topLoaded then
    loadTop()
  end
end

-- Sends the nodes' bounds, in each node's own space, with its place in the world (DESIGN 12.3): all of them, as a list in the order of
-- drawing, or after edits only those of the edited nodes and of the nodes under them, as changed, which the editor puts in place of
-- what it has. So a drag in a file of thousands of nodes sends a few of them.
local function sendBounds(view)
  local message = { type = "bounds", view = view.id, path = view.path }
  local ok, result = pcall(function()
    if view.boundsDue or not view.root then
      return view.root and treeview.bounds(view.root, pathOf) or {}
    end
    return treeview.boundsUnder(view.boundsChanged or {}, pathOf)
  end)
  if not ok then
    view.boundsDue, view.boundsChanged = false, nil
    send({ type = "error", view = view.id, path = view.path, file = view.path, message = tostring(result) })
    return
  end
  if view.boundsDue or not view.root then
    message.nodes = result
  else
    message.changed = result
  end
  view.boundsDue, view.boundsChanged = false, nil
  send(message)
end

-- Draws a view into its canvas, and sends its pixels as a frame (DESIGN 12.4).
local function draw(view)
  view.dirty = false
  view.keepOrder = true
  local depth = love.graphics.getStackDepth()
  local ok, data, failed = pcall(treeview.draw, view, view.root, next(view.hidden) and function(node)
    return view.hidden[node._path] == true
  end or nil, function(node)
    return view.chosen[node._path] == true
  end)
  if not ok then
    while love.graphics.getStackDepth() > depth do
      love.graphics.pop()
    end
    love.graphics.setCanvas()
    view.boundsDue, view.boundsChanged = false, nil
    send({ type = "error", view = view.id, path = view.path, file = view.path, message = tostring(data) })
    return
  end
  if not data then
    return
  end
  view.inFlight = view.inFlight + 1
  link.sendFrame(view, { type = "frame", view = view.id, path = view.path, width = view.canvas:getWidth(), height = view.canvas:getHeight(),
    x = view.x, y = view.y, zoom = view.zoom, background = view.background }, data)
  -- after the frame, so the editor shows it before it reads them
  if failed then
    view.boundsDue = true
  end
  if view.boundsDue or view.boundsChanged then
    sendBounds(view)
  end
end

-- A declaration as the editor gets it: its kind, default and options, and for a group its fields in their order.
local function declared(name, decl)
  local out = { name = name, kind = decl.kind, default = decl.default, options = decl.options, type = decl.type }
  if decl.item then
    out.item = declared(nil, decl.item)
  end
  if decl.fields then
    local fields = {}
    for field, fieldDecl in pairs(decl.fields) do
      fields[#fields + 1] = declared(field, fieldDecl)
      fields[#fields].order = fieldDecl.order
    end
    table.sort(fields, function(a, b)
      return a.order < b.order
    end)
    out.fields = fields
  end
  return out
end

-- Answers what a component type declares: its icon for the node view, its properties in their order, with whether a save keeps each, the
-- types that it needs, and whether its components show something in the node view, and have bounds there (DESIGN 12.5).
local function answer(name)
  local ok, info = pcall(component.type, name)
  if not ok then
    send({ type = "answer", name = name, error = tostring(info) })
    return
  end
  local properties = {}
  for i, p in ipairs(info.properties) do
    properties[i] = declared(p.name, p.decl)
    properties[i].kept = save._kept(p.decl)
  end
  send({
    type = "answer",
    name = name,
    file = info.file,
    description = info.description,
    icon = info.icon,
    properties = properties,
    needs = info.needs,
    conflicts = info.conflicts,
    shows = info.table.drawEditor ~= nil or info.table.drawMarks ~= nil,
    bounds = info.table.bounds ~= nil,
  })
end

-- What the editor asks of a shader (DESIGN 6.7, 12.5): the values that a GLSL file's text declares, with their notes, or an
-- ira-shader's properties, and with what each starts with; the error of a shader that does not compile, or of a graph that cannot be built,
-- with the block that it names; and a warning when it fails as GLSL ES, which a phone runs, or asks for GLSL 3.
local function answerShader(path)
  local read = shaders.read(path)
  for _, value in ipairs(read.values --[[@as table[] ]]) do
    value.start = shaders.start(value)
  end
  local out = { type = "shaderAnswer", path = path, values = read.values, error = read.error, block = read.block }
  local text = read.text
  if text then
    local ok, err = pcall(love.graphics.newShader, text)
    if not ok then
      out.error, out.block = shaders.message(path, err, read.lines)
    else
      local phone, why = love.graphics.validateShader(true, text)
      if not phone then
        out.warning = shaders.message(path, why, read.lines) .. " (as GLSL ES, which a phone runs; it works on a computer)"
      elseif text:find("#pragma%s+language%s+glsl3") then
        out.warning = path .. ": asks for GLSL 3, which a phone without OpenGL ES 3 cannot run"
      end
    end
  end
  send(out)
end

-- A graph's built code (DESIGN 6.8, 12.5), which the editor asks for when the user copies it (DESIGN 13.9): from the text that the
-- editor holds, in the block, or else from the file, or the text that the editor sent for it (DESIGN 12.2). The answer holds the code and, for each of its lines, its block's id; or
-- the error, which names the block that it is about, when there is one.
-- With whole, an ira-shader's answer is the whole shader, as Copy as GLSL writes it (DESIGN 13.9), with its externs and effect, and an
-- ira-script's the whole script, as Copy as Lua script writes it: graph.lua's component type with its functions.
local function answerBuild(path, kind, block, whole)
  local out = { type = "buildAnswer", path = path }
  local ok, g = pcall(function()
    if block and block ~= "" then
      return data.run(block, path)
    end
    return (graph.read(path))
  end)
  if not ok then
    out.error = { message = tostring(g) }
  else
    kind = kind or graph.kind(path) or "script"
    local code, lines
    if whole and kind == "shader" then
      code, lines = graph.glsl(g)
    elseif whole and kind == "script" then
      -- named as the type that the game loads it as: ira-scripts/door.lua is door (DESIGN 6.1)
      code, lines = graph.lua(g, graph.typeName(path))
    else
      code, lines = graph.build(g, kind)
    end
    if code then
      out.code, out.lines = code, lines
    else
      out.error = lines
    end
  end
  send(out)
end

-- Checks node files by building them with build.file(path, true) and calling loadEditor on each component, collecting errors as
-- plain values without leaving any node alive (DESIGN 12.5).
local function answerCheck(files, id)
  ensureTop()
  local errors = {}
  local list = type(files) == "table" and files or {}
  for _, path in ipairs(list) do
    local ok, root = pcall(build.file, path, true)
    if not ok then
      local file, line, rest = tostring(root):match("^([^:\n]+):(%d+): (.*)$")
      errors[#errors + 1] = { file = file or path, line = tonumber(line), message = rest or tostring(root) }
    else
      for _, entry in ipairs(ordered(root)) do
        local node = entry.node
        for _, msg in ipairs(node._errors or {}) do
          errors[#errors + 1] = { file = node._file or path, node = node._path, message = tostring(msg) }
        end
        for _, r in ipairs(node._records or {}) do
          local c = r.component
          if c.loadEditor then
            local okLoad, err = pcall(c.loadEditor, c)
            if not okLoad then
              errors[#errors + 1] = {
                file = node._file or path,
                node = node._path,
                component = r.type and r.type.name or nil,
                message = tostring(err),
              }
            end
          end
        end
      end
      life.finish(root, data)
    end
  end
  send({ type = "checkAnswer", id = id, checked = list, errors = errors })
end

local FIELDS = { name = true, posX = true, posY = true, rot = true, sclX = true, sclY = true }

local handlers = {}

-- How images are scaled, as the manifest says it, which the engine set before anything loaded (DESIGN 3.2). Once the manifest says another,
-- what loaded is let go, so it loads again with it.
local filter ---@type string?
local function setFilter()
  local ok, manifest = pcall(data.manifest)
  local now = ok and type(manifest) == "table" and manifest.defaultFilter or nil
  if now ~= filter then
    filter = now
    love.graphics.setDefaultFilter(now or "linear", now or "linear")
    data.forget()
  end
end

-- A node file as the editor holds it, saved or not, its text in the block: it is read in place of the project's file. One that is gone has none,
-- and what was read of it is let go. Only the views made of it are made again, and those that did not load, which it may mend.
function handlers.file(message, block)
  data.texts[message.path] = not message.gone and block or nil
  data.forget(message.path)
  -- a graph's text: its pictures, and the node views whose nodes draw with it as an ira-shader (DESIGN 13.9)
  if graph.kind(message.path) then
    shaderview.changed(message.path)
    if graph.kind(message.path) == "shader" then
      loadAll()
    end
    return
  end
  -- manifest.lua or topNode (or one of its bases): re-run topNode's loadEditor before rebuilding views (DESIGN 12.3)
  if message.path == "manifest.lua" or (topFiles and topFiles[message.path]) then
    setFilter()
    richtext.clear()
    loadTop()
    loadAll()
    return
  end
  -- another file that a component reads, such as a tileset that the Tile workspace's inspector changed: every view is made again, as the
  -- preview does not know which components read it (DESIGN 12.2, 11.7)
  if not message.path:match("^nodes/") then
    loadAll()
    return
  end
  for _, view in pairs(views) do
    if not view.root or view.files[message.path] then
      load(view)
    end
  end
end

-- Finds a component type's declared property by name.
local function declOf(record, name)
  for _, prop in ipairs(record and record.type and record.type.properties or {}) do
    if prop.name == name then
      return prop.decl
    end
  end
end

-- Merges an incoming partial group value over the component's current table so sibling fields are kept.
local function mergeGroup(decl, current, incoming)
  local out = {}
  if type(current) == "table" then
    for k, v in pairs(current) do
      out[k] = v
    end
  end
  for k, v in pairs(incoming) do
    local sub = decl and decl.fields and decl.fields[k]
    if sub and sub.kind == "group" and type(v) == "table" then
      out[k] = mergeGroup(sub, out[k], v)
    else
      out[k] = v
    end
  end
  return out
end

-- One edit of a node's own fields, such as a moved node, or of its components' values, such as a shape's dragged point, set on the
-- view's nodes without making them anew. A value is one that a node file holds as it is, such as a number or a list of vectors.
function handlers.change(message)
  for _, view in pairs(views) do
    local node = view.path == message.path and view.scope and view.scope.nodes[message.node]
    if node then
      for field, value in pairs(message.fields or {}) do
        if FIELDS[field] then
          node[field] = value
        elseif field == "z" then
          node._z = value
          view.orders = nil
          -- the order of drawing changes, which the editor's list of all the bounds follows
          view.boundsDue = true
        elseif field == "active" then
          node._active = value and true or false
          view.orders = nil
        end
      end
      for typeName, values in pairs(message.values or {}) do
        local c = node._byType[typeName]
        if c then
          local r = life.records[c]
          for name, value in pairs(values) do
            local decl = declOf(r, name)
            if decl and decl.kind == "group" and type(value) == "table" then
              c[name] = mergeGroup(decl, c[name], value)
            else
              c[name] = value
            end
          end
        end
      end
      if message.values then
        -- loadEditor may change what the node draws as, such as a group
        loadEditor(node)
        view.orders = nil
      end
      dropExtents(view, node)
      view.dirty = true
      view.boundsChanged = view.boundsChanged or {}
      view.boundsChanged[node] = true
    end
  end
end

-- Which node file to draw, from where, and at what size. A view that is closed is forgotten.
function handlers.view(message)
  local view = views[message.id]
  if message.closed then
    if view then
      setGhost(view, false)
      forget(view)
      link.dropMemory(view)
    end
    views[message.id] = nil
    return
  end
  if not view then
    view = {
      id = message.id, path = message.path, chosen = {}, hidden = {}, inFlight = 0, dirty = true, x = 0, y = 0, zoom = 1, width = 0,
      height = 0, extents = setmetatable({}, { __mode = "k" }),
    }
    views[message.id] = view
  end
  view.path = message.path or view.path
  view.x, view.y, view.zoom = message.x or view.x, message.y or view.y, message.zoom or view.zoom
  view.width, view.height = math.floor(message.width or view.width), math.floor(message.height or view.height)
  -- what the node view's Overlays bar leaves out (DESIGN 13.3): marks, shaders and motion
  view.overlays = message.overlays or view.overlays
  if message.hidden then
    view.hidden = {}
    for _, id in ipairs(message.hidden) do
      view.hidden[id] = true
    end
  end
  if message.chosen then
    view.chosen = {}
    for _, id in ipairs(message.chosen) do
      view.chosen[id] = true
    end
  end
  -- a view is made again only for another file, so a file that does not load is not read again at each pan and zoom
  ensureTop()
  if view.path ~= view.loaded then
    load(view)
  end
  if message.ghost ~= nil then
    setGhost(view, message.ghost)
  end
  -- the editor's view dropped the nodes that it had, so it gets all their bounds, not only those that changed (DESIGN 12.3)
  if message.fresh then
    view.boundsDue = true
  end
  view.dirty = true
end

-- A picture of an ira-shader, for the Preview panel or a graph panel's blocks, and the editor's taking of its frame (DESIGN 13.9).
handlers.shaderView = shaderview.view
handlers.shaderShown = shaderview.shown
handlers.shaderClock = shaderview.clock

-- The editor has taken the view's oldest frame on its way, and its slot of memory may be written again.
function handlers.shown(message)
  local view = views[message.id]
  if view then
    view.inFlight = math.max(0, view.inFlight - 1)
  end
end

-- The editor cannot open the memory that the frames lie in: they go through the link from now on, and each view is drawn again, as
-- the editor did not show the frame (DESIGN 12.4).
function handlers.memory(message)
  if message.ok == false then
    link.memory = false
    for _, view in pairs(views) do
      view.dirty = true
    end
  end
end

function handlers.question(message, block)
  if message.blocks then
    -- the types of blocks, which the graph panel offers (DESIGN 6.8, 12.5)
    send({ type = "blocksAnswer", types = graph.types() })
  elseif message.check ~= nil then
    answerCheck(message.check, message.id)
  elseif message.build then
    answerBuild(message.build, message.kind, block, message.whole)
  elseif message.shader then
    answerShader(message.shader)
  else
    answer(message.name)
  end
end

-- A file of the project that is not Lua changed, such as an image.
function handlers.reload(message)
  data.forget(message.path)
  shaderview.changed(message.path)
  richtext.clear()
  loadTop()
  loadAll()
end

function handlers.stop()
  love.event.quit(0)
end

-- How often the chosen nodes move in the node view, a second (DESIGN 6.5): a frame goes through the link each time, so
-- fewer than the game's.
local MOVES = 30

-- Calls updateEditor on the components of a view's chosen nodes, when the time of a step has passed, and gives whether one
-- moved, so the view is drawn again. A component that fails marks its node, and moves no more until its node is made again.
local function move(view, now)
  -- with Motion off in the node view's Overlays bar, nothing moves (DESIGN 13.3)
  if view.overlays and view.overlays.motion == false then
    view.moved = nil
    return false
  end
  local dt = now - (view.moved or now)
  if view.moved and dt < 1 / MOVES then
    return false
  end
  local moved = false
  for path in pairs(view.chosen) do
    local node = view.scope and view.scope.nodes[path]
    for _, r in ipairs(node and node._active and node._records or {}) do
      local c = r.component
      if r.enabled and c.updateEditor and not c._stopped then
        -- what the node draws may change with it, such as an animation's frame, or its place
        dropExtents(view, node)
        local ok, err = pcall(c.updateEditor, c, math.min(dt, 0.1))
        if not ok then
          c._stopped = true
          mark(node, tostring(err))
          view.boundsDue = true
        end
        moved = true
      end
    end
  end
  view.moved = moved and now or nil
  if moved then
    -- an updateEditor may change the order of drawing, such as a node's z (DESIGN 6.5)
    view.orders = nil
  end
  return moved
end

-- The preview's loop, in place of the game's: it waits for the editor, and draws when asked, or when a chosen node moves.
local function run()
  return function()
    love.event.pump()
    for name, a in love.event.poll() do
      if name == "quit" then
        return a or 0
      end
    end
    local busy = false
    for _, item in ipairs(link.poll()) do
      local handler = handlers[item[1].type]
      if handler then
        handler(item[1], item[2])
      end
      busy = true
    end
    if link.closed then
      return 0
    end
    local moving = false
    for _, view in pairs(views) do
      -- a chosen node moves only when the editor took every frame, so a slow editor gets fewer steps (DESIGN 6.5)
      if view.inFlight == 0 and move(view, love.timer.getTime()) then
        view.dirty = true
      end
      moving = moving or view.moved ~= nil
      if view.dirty and view.inFlight < link.IN_FLIGHT then
        draw(view)
        busy = true
      elseif (view.boundsDue or view.boundsChanged) and not view.dirty then
        -- bounds with no frame to come; else they go after the frame that shows them (DESIGN 12.4)
        sendBounds(view)
      end
    end
    local drew, timed = shaderview.step(love.timer.getTime())
    busy, moving = busy or drew, moving or timed
    if not busy then
      link.wait(moving and 1 / MOVES / 2 or 0.05)
    end
  end
end

-- On Windows SDL's offscreen driver cannot start LÖVE, so LÖVE opens its window and this hides it at once (DESIGN 12.1).
local function hideWindow()
  if love.system.getOS() ~= "Windows" then
    return
  end
  local ok, ffi = pcall(require, "ffi")
  if not ok then
    return
  end
  pcall(function()
    ffi.cdef([[
      typedef struct SDL_Window SDL_Window;
      SDL_Window *SDL_GL_GetCurrentWindow(void);
      void SDL_HideWindow(SDL_Window *window);
    ]])
    local sdl = ffi.load("SDL2")
    local window = sdl.SDL_GL_GetCurrentWindow()
    if window ~= nil then
      sdl.SDL_HideWindow(window)
    end
  end)
end

---Makes the game's start the preview's: called from onlr.start, in main.lua.
---@param keep fun(name: string, value: function, take: fun(value: any): function) keeps a function of LÖVE's, whatever main.lua sets
function preview.start(keep)
  life.mode = "preview"
  filter = data.manifest().defaultFilter
  hideWindow()
  if love.audio then
    love.audio.setVolume(0)
  end
  -- main.lua goes on after onlr.start, and may set a love.run of its own: the preview keeps its loop
  keep("run", run, function()
    return run
  end)
end

return preview
