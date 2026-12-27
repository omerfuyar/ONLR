-- The binser package's saves (DESIGN 11.15): what the game's onlr.saved components keep, which onlr.save.snapshot gives, turned
-- into bytes by binser and kept in LÖVE's save folder, and read back with onlr.save.restore.
-- A script loads it with require("binser.save").
local onlr = require("onlr")
local binser = require("binser")

local save = {}

-- The file of a save, in the save folder.
local function fileOf(slot)
  if type(slot) ~= "string" or slot == "" or slot:find("[/\\]") then
    error("a save's name is a text without slashes, such as \"slot1\"", 3)
  end
  return slot .. ".sav"
end

---Keeps what the game's onlr.saved components keep now under a name, in LÖVE's save folder as <slot>.sav, in place of a save of
---that name.
---@param slot string such as "slot1"
function save.write(slot)
  local file = fileOf(slot)
  local ok, err = love.filesystem.write(file, binser.serialize(onlr.save.snapshot()))
  if not ok then
    error(("binser.save.write: %s: %s"):format(file, tostring(err)), 2)
  end
end

---Puts a save back: its root loads in place of the root when the frame ends, and its saved nodes get what the save kept,
---before they start (onlr.save.restore). Returns false, and changes nothing, when there is no save of that name.
---@param slot string
---@return boolean read
function save.read(slot)
  local file = fileOf(slot)
  if not love.filesystem.getInfo(file, "file") then
    return false
  end
  local bytes = assert(love.filesystem.read(file))
  local ok, snapshot = pcall(binser.deserializeN, bytes, 1)
  if not ok or type(snapshot) ~= "table" then
    error(("binser.save.read: %s is no save of this game"):format(file), 2)
  end
  onlr.save.restore(snapshot)
  return true
end

---Whether there is a save of that name.
---@param slot string
---@return boolean
---@pure
function save.exists(slot)
  return love.filesystem.getInfo(fileOf(slot), "file") ~= nil
end

---Info for one save slot, { slot, time } where time is Unix seconds, or nil when there is no such save.
---@param slot string
---@return {slot: string, time: integer}?
---@pure
function save.info(slot)
  local info = love.filesystem.getInfo(fileOf(slot), "file")
  if not info then
    return nil
  end
  return { slot = slot, time = info.modtime or 0 }
end

---Lists every save in LÖVE's save folder, newest first, each { slot, time } (time in Unix seconds).
---@return {slot: string, time: integer}[]
---@pure
function save.list()
  local out = {}
  for _, name in ipairs(love.filesystem.getDirectoryItems("")) do
    local slot = name:match("^(.+)%.sav$")
    if slot and slot ~= "" then
      local info = love.filesystem.getInfo(name, "file")
      if info then
        out[#out + 1] = { slot = slot, time = info.modtime or 0 }
      end
    end
  end
  table.sort(out, function(a, b)
    if a.time ~= b.time then
      return a.time > b.time
    end
    return a.slot < b.slot
  end)
  return out
end

---Deletes a save. Nothing happens when there is none.
---@param slot string
function save.remove(slot)
  local file = fileOf(slot)
  if love.filesystem.getInfo(file, "file") then
    love.filesystem.remove(file)
  end
end

return save
