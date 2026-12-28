-- The graph panel (DESIGN 13.9): one graph of the project (DESIGN 6.8), an ira-script or an ira-shader by its folder, drawn with ui's
-- board (OpenECS-std DESIGN 5, Boards). The panel keeps the chosen blocks; the graph's file keeps the blocks, their places, their wires
-- and their values, and every change of it is a record of the project's history (DESIGN 13.6). ui gives the moves, the choices and the
-- dropped wires. Data helpers live in graphmodel.lua, the sidebar and functions in graphsidebar.lua, menus in graphmenus.lua and block
-- elements and shader pictures in graphblocks.lua.

local ecs = require("ecs")
local ui = require("ui")
local project = require("project")
local assets = require("projectassets")
local format = require("format")
local nodeview = require("nodeview")
local runners = require("runners")
local console = require("console")
local shared = require("shared")
local fields = require("fields")
local model = require("graphmodel")
local sidebar = require("graphsidebar")
local menus = require("graphmenus")
local gblocks = require("graphblocks")

local wires = model.wires

-- The graph panel

---@class onlr.editor.Graph
---@field panel ecs.Panel
---@field file string? the graph's path
---@field kind "script"|"shader" the kind of graph it shows, or of its workspace while it shows none
---@field pictureView integer? the number of its blocks' pictures at the preview, while it shows an ira-shader
---@field pictures table<string, draw.image> the blocks' pictures, by the blocks' ids
---@field width number the panel's size, in layout units
---@field height number
---@field asked string? what it asked of the preview last, so it asks again only when that changes
---@field openDescriptions table<string, true> property names whose Description field is expanded
---@field descOpen boolean? whether the Description section is open; nil defaults to open only when non-empty
---@field seenCalls table<string, table>? each call block's function as the block was last held against it, since its graph opened (DESIGN 13.9)
---@field liveCalls table<string, onlr.Call>? each call block's function as the calls give it now, with its doc and line (DESIGN 13.9)
---@field followed string? the graph whose calls' blocks were held against their functions since it opened
---@field gone table<string, string>? error message per call block whose function is no longer available
---@field messages table<string, string>? cached package message descriptions by message name
---@field inside string[]? stack of entered function ids
---@field folded table<string, boolean> each block's picture as its arrow left it, folded or not; a block of none is folded by default when its value is one for every pixel
---@field problem { block: string?, message: string }? why its ira-shader does not build
---@field chosen table<string, true> the chosen blocks, by their ids
---@field scale number the surface's pixels for each layout unit
---@field shown ui.Element? what the view gave last
---@field dropAlt boolean? whether Alt was held at the drop that is handled now
local Graph = {}
Graph.__index = Graph

local graphs = {} ---@type table<ecs.Panel, onlr.editor.Graph>
local focused ---@type onlr.editor.Graph?
-- the graph panel of each kind that had the focus last, beside which a graph of the kind opens (DESIGN 13.9)
local lastOf = {} ---@type table<string, onlr.editor.Graph>
-- The copied blocks, which Paste gives any graph of the same kind.
local clipboard ---@type { kind: string, blocks: table[] }?

---@param path string
---@return onlr.editor.Graph?
local function graphOf(path)
  for _, g in pairs(graphs) do
    if g.file == path then
      return g
    end
  end
end

local function closePath(path)
  for _, other in pairs(graphs) do
    if other.file == path then
      other:show(nil)
    end
  end
end

function Graph.create(panel, saved)
  local self = setmetatable({ panel = panel, chosen = {}, scale = 1, kind = "script", pictures = {}, folded = {}, openDescriptions = {} }, Graph)
  if type(saved) == "table" then
    -- a panel without a graph keeps the kind of its workspace, as the preset gives it (DESIGN 13.1)
    if saved.kind == "script" or saved.kind == "shader" then
      self.kind = saved.kind
    end
    -- a block's picture folded or unfolded by its arrow, or by default as its value varies (DESIGN 13.9)
    for _, id in ipairs(type(saved.folded) == "table" and saved.folded or {}) do
      self.folded[id] = true
    end
    for _, id in ipairs(type(saved.unfolded) == "table" and saved.unfolded or {}) do
      self.folded[id] = false
    end
    -- a kept panel's file may be gone since, as a node view's may (DESIGN 13.2)
    local kept = type(saved.file) == "string" and project.graphKind(saved.file) and project.file(saved.file)
    if kept and not kept.missing then
      self.file = saved.file
      self.kind = project.graphKind(saved.file)
    end
  end
  graphs[panel] = self
  panel:acceptDrops({ model.PIN, model.PROPERTY })
  self:title()
  -- once the panel is made, as a call's new pins are a change of the graph
  ecs.timer.start(0, false, function()
    self:followCalls()
  end)
  return self
