-- Shaders (DESIGN 6.7): loading a GLSL file or an ira-shader, reading its values from its text, sending values, and what
-- the engine fills, time and dpiscale.
-- data.load("shader", path) loads a file once, and the components that name it share it. An ira-shader is the GLSL that
-- graph.glsl builds from its graph (DESIGN 6.8), whose externs' notes give its properties as values.

local gradient = require("onlr.library.gradient")
local curve = require("onlr.library.curve")

---A value of a shader, as its text declares it, with what the note at the end of its line says (DESIGN 6.7).
---@class onlr.ShaderValue
---@field name string
---@field type string its type in GLSL, such as "vec4", or LÖVE's "number" and "Image"; "gradient" or "curve" for an array of vec4s that
---its note names a gradient or a curve (DESIGN 6.7)
---@field color boolean? the note says color: a vec3 or a vec4 that the inspector shows as a colour
---@field min number? the least value, from a note such as 0 to 1
---@field max number? the most value
---@field default any? the value that it starts with: a number, a boolean, a list of numbers for a vector, or a gradient's or a curve's
---value
---@field steps boolean? a gradient's note says steps: its default blends in steps
---@field description string? the note's text that is not a word of its own, which the inspector shows with the value

local shader = {}

---The seconds that the game has run, the sum of its frames' dt. A shader's extern number time gets it before each frame draws.
shader.time = 0

-- The loaded shaders that have time or dpiscale, and the names that each has, which LÖVE leaves out of a shader when its code does not use
-- them, so a value of such a name is not sent.
---@type table<love.Shader, boolean>
local filled = setmetatable({}, { __mode = "k" })
---@type table<love.Shader, table<string, boolean>>
local names = setmetatable({}, { __mode = "k" })
-- The values that each loaded shader's file declares, with their notes.
---@type table<love.Shader, onlr.ShaderValue[]>
local declared = setmetatable({}, { __mode = "k" })
-- The same values by their names, for a send that asks whether a name is declared.
local declaredByName = setmetatable({}, { __mode = "k" })
-- What send gives a declared value that the component does not set: its start, and a gradient's or curve's array, worked out once,
-- since send runs at every frame (DESIGN 10). NONE stands for a start of nil, such as an image's.
local defaults = setmetatable({}, { __mode = "k" })
-- Default images declared by a shader's notes, loaded and kept with the shader (DESIGN 6.7).
---@type table<love.Shader, table<string, love.Image>>
local defaultImages = setmetatable({}, { __mode = "k" })
---@type table<love.Shader, string[]>
local defaultImagePaths = setmetatable({}, { __mode = "k" })
local NONE = {}

-- The types whose values the inspector shows (DESIGN 6.7); another type, such as a matrix, a script sends itself.
-- The values that the engine fills, which the inspector does not show: time, dpiscale, and an onlr.shader pass's nodes (DESIGN 6.7, 10).
local ENGINE = { time = true, dpiscale = true, nodes = true }

local SHOWN = {
  float = true, number = true, int = true, bool = true, vec2 = true, vec3 = true, vec4 = true, Image = true, sampler2D = true,
}

-- The number of numbers in a value of each vector type.
local SIZES = { vec2 = 2, vec3 = 3, vec4 = 4 }

