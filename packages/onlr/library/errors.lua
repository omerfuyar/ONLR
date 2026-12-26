-- What the error screen says (DESIGN 8.1): LÖVE's message, with the node whose component failed, and in place of a line of an
-- ira-script's built Lua, which its author never sees, the block that the line came from.
---@diagnostic disable: invisible -- the engine reads the fields of its nodes that a script does not see
local life = require("onlr.library.life")

local errors = {}

---The component whose function failed, read from the stack: a component is the first argument, the self, of its functions. The one
---whose file the message names, else the innermost, as when a component calls a function of shared/.
---life.current alone is wrong once a script caught an error, as it stays with the component that failed then. It counts for a function
---that takes no self, while the engine's life.lua is on the stack.
---@param message any
---@return onlr.Record?
function errors.source(message)
  local file = tostring(message):match("^([^:\n]+):%d+: ")
  local innermost, called
  local level = 2
  while true do
    local info = debug.getinfo(level, "S")
    if not info then
      break
    end
    if info.what ~= "C" then
      local _, first = debug.getlocal(level, 1)
      local r = type(first) == "table" and life.records[first]
      if r and info.short_src == file then
        return r
      end
      innermost = innermost or r or nil
      called = called or info.source:find("onlr/library/life.lua", 1, true) ~= nil
    end
    level = level + 1
  end
  return innermost or called and life.current or nil
end

---The node whose entry in its node file is wrong, when the message is the build's of it (build.lua). life.building stays when a script caught
---a build's error, so the message must name the node's file.
---@param message any
---@return onlr.Node?
function errors.broken(message)
  local node = life.building
  return node and node._file and tostring(message):find(node._file .. ", ", 1, true) and node or nil
end

-- The engine's files that call the components' functions: a frame's, and node:send's.
local CALLERS = { "onlr/library/life.lua", "onlr/library/node.lua" }

---The component that says a warning (DESIGN 7.2), read from the stack: the innermost one whose function the engine called, so a body
---is named and not the world whose function it called. In the node view the editor's runner calls them, and the outermost is named.
---life.current alone is wrong once a script caught an error, and after a drawTree drew its nodes: it is then another component.
---It counts for a function that takes no self.
---@return onlr.Record?
function errors.speaker()
  local outermost, inner
  local called = false
  local level = 2
  while true do
    local info = debug.getinfo(level, "S")
    if not info then
      break
    end
    local engine = false
    for _, file in ipairs(CALLERS) do
      engine = engine or info.source:find(file, 1, true) ~= nil
    end
    -- inner is the component of the frame that this one called
    if engine and inner then
      return inner
    end
    called = called or engine
    inner = nil
    if info.what ~= "C" then
      local _, first = debug.getlocal(level, 1)
      inner = type(first) == "table" and life.records[first] or nil
      outermost = inner or outermost
    end
    level = level + 1
  end
  return outermost or called and life.current or nil
end

-- A block as a person finds it, by the name that the graph panel's Find lists, and by its id: "Set Property open (block s3tc00)".
-- The graph is read again, as an error is rare; when it cannot be, the id alone.
local function blockName(graph, path, id)
  local ok, name = pcall(function()
    local g, types = graph.expand(graph.read(path), path:find("ira%-shaders/") and "shader" or "script")
    for _, block in ipairs(types and g.blocks or {}) do
      if block.id == id then
        local label, named = require("onlr.library.wires").blockLabel(block, types)
        return named and label .. " " .. named or label
      end
    end
  end)
  return ok and name and ("%s (block %s)"):format(name, id) or "block " .. id
end

local function explain(message, stack)
  local r = errors.source(message)
  local on = r and "on the node " .. tostring(r.node.name)
  -- a game that loaded no graph runs without the graphs' files, as component.lua has it
  local graph = package.loaded["onlr.library.graph"]
  if graph then
    -- the message's own place is a block: a line of a loaded ira-script, or a graph that cannot be built
    local path, block, rest = graph.explain(message):match("^([%w_/]*ira%-[%w]+s/[^:\n]-%.lua): block ([%w_]+): (.*)$")
    if path then
      return ("%s: %s%s: %s"):format(path, blockName(graph, path, block), on and ", " .. on or "", rest)
    end
    -- a block called what failed, such as a function of the project's
    path, block = graph.errorBlock(stack)
    if path and block then
      return ("%s\n(%s: %s%s)"):format(message, path, blockName(graph, path, block), on and ", " .. on or "")
    end
  end
  return r and ("%s\n(%s %s)"):format(message, r.type.name, on) or message
end

---An error's message for the error screen: "ira-scripts/door.lua: Set Property open (block s3tc00), on the node Lonely: attempt to
---..." for a block, and for a script LÖVE's message with "(enemy on the node Bat 3)" under it. It reads the stack, so only an error
---handler calls it, such as a game's own love.errorhandler. It never fails: at worst the message is as it was.
---@param message any what LÖVE gives love.errorhandler
---@return string
function errors.explain(message)
  message = tostring(message)
  local ok, text = pcall(explain, message, debug.traceback("", 2))
  return ok and text or message
end

---The engine's love.errorhandler, unless the game or the editor's runner sets one: LÖVE's own screen, with the message explained.
---@param message any
---@return (fun(): any)?
function errors.handler(message)
  ---@diagnostic disable-next-line: undefined-field
  return love.errhand(errors.explain(message))
end

return errors
