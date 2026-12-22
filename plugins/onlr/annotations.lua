-- The calls that a graph's list offers, read from LuaCATS annotations (DESIGN 6.8): LÖVE's definitions, the engine's files,
-- the packages' definitions and component types, and the project's own modules and types. The editor reads them, and a
-- call's block keeps what it needs, its function and its pins (blocks/call.lua), so a game and an export need no annotations.
-- It is the editor's, so no project holds it (DESIGN 14.1). It requires nothing, so the graphs sample tests it in LÖVE, where
-- shuild puts a copy of it beside the tests' helper (DESIGN 16).

local annotations = {}

---A function that a graph can call, as the list offers it and a call's block keeps it (DESIGN 6.8).
---@class onlr.Call
---@field code string what the built Lua calls: love.audio.play, onlr.tree.find, require("shared.maths").lerp; a method's name, play
---@field label string what the block's title shows: play, or Source:play for a method
---@field method boolean? called on an object, its first input: source:play()
---@field pure boolean? a value block, built before each flow block that needs it, as Add is; else a flow block
---@field inputs onlr.CallPin[]
---@field outputs onlr.CallPin[]
---@field file string? an ira-shader's call: the GLSL file of shared/ that holds its function, which the built shader holds
---@field doc string? what its doc comment says, the block's tooltip (DESIGN 13.9)
---@field line integer? the line of its function in its file, where Go to Function opens it
---@field source string? the project's file that holds it, which calls.lua gives: packages/bump/bump.lua
---@field wiki string? a LÖVE function's page of LÖVE's wiki, love.graphics.draw or Source:play, which calls.lua gives
---@field forms onlr.CallForm[]? a function of several forms, its ---@overload lines: each its own pins, the first its own
---signature's, which inputs and outputs hold too; the block's values' form names the chosen one by its label

---One form of a function of several, as love.math.random(), random(max) and random(min, max) (DESIGN 6.8).
---@class onlr.CallForm
---@field label string what the block's dropdown shows: random(min, max)
---@field inputs onlr.CallPin[]
---@field outputs onlr.CallPin[]

---A pin of a call: a parameter or a return value, of the kind that its type gives (annotations.kindOf).
---@class onlr.CallPin
---@field name string
---@field kind string
---@field optional boolean? a parameter that may be left out: without a wire or a value, the call passes nil
---@field choices string[]? the texts that an alias of texts allows, as love.FilterMode's "linear" and "nearest"
---@field parents string[]? an output's of a class: the classes that its class comes from, which wires.meet reads

---A call as the list offers it: the call, and its place in the list's submenus.
---@class onlr.CallEntry
---@field call onlr.Call
---@field place string[] such as { "LÖVE", "audio", "Source" }

-- The kinds of LuaCATS's types that a graph's pins have, and TABLES's patterns, of a list and a table; a type that is no kind
-- of a graph's, as a union, is a "value", which joins any pin (wires.meet).
local KINDS = {
  number = "number",
  integer = "integer",
  string = "string",
  boolean = "bool",
  ["onlr.Node"] = "node",
  ["love.Image"] = "image",
  table = "table",
}
local TABLES = { "^[%w_%.]+%[%]$", "^%b()%[%]$", "^table%b<>$", "^%b{}$", "^%b{}%[%]$" }

-- LÖVE's functions that only compute, so are value blocks: love.math's that make no generator (DESIGN 6.8). LÖVE's functions
-- that read, by their names, get, is and has, are value blocks too.
local PURE = {
  ["love.math.noise"] = true,
  ["love.math.random"] = true,
  ["love.math.randomNormal"] = true,
  ["love.math.gammaToLinear"] = true,
  ["love.math.linearToGamma"] = true,
  ["love.math.colorFromBytes"] = true,
  ["love.math.colorToBytes"] = true,
  ["love.math.isConvex"] = true,
  ["love.math.triangulate"] = true,
}

-- A type's text at the start of a line, up to a space outside brackets: "fun(a: number):string" whole.
local function typeAt(text)
  local depth, i = 0, 1
  while i <= #text do
    local c = text:sub(i, i)
    if c == "(" or c == "<" or c == "{" or c == "[" then
      depth = depth + 1
    elseif c == ")" or c == ">" or c == "}" or c == "]" then
      depth = depth - 1
    elseif c:match("%s") and depth <= 0 then
      break
    end
    i = i + 1
  end
  return text:sub(1, i - 1), text:sub(i)