-- The numbers of a text, such as "1 0.5 0 1".
local function numbers(text)
  local list = {}
  for n in text:gmatch("%-?[%d%.]+") do
    list[#list + 1] = tonumber(n)
  end
  return list
end

---Reads a note, the comment at the end of a value's line, into the value: its words are color, "A to B", "A or more", "A or less" and "default V",
---parted by commas, and the text after a colon is its description. A note without such a word is a description whole.
---@param value onlr.ShaderValue
---@param note string
local function readNote(value, note)
  note = note:match("^%s*(.-)%s*$")
  local words, description = note:match("^([^:]*):%s*(.*)$")
  words = words or note
  local known = false
  for word in words:gmatch("[^,]+") do
    word = word:match("^%s*(.-)%s*$")
    local low, high = word:match("^(%-?[%d%.]+)%s+to%s+(%-?[%d%.]+)$")
    local limit, side = word:match("^(%-?[%d%.]+)%s+or%s+(%a+)$")
    local default = word:match("^default%s+(.+)$")
    if word == "color" and (value.type == "vec3" or value.type == "vec4") then
      value.color, known = true, true
    elseif (word == "gradient" or word == "steps") and value.type == "gradient" then
      value.steps, known = value.steps or word == "steps", true
    elseif word == "curve" and value.type == "curve" then
      known = true
    elseif low and tonumber(low) and tonumber(high) then
      value.min, value.max, known = tonumber(low), tonumber(high), true
    elseif tonumber(limit) and side == "more" then
      value.min, known = tonumber(limit), true
    elseif tonumber(limit) and side == "less" then
      value.max, known = tonumber(limit), true
    elseif default then
      known = true
      if value.type == "bool" then
        value.default = default == "true"
      elseif value.type == "gradient" then
        value.default = numbers(default)
      elseif value.type == "curve" then
        -- a curve's default holds words too, each point's way: curve.ofNote reads it
        value.default = curve.ofNote(default)
      elseif value.type == "Image" or value.type == "sampler2D" then
        -- an image's default is a file of the game, such as images/sky.png, which sendValue loads
        value.default = default
      elseif SIZES[value.type] then
        local list = numbers(default)
        if #list == SIZES[value.type] then
          value.default = list
        end
      elseif tonumber(default) then
        value.default = tonumber(default)
      end
    end
  end
  if value.type == "gradient" and type(value.default) == "table" then
    value.default = gradient.ofNumbers(value.default, value.steps == true)
  end
  if known then
    value.description = description ~= "" and description or nil
  elseif note ~= "" then
    value.description = note
  end
end

---What a value starts with when nothing sets it: its note's default, white for a colour, black to white for a gradient, a line from 0
---to 1 for a curve, and
---otherwise 0 or false, as GLSL gives. An image's default is its path, which sendValue loads; nil for none, which LÖVE draws as white.
---@param value onlr.ShaderValue
---@return any
function shader.start(value)
  if value.type == "gradient" then
    return gradient.plain(value.default)
  elseif value.type == "curve" then
    local points = {}
    for i, p in ipairs(type(value.default) == "table" and value.default or { { x = 0, y = 0 }, { x = 1, y = 1 } }) do
      points[i] = curve.point(p)
    end
    return points
  elseif value.default ~= nil then
    return type(value.default) == "table" and { unpack(value.default) } or value.default
  end
  local size = SIZES[value.type]
  if size then
    local list = {}
    for i = 1, size do
      list[i] = value.color and 1 or 0
    end
    return list
  elseif value.type == "bool" then
    return false
  elseif value.type == "Image" or value.type == "sampler2D" then
    return nil
  end
  return 0
end

---The values that a shader's text declares, in their order: each extern or uniform outside its functions, of a type that the
---inspector shows, with its note, each array of gradient.SIZE vec4s whose note says gradient, as a gradient, and each of curve.SIZE
---vec4s whose note says curve, as a curve (DESIGN 6.7).
---Those that the engine fills, time, dpiscale and nodes, are not among them.
---@param text string
---@return onlr.ShaderValue[]
function shader.values(text)
  -- each line's note, kept by the names that the line declares, before the comments are taken away
  local notes = {}
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    local code, note = line:match("^(.-)//(.*)$")
    if code and code:find("^%s*[%a_]") then
      for _, value in ipairs(shader.declared(code)) do
        notes[value.name] = note
      end
    end
  end
  local list = {}
  for _, value in ipairs(shader.declared(text)) do
    local note = notes[value.name]
    -- an array that its note does not name a gradient or a curve is another array, which a script sends itself
    if (value.type ~= "gradient" and value.type ~= "curve") or (note and note:match("^%s*" .. value.type)) then
      if note then
        readNote(value, note)
      end
      list[#list + 1] = value
    end
  end
  return list
end

---The values that a text declares, without their notes.
---@param text string
---@return onlr.ShaderValue[]
function shader.declared(text)
  -- comments, then what lies inside braces, the functions' bodies, are taken away, so only the declarations outside them stay
  text = text:gsub("/%*.-%*/", " "):gsub("//[^\n]*", " "):gsub("#[^\n]*", " ")
  local outside, depth = {}, 0
  for i = 1, #text do
    local c = text:sub(i, i)
    if c == "{" then
      -- what comes before a function's start is its head, not a declaration
      if depth == 0 then
        outside[#outside + 1] = ";"
      end
      depth = depth + 1
    elseif c == "}" then
      depth = math.max(0, depth - 1)
      -- a function's end ends what came before it, as a ; does
      if depth == 0 then
        outside[#outside + 1] = ";"
      end
    elseif depth == 0 then
      outside[#outside + 1] = c
    end
  end
  local list, seen = {}, {}
  local PRECISION = { highp = true, mediump = true, lowp = true }
  for statement in table.concat(outside):gmatch("[^;]+") do
    local qualifier, rest = statement:match("^%s*([%a_]+)%s+(.*)$")
    if qualifier == "extern" or qualifier == "uniform" then
      local glslType, declared = rest:match("^([%w_]+)%s+(.*)$")
      while PRECISION[glslType] do
        glslType, declared = declared:match("^([%w_]+)%s+(.*)$")
      end
      -- each name, but an array, name[4], which the inspector does not show unless it can be a gradient, vec4 name[11], or a curve,
      -- vec4 name[9]; an
      -- initial value, = 1.0, is passed over
      for item in (declared or ""):gmatch("[^,]+") do
        local name, after = item:match("^%s*([%a_][%w_]*)%s*(.*)$")
        local size = after and tonumber(after:match("^%[%s*(%d+)%s*%]"))
        if name and SHOWN[glslType] and after:sub(1, 1) ~= "[" and not ENGINE[name] and not seen[name] then
          seen[name] = true
          list[#list + 1] = { name = name, type = glslType }
        elseif name and glslType == "vec4" and size == gradient.SIZE and not seen[name] then
          seen[name] = true
          list[#list + 1] = { name = name, type = "gradient" }
        elseif name and glslType == "vec4" and size == curve.SIZE and not seen[name] then
          seen[name] = true
          list[#list + 1] = { name = name, type = "curve" }
        end
      end
    end
  end
  return list
end

---LÖVE's message, "Line 5: ERROR: '' : syntax error ...", as the file's own: "effects/flash.glsl:5: syntax error ...". For an
---ira-shader, given the lines that graph.glsl gave, the line's block: "ira-shaders/wave.lua: block c4k8wd: ...", and the block.
---@param path string
---@param err any
---@param lines table<integer, string>? an ira-shader's lines' blocks
---@return string message
---@return string? block
function shader.message(path, err, lines)
  err = tostring(err)
  local line, text = err:match("Line (%d+): ERROR: '[^']*' :%s*([^\n]*)")
  if not line then
    line, text = err:match("Line (%d+):%s*([^\n]*)")
  end
  if line and lines then
    local graph = require("onlr.library.graph")
    local block = graph.blockOf(lines, tonumber(line) --[[@as integer]])
    return graph.message(path, { block = block, message = text }), block
  elseif line then
    return ("%s:%s: %s"):format(path, line, text)
  end
  return ("%s: %s"):format(path, (err:gsub("\n+$", "")))
end

---What a shader's file gives (DESIGN 6.7): its GLSL, and for an ira-shader each line's block; its values; or the error of a
---file that is missing, or of a graph that cannot be built, which names its block. An ira-shader's values are its properties
---even when its blocks do not build, so the inspector still shows them. A GLSL file's text is read from the disk; a graph is
---read as data files are, so the preview reads the editor's copy of it (data.texts).
---@param path string
---@return {text: string?, lines: table<integer, string>?, values: onlr.ShaderValue[], error: string?, block: string?}
function shader.read(path)
  -- graph.lua is required only for a graph's file, so a game that holds no graphs runs without it (DESIGN 14.1)
  local inner = path:match("^packages/[%w_]+/(.*)$") or path
  local graph = (inner:match("^ira%-scripts/") or inner:match("^ira%-shaders/")) and require("onlr.library.graph") or nil
  local kind = graph and graph.kind(path)
  if kind == "script" then
    return { values = {}, error = path .. ": an ira-script is a component type, not a shader" }
  elseif graph and kind == "shader" then
    local ok, g = pcall(graph.read, path)
    if not ok then
      return { values = {}, error = tostring(g) }
    end
    local source, lines = graph.glsl(g)
    local out = { values = shader.values(graph.externs(g)) }
    if source then
      out.text, out.lines = source, lines
    else
      ---@cast lines onlr.GraphError
      out.error, out.block = graph.message(path, lines), lines.block
    end
    return out
  end
  local text = love.filesystem.read(path)
  if not text then
    return { values = {}, error = path .. ": no such file" }
  end
  return { text = text, values = shader.values(text) }
end

---Compiles a shader of the project: a GLSL file, in LÖVE's own form, or an ira-shader, built from its graph (DESIGN 6.8). An
---error names the file and its line, or the graph's file and its block.
---@param path string
---@return love.Shader
function shader.load(path)
  local read = shader.read(path)
  if read.error then
    error(read.error, 0)
  end
  local ok, made = pcall(love.graphics.newShader, read.text)
  if not ok then
    error((shader.message(path, made, read.lines)), 0)
  end
  names[made] = {}
  declared[made] = read.values
  local byName = {}
  for _, value in ipairs(read.values or {}) do
    byName[value.name] = true
  end
  declaredByName[made] = byName
  local imgs, imgPaths, seenPaths = {}, {}, {}
  local dataMod
  for _, value in ipairs(read.values or {}) do
    if (value.type == "Image" or value.type == "sampler2D") and type(value.default) == "string" then
      dataMod = dataMod or require("onlr.library.data")
      local imgOk, img = pcall(dataMod.load, "image", value.default)
      if imgOk and img then
        imgs[value.name] = img
        if not seenPaths[value.default] then
          seenPaths[value.default] = true
          imgPaths[#imgPaths + 1] = value.default
        end
      end
    end
  end
  if #imgPaths > 0 then
    defaultImages[made] = imgs
    defaultImagePaths[made] = imgPaths
  end
  if shader.has(made, "time") or shader.has(made, "dpiscale") then
    filled[made] = true
    shader.fill(made, shader.time)
  end
  return made
end

---Moves time by a frame's dt. The loop calls it in each frame that updates, so a paused game's shaders stand still.
---@param dt number
function shader.advance(dt)
  shader.time = shader.time + dt
end

---Gives a shader what the engine fills of what it declares: time, when it is given, and dpiscale, the real pixels in each of the
---game's, across and down, of what the drawing goes into: 1 on most computers, 2 or 3 on a phone (DESIGN 6.7). LÖVE's screen_coords and
---love_ScreenSize count the real ones, so a shader's length in the game's pixels is multiplied by it.
---@param s love.Shader
---@param time number?
function shader.fill(s, time)
  if time and shader.has(s, "time") then
    s:send("time", time)
  end
  if shader.has(s, "dpiscale") then
    local target = love.graphics.getCanvas()
    s:send("dpiscale", target and target:getDPIScale() or love.graphics.getDPIScale())
  end
end

---Fills time and dpiscale of every loaded shader that has them. The loop calls it before each frame draws. A shader that the game dropped is
---released by LÖVE's finalizer when it is collected, but LuaJIT keeps a finalized key in a weak-keyed table until the next
---collection, so pairs can still give it: it is skipped, and forgotten. The other tables are only read by a shader that is in
---use, which is never released.
function shader.fillAll()
  for s in pairs(filled) do
    local ok, err = pcall(shader.fill, s, shader.time)
    if not ok then
      if not tostring(err):find("released", 1, true) then
        error(err, 0)
      end
      filled[s] = nil
    end
  end
end

---Whether a shader has a value of that name, which LÖVE leaves out when the code does not use it.
---@param s love.Shader
---@param name string
---@return boolean
function shader.has(s, name)
  local known = names[s]
  if not known then
    known = {}
    names[s] = known
  end
  local has = known[name]
  if has == nil then
    has = s:hasUniform(name)
    known[name] = has
  end
  return has
end

---Sends values to a shader: every value that its file declares, the component's own or what it starts with (shader.start),
---since components that name one file share its shader and one's values must not stay for the next; then the others of the
---component's, such as a matrix, of the names that the shader has.
---@param s love.Shader
---@param values table<string, any>?
function shader.send(s, values)
  values = values or {}
  for _, value in ipairs(declared[s] or {}) do
    local v = values[value.name]
    if v ~= nil then
      if shader.has(s, value.name) then
        shader.sendValue(s, value, v)
      end
    elseif shader.has(s, value.name) then
      local start = defaults[value]
      if not start then
        local made = shader.start(value)
        start = made == nil and NONE or { value = made }
        if value.type == "gradient" then
          start.uniform = gradient.uniform(made)
        elseif value.type == "curve" then
          start.uniform = curve.uniform(made)
        end
        defaults[value] = start
      end
      if start.uniform then
        s:send(value.name, unpack(start.uniform))
      elseif start ~= NONE then
        local img = defaultImages[s] and defaultImages[s][value.name]
        if img then
          s:send(value.name, img)
        else
          shader.sendValue(s, value, start.value)
        end
      end
    end
  end
  for name, value in pairs(values) do
    if not ENGINE[name] and shader.has(s, name) and not shader.isDeclared(s, name) then
      s:send(name, value)
    end
  end
end

---Sends one value that a shader's text declares, as its type takes it: a gradient as gradient.SIZE vec4s (gradient.uniform), and a
---curve as curve.SIZE (curve.uniform).
---@param s love.Shader
---@param value onlr.ShaderValue
---@param v any
function shader.sendValue(s, value, v)
  if value.type == "gradient" then
    s:send(value.name, unpack(gradient.uniform(v)))
  elseif value.type == "curve" then
    s:send(value.name, unpack(curve.uniform(type(v) == "table" and v or shader.start(value))))
  elseif type(v) == "string" then
    -- an image's default, a path, loaded once with the game's other images (DESIGN 6.7)
    local ok, image = pcall(require("onlr.library.data").load, "image", v)
    if ok and image then
      s:send(value.name, image)
    end
  else
    s:send(value.name, v)
  end
end

---The deduplicated paths of default images declared by a loaded shader's notes (DESIGN 6.7).
---@param s love.Shader
---@return string[]
function shader.defaultImages(s)
  return defaultImagePaths[s] or {}
end

---Whether a loaded shader uses the given image path as a declared default image (DESIGN 6.7).
---@param s love.Shader
---@param path string
---@return boolean
function shader.usesDefaultImage(s, path)
  for _, imgPath in ipairs(defaultImagePaths[s] or {}) do
    if imgPath == path then
      return true
    end
  end
  return false
end

---Reads a shader file and returns the deduplicated paths of any default images declared by its notes (DESIGN 6.7).
---@param path string
---@return string[]
function shader.defaultImagePathsOf(path)
  local ok, read = pcall(shader.read, path)
  local out, seen = {}, {}
  if not ok or type(read) ~= "table" then
    return out
  end
  for _, value in ipairs(read.values or {}) do
    if (value.type == "Image" or value.type == "sampler2D") and type(value.default) == "string" and not seen[value.default] then
      seen[value.default] = true
      out[#out + 1] = value.default
    end
  end
  return out
end

---Whether a loaded shader's file declares a value of that name among those that the inspector shows.
---@param s love.Shader
---@param name string
---@return boolean
function shader.isDeclared(s, name)
  local byName = declaredByName[s]
  return byName ~= nil and byName[name] == true
end

return shader
