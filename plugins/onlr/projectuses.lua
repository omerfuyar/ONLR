-- What of the project names a file (DESIGN 13.7): the nodes of its node files, the blocks of its graphs, its tilesets, its manifest and the
-- lines of its scripts. The inspector's Used by and the question before a delete show it, and a rename changes it, but for the scripts, which
-- are the author's own.

local fs = require("fs")
local format = require("format")
local resolve = require("resolve")
local model = require("graphmodel")
local cache = require("projectfiles")
local absolute, walk, getFile, tree = cache.absolute, cache.walk, cache.getFile, cache.tree

local uses = {}

---What names a file, or a folder and what is in it.
---@class onlr.editor.Names
---@field path string its path in the project
---@field inside string what the paths of a folder's files start with
---@field types table<string, string> the component types whose files these are, by their names, each with its file
---@field module string? how require names a Lua file, such as shared.maths, or what the names of a folder's files start with
---@field folder boolean
---@field word string? a word that every way to name it holds, so a script without it is passed over; none for a folder whose types lack it

---One place that names a file.
---@class onlr.editor.Use
---@field file string the file that names it
---@field how string? how it does, such as "onlr.sprite, Image", or a script's line
---@field name string? what the place is called: a node after its parent, or a field in words
---@field node string? a node's path in its file
---@field block string? a block's id in its graph
---@field line integer? a script's line
---@field at integer? its place among those found, which its order in a file is

