-- The node view's pointer interaction, drops, framing glides and context menu (DESIGN 13.3, 13.4).

local ecs = require("ecs")
local project = require("project")
local services = require("services")
local format = require("format")
local runners = require("runners")
local console = require("console")
local fields = require("fields")
local tools = require("nodeviewtools")
local changes = require("runningchanges")
local shapetool = require("shapetool")
local viewdraw = require("nodeviewdraw")
local viewicons = require("nodeviewicons")

local viewinput = {}

local IMAGES = { png = true, jpg = true, jpeg = true, bmp = true, tga = true }
-- The glide of a frame (DESIGN 13.3): GLIDE_STEPS steps of GLIDE_STEP seconds, a quarter of a second, easing out.
local GLIDE_STEP, GLIDE_STEPS = 1 / 60, 15

-- Drops: an image makes a node with a sprite of it, and a node file an instance (DESIGN 13.3).
-- The place where dropped files land, in the first node's space, snapped as a moved node is (DESIGN 13.3).
---@param self onlr.editor.View
function viewinput.dropPlace(self, event, tree)
  local first = self.byPath[tree.first.path]
  local wx, wy = self:toWorld(event.x / self.scale, event.y / self.scale)
  local x, y = tools.worldToNode(first and first.place or tools.IDENTITY, wx, wy)
  return tools.snap(math.floor(x + 0.5), false, "x"), tools.snap(math.floor(y + 0.5), false, "y")
end

