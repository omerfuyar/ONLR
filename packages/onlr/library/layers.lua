-- Named layers and the matrices that say which of them meet, from manifest.lua (DESIGN 3.2, 7.2): up to 16 layers, so a library that
-- filters by the 16 bits of a category and a mask takes them as they are. The engine knows no matrix by its name: the packages
-- whose components read one declare it in their manifests, as the editor reads it too, and a script registers its own.
local bit = require("bit")
local data = require("onlr.library.data")
local checks = require("onlr.library.checks")

---@class onlr.layers
local layers = {}

local MAX = checks.LAYERS
local DEFAULT = { "default" }
-- Whether each matrix that a script registered is symmetric; layers.reset keeps them.
---@type table<string, boolean>
local registered = {}
-- The same of those that the project's packages declare, read with the layers; nil until then.
---@type table<string, boolean>?
local declared

---@type string[]?
local names
---@type table<string, integer>?
local indexByName
---@type integer[]?
local bitByIndex
---@type integer
local allBits = 0
---@type table<string, { masks: integer[], symmetric: boolean, version: integer }>
local matrices = {}

-- Monotonic version counter that never resets to 1, so components caching a version always detect resets and live edits.
local nextVersion = 1
local layersVersion = 1

local function declaredList(list)
  return table.concat(list or names or DEFAULT, ", ")
end

-- The matrices that the project's manifest holds.
---@return table<string, table>
local function written()
  local all = data.manifest().matrices
  if all ~= nil and type(all) ~= "table" then
    error("manifest.lua: matrices must be a table of matrices by their names, such as collisions", 0)
  end
  return all or {}
end

---@param matrixName string
---@param symmetric boolean
---@param list? string[]
---@param indices? table<string, integer>
---@param bits? integer[]
---@param maskAll? integer
---@param outMatrices? table<string, { masks: integer[], symmetric: boolean, version: integer }>
---@return { masks: integer[], symmetric: boolean, version: integer }
local function loadMatrix(matrixName, symmetric, list, indices, bits, maskAll, outMatrices)
  list = list or assert(names)
  indices = indices or assert(indexByName)
  bits = bits or assert(bitByIndex)
  maskAll = maskAll or allBits
  outMatrices = outMatrices or matrices
  local masks = {}
  for i = 1, #list do
    masks[i] = maskAll
  end
  local raw = written()[matrixName]
  if raw ~= nil then
    if type(raw) ~= "table" then
      error(("manifest.lua: matrices.%s must be a table"):format(matrixName), 0)
    end
    local seen = symmetric and {} or nil
    for rowName, row in pairs(raw) do
      local i = type(rowName) == "string" and indices[rowName] or nil
      if not i then
        error(("manifest.lua: matrices.%s names unknown layer %q (declared layers: %s)"):format(
          matrixName, tostring(rowName), declaredList(list)), 0)
      end
      if type(row) ~= "table" then
        error(("manifest.lua: matrices.%s.%s must be a table"):format(matrixName, rowName), 0)
      end
      for colName, enabled in pairs(row) do
        local j = type(colName) == "string" and indices[colName] or nil
        if not j then
          error(("manifest.lua: matrices.%s.%s names unknown layer %q (declared layers: %s)"):format(
            matrixName, rowName, tostring(colName), declaredList(list)), 0)
        end
        if type(enabled) ~= "boolean" then
          error(("manifest.lua: matrices.%s.%s.%s must be true or false, not %s"):format(
            matrixName, rowName, colName, type(enabled)), 0)
        end
        if seen then
          local reverse = seen[j * 32 + i]
          if reverse ~= nil and reverse ~= enabled then
            error(("manifest.lua: matrices.%s.%s.%s (%s) disagrees with %s.%s.%s (%s)"):format(
              matrixName, rowName, colName, tostring(enabled), matrixName, colName, rowName, tostring(reverse)), 0)
          end
          seen[i * 32 + j] = enabled
          if not enabled then
            masks[i] = bit.band(masks[i], bit.bnot(bits[j]))
            masks[j] = bit.band(masks[j], bit.bnot(bits[i]))
          end
        elseif not enabled then
          masks[i] = bit.band(masks[i], bit.bnot(bits[j]))
        end
      end
    end
  end
  local entry = { masks = masks, symmetric = symmetric, version = layersVersion }
  outMatrices[matrixName] = entry
  return entry
end