end

-- Holds the calls' blocks against their functions once after the graph opened, also in a new panel and in a session's, and when the preview
-- answers the types of blocks later than that (DESIGN 13.9).
function Graph:followCalls()
  if graphs[self.panel] == self and self.file and self.followed ~= self.file then
    self:refreshCalls()
  end
end

function Graph:title()
  local file = self.file and project.file(self.file)
  self.panel.title = self.file and ("Graph: " .. self.file:match("[^/]*$")) or (self.kind == "shader" and "Shader Graph" or "Script Graph")
  self.panel.unsaved = file ~= nil and file.dirty
end

---The graph's table as the editor holds it, its kind, and the types of blocks, or nil and why it shows none.
---@return table? data, string? kind, table? types, string? why
function Graph:graph()
  if not self.file then
    return nil, nil, nil, self.kind == "shader" and "Open an ira-shader from Files, or make one with its New menu."
      or "Open an ira-script from Files, or make one with its New menu."
  end
  local file = project.file(self.file)
  if not file or file.missing then
    return nil, nil, nil, self.file .. " is gone."
  elseif not file.data then
    return nil, nil, nil, file.error or (self.file .. " does not load.")
  end
  local types = project.blockTypes()
  if not types then
    return nil, nil, nil, "Waiting for the node preview, which tells the types of blocks."
  end
  local kind = project.graphKind(self.file)
  -- inside a function, its blocks, with its Inputs and Outputs (DESIGN 13.9); a function that is gone shows the graph itself
  local inside = self:insideOf(file.data)
  -- the pins of its kind only, so an ira-shader's Get shows no component, with the graph's functions (DESIGN 6.8)
  return inside and model.scoped(file.data, inside) or file.data, kind, wires.withFunctions(types, file.data, inside, kind), nil
end

