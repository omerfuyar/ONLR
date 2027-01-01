-- The parts that the packages give (DESIGN 11.2, 13.16): ready nodes, such as suit's button, which the Parts panel, Add part in the menus and a
-- call from outside put into a node file as its own nodes. A part is copied, not an instance, so what an author changes of it is theirs, and a
-- newer package changes no button of a game.

local ecs = require("ecs")
local fs = require("fs")
local ui = require("ui")
local console = require("console")
local format = require("format")
local resolve = require("resolve")
local project = require("project")
local edits = require("projectedits")
local assets = require("projectassets")
local packaging = require("projectpackages")
local anchors = require("anchors")

local parts = {}

---A part as a package's manifest lists it.
---@class onlr.editor.Part
---@field owner string the package that gives it, such as "suit"
---@field name string such as "Button"
---@field doc string? what it is
---@field icon string its picture, an icon of ui's
---@field path string its node file, in the package's folder: the project's copy, else ONLR's
---@field lacking boolean whether the project does not have the package yet

---@class onlr.editor.PartGroup
---@field owner string the package
---@field parts onlr.editor.Part[] in the order of the manifest's list
---@field lacking boolean whether the project does not have the package yet
---@field older true? the project's copy gives no parts, and ONLR's does

-- A part's picture, the SVG file beside its node file, as an icon of ui's; a node file's own for a part without one.
---@param package string
---@param path string the part's node file
---@return string
local function iconOf(package, path)
  local picture = path:gsub("%.lua$", ".svg")
  local svg = fs.info(picture) and format.readFile(picture)
  local name = ("onlr.part.%s.%s"):format(package, picture:match("([^/]*)%.svg$"))
  return svg and pcall(ui.registerIcon, name, svg) and name or "fileNode"
end

-- The parts that a package's manifest lists, each whose file is in the package's parts/. What is no part is passed over, as a manifest is
-- written by its author.
---@param package string
---@param manifest table?
---@param folder string the package's, with its slash
---@param lacking boolean
---@return onlr.editor.Part[]
local function listed(package, manifest, folder, lacking)
  local out = {}
  for _, part in ipairs(manifest and type(manifest.parts) == "table" and manifest.parts or {}) do
    local file = type(part) == "table" and type(part.name) == "string" and type(part.file) == "string" and part.file:match("^[%w_%-]+%.lua$")
    local path = file and folder .. "parts/" .. file
    if path and fs.info(path) then
      out[#out + 1] = { owner = package, name = part.name, doc = type(part.doc) == "string" and part.doc or nil, icon = iconOf(package, path),
        path = path, lacking = lacking }
    end
  end
  return out
end

local groups, from ---@type onlr.editor.PartGroup[]?, table?

