-- The links of ONLR's lines in the console (DESIGN 12.1): to a node, a block of a graph, a file where it lies, a panel, or Save. A line that
-- says what is wrong, or what was made, takes the user there in one click.

local ecs = require("ecs")
local fs = require("fs")
local process = require("process")
local project = require("project")
local console = require("console")

local links = {}

ecs.event.declare("showPanel", "A link of the console shows a panel of this type")

---What a link of ONLR's leads to, one of the first five. text and tooltip, when given, say more than the kind's own, such as which component
---raised an error.
---@class onlr.editor.Target
---@field node { file: string, id: string, name: string? }? a node of a node file, which the link opens and chooses
---@field graph { file: string, block: string?, text: string }? a graph, opened with its block chosen, which text marks
---@field written string? a file that was written, by its whole path, which the system's file manager shows
---@field panel { type: string, name: string }? a panel, which shows
---@field save true? saves the project
---@field text string?
---@field tooltip string?

---@param target onlr.editor.Target
local function follow(target)
  if target.graph then
    ecs.event.emit("onlr.graphError", { file = target.graph.file, block = target.graph.block, text = target.graph.text, open = true })
  elseif target.node then
    -- the node's file opens in a node view, through its opener, which ONLR's panels give fs (DESIGN 13.7)
    fs.openFile(target.node.file)
    project.choose(target.node.file, { target.node.id })
  elseif target.written then
    local shown, why = process.reveal(target.written)
    if not shown then
      console.add(("%s is not shown: %s"):format(target.written, tostring(why)), "warn", nil, "onlr")
    end
  elseif target.panel then
    ecs.event.emit("onlr.showPanel", target.panel.type)
  elseif target.save then
    project.saveAll()
  end
end

-- What a link says, and its tooltip, when its target gives none.
---@param target onlr.editor.Target
---@return string text
---@return string tooltip
local function words(target)
  if target.graph then
    local file, block = target.graph.file, target.graph.block
    return block and ("Block %s of %s"):format(block, file) or file, "Open graph at the error block"
  elseif target.node then
    local name = target.node.name
    return "Node " .. (name and name ~= "" and name or target.node.id), "Select the node"
  elseif target.written then
    return "Show in file manager", target.written
  elseif target.panel then
    return "Open " .. target.panel.name, ("Show the %s panel"):format(target.panel.name)
  end
  return "Save", "Save every changed file"
end

---Adds a line to the console, with links to what it names.
---@param text string
---@param level "info"|"warn"|"error"
---@param targets onlr.editor.Target[]? none when nil
---@param source string whose line it is, such as "onlr"
function links.say(text, level, targets, source)
  local list = {}
  for i, target in ipairs(targets or {}) do
    local shown, tooltip = words(target)
    list[i] = { text = target.text or shown, tooltip = target.tooltip or tooltip, link = target }
  end
  if list[1] then
    console.add(text, level, list, source, follow)
  else
    console.add(text, level, nil, source)
  end
end

return links