-- Which matrices the project's packages declare, and whether each is symmetric (DESIGN 11.2). Their manifests are read, and not their
-- components, which load when a node has one: a menu may change a matrix before the level's first body is there.
---@return table<string, boolean>
local function readDeclared()
  local found, from = {}, {}
  for _, name in ipairs(love.filesystem.getDirectoryItems("packages")) do
    local path = "packages/" .. name .. "/manifest.lua"
    local list = love.filesystem.getInfo(path, "file") and data.read(path).matrices or nil
    for _, matrix in ipairs(type(list) == "table" and list or {}) do
      local symmetric = matrix.symmetric == true
      if found[matrix.name] == nil then
        found[matrix.name], from[matrix.name] = symmetric, path
      elseif found[matrix.name] ~= symmetric then
        error(("%s and %s disagree on whether the matrix %q is symmetric"):format(from[matrix.name], path, matrix.name), 0)
      end
    end
  end
  return found
end

-- Whether a matrix is symmetric, as a package declares or a script registered it; nil when nothing does.
---@param matrix string
---@param found table<string, boolean>? what the packages declare
---@return boolean?
local function symmetryOf(matrix, found)
  found = found or declared or {}
  if found[matrix] ~= nil then
    return found[matrix]
  end
  return registered[matrix]
end