---The function that the panel shows the blocks of, the last that it went into, else nil for the graph itself (DESIGN 13.9).
---@param data onlr.Graph the file's
---@return onlr.GraphFunction?
function Graph:insideOf(data)
  local id = self.inside and self.inside[#self.inside]
  return id and (model.functionOf(data, id)) or nil
end

---Makes one change of the graph, a record of the project's history.
---@param label string
---@param fn fun(data: table)
---@param merge string? a key that joins changes of the same value, as typing does
function Graph:change(label, fn, merge)
  local path = self.file
  if not path then
    return false
  end
  local inside = self.inside and self.inside[#self.inside]
  return project.edit(label, function(touch)
    local data = touch(path)
    if data then
      data.blocks = data.blocks or {}
      -- inside a function, the change is the function's (DESIGN 13.9)
      local f = inside and model.functionOf(data, inside)
      if f then
        f.blocks = f.blocks or {}
        fn(model.scoped(data, f))
      else
        fn(data)
      end
    end
  end, merge and (path .. "\0" .. merge) or nil)
end

-- The chosen blocks, in the graph's order.
function Graph:chosenBlocks(data)
  local out = {}
  for _, block in ipairs(data.blocks or {}) do
    -- a function's Inputs and Outputs stay, one of each, so they are never copied, duplicated or deleted (DESIGN 13.9)
    if self.chosen[block.id] and not model.FIXED[block.type] then
      out[#out + 1] = block
    end
  end
  return out
end

---Deletes the chosen blocks, as one change.
function Graph:deleteChosen()
  local data = self:graph()
  if not data or next(self.chosen) == nil then
    return
  end
  local ids = {}
  for id in pairs(self.chosen) do
    local b = model.blockOf(data, id)
    if not (b and model.FIXED[b.type]) then
      ids[id] = true
    end
  end
  local blocks = #self:chosenBlocks(data)
  self:change(blocks == 0 and "Delete Frame" or blocks == 1 and "Delete Block" or "Delete Blocks", function(d)
    model.removeBlocks(d, ids)
    -- the chosen frames go too, and the blocks inside them stay
    for i = #(d.frames or {}), 1, -1 do
      if ids[d.frames[i].id] then
        table.remove(d.frames, i)
      end
    end
    if d.frames and not d.frames[1] then
      d.frames = nil
    end
  end)
  self.chosen = {}
  self.panel:redraw()
end

---Keeps copies of the chosen blocks, which Paste gives a graph of the same kind.
function Graph:copyChosen()
  local data, kind = self:graph()
  if not data then
    return
  end
  local blocks = self:chosenBlocks(data)
  if #blocks > 0 then
    clipboard = { kind = assert(kind), blocks = format.copy(blocks) }
  end
end

---Pastes the copied blocks, a little below and right of where they were, and chooses them.
function Graph:paste()
  local data, kind = self:graph()
  if not data or not clipboard or clipboard.kind ~= kind then
    return
  end
  local made
  local blocks = clipboard.blocks
  local types = project.blockTypes()
  self:change(#blocks == 1 and "Paste Block" or "Paste Blocks", function(d)
    made = model.pasteBlocks(d, blocks, 32, 32, kind, types)
  end)
  self:choose(made or {})
end

---Duplicates the chosen blocks, and chooses the copies.
function Graph:duplicateChosen()
  local data, kind, types = self:graph()
  if not data then
    return
  end
  local blocks = format.copy(self:chosenBlocks(data))
  if #blocks == 0 then
    return
  end
  local made
  self:change(#blocks == 1 and "Duplicate Block" or "Duplicate Blocks", function(d)
    made = model.pasteBlocks(d, blocks, 32, 32, kind, types)
  end)
  self:choose(made or {})
end

---Chooses every block of the graph, as Select all does in the node view (DESIGN 13.9).
function Graph:selectAll()
  local data = self:graph()
  local ids = {}
  for _, block in ipairs(data and data.blocks or {}) do
    ids[#ids + 1] = block.id
  end
  self:choose(ids)
end

---Select children has nothing to add in a graph, whose blocks have no children: the chosen blocks stay.
function Graph:selectWithChildren() end

function Graph:choose(ids)
  self.chosen = {}
  for _, id in ipairs(ids) do
    self.chosen[id] = true
  end
  self.panel:redraw()
end

-- The panel's point of a point of the board, from ui.boardPoint, which the view's place and zoom make a line of.
function Graph:panelPoint(x, y)
  local x0, y0 = ui.boardPoint(self.panel, "board", 0, 0)
  local x1, y1 = ui.boardPoint(self.panel, "board", 1, 1)
  local zx, zy = x1 - x0, y1 - y0
  if not x0 or zx == 0 or zy == 0 then
    return 0, 0
  end
  return (x - x0) / zx, (y - y0) / zy
end

-- Draws the panel again after an answer that comes later, such as the preview's, unless the panel closed meanwhile.
function Graph:redrawOpen()
  if graphs[self.panel] == self then
    self.panel:redraw()
  end
end

-- Methods from graphsidebar.lua, graphmenus.lua and graphblocks.lua
Graph.defaultField = sidebar.defaultField
Graph.enter = sidebar.enter
Graph.leave = sidebar.leave
Graph.showBlock = sidebar.showBlock
Graph.addFunction = sidebar.addFunction
Graph.removeFunction = sidebar.removeFunction
Graph.makeFunction = sidebar.makeFunction
Graph.functionList = sidebar.functionList
Graph.pathBar = sidebar.pathBar
Graph.addProperty = sidebar.addProperty
Graph.renameProperty = sidebar.renameProperty
Graph.setDescription = sidebar.setDescription
Graph.setPropertyDescription = sidebar.setPropertyDescription
Graph.setProperty = sidebar.setProperty
Graph.removeProperty = sidebar.removeProperty
Graph.itemKindRow = sidebar.itemKindRow
Graph.propertiesList = sidebar.propertiesList
Graph.copyAsGlsl = sidebar.copyAsGlsl
Graph.builtLua = sidebar.builtLua
Graph.copyAsLua = sidebar.copyAsLua
function Graph:convertToScript()
  sidebar.convertToScript(self, closePath)
end

Graph.blockMenu = menus.blockMenu
Graph.messageDocs = menus.messageDocs
Graph.findBlock = menus.findBlock
Graph.addFrame = menus.addFrame
Graph.frameMenu = menus.frameMenu
Graph.offers = menus.offers
Graph.addOffer = menus.addOffer
Graph.openList = menus.openList

Graph.pinRow = gblocks.pinRow
Graph.refreshCalls = gblocks.refreshCalls
Graph.isFolded = gblocks.isFolded
Graph.blockElement = gblocks.blockElement
Graph.dropPictures = gblocks.dropPictures
Graph.onPictures = gblocks.onPictures
Graph.askPictures = gblocks.askPictures

function Graph:view(surface)
  self.scale = surface.scale
  self.width, self.height = surface.width / surface.scale, surface.height / surface.scale
  local data, kind, types, why = self:graph()
  if not data then
    self:dropPictures()
    return ui.column({ id = "root", grow = 1, padding = 8 }, { project.folder() == "" and fields.noProject() or fields.empty(why or "") })
  end
  ---@cast kind string
  ---@cast types table
  local kinds = model.pinKinds(data, kind, types)
  -- what is likely wrong, though the graph builds: amber blocks, each with why as its tooltip (DESIGN 13.9)
  local ok, warnings = pcall(wires.warnings, data, types, kind)
  self.warnings = {}
  self.warned = self.warned or {}
  for _, w in ipairs(ok and warnings or {}) do
    self.warnings[w.block] = self.warnings[w.block] or w.message
    -- the console says each once, by its graph, block and message, as the owner chose on 2026-12-22
    local key = tostring(self.file) .. "\0" .. tostring(w.block) .. "\0" .. w.message
    if not self.warned[key] then
      self.warned[key] = true
      local b = model.blockOf(data, w.block)
      local t = b and types[b.type]
      console.add(("%s: %s: %s"):format(tostring(self.file), t and t.label or tostring(w.block), w.message), "warn", nil, "onlr")
    end
  end
  local blocks, selected = {}, {}
  -- the frames, which the board draws behind the blocks (DESIGN 13.9)
  for _, frame in ipairs(data.frames or {}) do
    blocks[#blocks + 1] = ui.frame({ id = frame.id, x = frame.x, y = frame.y, width = frame.width, height = frame.height,
      title = frame.title, color = frame.color or model.FRAME_GREY })
    if self.chosen[frame.id] then
      selected[#selected + 1] = frame.id
    end
  end
  ---@type ui.Element
  for _, block in ipairs(data.blocks or {}) do
    blocks[#blocks + 1] = self:blockElement(data, kind, types, kinds, block)
    if self.chosen[block.id] then
      selected[#selected + 1] = block.id
    end
  end
  local board = ui.board({
      id = "board",
      grow = 1,
      selected = selected,
      wires = model.boardWires(data, kinds),
      -- choosing is the node view's: a press chooses a block, Shift or Ctrl adds one, a rectangle chooses those it touches
      onSelect = function(id, how, between)
        if how == "toggle" then
          self.chosen[id] = not self.chosen[id] or nil
        elseif how == "range" then
          self.chosen = {}
          for _, each in ipairs(between or {}) do
            self.chosen[each] = true
          end
        elseif id then
          self.chosen = { [id] = true }
        end
        self.panel:redraw()
      end,
      -- a drag of blocks moves them as one change, at its end; a frame's moves the blocks inside it too, and its corner sizes it
      onMove = function(places)
        local count, frames, sized = 0, 0, false
        for id, place in pairs(places) do
          count = count + 1
          frames = frames + (model.frameOf(data, id) and 1 or 0)
          sized = sized or place.width ~= nil
        end
        local label = sized and "Resize Frame" or frames > 0 and "Move Frame" or count == 1 and "Move Block" or "Move Blocks"
        self:change(label, function(d)
          for id, place in pairs(places) do
            local b = model.blockOf(d, id) or model.frameOf(d, id)
            if b then
              b.x, b.y = math.floor(place.x + 0.5), math.floor(place.y + 0.5)
              if place.width then
                b.width, b.height = math.floor(place.width + 0.5), math.floor(place.height + 0.5)
              end
            end
          end
        end)
      end,
      -- a double click on a frame's title renames it; on a block that uses a function, goes into the function (DESIGN 13.9)
      onOpen = function(id)
        local b = model.blockOf(data, id)
        local t = b and types[b.type]
        if model.frameOf(data, id) then
          self:frameMenu(id)
        elseif t and t.func then
          self:enter(t.func)
        end
      end,
      -- a right click on a block opens its menu; on empty space, the list of blocks, which adds one there
      onMenu = function(x, y, block)
        if block and model.frameOf(data, block) then
          self:frameMenu(block)
          return
        elseif block then
          self:blockMenu(block)
          return
        end
        local bx, by = ui.boardPoint(self.panel, "board", x, y)
        self:openList(x, y, bx, by, nil)
      end,
      -- a wire dropped on empty space opens the list with the blocks that it can join; a property dropped makes a block that gets it
      onDragOver = function(dataType, _, _, _, block)
        return (dataType == model.PIN or dataType == model.PROPERTY) and block == nil
      end,
      onDrop = function(dataType, value, x, y, block)
        if block then
          return
        end
        if dataType == model.PIN then
          local px, py = self:panelPoint(x, y)
          self:openList(px, py, x, y, value)
        elseif dataType == model.PROPERTY then
          -- with Alt, a block that sets it (similar to Unreal's variables); an ira-shader's property is only got (DESIGN 13.9)
          local typeName = self.dropAlt and kind == "script" and "property.set" or "property.get"
          if not types[typeName] then
            return
          end
          local made
          self:change("Add Block", function(d)
            made = model.newBlock(d, typeName, types[typeName], x, y)
            made.values = made.values or {}
            made.values.name = value
          end)
          if made then
            self:choose({ made.id })
          end
        end
      end,
    }, blocks)
  self.shown = ui.row({ id = "root", grow = 1 }, {
    self:propertiesList(data, kind),
    ui.separator({ vertical = true }),
    -- inside a function, the path back above its blocks (DESIGN 13.9)
    data.inside and ui.column({ grow = 1 }, { self:pathBar(data), ui.separator(), board }) or board,
  })
  ---@cast kind string
  self:askPictures(data, kind, types)
  return self.shown
end

-- A wire dropped on a pin that refuses it: the console says why, as wires.lua gives it (DESIGN 13.9), as it says why another drop is
-- refused (DESIGN 13.4).
function Graph:refusedDrop(event)
  local data, kind, types = self:graph()
  if not data or event.dataType ~= model.PIN then
    return
  end
  ---@cast kind string
  local x, y = (event.x or 0) / self.scale, (event.y or 0) / self.scale
  for id, r in pairs(self:rects()) do
    local _, side = model.parsePin(id)
    if r and (side == "in" or side == "out" or side == "flow" or side == "flowIn") and model.parsePin(id) ~= nil
      and x >= r.x and x <= r.x + r.width and y >= r.y and y <= r.y + r.height and id ~= event.value then
      local ok, why = model.canJoin(data, kind, types, event.value, id)
      if not ok and why then
        console.add("The wire is refused: " .. why, "warn", nil, "onlr")
      end
      return
    end
  end
end

-- The node view's functions on keys with Ctrl, which an edited field takes first (below).
local CTRL_KEYS = { A = "selectAll", C = "copyChosen", V = "pasteChosen", D = "duplicateChosen" }

function Graph:event(event)
  if event.type == "drop" then
    self:refusedDrop(event)
  elseif event.type == "focused" then
    focused = self
    if lastOf[self.kind] ~= self then
      self:setLast()
      self:goToHolder()
    end
  elseif event.type == "unfocused" then
    if focused == self then
      focused = nil
    end
  elseif event.type == "keyDown" and event.key == "A" and event.shift and not event.ctrl and not event.alt then
    -- Shift+A opens the list of blocks, whose block goes to the middle of the view (similar to Blender's Add) (DESIGN 13.9)
    local px, py = (self.width or 0) / 2, (self.height or 0) / 2
    local bx, by = ui.boardPoint(self.panel, "board", px, py)
    if bx then
      self:openList(px, py, bx, by)
    end
    return true
  elseif event.type == "keyDown" and event.ctrl and not event.shift and not event.alt and CTRL_KEYS[event.key] then
    nodeview[CTRL_KEYS[event.key]]()
    return true
  elseif event.type == "keyDown" and event.key == "F" and not event.ctrl and not event.alt then
    -- F fits the view to the chosen blocks, or to every block when none is chosen (DESIGN 13.9)
    local ids = {}
    for id in pairs(self.chosen) do
      ids[#ids + 1] = id
    end
    ui.fit(self.panel, "board", #ids > 0 and ids or nil)
    return true
  end
end

-- Makes the panel the last of its kind that had the focus, whose ira-shader the Preview panel shows (DESIGN 13.9).
function Graph:setLast()
  lastOf[self.kind] = self
  ecs.event.emit("onlr.shaderGraph")
end

-- The inspector and the Script workspace's node view go to a node that holds the graph, so its values and what it does show beside it
-- (DESIGN 13.9); a graph that no node holds leaves them where they are.
function Graph:goToHolder()
  local holder = self.file and project.holderOf(self.file)
  if holder then
    nodeview.showHolder(holder.file, holder.node)
  end
end

---Shows a graph, or none.
---@param path string?
function Graph:show(path)
  local other = path ~= self.file
  if other then
    self:dropPictures()
    self.problem = nil
    self.inside = nil
    self.descOpen = nil
    self.openDescriptions = {}
    self.seenCalls = nil
  end
  self.file = path
  self.kind = path and project.graphKind(path) or self.kind
  if other and (focused == self or lastOf[self.kind] == self) then
    self:setLast()
  end
  self.chosen = {}
  self:title()
  self.panel:redraw()
  if path then
    ui.fit(self.panel, "board", nil)
    self:refreshCalls()
    if other then
      self:goToHolder()
    end
  end
end

-- The rectangles of the shown elements, in layout units, by their ids, which a test reads (DESIGN 16).
function Graph:rects()
  local found = {}
  local function walk(element)
    if type(element) == "table" then
      if element.id then
        local r = ui.rect(self.panel, element.id)
        found[element.id] = r and { x = r.x, y = r.y, width = r.width, height = r.height }
      end
      for _, child in ipairs(element.children or {}) do
        walk(child)
      end
    end
  end
  walk(self.shown)
  return found
end

-- what the panel reads back when it opens again: its file, its kind and the blocks whose pictures are folded (DESIGN 13.9)
function Graph:saveState()
  local folded, unfolded = {}, {}
  for id, is in pairs(self.folded) do
    local list = is and folded or unfolded
    list[#list + 1] = id
  end
  table.sort(folded)
  table.sort(unfolded)
  return { file = self.file, kind = self.kind, folded = folded, unfolded = unfolded }
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1)
function Graph:testState()
  local chosen = {}
  for id in pairs(self.chosen) do
    chosen[#chosen + 1] = id
  end
  table.sort(chosen)
  local folded, unfolded = {}, {}
  for id, is in pairs(self.folded) do
    local list = is and folded or unfolded
    list[#list + 1] = id
  end
  table.sort(folded)
  table.sort(unfolded)
  local pictures = 0
  for _ in pairs(self.pictures) do
    pictures = pictures + 1
  end
  return { file = self.file, kind = self.kind, chosen = chosen, folded = folded, unfolded = unfolded, pictures = pictures,
    problem = self.problem and (self.problem.block or "") or nil, warnings = self.warnings, rects = self:rects(),
    inside = self.inside and { unpack(self.inside) } or {}, note = ui.dropNote(self.panel) }
end

function Graph:save()
  if self.file and not project.saveFile(self.file) then
    return nil, self.file .. " is not saved"
  end
  return true
end

function Graph:destroy()
  self:dropPictures()
  if focused == self then
    focused = nil
  end
  graphs[self.panel] = nil
  if lastOf[self.kind] == self then
    lastOf[self.kind] = nil
    ecs.event.emit("onlr.shaderGraph")
  end
  -- OpenECS closes a panel with unsaved work only after the user chose Save or Discard: a graph still unsaved was discarded, so the
  -- editor reads it back from disk, unless another graph panel shows it (DESIGN 13.6)
  if self.file then
    for _, other in pairs(graphs) do
      if other.file == self.file then
        return
      end
    end
    project.discard(self.file)
  end
end

-- ui's panel type builds the elements, so a field that keeps a state of its own, as a gradient's chosen stop, works in a block and in the
-- properties' list (OpenECS-std DESIGN 5), and gives each event here first, so the board's drop knows whether Alt was held
-- (DESIGN 13.1, 13.9).
ecs.panel.registerType(ui.panelType({
  name = "graph",
  title = "Graph",
  category = "Graphs",
  surface = "gpu",
  redrawOn = { "onlr.changed", "onlr.types", "onlr.saved", "onlr.settings" },
  stateVersion = 1,
  create = Graph.create,
  view = Graph.view,
  beforeEvent = function(self, event)
    self.dropAlt = event.type == "drop" and event.alt == true or nil
  end,
  event = Graph.event,
  saveState = Graph.saveState,
  testState = Graph.testState,
  save = Graph.save,
  destroy = Graph.destroy,
}))

-- Delete, Copy, Paste, Duplicate and Select all are the node view's functions, which act on the graph whose panel has the focus, from
-- the menu Edit too; Shift+A is the graph's list of blocks, and Select children, from the menu, keeps the choice (DESIGN 13.9). Delete
-- and Backspace are bindings, which typing skips; the keys with Ctrl are read in Graph:event, after ui, so a block's edited field keeps them for its
-- text, as the node hierarchy's Ctrl+A.
ecs.key.bind("onlr.graph", "Delete", "onlr.deleteChosen")
ecs.key.bind("onlr.graph", "Backspace", "onlr.deleteChosen")
-- Ctrl+F finds a block of the graph: the panel type's binding wins over ui's Ctrl+F, which types in a panel's search field
ecs.key.bind("onlr.graph", "Ctrl+F", "onlr.findBlock")
-- Escape goes back out of a function, one at a time, else ends a pick, as the plugin's own Escape does (DESIGN 13.9)
ecs.key.bind("onlr.graph", "Escape", "onlr.leaveFunction")

local part = {}

ecs.event.declare("shaderGraph", "The graph panel of an ira-shader that had the focus last changed, which the Preview panel follows")

---The graph of a kind that the graph panel of the kind that had the focus last shows, else that of any graph panel of the kind
---that shows one: the ira-shader that the Preview panel shows, and the ira-script whose node files the Script workspace's node view
---offers (DESIGN 13.9).
---@param kind "script"|"shader"
---@return string? path
function part.lastGraph(kind)
  local last = lastOf[kind]
  if last and last.file and last.kind == kind then
    return last.file
  end
  for _, g in pairs(graphs) do
    if g.file and g.kind == kind then
      return g.file
    end
  end
end
-- The plugin's functions of the graph panel, which init.lua registers as the other parts' (DESIGN 13.1).
part.functions = {
  openGraph = { sig = "void(string path)", doc = "Open a graph in a graph panel", fn = function(path)
    part.openFile(path)
  end },
  findBlock = { sig = "void()", doc = "Find a block of the graph", fn = function()
    if focused then
      focused:findBlock()
    end
  end },
  leaveFunction = { sig = "void()", doc = "Go back out of the function that the graph shows", fn = function()
    if not (focused and focused:leave(#(focused.inside or {}) - 1)) then
      ecs.service.get("onlr.cancelPick")()
    end
  end },
  -- Search everything's block (DESIGN 13.8): opens its graph, chooses it and centres the view on it
  showBlock = { sig = "void(string path, string block)", doc = "Open a graph and show one of its blocks", fn = function(path, block)
    part.openFile(path)
    for _, g in pairs(graphs) do
      if g.file == path then
        g:showBlock(block)
      end
    end
  end },
}

-- The project's events

ecs.event.subscribe("onlr.changed", function(_, value)
  -- an ira-script's red block is red until its graph changes (DESIGN 13.9); an ira-shader's follows what the preview builds
  local changed = {}
  for _, path in ipairs(value and value.files or {}) do
    changed[path] = true
  end
  for _, g in pairs(graphs) do
    if g.problem and g.kind == "script" and changed[g.file] then
      g.problem = nil
      g.panel:redraw()
    end
  end
  for _, g in pairs(graphs) do
    local file = g.file and project.file(g.file)
    if g.file and (not file or file.missing) then
      g:show(nil)
    end
    g:title()
  end
  -- Undoing or redoing a change of a graph that no panel shows opens it, as a node file's opens a node view (DESIGN 13.6).
  local file = value and value.history and value.shows and project.file(value.shows)
  if file and file.kind == "graph" and file.data and (file.dirty or value.made) and not graphOf(value.shows) then
    part.openFile(value.shows)
  end
end)

-- An ira-script's red block is red until the game plays again (DESIGN 13.9).
local wasPlaying = false
ecs.event.subscribe("onlr.state", function()
  local playing = runners.running.playing == true
  if playing and not wasPlaying then
    for _, g in pairs(graphs) do
      if g.problem and g.kind == "script" then
        g.problem = nil
        g.panel:redraw()
      end
    end
  end
  wasPlaying = playing
end)

ecs.event.subscribe("onlr.types", function()
  for _, g in pairs(graphs) do
    g:followCalls()
  end
end)

ecs.event.subscribe("onlr.saved", function(_, value)
  for _, g in pairs(graphs) do
    g:title()
    -- a saved file may change a function's annotations, which each call's block follows (DESIGN 13.9)
    g:refreshCalls()
  end
  -- A saved ira-script is a component type that changed, as a saved script is: the preview, which keeps the types that it loaded,
  -- starts again, and the editor asks again what the type declares (DESIGN 12.5).
  local changed = false
  for _, path in ipairs(value and value.files or {}) do
    if project.graphKind(path) == "script" then
      project.setTypeInfo(project.graphType(path), nil)
      changed = true
    end
  end
  if changed then
    runners.restartPreview()
  end
end)

-- code changed on disk, as a shared/ module saved in a code editor: each call's block follows its annotations (DESIGN 13.9)
ecs.event.subscribe("onlr.disk", function(_, value)
  if value and value.kind == "code" then
    for _, g in pairs(graphs) do
      g:refreshCalls()
    end
  end
end)

ecs.event.subscribe("onlr.closed", function()
  for _, g in pairs(graphs) do
    g:show(nil)
  end
end)

-- A graph panel of a file that was renamed or moved shows it under its new path.
ecs.event.subscribe("onlr.renamed", function(_, value)
  for _, g in pairs(graphs) do
    if g.file and (g.file == value.from or g.file:sub(1, #value.from + 1) == value.from .. "/") then
      g.file = value.to .. g.file:sub(#value.from + 1)
      g:title()
    end
  end
end)

-- The workspace of each kind of graph, by its name in the preset (DESIGN 13.1).
local WORKSPACES = { script = "Script", shader = "Shader" }

---Opens a graph in a graph panel of its kind, or shows the panel that has it, which shows its workspace: an empty panel of the kind
---shows it, else a new one opens as a tab beside the panel of the kind focused last, else in the kind's workspace (DESIGN 13.9).
---@param path string
function part.openFile(path)
  -- a headless run has no panels (OpenECS DESIGN 13.6)
  if ecs.app.isHeadless() then
    return
  end
  local kind = project.graphKind(path)
  local g, beside = graphOf(path), nil
  if not g and shared.isGone(path) then
    return
  end
  for _, other in pairs(graphs) do
    if not g and not other.file and other.kind == kind then
      other:show(path)
      g = other
    end
    if other.kind == kind and (not beside or other == lastOf[kind]) then
      beside = other
    end
  end
  if g then
    ecs.layout.focus(g.panel)
    return
  end
  local target = beside and beside.panel
  if not target then
    shared.switchWorkspace(WORKSPACES[kind])
    target = ecs.layout.getFocus()
  end
  ecs.layout.open("onlr.graph", { file = path, kind = kind }, target, target and "center" or nil)
end

---Makes a graph in its kind's folder, ira-scripts or ira-shaders, the project's or a package's, from the name that the files panel's New
---menu was given, and opens it.
---@param folder string
---@param path string
---@return boolean ok, string? message
function part.newFile(folder, path)
  path = path:gsub("%.lua$", "") .. ".lua"
  local pattern = folder:gsub("%-", "%%-") .. "/"
  if not (path:match("^" .. pattern) or path:match("^packages/[%w_]+/" .. pattern)) then
    path = folder .. "/" .. path:match("[^/]*$")
  end
  -- the files panel records it (DESIGN 13.7)
  local ok, message = assets.newGraph(assets.makeFile, path)
  if ok then
    part.openFile(path)
    -- the files panels show it where it was put (DESIGN 13.7)
    require("files").reveal(path)
  end
  return ok, message
end

-- Marks the block that an error names red, in the graph panels that show its graph, with the error as its tooltip, until the graph
-- changes or the game plays again (DESIGN 6.8, 13.9). With open, as the console's link does, opens the graph and chooses the block.
-- The runners tell of the error with onlr.graphError, as they know no panel.
local function showError(path, block, message, open)
  if not project.graphKind(path) then
    return
  end
  if open then
    part.openFile(path)
  end
  for _, g in pairs(graphs) do
    if g.file == path then
      g.problem = { block = block, message = message }
      if open and block then
        g:showBlock(block)
      end
      g.panel:redraw()
    end
  end
end

ecs.event.subscribe("onlr.graphError", function(_, named)
  showError(named.file, named.block, named.text, named.open)
end)

---The graph panel that has the focus, for the node view's functions that act on it (DESIGN 13.9).
---@return onlr.editor.Graph?
function part.focused()
  return focused and graphs[focused.panel] and focused or nil
end

-- the node view asks which graph had the focus and which was shown last, and this file requires the node view, so it gives them
nodeview.useGraphs(part.lastGraph, part.focused)

return part
