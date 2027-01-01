-- Named layers and layer interaction matrices from manifest.lua (DESIGN 3.2, 7.2, 11.3, 11.4, 11.14).
-- Up to 16 named layers (mapping 1-to-1 to 16-bit category/mask filters such as Box2D's setFilterData,
-- bump's collision filter, and Shädows' caster/light masks).
local bit = require("bit")
local data = require("onlr.library.data")
local checks = require("onlr.library.checks")

---@class onlr.layers
local layers = {}

local MAX = checks.LAYERS
local DEFAULT = { "default" }
-- Registered matrix symmetry rules; preserved across manifest reloads (layers.reset).
---@type table<string, boolean>
local registered = { collisions = true, shadows = false }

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
  local raw = data.manifest()[matrixName]
  if raw ~= nil then
    if type(raw) ~= "table" then
      error(("manifest.lua: %s must be a table"):format(matrixName), 0)
    end
    local seen = symmetric and {} or nil
    for rowName, row in pairs(raw) do
      local i = type(rowName) == "string" and indices[rowName] or nil
      if not i then
        error(("manifest.lua: %s names unknown layer %q (declared layers: %s)"):format(
          matrixName, tostring(rowName), declaredList(list)), 0)
      end
      if type(row) ~= "table" then
        error(("manifest.lua: %s.%s must be a table"):format(matrixName, rowName), 0)
      end
      for colName, enabled in pairs(row) do
        local j = type(colName) == "string" and indices[colName] or nil
        if not j then
          error(("manifest.lua: %s.%s names unknown layer %q (declared layers: %s)"):format(
            matrixName, rowName, tostring(colName), declaredList(list)), 0)
        end
        if type(enabled) ~= "boolean" then
          error(("manifest.lua: %s.%s.%s must be true or false, not %s"):format(
            matrixName, rowName, colName, type(enabled)), 0)
        end
        if seen then
          local reverse = seen[j * 32 + i]
          if reverse ~= nil and reverse ~= enabled then
            error(("manifest.lua: %s.%s.%s (%s) disagrees with %s.%s.%s (%s)"):format(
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
  -- Validate the standard manifest matrices into local tables before committing module state atomically.
  local maskAll = bit.lshift(1, #list) - 1
  local loadedMatrices = {}
  if manifest.collisions ~= nil then
    loadMatrix("collisions", true, list, indices, bits, maskAll, loadedMatrices)
  end
  if manifest.shadows ~= nil then
    loadMatrix("shadows", false, list, indices, bits, maskAll, loadedMatrices)
  end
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
  return loadMatrix(matrix, registered[matrix] == true)
end

---Register a custom layer interaction matrix declared in manifest.lua.
---Call before reading or changing the matrix; conflicting definitions raise an error.
---@param matrix string manifest matrix name (such as "aiSight")
---@param options { symmetric?: boolean }? defaults to { symmetric = false } (directed)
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
  local prev = registered[matrix]
  if prev ~= nil and prev ~= symmetric then
    error(("onlr.layers.register: matrix %q is already registered as %s"):format(
      matrix, prev and "symmetric" or "directed"), 2)
  end
  local cached = matrices[matrix]
  if cached and cached.symmetric ~= symmetric then
    error(("onlr.layers.register: matrix %q was already loaded as %s"):format(
      matrix, cached.symmetric and "symmetric" or "directed"), 2)
  end
  registered[matrix] = symmetric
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

---16-bit mask of all layers enabled for `layer` in `matrix` (such as "collisions" or "shadows").
---@param matrix string manifest matrix name ("collisions", "shadows", ...)
---@param layer string declared layer name
---@return integer
function layers.mask(matrix, layer)
  local i = requireIndex(layer)
  return ensureMatrix(matrix).masks[i]
end

---Whether `row` interacts with `col` in `matrix` (such as "collisions" or "shadows").
---@param matrix string manifest matrix name ("collisions", "shadows", ...)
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
---@param matrix string manifest matrix name ("collisions", "shadows", ...)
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
  names, indexByName, bitByIndex = nil, nil, nil
  allBits = 0
  matrices = {}
  nextVersion = nextVersion + 1
  layersVersion = nextVersion
end

return layers