end

---The kind of a pin of a LuaCATS type, and whether it may be nil, and an alias's texts (DESIGN 6.8).
---@param type string such as "number", "love.Source", "string?", "number|string"
---@param classes table<string, string[]> the classes known, each with the classes that it comes from, whose names are kinds of
---their own, which join the same and the classes that they come from
---@param aliases table<string, string[]> the aliases of texts, by their names
---@return string kind
---@return boolean optional
---@return string[]? choices
function annotations.kindOf(type, classes, aliases)
  local optional = type:sub(-1) == "?"
  if optional then
    type = type:sub(1, -2)
  end
  if KINDS[type] or type:match("^`.*`$") then
    -- a generic's name in backticks is a text, the name of a type: findComponent("bump.world")
    return KINDS[type] or "string", optional
  elseif aliases[type] then
    return "string", optional, aliases[type]
  elseif classes[type] then
    return type, optional
  end
  for _, pattern in ipairs(TABLES) do
    if type:match(pattern) then
      return "table", optional
    end
  end
  return "value", optional
end

-- The parts of a list at its commas outside brackets: "a: fun(x, y), b" gives "a: fun(x, y)" and " b".
local function parts(text)
  local out, depth, from = {}, 0, 1
  for i = 1, #text do
    local c = text:sub(i, i)
    if c == "(" or c == "<" or c == "{" or c == "[" then
      depth = depth + 1
    elseif c == ")" or c == ">" or c == "}" or c == "]" then
      depth = depth - 1
    elseif c == "," and depth == 0 then
      out[#out + 1] = text:sub(from, i - 1)
      from = i + 1
    end
  end
  out[#out + 1] = text:sub(from)
  return out
end

-- The values of a ---@return line, or of a fun's after its colon: "number x, number y # what", each { type, name }. With
-- named, as a fun's, "x: number" names its value first.
local function returnsOf(rest, named)
  local out = {}
  if not rest or not rest:find("%S") then
    return out
  end
  rest = rest:match("^%s*(.-)%s*$")
  local inner = rest:match("^(%b())")
  if inner then
    for _, part in ipairs(parts(inner:sub(2, -2))) do
      local name, type = part:match("^%s*([%a_][%w_]*)%s*:%s*(.-)%s*$")
      out[#out + 1] = { type = type or part:match("^%s*(.-)%s*$"), name = name }
    end
    return out
  end
  -- one or more values: number x, number y; a fun's are types alone, number, number
  while rest do
    local type, after = typeAt(rest)
    type = type:gsub(",$", "")
    local rname = not named and after:match("^%s+([%a_][%w_]*)") or nil
    out[#out + 1] = { type = type, name = rname }
    rest = (rname and after:match("^%s*[%a_][%w_]*%s*,%s*(.+)$")) or (after:match("^%s*,%s*(.+)$"))
      or ((typeAt(rest)):sub(-1) == "," and after:match("^%s*(.+)$")) or nil
    if rest and rest:match("^#") then
      rest = nil
    end
  end
  return out
end

-- What a ---@param or a ---@return line says of its value after its type, which the pin's tooltip shows (DESIGN 13.9): the
-- text after #, or the words after the type, as LuaCATS takes both; nil for none.
local function note(after)
  local text = (after or ""):gsub("^%s*#?%s*", ""):gsub("%s+$", "")
  return text ~= "" and text or nil
end

-- A fun's parameters and values: "fun(self: love.Source, name?: string):boolean", without self; nil for a text that is none.
local function funOf(text)
  local inner, rest = text:match("^fun(%b())(.*)$")
  if not inner then
    return nil
  end
  local params, self = {}, false
  for _, part in ipairs(parts(inner:sub(2, -2))) do
    local name, type = part:match("^%s*([%a_][%w_]*%??)%s*:%s*(.-)%s*$")
    if name == "self" then
      self = true
    elseif name then
      local optional = name:sub(-1) == "?"
      params[#params + 1] = { name = optional and name:sub(1, -2) or name, type = optional and type .. "?" or type }
    end
  end
  return { params = params, returns = returnsOf(rest:match("^%s*:%s*(.*)$"), true), self = self }
end

-- Every class that a class comes from, nearest first, from the classes' parents.
local function ancestors(class, classes)
  local out, seen, i = {}, { [class] = true }, 0
  local list = { class }
  while i < #list do
    i = i + 1
    local parents = classes[list[i]]
    for _, parent in ipairs(type(parents) == "table" and parents or {}) do
      if not seen[parent] then
        seen[parent] = true
        out[#out + 1] = parent
        list[#list + 1] = parent
      end
    end
  end
  return out
end

-- The pins of a form: an object first for a method, then the parameters, in order; then each value, named as it, else result.
local function pinsOf(object, params, returns, options)
  local inputs, outputs = {}, {}
  if object then
    inputs[1] = object
  end
  for _, p in ipairs(params) do
    if p.name ~= "..." and p.name ~= "self" then
      local kind, optional, choices = annotations.kindOf(p.type or "any", options.classes, options.aliases)
      inputs[#inputs + 1] = { name = p.name, kind = kind, optional = optional or nil, choices = choices, doc = p.doc }
    end
  end
  for i, r in ipairs(returns) do
    local kind = annotations.kindOf(r.type, options.classes, options.aliases)
    local name = r.name or (#returns == 1 and "result" or "result" .. i)
    local parents = options.classes[kind] and ancestors(kind, options.classes) or nil
    outputs[#outputs + 1] = { name = name, kind = kind, parents = parents and parents[1] and parents or nil, doc = r.doc }
  end
  return inputs, outputs
end

---Reads the calls of a file's annotations (DESIGN 6.8): each function with ---@param and ---@return lines before it, of a table
---that the file names, as love.audio.play, of the table that the file returns, which module names, or a method of a class,
---function Source:play, or a class's field of a fun whose first parameter is self, ---@field isEnabled fun(self: X): boolean.
---A function whose name starts with _ is the file's own, and one marked ---@deprecated is left out.
---@param text string the file's Lua
---@param options {module: string?, package: string?, place: string[], classes: table<string, string[]>, aliases: table<string, string[]>, love: boolean?, documented: boolean?, class: string?, skip: table<string, boolean>?}
---module is what the built Lua calls the table that the file returns, such as onlr.tree; place the submenus of its functions,
---to which a method adds its class's name; classes and aliases are every file's, which annotations.scan gathers first; love
---marks LÖVE's own functions that read, get, is and has, as pure; documented lists only the functions with a --- comment
---before them, as the project's and the packages' are (DESIGN 6.8); class makes the methods of the table that the file
---returns those of a component type of that name, which comes from onlr.Component; skip leaves out the functions so named,
---as a type's functions that the engine calls; package names the table of a package's definitions, ---@class bump, whose
---functions module calls
---@return onlr.CallEntry[]
function annotations.read(text, options)
  local entries = {}
  local doc = {}
  local locals = {} -- the class of each local table: local Source = {} after ---@class love.Source
  local returned = text:match("\nreturn%s+([%a_][%w_]*)%s*$") or text:match("\nreturn%s+([%a_][%w_]*)%s*\n%s*$")
  local shorts = {} -- the classes that the file declares, by the last part of their names: Source for love.Source
  local current -- the class whose ---@field lines follow
  if options.class and returned then
    locals[returned] = options.class
  end
  local number = 0
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    number = number + 1
    local tag = line:match("^%-%-%-%s*(.*)$")
    if tag then
      local class = tag:match("^@class%s+([%w_%.]+)")
      if class then
        shorts[class:match("([%w_]+)$")] = class
        current = class
        doc = {}
      else
        -- a class's method as a field: ---@field isEnabled fun(self: onlr.Component): boolean what it gives
        local name, fun = tag:match("^@field%s+([%a_][%w_]*)%s+(fun%b().*)$")
        local f = name and current and not name:match("^_") and funOf(fun)
        if f and f.self then
          local entry = annotations.entry({ "@field" }, current, true, name, nil, returned, locals, options, f)
          if entry then
            entry.call.line = number
          end
          entries[#entries + 1] = entry
        else
          doc[#doc + 1] = tag
        end
      end
    else
      if not line:match("^%s*$") then
        current = nil
      end
      -- a class's table is a local of its last name: local Source = {} after ---@class love.Source
      local name = line:match("^local%s+([%a_][%w_]*)%s*=%s*{")
      if name and shorts[name] and not locals[name] then
        locals[name] = shorts[name]
      end
      local owner, sep, fn, args = line:match("^function%s+([%w_%.]+)([%.:])([%a_][%w_]*)%s*%(([^)]*)%)")
      if owner and not fn:match("^_") and not owner:match("[%.:]_") and not (options.skip and options.skip[fn])
        and not (options.documented and not doc[1]) then
        local entry = annotations.entry(doc, owner, sep == ":", fn, args, returned, locals, options)
        if entry then
          -- the line of its function, where the block's Go to Function opens the file (DESIGN 13.9)
          entry.call.line = number
          entries[#entries + 1] = entry
        end
      end
      doc = {}
    end
  end
  return entries
end

---One function's call, from its doc's lines, or nil when the graph cannot call it: it is deprecated, or of a table that is
---neither the file's module, a class nor a global's path such as love.audio. A fun gives a field's function, whose parameters
---and values it holds in place of the function's own line.
---@return onlr.CallEntry?
function annotations.entry(doc, owner, isMethod, fn, args, returned, locals, options, fun)
  local params, returns, pure, overloads, notes = {}, {}, false, {}, {}
  for _, tag in ipairs(doc) do
    if tag:match("^@deprecated") then
      return nil
    elseif tag:match("^@pure") then
      pure = true
    end
    local name, rest = tag:match("^@param%s+([%a_][%w_]*%??)%s+(.*)$")
    if name then
      local type, after = typeAt(rest)
      if name:sub(-1) == "?" then
        name, type = name:sub(1, -2), type .. "?"
      end
      params[name] = type
      notes[name] = note(after)
    end
    local values = tag:match("^@return%s+(.*)$")
    if values then
      local list = returnsOf(values)
      for _, r in ipairs(list) do
        returns[#returns + 1] = r
      end
      -- a line of one value says what it is, after its name: ---@return number x # The x position.
      if #list == 1 then
        list[1].doc = note(values:match("#(.*)$") or "")
      end
    end
    local overload = funOf(tag:match("^@overload%s+(.*)$") or "")
    if overload then
      overloads[#overloads + 1] = overload
    end
  end
  local place, code, object = {}, nil, nil
  for i, part in ipairs(options.place) do
    place[i] = part
  end
  local label = fn
  local class = locals[owner]
  if isMethod then
    class = class or (options.classes[owner] and owner)
    if not class then
      return nil
    end
    local short = class:match("([%w_]+)$")
    -- a component type's methods are in its own place, which names it already
    if not options.class then
      place[#place + 1] = short
    end
    label = short .. ":" .. fn
    code = fn
    local kind = options.class == class and class or (annotations.kindOf(class, options.classes, options.aliases))
    object = { name = short:sub(1, 1):lower() .. short:sub(2), kind = kind }
  elseif owner == returned and options.module then
    code = options.module .. "." .. fn
  elseif options.module and options.classes[owner] and owner == options.package then
    -- a package's definitions: ---@class bump and function bump.newWorld, called as require("bump").newWorld
    code = options.module .. "." .. fn
  elseif owner:match("^love[%.%w_]*$") then
    code = owner .. "." .. fn
  else
    return nil
  end
  local ordered = {}
  if fun then
    ordered, returns = fun.params, fun.returns
  else
    for arg in args:gmatch("[^,%s]+") do
      ordered[#ordered + 1] = { name = arg, type = params[arg], doc = notes[arg] }
    end
  end
  local inputs, outputs = pinsOf(object, ordered, returns, options)
  -- what the doc's text says, its lines before the tags, which the block's tooltip shows (DESIGN 13.9)
  local words = {}
  for _, tag in ipairs(doc) do
    -- LÖVE's link to its wiki is Go to Function's, not the tooltip's (DESIGN 13.9)
    if tag:sub(1, 1) ~= "@" and tag:match("%S") and not tag:match("^%[Open in Browser%]") then
      words[#words + 1] = tag
    end
  end
  local call = { code = code, label = label, method = isMethod or nil, inputs = inputs, outputs = outputs,
    doc = words[1] and table.concat(words, " ") or nil }
  -- a function of several forms gives the block a dropdown of them, the first its own (DESIGN 6.8)
  if overloads[1] then
    local forms, seen = {}, {}
    local function add(formInputs, formOutputs)
      local names = {}
      for i, pin in ipairs(formInputs) do
        if not (object and i == 1) then
          names[#names + 1] = pin.name .. (pin.optional and "?" or "")
        end
      end
      local formLabel = ("%s(%s)"):format(fn, table.concat(names, ", "))
      while seen[formLabel] do
        formLabel = formLabel .. "'"
      end
      seen[formLabel] = true
      forms[#forms + 1] = { label = formLabel, inputs = formInputs, outputs = formOutputs }
    end
    add(inputs, outputs)
    for _, overload in ipairs(overloads) do
      -- a fun's values have no names: each takes the name of the function's own value in its place, so a wire from it stays
      -- when the form changes
      for i, r in ipairs(overload.returns) do
        r.name = r.name or (returns[i] and returns[i].name)
        r.doc = r.name and returns[i] and returns[i].name == r.name and returns[i].doc or nil
      end
      -- and a parameter of the function's own name says what it does
      for _, p in ipairs(overload.params) do
        p.doc = notes[p.name]
      end
      add(pinsOf(object, overload.params, overload.returns, options))
    end
    call.forms = forms
  end
  if options.love then
    local full = isMethod and fn or code
    pure = pure or PURE[full] or fn:match("^get%u") ~= nil or fn:match("^is%u") ~= nil or fn:match("^has%u") ~= nil
  end
  -- a value block gives a value, so a function that gives none is a flow block however it is marked; a function of several
  -- forms is pure when each of its forms gives a value
  local gives = outputs[1] ~= nil
  for _, form in ipairs(call.forms or {}) do
    gives = gives and form.outputs[1] ~= nil
  end
  call.pure = (pure and gives) or nil
  return { call = call, place = place }
end

-- The kinds of GLSL's types that an ira-shader's pins have (DESIGN 6.8).
local GLSL = { float = "number", vec2 = "vector", vec3 = "vector3", vec4 = "color" }

---Reads the functions of a GLSL file of shared/ that an ira-shader calls (DESIGN 6.8): each of GLSL's types float, vec2, vec3
---and vec4 alone, with a // comment just before it, as a Lua function's --- comment documents it. Its parameters are inputs,
---and its value the output result; a function whose name starts with _ is the file's own, and one of other types, as an int,
---is left out. Each is a value block, which the built shader holds with its file, once.
---@param text string the file's GLSL
---@param options {file: string, place: string[]} file is its path in the project, shared/noise.glsl
---@return onlr.CallEntry[]
function annotations.glsl(text, options)
  local entries = {}
  local documented, comment, number = false, nil, 0
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    number = number + 1
    local returns, name, args = line:match("^%s*([%w_]+)%s+([%a_][%w_]*)%s*%(([^)]*)%)")
    if returns and GLSL[returns] and documented and not name:match("^_") then
      local inputs, ok = {}, true
      for part in args:gmatch("[^,]+") do
        local type, pname = part:match("^%s*([%w_]+)%s+([%a_][%w_]*)%s*$")
        if type == "in" then
          type, pname = part:match("^%s*in%s+([%w_]+)%s+([%a_][%w_]*)%s*$")
        end
        if not (type and GLSL[type]) then
          ok = false
        else
          inputs[#inputs + 1] = { name = pname, kind = GLSL[type] }
        end
      end
      if ok and (args:match("^%s*$") or inputs[1]) then
        entries[#entries + 1] = { place = options.place, call = { code = name, label = name, file = options.file, pure = true,
          inputs = inputs, outputs = { { name = "result", kind = GLSL[returns] } }, doc = comment, line = number } }
      end
    end
    comment = line:match("^%s*//%s*(.-)%s*$")
    documented = comment ~= nil
  end
  return entries
end

---The classes and the aliases of texts that a file declares, added to the lists given, which annotations.read takes.
---@param text string
---@param classes table<string, string[]> each class with the classes that it comes from
---@param aliases table<string, string[]>
function annotations.scan(text, classes, aliases)
  local alias
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    local class, rest = line:match("^%-%-%-@class%s+([%w_%.]+)%s*(.*)$")
    if class then
      -- the classes that it comes from: ---@class door : onlr.Component, or love.Canvas: love.Texture, love.Drawable
      local parents = {}
      for parent in (rest:match("^:%s*([^#]*)") or ""):gmatch("[%w_%.]+") do
        parents[#parents + 1] = parent
      end
      classes[class] = parents
    end
    local name = line:match("^%-%-%-@alias%s+([%w_%.]+)%s*$")
    if name then
      alias = { name = name, texts = {} }
    elseif alias then
      local text = line:match("^%-%-%-|%s*[\"']([^\"']*)[\"']")
      if text then
        alias.texts[#alias.texts + 1] = text
      elseif not line:match("^%-%-%-") then
        if alias.texts[1] then
          aliases[alias.name] = alias.texts
        end
        alias = nil
      end
    end
  end
end

return annotations