-- What names a file or a folder of the project as it is now. A folder is told by what is on disk, so one that moved is told by folder.
---@param path string
---@param folder boolean?
---@return onlr.editor.Names
local function namesOf(path, folder)
  path = path:gsub("/+$", "")
  if folder == nil then
    local info = fs.info(absolute(path))
    folder = info ~= nil and info.type == "folder"
  end
  local inside = path .. "/"
  local types = {}
  for name, file in pairs(assert(cache.P).typeFiles or {}) do
    if file == path or folder and file:sub(1, #inside) == inside then
      types[name] = file
    end
  end
  -- LÖVE looks for a module from the project's folder and in packages/ (DESIGN 11.2), and a folder's init.lua is the folder's module
  local module
  if folder or path:match("%.lua$") then
    module = path:gsub("^packages/", ""):gsub("%.lua$", ""):gsub("/init$", ""):gsub("/", ".")
  end
  local word = path:gsub("%.lua$", ""):gsub("/init$", ""):match("[^/]*$")
  for name in pairs(types) do
    word = word and name:find(word, 1, true) and word or nil
  end
  return { path = path, inside = inside, types = types, module = module, folder = folder, word = word }
end

-- Whether a text is the path, or for a folder the path of a file in it. A folder's own path, such as music, may be any other text, such as a
-- node's name.
local function isPath(names, text)
  return names.folder and text:sub(1, #names.inside) == names.inside or not names.folder and text == names.path
end

-- Whether a value of a data file, or a value in it, is the path.
local function holds(names, value)
  if type(value) == "string" then
    return isPath(names, value)
  elseif type(value) == "table" then
    for _, each in pairs(value) do
      if holds(names, each) then
        return true
      end
    end
  end
  return false
end

-- Goes through the texts of a component's values that name a thing by itself, as their declarations' pick says, which the preview answered
-- (DESIGN 6.2, 12.5): a component's property, such as player.coins in onlr.saved's list, a file of a folder, such as a language, a tag or
-- a layer.
---@param info table? what the preview answered of the component's type
---@param values table
---@param visit fun(holder: table, key: any, options: table, name: string) the table and the key of a text, its options, and the property's name
local function eachPicked(info, values, visit)
  local function go(holder, key, decl, name)
    local value, options = holder[key], decl.options
    if type(value) == "table" and decl.item then
      for i = 1, #value do
        go(value, i, decl.item, name)
      end
    elseif type(value) == "table" and decl.fields then
      for _, field in ipairs(decl.fields) do
        go(value, field.name, field, name)
      end
    elseif type(value) == "string" and options and options.pick then
      visit(holder, key, options, name)
    end
  end
  for _, decl in ipairs(info and info.properties or {}) do
    go(values, decl.name, decl, decl.name)
  end
end

-- The component type of a text that names a property, player.coins, and the property's name.
local function pickedType(text)
  return text:match("^(.+)%.([^.]+)$")
end

-- The file that a text names in the pick's folder, without its ending, as the text has none.
local function pickedFile(text, options)
  return options.folder .. "/" .. text
end

-- A file's path without its ending.
local function stem(path)
  return path:match("^(.+)%.[^./]+$") or path
end

-- Whether a text that a declaration's pick explains names it, which a tag and a layer never do.
local function picks(names, text, options)
  if options.pick == "property" then
    return names.types[pickedType(text) or ""] ~= nil
  elseif options.pick ~= "name" then
    return false
  end
  local file = pickedFile(text, options)
  return names.folder and file:sub(1, #names.inside) == names.inside or not names.folder and file == stem(names.path)
end

---Goes through every data file of the project that the editor reads, and its packages': the manifest, the node files, the graphs and the
---tilesets.
---@param visit fun(path: string)
function uses.eachDataFile(visit)
  local function each(path)
    if cache.isEditorsFile(path) then
      visit(path)
    end
  end
  local places = { "" }
  for _, entry in ipairs(format.list(absolute("packages"))) do
    if entry.type == "folder" and entry.name:sub(1, 1) ~= "." then
      places[#places + 1] = "packages/" .. entry.name .. "/"
    end
  end
  each("manifest.lua")
  for _, place in ipairs(places) do
    for _, dir in ipairs({ "nodes", "ira-scripts", "ira-shaders", "tilesets" }) do
      walk(place .. dir, each)
    end
  end
end

---What a node file itself writes of a component of one of its nodes: what the node has from its base is the base's file's.
---@param node onlr.editor.Node
---@param typeName string
---@return table<string, any> values
---@return boolean own whether the component is the file's own, not its base's
function uses.written(node, typeName)
  local c = node.components[typeName]
  if node.own or c.base == nil then
    return c.values, true
  end
  local changes = node.holder and node.holder.instance.changes
  local change = changes and changes[node.key]
  return change and resolve.component(change, typeName) or {}, false
end

-- The nodes of a node file that name it, by what the file itself writes: an instance of it, its component, or a value.
local function inNodes(names, file, add)
  local t = tree(file)
  for _, node in ipairs(t.order) do
    local how = {}
    local entry = t.instances[node.path]
    if entry and holds(names, entry.instance.base) then
      how[1] = "Instance of " .. entry.instance.base
    end
    for _, typeName in ipairs(cache.ordered(node.components, node.componentOrder)) do
      local written, own = uses.written(node, typeName)
      if own and names.types[typeName] then
        how[#how + 1] = "Has the component " .. typeName
      end
      local values, found = {}, {}
      for name, value in pairs(written) do
        found[name] = holds(names, value) or nil
      end
      eachPicked(assert(cache.P).types[typeName], written, function(holder, key, options, name)
        found[name] = found[name] or picks(names, holder[key], options) or nil
      end)
      for name in pairs(found) do
        values[#values + 1] = name
      end
      table.sort(values)
      for _, name in ipairs(values) do
        how[#how + 1] = typeName .. ", " .. format.words(name)
      end
    end
    if how[1] then
      local name = node.name or "(no name)"
      -- a node below another is told by both names, as nodes of one name are often under different ones
      local parent = node.parent and node.parent.parent and node.parent
      add({ file = file, node = node.path, name = parent and ("%s \u{203A} %s"):format(parent.name or "(no name)", name) or name,
        how = table.concat(how, "\n") })
    end
  end
end

-- The module that a call's code requires: shared.maths of require("shared.maths").lerp.
local function moduleOf(code)
  return type(code) == "string" and code:match('^require%("([^"]+)"%)') or nil
end

-- Whether a name of a module is the file's, or one of the folder's.
local function isModule(names, name)
  return names.module ~= nil and name ~= nil
    and (name == names.module or names.folder and name:sub(1, #names.module + 1) == names.module .. ".")
end

-- The lists of pins of a call: its own and each of its forms'.
local function pinsOf(call)
  local lists = { call.inputs, call.outputs }
  for _, form in ipairs(type(call.forms) == "table" and call.forms or {}) do
    lists[#lists + 1] = form.inputs
    lists[#lists + 1] = form.outputs
  end
  return lists
end

-- How a block names it: a value, the type that Get Component takes, or the file or the type of the function that it calls.
local function howBlock(names, block)
  if holds(names, block.values) then
    return "One of its values"
  elseif block.type == "node.getComponent" and type(block.values) == "table" and names.types[block.values.type] then
    return "Gets the component " .. block.values.type
  end
  local call = block.call
  if type(call) ~= "table" then
    return nil
  elseif holds(names, call.file) or isModule(names, moduleOf(call.code)) then
    return "Calls a function of it"
  end
  for _, pins in pairs(pinsOf(call)) do
    for _, pin in ipairs(pins) do
      if names.types[pin.kind] then
        return call.method and "Calls a function of " .. pin.kind or "Takes the component " .. pin.kind
      end
    end
  end
end

-- The blocks of a function that have its pins, each with where the function holds them (DESIGN 6.8).
local FUNCTION_PINS = { ["function.in"] = "inputs", ["function.out"] = "outputs" }

-- What of a graph names it: its properties, its needs, and its blocks, those of its functions too.
local function inGraph(names, file, data, add)
  for _, p in ipairs(type(data.properties) == "table" and data.properties or {}) do
    if holds(names, p.default) or holds(names, p.options) then
      add({ file = file, name = tostring(p.name), how = "The property's default" })
    end
  end
  for _, need in ipairs(type(data.needs) == "table" and data.needs or {}) do
    if names.types[need] then
      add({ file = file, name = "Needs " .. need, how = "The ira-script needs it on its node" })
    end
  end
  for _, holder in ipairs(model.holders(data)) do
    for _, block in ipairs(type(holder.blocks) == "table" and holder.blocks or {}) do
      local how = howBlock(names, block)
      -- a function's Inputs and Outputs have the pins that the function itself holds
      for _, pin in ipairs(FUNCTION_PINS[block.type] and type(holder[FUNCTION_PINS[block.type]]) == "table" and holder[FUNCTION_PINS[block.type]] or {}) do
        how = how or names.types[pin.kind] and ("Its %s is the component %s"):format(tostring(pin.name), pin.kind) or nil
      end
      if how then
        add({ file = file, block = block.id, how = how })
      end
    end
  end
end

-- The fields of a tileset or of the manifest that hold the path. A manifest's exclude leaves files out of the export, so it is no use of one.
local function inFields(names, file, data, add)
  local fields = {}
  for key, value in pairs(data) do
    if key ~= "exclude" and holds(names, value) then
      fields[#fields + 1] = tostring(key)
    end
  end
  table.sort(fields)
  for _, key in ipairs(fields) do
    add({ file = file, name = format.words(key) })
  end
end

local function escaped(text)
  return (text:gsub("%p", "%%%0"))
end

-- The lines of a script that name it, each with its text, apart from comments: the path in quotes, a module that is required, or a
-- component's type where a type goes, as in node.components.door, addComponent("door") and needs = { "door" }. A type of one word in
-- other quotes may be any text.
---@param names onlr.editor.Names
---@param text string
---@return { line: integer, text: string }[]
local function linesOf(names, text)
  if names.word and not text:find(names.word, 1, true) then
    return {}
  end
  local places = {}
  local at = text:find(names.path, 1, true)
  while at do
    local before, after = text:sub(at - 1, at - 1), text:sub(at + #names.path, at + #names.path)
    if (before == '"' or before == "'") and (after == before or names.folder and after == "/") or before == "[" and after == "]" then
      places[#places + 1] = at
    end
    at = text:find(names.path, at + 1, true)
  end
  local function find(pattern)
    for place in text:gmatch("()" .. pattern) do
      places[#places + 1] = place
    end
  end
  if names.module then
    local module = escaped(names.module):gsub("%%%.", "[./]")
    find("require%s*%(?%s*[\"']" .. module .. (names.folder and "[\"'./]" or "[\"']"))
  end
  for typeName in pairs(names.types) do
    local quoted = "[\"']" .. escaped(typeName) .. "[\"']"
    find("components%." .. escaped(typeName) .. "%f[^%w_]")
    find("omponents?%s*[%(%[]%s*" .. quoted)
    if typeName:find(".", 1, true) then
      find(quoted)
    else
      for _, field in ipairs({ "needs", "conflicts" }) do
        for start, list in text:gmatch(field .. "%s*=%s*()(%b{})") do
          local inner = list:find(quoted)
          if inner then
            places[#places + 1] = start + inner - 1
          end
        end
      end
    end
  end
  table.sort(places)
  local found, line, from = {}, 1, 1
  for _, place in ipairs(places) do
    -- the line's number: the ends of lines between the last place and this one
    local stop = text:find("\n", from, true)
    while stop and stop < place do
      line, from = line + 1, stop + 1
      stop = text:find("\n", from, true)
    end
    local words = text:sub(from, (stop or #text + 1) - 1):match("^%s*(.-)%s*$")
    if words:sub(1, 2) ~= "--" and (not found[#found] or found[#found].line ~= line) then
      found[#found + 1] = { line = line, text = words }
    end
  end
  return found
end

---A search of the project's files for what names one file or folder.
---@class onlr.editor.UseSearch
---@field names onlr.editor.Names
---@field add fun(use: onlr.editor.Use)

---Goes through the scripts of the project and of its packages. What the build made is no source.
---@param visit fun(path: string, package: string?) gets a package's script with the package's folder
function uses.eachScript(visit)
  walk("", function(path)
    if path:match("%.lua$") and not cache.isEditorsFile(path) and not path:match("^build/") then
      visit(path, path:match("^packages/[^/]+/"))
    end
  end)
end

-- Finds the lines of the project's scripts that name what each search looks for. A package's own scripts count for a file of the package
-- alone, as they name one another.
---@param searches onlr.editor.UseSearch[]
local function inScripts(searches)
  uses.eachScript(function(path, package)
    local text
    for _, search in ipairs(searches) do
      local names = search.names
      if (not package or package == names.path:match("^packages/[^/]+/")) and not isPath(names, path) then
        text = text or format.readFile(absolute(path)) or ""
        for _, found in ipairs(linesOf(names, text)) do
          search.add({ file = path, line = found.line, name = "line " .. found.line, how = found.text })
        end
      end
    end
  end)
end

-- The order that the uses are listed in: node files, graphs, tilesets, the manifest, then scripts.
local function rankOf(file)
  return cache.isNodeFile(file) and 1 or cache.graphKind(file) and 2 or file:match("tilesets/") and 3 or file == "manifest.lua" and 4 or 5
end

---Every place of the project that names each of some files, or a file in a folder, found in one pass over the project's files: in the order of
---the files' kinds and paths, then of the places in each. A path or a type that a script builds from parts is not found, nor one that a value
---holds among other words.
---@param paths string[]
---@return table<string, onlr.editor.Use[]> uses by the path that they name
function uses.ofAll(paths)
  local out, searches = {}, {}
  for _, path in ipairs(paths) do
    out[path] = {}
    if cache.P and path ~= "" then
      searches[#searches + 1] = { names = namesOf(path), add = function(use)
        use.at = #out[path] + 1
        out[path][use.at] = use
      end }
    end
  end
  if not searches[1] then
    return out
  end
  uses.eachDataFile(function(file)
    local held = getFile(file)
    local data = held and held.data
    if not (held and data) then
      return
    end
    for _, search in ipairs(searches) do
      local names, add = search.names, search.add
      -- what a file names of itself, or of its folder, is no use of it by another
      if not isPath(names, file) then
        if held.kind == "node" then
          inNodes(names, file, add)
        elseif held.kind == "graph" then
          inGraph(names, file, data, add)
        else
          inFields(names, file, data, add)
        end
      end
    end
  end)
  inScripts(searches)
  for _, list in pairs(out) do
    table.sort(list, function(a, b)
      local ra, rb = rankOf(a.file), rankOf(b.file)
      if ra ~= rb then
        return ra < rb
      elseif a.file ~= b.file then
        return a.file < b.file
      end
      return a.at < b.at
    end)
  end
  return out
end

---What uses.ofAll finds of one file or folder.
---@param path string
---@return onlr.editor.Use[]
function uses.of(path)
  return uses.ofAll({ path })[path]
end

---The files that name a file, or a file in a folder, for the question before it is deleted.
---@param path string
---@return string[]
function uses.files(path)
  local out = {}
  for _, use in ipairs(uses.of(path)) do
    if out[#out] ~= use.file then
      out[#out + 1] = use.file
    end
  end
  return out
end

-- Renames

-- Changes each text of a data file that is the path, or for a folder the path of a file in it; with whole, a folder's own path too.
local function renamePaths(names, to, t, whole)
  local any = false
  for key, value in pairs(t) do
    if type(value) == "string" then
      if isPath(names, value) or whole and value == names.path then
        t[key] = to .. value:sub(#names.path + 1)
        any = true
      end
    elseif type(value) == "table" then
      any = renamePaths(names, to, value, whole) or any
    end
  end
  return any
end

-- Goes through what a node file writes: the entries of its nodes, and the changes of its instances.
---@param e table a node's entry, the file's first at first, or a change
---@param visit fun(e: table)
local function eachEntry(e, visit)
  visit(e)
  for _, child in ipairs(type(e.children) == "table" and e.children or {}) do
    eachEntry(child, visit)
  end
  if type(e.instance) == "table" then
    for _, change in pairs(type(e.instance.changes) == "table" and e.instance.changes or {}) do
      eachEntry(change, visit)
    end
  end
end

---Changes the name of a layer in what a node file writes: in the values whose pick is "layer", of the types that the preview answered of
---(DESIGN 13.2).
---@param data table the node file's
---@param from string
---@param to string
function uses.renameLayer(data, from, to)
  local P = assert(cache.P)
  eachEntry(data, function(e)
    for typeName, values in pairs(resolve.flatten(type(e.components) == "table" and e.components or {}, P.space)) do
      eachPicked(P.types[typeName], values, function(holder, key, options)
        if options.pick == "layer" and holder[key] == from then
          holder[key] = to
        end
      end)
    end
  end)
end

-- Changes the types' names in a node's entry or in a change, and what the values of its components pick.
---@param names onlr.editor.Names
---@param to string
---@param types table<string, string> the types whose names change, each with its new one
---@param was table<string, string> the other way round
---@param e table
---@return boolean any whether anything changed
local function renameInEntry(names, to, types, was, e)
  local any = false
  for i, name in ipairs(type(e.componentOrder) == "table" and e.componentOrder or {}) do
    if types[name] then
      e.componentOrder[i] = types[name]
      any = true
    end
  end
  for old, new in pairs(types) do
    local values = resolve.component(e, old)
    if values then
      resolve.dropComponent(e, old)
      local into = resolve.component(e, new, true)
      for key, value in pairs(values) do
        into[key] = value
      end
      any = true
    end
  end
  local P = assert(cache.P)
  for typeName, values in pairs(resolve.flatten(type(e.components) == "table" and e.components or {}, P.space)) do
    -- the preview answered of a type by the name that it had
    eachPicked(P.types[was[typeName] or typeName], values, function(holder, key, options)
      local text, new = holder[key], nil
      if picks(names, text, options) then
        if options.pick == "property" then
          local typeOf, property = pickedType(text)
          new = types[typeOf] and types[typeOf] .. "." .. property
        else
          -- a file that left the folder has no name there
          local file = to .. pickedFile(text, options):sub(#(names.folder and names.path or stem(names.path)) + 1)
          file = names.folder and file or stem(file)
          new = file:sub(1, #options.folder + 1) == options.folder .. "/" and file:sub(#options.folder + 2) or nil
        end
      end
      if new and new ~= text then
        holder[key] = new
        any = true
      end
    end)
  end
  return any
end

-- The last part of a type's name, which a call's first pin has: bat of enemies.bat.
local function short(typeName)
  return typeName:match("[^.]*$")
end

-- Changes the types' names in a graph: its needs, what Get Component gets, and its calls' pins. A method's first pin is named after its
-- type, so its label and the wire into it follow; the graph panel takes the rest from the code's annotations when it opens (DESIGN 6.8).
local function renameInGraph(names, module, types, data)
  local any = false
  for i, need in ipairs(type(data.needs) == "table" and data.needs or {}) do
    if types[need] then
      data.needs[i] = types[need]
      any = true
    end
  end
  for i, holder in ipairs(model.holders(data)) do
    -- a function's own pins, whose names its author gave
    for _, list in pairs(i > 1 and FUNCTION_PINS or {}) do
      for _, pin in ipairs(type(holder[list]) == "table" and holder[list] or {}) do
        if types[pin.kind] then
          pin.kind = types[pin.kind]
          any = true
        end
      end
    end
    for _, block in ipairs(type(holder.blocks) == "table" and holder.blocks or {}) do
      local values, call = block.values, block.call
      if block.type == "node.getComponent" and type(values) == "table" and types[values.type] then
        values.type = types[values.type]
        any = true
      end
      if type(call) == "table" then
        local name = moduleOf(call.code)
        if module and name and isModule(names, name) then
          call.code = ('require("%s")'):format(module .. name:sub(#names.module + 1)) .. call.code:match('^require%("[^"]+"%)(.*)$')
          any = true
        end
        local object = call.method and type(call.inputs) == "table" and call.inputs[1]
        local old = object and types[object.kind] and object.kind
        if old then
          local from, into = short(old), short(types[old])
          for _, pins in pairs(pinsOf(call)) do
            if pins[1] and pins[1].kind == old and pins[1].name == from then
              pins[1].name = into
            end
          end
          if type(call.label) == "string" and call.label:sub(1, #from + 1) == from .. ":" then
            call.label = into .. call.label:sub(#from + 1)
          end
          if type(block.inputs) == "table" and from ~= into and block.inputs[from] ~= nil then
            block.inputs[into], block.inputs[from] = block.inputs[from], nil
          end
        end
        for _, pins in pairs(pinsOf(call)) do
          for _, pin in ipairs(pins) do
            if types[pin.kind] then
              pin.kind = types[pin.kind]
              any = true
            end
          end
        end
      end
    end
  end
  return any
end

-- Changes the editor's own marks of the nodes, which its settings for the project keep by node file: the eye's, the padlock's, and the locked
-- values, whose keys start with their component's type (DESIGN 13.3).
local function renameMarks(names, to, types)
  local settings, any = assert(cache.P).settings, false
  for _, kind in ipairs({ "hidden", "locked", "lockedValues" }) do
    local all, moved = {}, {}
    for file, marks in pairs(type(settings[kind]) == "table" and settings[kind] or {}) do
      (isPath(names, file) and moved or all)[file] = marks
    end
    for file, marks in pairs(moved) do
      -- over those of a file that had the name before
      all[to .. file:sub(#names.path + 1)], any = marks, true
    end
    settings[kind] = next(all) and all or settings[kind]
  end
  for _, byNode in pairs(next(types) and type(settings.lockedValues) == "table" and settings.lockedValues or {}) do
    for path, keys in pairs(byNode) do
      local renamed = {}
      for key, on in pairs(keys) do
        for old, new in pairs(types) do
          if key:sub(1, #old + 1) == old .. "." then
            key, any = new .. key:sub(#old + 1), true
            break
          end
        end
        renamed[key] = on
      end
      byNode[path] = renamed
    end
  end
  if any then
    cache.writeSettings()
  end
end

---What names a file or a folder before it moves, for uses.rename.
uses.namesOf = namesOf

---Changes what names a file that moved, in every data file of the project and in the editor's own marks of its nodes: its path, its
---component type, and the module that a graph calls. A file that is a component type no longer, as one that moved out of components/, keeps
---its type's name in the files, so its values stay. An undo or a redo of a rename gives the texts that the rename turned, and a data file that has
---the one gets the other; one that changed since, as outside the editor, has its names changed.
---@param names onlr.editor.Names what named it before it moved
---@param to string its new path
---@param turns onlr.editor.Turns? the texts to turn, for an undo or a redo
---@return onlr.editor.File[] changed the files that changed
---@return onlr.editor.Turns made every data file's text before and after
function uses.rename(names, to, turns)
  local after = namesOf(to, names.folder)
  local byFile = {}
  for name, file in pairs(after.types) do
    byFile[file] = name
  end
  local types, was = {}, {}
  for name, file in pairs(names.types) do
    local new = byFile[to .. file:sub(#names.path + 1)]
    if new and new ~= name then
      types[name], was[new] = new, name
    end
  end
  local module = after.module ~= names.module and after.module or nil
  local function changeNames(file)
    local any = renamePaths(names, to, file.data)
    if file.kind == "node" then
      eachEntry(file.data, function(e)
        any = renameInEntry(names, to, types, was, e) or any
      end)
    elseif file.kind == "graph" then
      any = renameInGraph(names, module, types, file.data) or any
    elseif file.kind == "manifest" and type(file.data.exclude) == "table" then
      -- what the export leaves out may be a folder as a whole (DESIGN 3.2)
      any = renamePaths(names, to, file.data.exclude, true) or any
    end
    return any
  end
  local changed, made = {}, {}
  uses.eachDataFile(function(path)
    local file = getFile(path)
    if not (file and file.data) then
      return
    end
    local text, turn, any = file.text, turns and turns[path], nil
    if turn and turn.was == text then
      any = turn.now ~= text
      file.data = any and format.read(turn.now, path) or file.data
    else
      any = changeNames(file)
    end
    if any then
      cache.refresh(file)
      changed[#changed + 1] = file
    end
    made[path] = { was = text, now = file.text }
  end)
  renameMarks(names, to, types)
  return changed, made
end

---The lines of the project's scripts that still name a file which moved.
---@param names onlr.editor.Names what named it before it moved
---@return onlr.editor.Use[]
function uses.inScripts(names)
  local out = {}
  inScripts({ { names = names, add = function(use)
    out[#out + 1] = use
  end } })
  table.sort(out, function(a, b)
    if a.file ~= b.file then
      return a.file < b.file
    end
    return a.line < b.line
  end)
  return out
end

return uses