---@return string[], table<string, integer>, integer[]
local function ensure()
  if names and indexByName and bitByIndex then
    return names, indexByName, bitByIndex
  end
  local manifest = data.manifest()
  local raw = manifest.layers
  local list, indices, bits = {}, {}, {}
  if raw == nil then
    list[1] = DEFAULT[1]
    indices[DEFAULT[1]] = 1
    bits[1] = 1
  else
    if type(raw) ~= "table" then
      error("manifest.lua: layers must be a list of 1 to 16 layer names", 0)
    end
    local count = #raw
    for k in pairs(raw) do
      if type(k) ~= "number" or k ~= math.floor(k) or k < 1 or k > count then
        error(("manifest.lua: layers must be a plain list (unexpected key %q)"):format(tostring(k)), 0)
      end
    end
    if count < 1 then
      error("manifest.lua: layers must have at least 1 layer name", 0)
    end
    if count > MAX then
      error(("manifest.lua: layers supports at most %d layers, got %d"):format(MAX, count), 0)
    end
    for i = 1, count do
      local name = raw[i]
      if type(name) ~= "string" or name == "" then
        error(("manifest.lua: layers[%d] must be a non-empty string"):format(i), 0)
      end
      if indices[name] then
        error(("manifest.lua: duplicate layer %q in layers"):format(name), 0)
      end
      list[i] = name
      indices[name] = i
      bits[i] = bit.lshift(1, i - 1)
    end
  end
  -- Every matrix of the manifest is checked before any of this is kept, so a wrong one fails each time. One that nothing declares is only
  -- checked here, as a script may still register it.
  local maskAll = bit.lshift(1, #list) - 1
  local loadedMatrices, found = {}, readDeclared()
  for name in pairs(written()) do
    local symmetric = symmetryOf(name, found)
    loadMatrix(name, symmetric == true, list, indices, bits, maskAll, symmetric ~= nil and loadedMatrices or {})
  end
  declared = found
  names, indexByName, bitByIndex = list, indices, bits
  allBits = maskAll
  matrices = loadedMatrices
  return list, indices, bits
end

---@param name string
---@return integer
local function requireIndex(name)
  local _, indices = ensure()
  local i = type(name) == "string" and indices[name] or nil
  if not i then
    error(("unknown layer %q (declared layers: %s)"):format(tostring(name), declaredList()), 3)
  end
  return i
end

-- The names of the matrices that the packages, the manifest and the scripts name, for an error.
---@return string
local function knownMatrices()
  local known, seen = {}, {}
  for _, from in ipairs({ declared or {}, registered, written() }) do
    for name in pairs(from) do
      if not seen[name] then
        seen[name] = true
        known[#known + 1] = name
      end
    end
  end
  table.sort(known)
  return #known > 0 and table.concat(known, ", ") or "none"
end

---@param matrix string
---@return { masks: integer[], symmetric: boolean, version: integer }
local function ensureMatrix(matrix)
  if type(matrix) ~= "string" or matrix == "" then
    error("layer matrix name must be a non-empty string", 3)
  end
  ensure()
  local entry = matrices[matrix]
  if entry then
    return entry
  end
  local symmetric = symmetryOf(matrix)
  if symmetric == nil and written()[matrix] == nil then
    error(("unknown layer matrix %q (known: %s); onlr.layers.register adds one"):format(matrix, knownMatrices()), 3)
  end
  return loadMatrix(matrix, symmetric == true)
end

---Registers a matrix of the project's own, such as which layers a guard sees. A package declares its matrices in its manifest.
---Call it before the matrix is read or changed.
---@param matrix string its name, under matrices in manifest.lua, such as "sight"
---@param options { symmetric?: boolean }? symmetric: two layers meet both ways or not at all
function layers.register(matrix, options)
  if type(matrix) ~= "string" or matrix == "" then
    error("onlr.layers.register: matrix name must be a non-empty string", 2)
  end
  if options ~= nil and type(options) ~= "table" then
    error(("onlr.layers.register: options must be a table, not %s"):format(type(options)), 2)
  end
  local symmetric = false
  if options then
    for k in pairs(options) do
      if k ~= "symmetric" then
        error(("onlr.layers.register: unknown option %q"):format(tostring(k)), 2)
      end
    end
    if options.symmetric ~= nil then
      if type(options.symmetric) ~= "boolean" then
        error(("onlr.layers.register: symmetric must be true or false, not %s"):format(type(options.symmetric)), 2)
      end
      symmetric = options.symmetric
    end
  end
  ensure()
  local prev = symmetryOf(matrix)
  if prev ~= nil and prev ~= symmetric then
    error(("onlr.layers.register: matrix %q is already registered as %s"):format(
      matrix, prev and "symmetric" or "directed"), 2)
  end
  local cached = matrices[matrix]
  if cached and cached.symmetric ~= symmetric then
    error(("onlr.layers.register: matrix %q was already loaded as %s"):format(
      matrix, cached.symmetric and "symmetric" or "directed"), 2)
  end
  if assert(declared)[matrix] == nil then
    registered[matrix] = symmetric
  end
end

---Declared layer names from manifest.lua (defaults to { "default" }).
---@return string[]
function layers.list()
  local list = ensure()
  local out = {}
  for i = 1, #list do
    out[i] = list[i]
  end
  return out
end

---Whether a layer name is declared in manifest.lua.
---@param name any
---@return boolean
function layers.has(name)
  local _, indices = ensure()
  return type(name) == "string" and indices[name] ~= nil
end

---1-based index (1..16) of a declared layer.
---@param name string
---@return integer
function layers.index(name)
  -- Parentheses prevent tail-call elimination so requireIndex's error level 3 points at the caller.
  return (requireIndex(name))
end

---Single-bit mask (1, 2, 4, ..., 32768) for a declared layer.
---@param name string
---@return integer
function layers.bit(name)
  local _, _, bits = ensure()
  return bits[requireIndex(name)]
end

---16-bit mask of all layers enabled for `layer` in `matrix`, such as "collisions".
---@param matrix string its name, such as "collisions"
---@param layer string declared layer name
---@return integer
function layers.mask(matrix, layer)
  local i = requireIndex(layer)
  return ensureMatrix(matrix).masks[i]
end

---Whether `row` interacts with `col` in `matrix`, such as "collisions".
---@param matrix string its name, such as "collisions"
---@param row string declared layer name
---@param col string declared layer name
---@return boolean
function layers.get(matrix, row, col)
  local _, _, bits = ensure()
  local i = requireIndex(row)
  local j = requireIndex(col)
  local entry = ensureMatrix(matrix)
  return bit.band(entry.masks[i], bits[j]) ~= 0
end

---Enable or disable interaction between `row` and `col` in `matrix` at runtime.
---For symmetric matrices (such as "collisions"), updates both directions.
---@param matrix string its name, such as "collisions"
---@param row string declared layer name
---@param col string declared layer name
---@param enabled boolean
function layers.set(matrix, row, col, enabled)
  if type(enabled) ~= "boolean" then
    error(("onlr.layers.set: enabled must be true or false, not %s"):format(type(enabled)), 2)
  end
  local _, _, bits = ensure()
  local i = requireIndex(row)
  local j = requireIndex(col)
  local entry = ensureMatrix(matrix)
  local masks = entry.masks
  local oldI = masks[i]
  local newI = enabled and bit.bor(oldI, bits[j]) or bit.band(oldI, bit.bnot(bits[j]))
  local changed = newI ~= oldI
  masks[i] = newI
  if entry.symmetric then
    local oldJ = masks[j]
    local newJ = enabled and bit.bor(oldJ, bits[i]) or bit.band(oldJ, bit.bnot(bits[i]))
    if newJ ~= oldJ then
      changed = true
    end
    masks[j] = newJ
  end
  if changed then
    nextVersion = nextVersion + 1
    entry.version = nextVersion
  end
end

---Version number that increases when layers change; pass a matrix name to track matrix edits too.
---@param matrix string?
---@return integer
function layers.version(matrix)
  if matrix then
    return ensureMatrix(matrix).version
  end
  ensure()
  return layersVersion
end

---Reload layers and matrices from manifest.lua on next access.
function layers.reset()
  names, indexByName, bitByIndex, declared = nil, nil, nil, nil
  allBits = 0
  matrices = {}
  nextVersion = nextVersion + 1
  layersVersion = nextVersion
end

return layers