---The packages that give parts, in the order of their names: the project's, and those of ONLR's and the user's that it lacks.
---@return onlr.editor.PartGroup[]
function parts.groups()
  local packages = project.packages()
  if not groups or from ~= packages then
    groups, from = {}, packages
    for _, entry in ipairs(packages) do
      local source = packaging.packageSource(entry.name)
      local upstream = source and listed(entry.name, entry.ours or entry.user, source .. "/", true) or {}
      local own = entry.theirs and listed(entry.name, entry.theirs, project.folder() .. "packages/" .. entry.name .. "/", false)
      local all = own or upstream
      if all[1] or upstream[1] then
        groups[#groups + 1] = { owner = entry.name, parts = all, lacking = own == nil, older = not all[1] or nil }
      end
    end
    table.sort(groups, function(a, b)
      return a.owner < b.owner
    end)
  end
  return groups
end

---Whether a path of the project is a file of a package's parts, which no game needs, as a part is copied into its node files (DESIGN 14.1).
---@param path string
---@return boolean
function parts.isPart(path)
  return path:match("^packages/[^/]+/parts/") ~= nil
end

-- a part's file or its picture changed, such as as its author works on it
ecs.event.subscribe("onlr.disk", function(_, change)
  for _, path in ipairs(change and change.paths or {}) do
    if parts.isPart(path) then
      groups = nil
    end
  end
end)

---The node files that hold an interface, which the UI workspace's node view lists (DESIGN 13.16): those with an anchor, or with a component of a
---package that gives parts.
---@return string[]
function parts.nodeFiles()
  local types = { "onlr.anchor" }
  for _, entry in ipairs(project.packages()) do
    if entry.theirs and type(entry.theirs.parts) == "table" then
      for _, name in ipairs(entry.types) do
        types[#types + 1] = name
      end
    end
  end
  return assets.nodeFilesWith(unpack(types))
end

---The part of a name, such as "suit.Button", or "Button" when one package alone has it; nil and the names of those that are there.
---@param name string
---@return onlr.editor.Part? part
---@return string[] names
function parts.find(name)
  local names, found = {}, {}
  for _, group in ipairs(parts.groups()) do
    for _, part in ipairs(group.parts) do
      local whole = part.owner .. "." .. part.name
      names[#names + 1] = whole
      if whole:lower() == name:lower() then
        return part, names
      elseif part.name:lower() == name:lower() then
        found[#found + 1] = part
      end
    end
  end
  return #found == 1 and found[1] or nil, names
end

---The node of a part, as its file holds it, or nil and why the file does not read.
---@param part onlr.editor.Part
---@return table? entry
---@return string? message
function parts.nodeOf(part)
  local entry, why = format.read(format.readFile(part.path) or "", ("packages/%s/parts/%s"):format(part.owner, part.path:match("[^/]*$")))
  if type(entry) ~= "table" then
    return nil, why or "no file"
  end
  return entry
end

---The rectangle that a part takes, in its own space: its onlr.shape's; nothing for a part without one, which goes to a place by its middle.
---@param entry table
---@return number[] box x, y, width and height
function parts.boxOf(entry)
  local shape = resolve.component(entry, "onlr.shape")
  if not shape or (shape.kind or "rectangle") ~= "rectangle" then
    return { 0, 0, 0, 0 }
  end
  local origin = type(shape.origin) == "table" and shape.origin or {}
  -- what the file leaves out is the type's own
  return { -(tonumber(origin.x) or 0), -(tonumber(origin.y) or 0), tonumber(shape.width) or 32, tonumber(shape.height) or 32 }
end

-- The room between two parts that clicks put below each other.
local GAP = 8

-- A node file leaves out a position of 0, which is a new node's own.
local function cleanPlace(entry)
  entry.posX, entry.posY = entry.posX ~= 0 and entry.posX or nil, entry.posY ~= 0 and entry.posY or nil
end

---Gives a part its place: the sides of what it is in that it is nearest to, and its position from them, for one with an onlr.anchor, whose middle
---goes to the point; else the point itself (DESIGN 13.16).
---@param entry table
---@param area number[] what its position counts from, in its parent's space: x, y, width and height
---@param x number the point, in its parent's space
---@param y number
---@param snap fun(value: number, axis: "x"|"y"): number
function parts.placeAt(entry, area, x, y, snap)
  local values = resolve.component(entry, "onlr.anchor")
  local posX, posY
  if values and values.enabled ~= false then
    local box = parts.boxOf(entry)
    posX, posY = anchors.nearest(values, { area = area, box = { x - box[3] / 2, y - box[4] / 2, box[3], box[4] } })
  else
    posX, posY = x, y
  end
  -- a side that the part stretches along keeps its margin
  entry.posX = posX and snap(math.floor(posX + 0.5), "x") or entry.posX
  entry.posY = posY and snap(math.floor(posY + 0.5), "y") or entry.posY
  cleanPlace(entry)
end

-- The chosen node of a file, or its first one when none is chosen; nil for a file that does not load.
---@param file string
---@return onlr.editor.Node?
local function chosenOf(file)
  local tree, chosen = project.tree(file), project.chosen()
  return chosen.file == file and tree.index[chosen.paths[1]] or tree.first
end

---Where a click puts a part (DESIGN 13.16): under the chosen node; beside it when it holds nothing, as a button does; and under the file's first
---node when none is chosen.
---@param file string
---@return onlr.editor.Node? parent nil for a file that does not load
---@return integer? index its place among the parent's own nodes; nil for the end
function parts.placeFor(file)
  local node = chosenOf(file)
  if node and node.parent and edits.holds(node) == false then
    return node.parent, edits.placeBeside(node, true)
  end
  return node
end

---Puts a part into a node file and chooses it, as one change. A package that the project lacks comes in first, which the console says, as with a
---component of it (DESIGN 11.2, 13.4). Under a node that arranges what is under it, such as a row, it loses its anchor.
---@param file string
---@param part onlr.editor.Part
---@param parent onlr.editor.Node
---@param index integer? its place among the parent's own nodes; nil for the end
---@param place (fun(entry: table))? gives the part its place; without it, it keeps its own
---@return string? id
---@return string? message why it is not added
function parts.add(file, part, parent, index, place)
  local entry, why = parts.nodeOf(part)
  if not entry then
    return nil, ("The part %s does not load: %s"):format(part.name, why)
  end
  local closed = edits.closed(parent)
  if closed then
    return nil, closed
  end
  if part.lacking then
    local done, problem = packaging.addPackage(part.owner, (part.name:match("^[AEIOUaeiou]") and "an " or "a ") .. part.name:lower())
    if not done then
      return nil, problem
    end
    ecs.event.emit("onlr.packages")
  end
  if edits.holds(parent) then
    edits.unanchor(parent, entry)
  elseif place then
    place(entry)
  end
  local ids, message = edits.addCopies(file, parent.path, { entry }, "Add " .. part.name, index)
  if not ids[1] then
    return nil, message
  end
  project.choose(file, ids)
  return ids[1]
end

-- What the node view has of a node of a file, by the node's path, which nodeview.lua gives, as it needs this file.
---@type fun(file: string, path: string): table?
local placedOf = function()
  return nil
end

---@param fn fun(file: string, path: string): table?
function parts.setPlaced(fn)
  placedOf = fn
end

-- Adds a part where placeFor says, and tells in the console why it cannot.
local function put(file, part)
  -- its package may have come in since the click
  part = parts.find(part.owner .. "." .. part.name) or part
  local parent, index = parts.placeFor(file)
  local beside = index and chosenOf(file) or nil
  local id, why
  if parent then
    id, why = parts.add(file, part, parent, index, function(entry)
      anchors.placeFree(entry, parts.boxOf(entry)[4], GAP, parent.children, beside, function(node)
        local placed = placedOf(file, node.path)
        return placed and anchors.boxOf(placed)[4] or nil
      end)
      cleanPlace(entry)
    end)
  else
    why = file .. " does not load."
  end
  if not id then
    console.add(why or "The part was not added.", "warn", nil, "onlr")
  end
end

-- The clicks that wait for the preview to answer of the chosen node's types, which say whether a part goes into it: the first part of a package is
-- chosen a moment before the preview has loaded the package. A click waits no longer than PATIENCE.
local PATIENCE = 5
local waiting = {} ---@type { file: string, part: onlr.editor.Part }[]
local timer ---@type ecs.Timer?

-- Whether the preview answered of each of the chosen node's types.
local function isKnown(file)
  local node = chosenOf(file)
  for name in pairs(node and node.components or {}) do
    if project.typeFile(name) and not project.typeInfo(name) then
      return false
    end
  end
  return true
end

---@param late boolean? they wait no longer
local function putWaiting(late)
  while waiting[1] and (late or isKnown(waiting[1].file)) do
    local each = table.remove(waiting, 1)
    put(each.file, each.part)
  end
  if timer and not waiting[1] then
    timer:stop()
    timer = nil
  end
end

---Adds a part as a click on it does (DESIGN 13.16), where placeFor says; in the console it tells why it cannot.
---@param file string
---@param part onlr.editor.Part
function parts.click(file, part)
  waiting[#waiting + 1] = { file = file, part = part }
  putWaiting()
  if waiting[1] and not timer then
    timer = ecs.timer.start(PATIENCE, false, function()
      timer = nil
      putWaiting(true)
    end)
  end
end

ecs.event.subscribe("onlr.types", function()
  putWaiting()
end)
ecs.event.subscribe("onlr.closed", function()
  waiting = {}
  putWaiting()
end)

---The entries of a menu of the parts, for Add part (DESIGN 13.4): those of one package after another, with the package's name over them when
---there are several.
---@param choose fun(part: onlr.editor.Part)
---@return ecs.MenuEntry[]
function parts.menu(choose)
  local entries, all = {}, parts.groups()
  for _, group in ipairs(all) do
    if #all > 1 and group.parts[1] then
      entries[#entries + 1] = { label = group.owner, heading = true }
    end
    for _, part in ipairs(group.parts) do
      entries[#entries + 1] = {
        label = part.name, keys = part.lacking and part.owner .. " \u{B7} not in project" or nil,
        tooltip = parts.tip(part),
        onClick = function()
          choose(part)
        end,
      }
    end
  end
  return entries
end

---What a part is, for its tooltip, and what it brings with it.
---@param part onlr.editor.Part
---@return string
function parts.tip(part)
  local doc = part.doc or part.name
  return part.lacking and ("%s. Adds the %s package to the project"):format(doc, part.owner) or doc
end

return parts
