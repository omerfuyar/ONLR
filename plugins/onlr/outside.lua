-- What a call from outside the editor needs around an action (DESIGN 13.15), such as a script's or an AI agent's: the project as it is on disk
-- now, the component types as LÖVE knows them, a node by the name that a person gives it, and the change in its file when the call ends.
-- offered.lua and offeredgame.lua offer the functions.

local ecs = require("ecs")
local fs = require("fs")
local console = require("console")
local project = require("project")
local cache = require("projectfiles")
local runners = require("runners")
local services = require("services")
local hint = services.checks.hint

local outside = {}

-- How long a call waits for LÖVE to start and to answer of every type, in seconds.
local PATIENCE = 60

local NO_PROJECT = "No project is open. Call from a project's folder, open one with onlr.open, or make one with onlr.create."
local NO_LOVE = "LÖVE is not on this computer, and ONLR reads the components and plays the game with it. Download it with onlr.download and love."

---The console's newest lines, the oldest first.
---@param from integer the serial of the last line that is left out; 0 for none
---@param count integer? how many at most
---@return { level: string, text: string, from: string, count: integer? }[]
function outside.lines(from, count)
  local list = {}
  for _, entry in ipairs(console.entries()) do
    if entry.serial > from then
      list[#list + 1] = { level = entry.level, text = entry.text, from = entry.source, count = entry.count > 1 and entry.count or nil }
    end
  end
  while count and #list > count do
    table.remove(list, 1)
  end
  return list
end

---The serial of the console's newest line.
---@return integer
function outside.newestLine()
  local newest = 0
  for _, entry in ipairs(console.entries()) do
    newest = math.max(newest, entry.serial)
  end
  return newest
end

-- Why LÖVE does not answer: how it ended, and what it said last.
local function whyDown()
  local said = ""
  for _, line in ipairs(outside.lines(0)) do
    said = line.from == "preview" and line.level == "error" and line.text ~= runners.down and line.text or said
  end
  return (tostring(runners.down):gsub(" See the Console.*$", ""):gsub(" Click Make it in the Console%.$", "")) .. (said ~= "" and "\n" .. said or "")
end

---What is wrong with the options that a call names, such as { width = 320 }: a name that is none of them, which would else do nothing, or a value of
---another kind; nil when nothing is.
---@param given table?
---@param kinds table<string, string> the kind of each option, as a property's; "any" for one that is looked at elsewhere
---@return string?
function outside.optionProblem(given, kinds)
  local names = {}
  for name in pairs(kinds) do
    names[#names + 1] = name
  end
  table.sort(names)
  for name, value in pairs(given or {}) do
    if not kinds[name] then
      return "There is no option " .. tostring(name) .. services.ending(name, names, "The options are")
    end
    local problem = kinds[name] ~= "any" and services.checks.value({ kind = kinds[name] }, value)
    if problem then
      return ("The option %s: %s."):format(name, problem)
    end
  end
end

---Reads what changed on disk, and tells whether a project is open. A run without windows that names no project works on the one that holds the
---folder it was started in.
---@return boolean open
---@return string why an empty text when one is open
function outside.look()
  cache.catchUp()
  if project.folder() == "" and ecs.app.isHeadless() and not project.refusal() then
    project.open(fs.currentFolder())
  end
  if project.folder() == "" then
    return false, project.refusal() or NO_PROJECT
  end
  return true, ""
end

ecs.event.declare("looked", "A call from outside read what changed on disk, and the events of it were heard (DESIGN 13.15)")

---Calls back once the panels and the runners heard what outside.look found changed, as events are heard after the code that emits them, in
---their order.
---@param back fun()
function outside.whenHeard(back)
  local subscription ---@type ecs.Subscription
  subscription = ecs.event.subscribe("onlr.looked", function()
    subscription:unsubscribe()
    back()
  end)
  ecs.event.emit("onlr.looked")
end

-- Whether LÖVE answered of every type: nil while it did not yet, or false and why it cannot.
---@return boolean? known
---@return string? why
local function typesKnown()
  if project.folder() == "" then
    return false, NO_PROJECT
  elseif runners.loveMissing() then
    return false, NO_LOVE
  elseif runners.down then
    return false, whyDown()
  elseif not runners.previewReady() or not project.blockTypes() then
    return nil
  end
  for _, name in ipairs(project.typeNames()) do
    if not project.typeAnswered(name) then
      return nil
    end
  end
  return true
end

---Looks again and again until a condition holds, a few times in each frame of a game.
---@param seconds number how long at most
---@param holds fun(): any, string? nil while it does not hold yet; else what it gives, or false and why it never will
---@param back fun(result: any, why: string)
---@param late string why nothing came, when the time is over
function outside.await(seconds, holds, back, late)
  local result, why = holds()
  if result ~= nil then
    return back(result, why or "")
  end
  local started = os.time()
  local timer ---@type ecs.Timer
  timer = ecs.timer.start(0.01, true, function()
    result, why = holds()
    if result == nil and os.difftime(os.time(), started) > seconds then
      result, why = false, late
    end
    if result ~= nil then
      timer:stop()
      back(result, why or "")
    end
  end)
end

---Calls back once the project is as on disk and LÖVE answered of every component type.
---@param back fun(known: boolean, why: string)
function outside.whenKnown(back)
  local open, why = outside.look()
  if not open then
    return back(false, why)
  end
  runners.wantPreview()
  outside.await(PATIENCE, typesKnown, back, ("LÖVE did not answer in %d seconds."):format(PATIENCE))
end

-- Writes what a call changed, in a run without windows; in the editor it waits for Save, as what the user changes does. What cannot be written is
-- taken back, so a call that fails changes nothing.
---@param before integer how many records the history had
---@return boolean saved
---@return string? why
local function save(before)
  if not ecs.app.isHeadless() then
    return true
  end
  local why
  for _, path in ipairs(project.unsavedFiles()) do
    local file = project.file(path)
    if file.handwritten then
      _, why = cache.saveFile(file)
    end
  end
  if not why then
    local saved, message = project.saveAll()
    if saved then
      return true
    end
    why = message or "The change is not saved."
  end
  while project.historyState().position > before do
    project.undo()
  end
  for _, path in ipairs(project.unsavedFiles()) do
    project.discard(path)
  end
  return false, why
end

---Makes a change, and writes it.
---@param fn fun(...): any, string? the action, which gives what it did, or nothing and why
---@return any result nil when it failed
---@return string? why
function outside.change(fn, ...)
  local before = project.historyState().position
  local result, why = fn(...)
  if not result then
    return nil, why or "Nothing was changed."
  end
  local saved, problem = save(before)
  if not saved then
    return nil, problem
  end
  return result
end

---Ends a call with what its work gives. An error in it ends the call too, as one that never ends would keep the agent waiting.
---@param done fun(result: any, error: string?)
---@param fn fun(...): any, string?
function outside.finish(done, fn, ...)
  local ran, result, why = pcall(fn, ...)
  if not ran then
    result, why = nil, tostring(result)
  end
  if why then
    return done(nil, ecs.fail(why))
  end
  done(result)
end

---A function that changes the project and needs no types, as a signature with "out string error" has it.
---@param fn fun(...): any, string?
---@return fun(...): any, string?
function outside.atOnce(fn)
  return function(...)
    local open, closed = outside.look()
    if not open then
      return nil, ecs.fail(closed)
    end
    local result, why = outside.change(fn, ...)
    if why then
      return nil, ecs.fail(why)
    end
    return result
  end
end

---A function that needs the types, as a signature with "keep fn done" as its last parameter has it.
---@param fn fun(...): any, string?
---@param reads boolean? it changes nothing
function outside.withTypes(fn, reads)
  return function(...)
    local count, arguments = select("#", ...), { ... }
    local done = arguments[count]
    outside.whenKnown(function(known, why)
      if not known then
        return done(nil, ecs.fail(why))
      elseif reads then
        return outside.finish(done, fn, unpack(arguments, 1, count - 1))
      end
      outside.finish(done, outside.change, fn, unpack(arguments, 1, count - 1))
    end)
  end
end

---A file's path as the project writes it: an agent may give a whole one, or one that starts with ./.
---@param path any
---@return string
function outside.path(path)
  path = tostring(path or ""):gsub("\\", "/"):gsub("^%./", "")
  local folder = project.folder()
  return path:sub(1, #folder) == folder and path:sub(#folder + 1) or path
end

---A new file's path, which a person may shorten to its name: enemy for nodes/enemy.lua.
---@param folder string where such files go, such as nodes/
---@param path any
---@return string
function outside.newPath(folder, path)
  path = outside.path(path)
  return path ~= "" and not path:find("[/.]") and folder .. path .. ".lua" or path
end

---A node file's path, which its name may stand for: player for nodes/player.lua.
---@param file any
---@return string
function outside.nodeFile(file)
  file = outside.path(file)
  local whole = outside.newPath("nodes/", file)
  return whole ~= file and project.isNodeFile(whole) and project.file(whole) and whole or file
end

---The nodes of a node file.
---@param file any
---@return table? tree
---@return string file its path in the project, or why it has none
function outside.tree(file)
  file = outside.nodeFile(file)
  local tree, why = services.openTree(file)
  if not tree then
    why = why == "Node file not found: " .. file and why .. hint(file, project.nodeFiles()) or why
    return nil, why --[[@as string]]
  end
  return tree, file
end

-- A node's names from its file's first node down to it, as a person writes a place: Level/Player/Gun.
local function namesOf(node)
  local names = {}
  while node do
    table.insert(names, 1, node.name or "")
    node = node.parent
  end
  return table.concat(names, "/")
end

---A node of a node file, by its path of ids, by its name, or by the end of its names' path, such as Player/Gun.
---@param tree table
---@param node any
---@return string? path
---@return string? why
function outside.node(tree, node)
  if type(node) ~= "string" and type(node) ~= "number" or node == "" then
    return nil, "No node was given. Name one by its name or its path, as onlr.listNodes gives them."
  end
  node = tostring(node)
  if tree.index[node] then
    return node
  end
  local found, names = {}, {}
  for _, each in ipairs(tree.order) do
    local whole = namesOf(each)
    if whole == node or whole:sub(-#node - 1) == "/" .. node then
      found[#found + 1] = each.path
    end
    names[#names + 1] = each.name
  end
  if #found == 1 then
    return found[1]
  elseif #found > 1 then
    return nil, ("%d nodes are named %s: say which by its path, %s."):format(#found, node, table.concat(found, " or ", 1, math.min(#found, 8)))
  end
  return nil, "Node not found: " .. node .. hint(node, names)
end

---One node, or a list of them.
---@param tree table
---@param nodes any
---@return string[]? paths
---@return string? why
function outside.nodes(tree, nodes)
  local list = type(nodes) == "table" and nodes or { nodes }
  local paths = {}
  for i, node in ipairs(list) do
    local path, why = outside.node(tree, node)
    if not path then
      return nil, why
    end
    paths[i] = path
  end
  if #paths == 0 then
    return nil, select(2, outside.node(tree, nil))
  end
  return paths
end

-- The kinds of property that name a file.
local FILE_KINDS = { image = true, sound = true, font = true, shader = true, tileset = true, file = true, nodeFile = true }

---A value for a property as a node file holds it: a node that it names, by its name or path, becomes its path. A file that it names must be there,
---which nothing else tells before the project is checked.
---@param tree table? the node file's tree; nil where no value may name a node
---@param decl table the property's declaration
---@param value any one that services takes for it, or not
---@param path string the property's name, for the error
---@return any value
---@return string? why the value does not do
function outside.value(tree, decl, value, path)
  local kind = decl.kind
  if FILE_KINDS[kind] then
    local file = type(value) == "table" and value.path or value
    if type(file) == "string" and file ~= "" and not fs.info(project.folder() .. file) then
      local ending = file:match("%.([%w]+)$")
      return nil, ("Property %s: there is no file %s"):format(path, file) .. (ending and hint(file, project.filesEnding({ ending })) or "")
    end
  elseif (kind == "node" or kind == "component") and tree and type(value) == "string" and value ~= "" then
    local node, why = outside.node(tree, value)
    return node, why and ("Property %s: %s"):format(path, why)
  elseif (kind == "list" or kind == "group") and type(value) == "table" then
    local out = {}
    for name, item in pairs(value) do
      local inner = kind == "list" and decl.item or nil
      for _, field in ipairs(kind == "group" and decl.fields or {}) do
        inner = field.name == name and field or inner
      end
      local why
      out[name], why = item, nil
      if inner then
        out[name], why = outside.value(tree, inner, item, path .. (kind == "list" and ("[%s]"):format(tostring(name)) or "." .. tostring(name)))
      end
      if why then
        return nil, why
      end
    end
    return out
  end
  return value
end

---Whether what is asked for is in one of some texts: each of its words, in any case. Nothing asks for all.
---@param asked any
---@param ... string?
---@return boolean
function outside.matches(asked, ...)
  local text = table.concat({ ... }, "\n"):lower()
  for word in tostring(asked or ""):lower():gmatch("%S+") do
    if not text:find(word, 1, true) then
      return false
    end
  end
  return true
end

return outside
