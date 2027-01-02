-- Reading data files (DESIGN 4): the manifest and the node files, each a Lua file that returns a table.
-- And the files that properties name, such as images, which the engine loads once and shares (DESIGN 6.2).
-- No function here uses LÖVE while this file loads: conf.lua loads the engine before LÖVE's other modules.

local data = {}

-- The version of the data files' format that this engine reads (DESIGN 17).
data.FORMAT = 1

-- The basic functions that a data file may call: those that compute. Those that load code or reach outside are left out.
local BASIC = {
  "assert", "error", "getmetatable", "ipairs", "next", "pairs", "pcall", "rawequal", "rawget", "rawset", "select",
  "setmetatable", "tonumber", "tostring", "type", "unpack", "xpcall",
}

local function copy(t)
  local c = {}
  for k, v in pairs(t) do
    c[k] = v
  end
  return c
end

-- A new table of globals for one data file: the basic functions, and copies of string, table and math,
-- so a file cannot change what another file or the game sees.
local function sandbox()
  local env = {}
  for _, name in ipairs(BASIC) do
    env[name] = _G[name]
  end
  env.string = copy(string)
  env.table = copy(table)
  env.math = copy(math)
  -- A text's metatable is shared by every text, and its __index is the real string, so the file gets nothing for it.
  env.getmetatable = function(value)
    if type(value) == "string" then
      return nil
    end
    return getmetatable(value)
  end
  env._G = env
  return env
end

-- Texts that the runner gives in place of a file on disk, such as a node file that the editor holds unsaved (DESIGN 12.2).
---@type table<string, string>
data.texts = {}

---Runs a data file's text in its sandbox and gives the table it returns.
---@param text string the file's Lua
---@param path string its path, for the messages
---@param anyFormat boolean? a file of another tool, such as a map of Tiled's, which has no format of ONLR's to check
---@return table
function data.run(text, path, anyFormat)
  local chunk, err = loadstring(text, "@" .. path)
  if not chunk then
    error(err, 0)
  end
  setfenv(chunk, sandbox())
  local ok, result = pcall(chunk)
  if not ok then
    error(result, 0)
  end
  if type(result) ~= "table" then
    error(path .. ": a data file returns a table", 0)
  end
  if not anyFormat and result.format ~= data.FORMAT then
    error(("%s: format %s is not %d, the one that this version of ONLR reads"):format(path, tostring(result.format), data.FORMAT), 0)
  end
  return result
end

---Reads a data file of the game, in its sandbox, and checks its format.
---@param path string such as "nodes/level.lua"
---@param anyFormat boolean? a file of another tool, whose format is not checked
---@return table
function data.read(path, anyFormat)
  local text = data.texts[path]
  if not text then
    if not love.filesystem.getInfo(path, "file") then
      error(path .. ": no such file", 0)
    end
    text = assert(love.filesystem.read(path))
  end
  return data.run(text, path, anyFormat)
end

local manifest

---The project's manifest, read once.
---@return onlr.Project
function data.manifest()
  manifest = manifest or data.read("manifest.lua")
  return manifest
end

-- Loaded files, by a key of their kind and path: an entry holds the value and how many components hold it.
-- An entry that nothing holds stays until the root changes, when the engine lets it go (data.collect).
---@type table<string, {value: any, holds: integer}>
local loaded = {}

local function get(key, make)
  local entry = loaded[key]
  if not entry then
    entry = { value = make(), holds = 0 }
    loaded[key] = entry
  end
  return entry
end

-- What an Aseprite file holds beside its pixels, its frames' times and its tags, by the image that was made of it, for onlr.sprite and
-- onlr.animation (DESIGN 6.9).
---@type table<love.Image, onlr.Drawing>
data.drawings = setmetatable({}, { __mode = "k" })

---The pixels of an image file, which the decoder's thread also reads with this (DESIGN 7.5): LÖVE's, or an Aseprite file's sheet.
---@param path string
---@return love.ImageData
---@return onlr.Drawing? drawing an Aseprite file's
function data.pixels(path)
  local aseprite = require("onlr.library.aseprite")
  if not aseprite.is(path) then
    return love.image.newImageData(path)
  end
  local drawing, pixels, width, height = aseprite.read(assert(love.filesystem.read(path)), function(packed)
    return love.data.decompress("string", "zlib", packed) --[[@as string]]
  end)
  if not drawing then
    error(("%s: %s"):format(path, pixels), 0)
  end
  local made = love.image.newImageData(width, height)
  require("ffi").copy(made:getFFIPointer(), pixels, width * height * 4)
  return made, drawing
end

-- What each loaded object was loaded from: an image's or a sound's path, and a font's path and size.
-- The game sends a reference as what it names (DESIGN 12.6).
---@type table<any, string|table>
data.paths = setmetatable({}, { __mode = "k" })

---Whether a path names a file of the game.
---@param path string
---@return boolean
function data.exists(path)
  return type(path) == "string" and love.filesystem.getInfo(path, "file") ~= nil
end

-- The keys of fonts, by their path, "" for LÖVE's own, and their size: made once, so a font that onlr.font asks for at each
-- draw makes no string.
---@type table<string, table<any, string>>
local fontKeys = {}

local function fontKey(path, size)
  local sizes = fontKeys[path or ""]
  if not sizes then
    sizes = {}
    fontKeys[path or ""] = sizes
  end
  if size == nil then
    return "font:" .. (path or "") .. ":nil"
  end
  local key = sizes[size]
  if not key then
    key = "font:" .. (path or "") .. ":" .. tostring(size)
    sizes[size] = key
  end
  return key