-- Shows, while files are dragged over the view, what their drop makes: each image a sprite and each node file an instance, at the place
-- where they land, half seen, which the preview draws as a node file of their nodes (DESIGN 13.3). A file from outside the project, which a
-- drop asks to copy in first, shows nothing; nil, at the drag's leave, takes the ghost away.
---@param self onlr.editor.View
function viewinput.ghostAt(self, event)
  local external = event ~= nil and not self.live and self.file ~= nil and event.dataType == "file-list"
    and type(event.value) == "table" and #event.value == 0
  if (external or nil) ~= self.externalDrop then
    self.externalDrop = external or nil
    self.panel:redraw()
  end
  local tree = event and not self.live and self.file and type(event.value) == "table" and project.tree(self.file)
  local children = {}
  if tree and tree.first then
    local x, y = self:dropPlace(event, tree)
    local folder = project.folder()
    for i, path in ipairs(event.value) do
      local inside = path:sub(1, #folder) == folder and path:sub(#folder + 1) or (not path:match("^/") and not path:match("^%a:[/\\]") and path)
      local ending = inside and (inside:match("%.(%w+)$") or ""):lower()
      if inside and project.isNodeFile(inside) and inside ~= self.file then
        -- the instance's first node lands at the place, keeping its own turn and scale, as addInstance sets its place
        local base = project.file(inside)
        local data = base and base.data or {}
        children[#children + 1] = { id = "g" .. i, name = "Ghost", posX = x - (data.posX or 0), posY = y - (data.posY or 0),
          children = { { id = "i" .. i, instance = { base = inside } } } }
      elseif inside and IMAGES[ending] then
        children[#children + 1] = { id = "g" .. i, name = "Ghost", posX = x, posY = y, components = { onlr = { sprite = { image = inside } } } }
      end
    end
  end
  runners.setGhost(self.id, #children > 0 and format.write({ format = 1, id = "ghost", name = "Ghost", children = children }, "node") or false)
end

---@param self onlr.editor.View
function viewinput.drop(self, event)
  if self.externalDrop then
    self.externalDrop = nil
    self.panel:redraw()
  end
  if self.live then
    console.add("The node view shows the running game; drop files on it after Stop.", "warn", nil, "onlr")
    return
  end
  if not self.file or type(event.value) ~= "table" then
    return
  end
  local tree = project.tree(self.file)
  if not tree.first then
    return
  end
  local x, y = self:dropPlace(event, tree)
  -- a script or an ira-script becomes a component of the node under the pointer, as Add component makes it (DESIGN 13.4)
  local under = self:hits(event.x / self.scale, event.y / self.scale)[1]
  local made = {}
  for _, path in ipairs(event.value) do
    -- a file from outside the project is copied in first, after asking (DESIGN 13.4)
    local scripted = project.typeOfFile(path)
    local inside = not scripted and project.bringIn(path)
    if scripted then
      if under then
        project.addScripts(self.file, { under }, { path })
      else
        console.add(("Drop %s on a node to add it."):format(scripted), "warn", nil, "onlr")
      end
    elseif inside then
      local ending = (inside:match("%.(%w+)$") or ""):lower()
      local id, message
      if project.isNodeFile(inside) then
        id, message = project.addInstance(self.file, tree.first.path, inside, x, y)
      elseif IMAGES[ending] then
        local name = inside:match("([^/]*)%.%w+$")
        id, message = services.addNode(self.file, tree.first.path, {
          name = name:sub(1, 1):upper() .. name:sub(2),
          posX = x ~= 0 and x or nil, posY = y ~= 0 and y or nil,
          components = { onlr = { sprite = { image = inside } } },
        })
      end
      if message then
        console.add(message, "error", nil, "onlr")
      end
      made[#made + 1] = id
    end
  end
  if #made > 0 then
    self:choose(made)
  end
end

-- Moves and zooms the view so that the chosen nodes fill it, or every node when none is chosen (similar to Unity's F).
-- A lone node without bounds is centred at the zoom the view has.
---@param self onlr.editor.View
function viewinput.fit(self)
  local minX, minY, maxX, maxY
  local function add(x, y)
    minX, maxX = math.min(minX or x, x), math.max(maxX or x, x)
    minY, maxY = math.min(minY or y, y), math.max(maxY or y, y)
  end
  local all = #self.chosen == 0
  for _, node in ipairs(self.nodes) do
    if all or self:isChosen(node.path) then
      local r = node.rect
      if r then
        add(tools.nodeToWorld(node, r[1], r[2]))
        add(tools.nodeToWorld(node, r[1] + r[3], r[2]))
        add(tools.nodeToWorld(node, r[1], r[2] + r[4]))
        add(tools.nodeToWorld(node, r[1] + r[3], r[2] + r[4]))
      else
        add(node.place[5], node.place[6])
      end
    end
  end
  if not minX or self.width < 1 then
    return
  end
  local w, h = maxX - minX, maxY - minY
  local zoom = self.zoom
  if w > 0 or h > 0 then
    -- A margin of a fifth of the view on each side.
    zoom = math.max(0.05, math.min(32, math.min(self.width / math.max(w, 1e-3), self.height / math.max(h, 1e-3)) * 0.6))
  end
  self:glideTo((minX + maxX) / 2, (minY + maxY) / 2, zoom)
end

-- Moves and zooms the view so that the whole of the game's screen shows, with room around it for its name and its handles (DESIGN 13.16).
---@param self onlr.editor.View
function viewinput.fitScreen(self)
  local screen = self.screen
  if not screen or self.width < 1 then
    return
  end
  -- the bar at the top, which holds the dropdown, covers a part of the view
  local bar = self.picker and viewdraw.HEADER or 0
  local room = math.max(1, self.height - bar)
  local zoom = math.max(0.05, math.min(32, math.min(self.width / screen.width, room / screen.height) * 0.86))
  self:glideTo(screen.width / 2, screen.height / 2 - bar / 2 / zoom, zoom)
end

-- Moves the view's middle to a point of the world at a zoom over a quarter of a second, so the user sees where it went from; the zoom
-- changes by the same factor at each step, and the middle in a straight line. A press, a drag or the wheel stops it where it is.
---@param self onlr.editor.View
function viewinput.glideTo(self, cx, cy, zoom)
  self:stopGlide()
  local fromX, fromY = self.x + self.width / 2 / self.zoom, self.y + self.height / 2 / self.zoom
  local fromZoom, step = self.zoom, 0
  local function place(t)
    local e = 1 - (1 - t) ^ 3
    self.zoom = fromZoom * (zoom / fromZoom) ^ e
    self.x = fromX + (cx - fromX) * e - self.width / 2 / self.zoom
    self.y = fromY + (cy - fromY) * e - self.height / 2 / self.zoom
    self:sync()
    self.panel:redraw()
  end
  self.glide = ecs.timer.start(GLIDE_STEP, true, function()
    step = step + 1
    place(step / GLIDE_STEPS)
    if step >= GLIDE_STEPS then
      self:stopGlide()
    end
  end)
end

---@param self onlr.editor.View
function viewinput.stopGlide(self)
  if self.glide then
    self.glide:stop()
    self.glide = nil
  end
end

-- The menu of a right click (DESIGN 13.3): about the chosen nodes when the click was on one, which it chose when it was not chosen,
-- or else about the point. The core opens it at the pointer (OpenECS DESIGN 6.8).
---@param self onlr.editor.View
function viewinput.menu(self, _, x, y, functions)
  local found = self:hits(x, y)
  local wx, wy = self:toWorld(x, y)
  if #found == 0 then
    -- a file that does not load, such as one with git's conflict marks, has no top node to add to (DESIGN 4.2)
    local top = self.file and project.tree(self.file).first
    local first = top and self.byPath[top.path]
    local nx, ny = tools.worldToNode(first and first.place or tools.IDENTITY, wx, wy)
    nx, ny = tools.snap(math.floor(nx + 0.5), false, "x"), tools.snap(math.floor(ny + 0.5), false, "y")
    self.panel:openMenu({
      { label = "Add node here", enabled = top ~= nil, onClick = function()
        ---@cast top -?
        local id, message = services.addNode(self.file, top.path, { posX = nx ~= 0 and nx or nil, posY = ny ~= 0 and ny or nil })
        if id then
          self:choose({ id })
        elseif message then
          console.add(message, "warn", nil, "onlr")
        end
      end },
      { label = "Paste", keys = "{onlr.pasteChosen}", onClick = functions.pasteChosen.fn },
      { line = true },
      { label = "Frame all", keys = "{onlr.keyF}", onClick = function()
        self:fit()
      end },
    })
    return
  end
  self.panel:openMenu({
    { label = "Duplicate", keys = "{onlr.duplicateChosen}", onClick = functions.duplicateChosen.fn },
    { label = "Delete", keys = "{onlr.deleteChosen}", onClick = functions.deleteChosen.fn },
    { line = true },
    { label = "Copy", keys = "{onlr.copyChosen}", onClick = functions.copyChosen.fn },
    { label = "Paste", keys = "{onlr.pasteChosen}", onClick = functions.pasteChosen.fn },
    { line = true },
    { label = "Select with children", keys = "{onlr.selectWithChildren}", onClick = functions.selectWithChildren.fn },
    { label = "Select all", keys = "{onlr.selectAll}", onClick = functions.selectAll.fn },
    { line = true },
    { label = "Frame selected", keys = "{onlr.keyF}", onClick = function()
      self:fit()
    end },
    { line = true },
    { label = "Hide in Node view", keys = "{onlr.hideChosen}", onClick = functions.hideChosen.fn },
    { label = "Lock in Node view", keys = "{onlr.lockChosen}", onClick = functions.lockChosen.fn },
  })
end

---Ends a drag that changes nodes, or that chooses them, as Escape does (DESIGN 13.3): the preview, or the running game, gets back what
---they had before it.
---@param self onlr.editor.View
---@return boolean ended false without such a drag
function viewinput.cancelDrag(self)
  local d = self.drag
  if not d or d.kind == "pan" then
    return false
  end
  self.drag, self.press = nil, nil
  if d.kind ~= "rectangle" then
    if self.live then
      changes.cancel()
    else
      runners.dropChanges(self.file)
    end
  end
  self.panel:redraw()
  return true
end

-- Where the chosen node is among those under the pointer, when the last click chose it at this place: a click there goes on to the next one
-- under it, and a drag there moves it, though another node lies above it (DESIGN 13.3).
---@param self onlr.editor.View
---@param found string[]
---@return integer?
local function chosenHere(self, found, x, y)
  local last = self.lastClick
  if last and #self.chosen == 1 and self.chosen[1] == last.path and math.abs(last.x - x) <= 3 and math.abs(last.y - y) <= 3 then
    for i, path in ipairs(found) do
      if path == last.path then
        return i
      end
    end
  end
  return nil
end

---@param self onlr.editor.View
---@param event table
---@param picking onlr.editor.Picking?
---@param pick fun(file: string, path: string?): boolean
function viewinput.pointer(self, event, picking, pick)
  local x, y = event.x / self.scale, event.y / self.scale
  -- The picture of the game's screen hides the nodes under it, so a click there chooses none, and opens no menu; a pan and the wheel move
  -- the view from there too, and a drag that began beside it goes on over it (DESIGN 13.3).
  local onPicture = not self.drag and not self.press and not self.tileDrag and viewdraw.onPicture(self, x, y)
  if onPicture and (event.button == 3 or event.type == "pointerDown" and event.button == 1 and not event.alt) then
    return
  end
  if self:tilePointer(event, x, y) then
    return
  end
  if event.type == "pointerDown" and event.button == 3 and (self.file or self.live) then
    local top = self:hits(x, y)[1]
    if top and not self:isChosen(top) then
      self:choose({ top })
    end
  elseif event.type == "pointerUp" and event.button == 3 and self.file and not self.drag and not self.live then
    self:menu(event, x, y)
  elseif event.type == "pointerDown" and event.button == 1 and not event.alt and picking and not self.live then
    -- a pick waits: the node under the pointer is the reference's, and a click beside the nodes ends the pick
    pick(self.file, self:hits(x, y)[1])
  elseif event.type == "pointerDown" then
    -- any press ends the Shape tool's wait to clear the choice: a double click keeps it, and another press chooses anew
    if self.clearing then
      self.clearing:stop()
      self.clearing = nil
    end
    local panning = event.button == 2 or event.button == 1 and event.alt
    local handle = event.button == 1 and not panning and shapetool.handleAt(self, x, y) or nil
    if panning then
      self.drag = { kind = "pan", startX = x, startY = y, viewX = self.x, viewY = self.y }
    elseif handle then
      -- a handle of the Shape tool is above the nodes, and drags its point, edge or radius
      self.press = { x = x, y = y, found = {}, handle = handle, wasChosen = true }
      self.point = handle.index and handle or nil
      self.panel:redraw()
    elseif event.button == 1 and (self.file or self.live) and project.tool() == "shape" and self.lastDown
      and (event.clicks or 1) >= 2 and math.abs(self.lastDown.x - x) <= 3 and math.abs(self.lastDown.y - y) <= 3
      and shapetool.addPoint(self, x, y, event.ctrl) then
      -- a second press there, which the system counts as a double click (OpenECS DESIGN 8), added a point
      self.lastDown = nil
    elseif event.button == 1 and (self.file or self.live) and self:handleAt(x, y) then
      -- a handle of the move, turn or scale tool is above the nodes, and drags the chosen ones, along its axis or both
      local _, axis = self:handleAt(x, y)
      local found = self:hits(x, y)
      self.press = { x = x, y = y, found = found, axis = axis, shift = event.shift, here = chosenHere(self, found, x, y) }
    elseif event.button == 1 and (self.file or self.live) then
      if project.tool() == "shape" then
        self.point = nil
        self.lastDown = { x = x, y = y }
      end
      local found = self:hits(x, y)
      local top, here = found[1], chosenHere(self, found, x, y)
      self.press = { x = x, y = y, found = found, shift = event.shift, here = here, wasChosen = here ~= nil or top ~= nil and self:isChosen(top) }
      if top and not event.shift and not self.press.wasChosen then
        self:choose({ top })
      end
    end
  elseif event.type == "pointerMove" then
    viewicons.follow(self, not onPicture and x or nil, y)
    local d, press = self.drag, self.press
    if press and not d and (math.abs(x - press.x) > 3 or math.abs(y - press.y) > 3) then
      if press.handle then
        shapetool.start(self, press.handle)
      elseif press.axis or press.found[1] and (not press.shift or press.wasChosen) then
        -- Shift on a chosen node drags it on one axis; on another node, or on empty space, it adds a rectangle to the choice (DESIGN 13.3)
        self:startToolDrag(press.x, press.y, press.axis)
      else
        self.drag = { kind = "rectangle", startX = press.x, startY = press.y, x = x, y = y, shift = press.shift }
      end
      d = self.drag
    end
    if d and d.kind == "pan" then
      self.x = d.viewX - (x - d.startX) / self.zoom
      self.y = d.viewY - (y - d.startY) / self.zoom
      self:sync()
    elseif d and d.kind == "tool" then
      self:toolDrag(x, y, event.ctrl, event.shift)
    elseif d and d.kind == "shape" then
      shapetool.move(self, x, y, event.ctrl, event.shift)
    elseif d and d.kind == "rectangle" then
      d.x, d.y = x, y
    end
    if d then
      self.panel:redraw()
    end
  elseif event.type == "pointerUp" then
    local d, press = self.drag, self.press
    self.drag, self.press = nil, nil
    if d and d.kind == "tool" and self.live then
      -- the game has each step already, and nothing goes into the history; the inspector's Keep writes where the node came to (DESIGN 12.6)
      for _, n in ipairs(d.nodes) do
        changes.set("view", n, { fields = d.fields[n.path] })
      end
    elseif d and d.kind == "tool" then
      if next(d.fields) then
        local label = d.tool == "move" and "Move" or d.tool == "turn" and "Turn" or "Scale"
        project.setFields(self.file, d.fields, label)
        if d.tool ~= "move" and tools.pivotMode() == "selection" then
          self.keptPivot = { key = self:placesKey(), x = d.centerX, y = d.centerY }
        end
      end
    elseif d and d.kind == "shape" then
      shapetool.drop(self, d)
    elseif d and d.kind == "rectangle" then
      -- Every node whose place or bounds' middle is in the rectangle, but none that does not show: one that is hidden, and one without
      -- bounds while the Icons overlay is off.
      local x1, y1 = math.min(d.startX, d.x), math.min(d.startY, d.y)
      local x2, y2 = math.max(d.startX, d.x), math.max(d.startY, d.y)
      local paths = d.shift and format.copy(self.chosen) or {}
      local taken = {}
      for _, path in ipairs(paths) do
        taken[path] = true
      end
      for _, node in ipairs(self.nodes) do
        local cx, cy = 0, 0
        if node.rect then
          cx, cy = node.rect[1] + node.rect[3] / 2, node.rect[2] + node.rect[4] / 2
        end
        local sx, sy = self:toScreen(tools.nodeToWorld(node, cx, cy))
        local free = not self:isMarked("hidden", node.path) and not self:isMarked("locked", node.path)
          and (node.rect ~= nil or viewicons.isShown(self, node))
        if free and sx >= x1 and sx <= x2 and sy >= y1 and sy <= y2 and not taken[node.path] then
          paths[#paths + 1] = node.path
          taken[node.path] = true
        end
      end
      self:choose(paths)
    elseif press and not d and not press.handle then
      local found = press.found
      if press.shift then
        -- Shift adds the node to the choice, or takes it out.
        local paths = {}
        local had = false
        for _, path in ipairs(self.chosen) do
          if path == found[1] then
            had = true
          else
            paths[#paths + 1] = path
          end
        end
        if found[1] and not had then
          paths[#paths + 1] = found[1]
        end
        self:choose(paths)
      elseif press.axis and not press.here then
        -- a handle is the chosen nodes', so a click on it is one on them: it takes no node from the choice, and the hierarchy shows them
        self:choose(self.chosen)
      elseif #found == 0 then
        -- a click on empty space clears the choice, with every tool (DESIGN 13.3); the Shape tool clears it once the time of a double
        -- click has passed without a second press, which adds a point beside the shape in its place
        if project.tool() == "shape" and #self.chosen > 0 then
          local chosen, at = self.chosen, project.historyState().position
          self.clearing = ecs.timer.start(tools.DOUBLE_CLICK, false, function()
            self.clearing = nil
            -- what was done meanwhile stays: a choice elsewhere, such as in the node hierarchy, a change, and an undo, whose redo would be
            -- lost with a choice after it
            local quiet = self.live or project.chosen().file == self.file and project.historyState().position == at
            if quiet and format.same(self.chosen, chosen) then
              self:choose({})
              self.panel:redraw()
            end
          end)
        else
          self:choose({})
        end
      else
        -- another click at the same place chooses the node under the chosen one, and after the last the first again
        local chosen = found[(press.here or 0) % #found + 1]
        self.lastClick = { x = x, y = y, path = chosen }
        self:choose({ chosen })
      end
    end
    self.panel:redraw()
  elseif event.type == "wheel" then
    -- The wheel zooms around the pointer; across, as Shift gives it, it moves the view sideways, as a graph's board does (DESIGN 13.3).
    local across, down = event.scrollX or 0, event.scrollY or 0
    if down ~= 0 then
      local wx, wy = self:toWorld(x, y)
      self.zoom = math.max(0.05, math.min(32, self.zoom * (down > 0 and 1.25 or 0.8)))
      self.x, self.y = wx - x / self.zoom, wy - y / self.zoom
    elseif across ~= 0 then
      self.x = self.x + across * fields.wheelStep() / self.zoom
    else
      return
    end
    self:sync()
    self.panel:redraw()
  end
end

return viewinput