end

local function need(path)
  if not data.exists(path) then
    error(tostring(path) .. ": no such file", 0)
  end
end

---The key under which a file is held.
---@param kind "image"|"font"|"sound"|"shader"|"tileset"|"node"
---@param path string?
---@param option any
---@return string
function data.key(kind, path, option)
  if kind == "font" then
    return fontKey(path, option)
  end
  return kind .. ":" .. tostring(path) .. (kind == "sound" and option and ":stream" or "")
end

---A loaded file, by its kind, and the key under which it is held.
---kind is "image", "font", "sound", "shader", "tileset" or "node". A sound is the source that each component clones,
---a font is a path and a size, a shader is a GLSL file or an ira-shader, compiled (DESIGN 6.7), a tileset its file read with its
---image (11.7), and a node file is its table.
---@param kind "image"|"font"|"sound"|"shader"|"tileset"|"node"
---@param path string? nil only for a font
---@param option any the font's size, or whether a sound streams
---@param decoded love.Data? the image's or the sound's contents, which onlr.tree.loadAhead decoded in a thread; read from the file when nil
---@param drawing onlr.Drawing? what an Aseprite file held beside its decoded pixels
---@return any value
---@return string key
function data.load(kind, path, option, decoded, drawing)
  local key
  local entry
  if kind == "image" then
    key = data.key(kind, path)
    entry = loaded[key] or (need(path) or get(key, function()
      if not decoded and require("onlr.library.aseprite").is(path --[[@as string]]) then
        decoded, drawing = data.pixels(path --[[@as string]])
      end
      local image = love.graphics.newImage(decoded or path --[[@as string]])
      data.drawings[image] = drawing
      return image
    end))
  elseif kind == "font" then
    key = fontKey(path, option)
    entry = loaded[key]
    if path and not entry then
      need(path)
    end
    entry = entry or get(key, function()
      if path then
        return love.graphics.newFont(path, option)
      end
      return love.graphics.newFont(option)
    end)
  elseif kind == "sound" then
    key = data.key(kind, path, option)
    entry = loaded[key] or (need(path) or get(key, function()
      if decoded then
        return love.audio.newSource(decoded --[[@as love.SoundData]])
      end
      return love.audio.newSource(path --[[@as string]], option and "stream" or "static")
    end))
  elseif kind == "shader" then
    key = data.key(kind, path)
    entry = loaded[key] or (need(path) or get(key, function()
      return require("onlr.library.shader").load(path --[[@as string]])
    end))
  elseif kind == "tileset" then
    -- a tileset's file, with its image, which the tileset holds as long as it is loaded (DESIGN 11.7)
    key = data.key(kind, path)
    entry = loaded[key] or (need(path) or get(key, function()
      local t = data.read(path --[[@as string]])
      if type(t.image) ~= "string" or not data.exists(t.image) then
        error(("%s: its image %s is no file of the game"):format(path, tostring(t.image)), 0)
      end
      return require("onlr.library.tileset").new(t, path --[[@as string]], (data.load("image", t.image)))
    end))
  else
    key = data.key(kind, path)
    entry = loaded[key] or get(key, function()
      return data.read(path --[[@as string]])
    end)
  end
  if kind == "image" or kind == "sound" or kind == "shader" or kind == "tileset" then
    data.paths[entry.value] = path
  elseif kind == "font" and not data.paths[entry.value] then
    data.paths[entry.value] = { path = path, size = option }
  end
  return entry.value, key
end

---Holds a loaded file, so it stays when the root changes.
---@param key string
function data.hold(key)
  local entry = loaded[key]
  if entry then
    entry.holds = entry.holds + 1
  end
end

---Lets go of a file that data.hold held.
---@param key string
function data.release(key)
  local entry = loaded[key]
  if entry then
    entry.holds = entry.holds - 1
  end
end

---Lets go of every loaded file that nothing holds. The engine calls it when the root changes.
function data.collect()
  for key, entry in pairs(loaded) do
    if entry.holds <= 0 then
      loaded[key] = nil
    end
  end
end

---Lets go of one loaded file when nothing holds it, as onlr.font does with the sizes that it made for a scale and no longer draws.
---@param key string
---@return boolean dropped false when something holds it, or it was not loaded
function data.drop(key)
  local entry = loaded[key]
  if entry and entry.holds <= 0 then
    loaded[key] = nil
    return true
  end
  return false
end

---Forgets every loaded file, held or not, such as when the runner reads a changed image again (DESIGN 12.2).
---@param path string? only the files of this path
function data.forget(path)
  if not path or path == "manifest.lua" then
    manifest = nil
    local layers = package.loaded["onlr.library.layers"]
    if layers then
      layers.reset()
    end
  end
  local shaders = package.loaded["onlr.library.shader"]
  for key, entry in pairs(loaded) do
    -- a tileset holds its image, and a shader may hold default images, so reload them when a referenced file changes
    local shaderHit = path and key:match("^shader:") and shaders and shaders.usesDefaultImage(entry.value, path)
    if not path or key:find(":" .. path, 1, true) or key:match("^tileset:") or shaderHit then
      loaded[key] = nil
    end
  end
end

---The loaded files by their keys, for the runner, which loads a changed one again while the game plays (DESIGN 12.7).
---@return table<string, {value: any, holds: integer}>
function data.entries()
  return loaded
end

---Whether a file is loaded, for the tests.
---@param key string such as "image:images/coin.png"
---@return boolean
function data.isLoaded(key)
  return loaded[key] ~= nil
end

return data
