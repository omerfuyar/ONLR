-- The bounds of a view of the running game as numbers (DESIGN 12.6): each node that a frame sends is a record of RECORD doubles,
-- which the game writes with LuaJIT's FFI, without a table for each node, and the editor reads from where the link's block lies.
-- Both ends load this file, as wire.lua. A record holds, in this order: the node's number, its parent's or -1, its place in the world
-- (a, b, c, d, tx, ty), its bounds in its own space (x, y, width, height, NaN for a node without bounds), its posX, posY, rot, sclX
-- and sclY, and its flags, added up: 1 when it has errors, which the message's text holds, and 2 when it holds something to see beside its bounds,
-- a node with bounds under it, or what a script draws without any, which the node view asks for the icons of nodes with nothing to see
-- (DESIGN 13.3), as it gets the nodes in the view alone; and 4 when it cuts what is under it at its bounds (6.5).

local ffi = require("ffi")

local records = {}

records.RECORD = 18
records.BYTES = records.RECORD * 8

local doubles = ffi.typeof("double *")
local NAN = 0 / 0

---A buffer of doubles for at least count records, grown from the one given.
---@param buffer table? { data = double*, records = how many it holds }
---@param count integer
---@return table buffer
function records.buffer(buffer, count)
  if buffer and buffer.records >= count then
    return buffer
  end
  local size = math.max(64, count * 2)
  local data = ffi.new("double[?]", size * records.RECORD)
  return { data = data, records = size }
end

---Writes a node's record at index i, from 0.
---@param data ffi.cdata* the buffer's doubles
---@param i integer
---@param n number the node's number
---@param parent number the parent's number, or -1
---@param place number[] a, b, c, d, tx, ty
---@param rect number[]? x, y, width, height
---@param node table posX, posY, rot, sclX, sclY
---@param errors boolean
---@param holds boolean? whether it holds something to see beside its bounds
---@param cuts boolean? whether it cuts what is under it at its bounds
function records.write(data, i, n, parent, place, rect, node, errors, holds, cuts)
  local at = i * records.RECORD
  data[at], data[at + 1] = n, parent
  data[at + 2], data[at + 3], data[at + 4], data[at + 5], data[at + 6], data[at + 7] = place[1], place[2], place[3], place[4], place[5], place[6]
  if rect then
    data[at + 8], data[at + 9], data[at + 10], data[at + 11] = rect[1], rect[2], rect[3], rect[4]
  else
    data[at + 8], data[at + 9], data[at + 10], data[at + 11] = NAN, NAN, NAN, NAN
  end
  data[at + 12], data[at + 13], data[at + 14], data[at + 15], data[at + 16] = node.posX, node.posY, node.rot, node.sclX, node.sclY
  data[at + 17] = (errors and 1 or 0) + (holds and 2 or 0) + (cuts and 4 or 0)
end

---Whether the record at i of one buffer equals the record at j of another, its number aside, which the caller matched. NaN, a node
---without bounds, equals NaN here.
---@return boolean
function records.same(a, i, b, j)
  local p, q = i * records.RECORD, j * records.RECORD
  for k = 1, records.RECORD - 1 do
    local x, y = a[p + k], b[q + k]
    if x ~= y and (x == x or y == y) then
      return false
    end
  end
  return true
end

---The record at index i of what the link gave, from its first byte, as the table that a node view reads (DESIGN 12.3, 12.6).
---@param data ffi.cdata* the block's doubles
---@param i integer
---@param nameOf fun(n: number): string a node's number as the text that the node view knows it by
---@param errors table<string, string[]>? the message's errors, by the node's name
---@return table
function records.read(data, i, nameOf, errors)
  local at = i * records.RECORD
  local path = nameOf(data[at])
  local parent = data[at + 1]
  local x, flags = data[at + 8], data[at + 17]
  return {
    path = path,
    parent = parent >= 0 and nameOf(parent) or nil,
    place = { data[at + 2], data[at + 3], data[at + 4], data[at + 5], data[at + 6], data[at + 7] },
    rect = x == x and { x, data[at + 9], data[at + 10], data[at + 11] } or nil,
    posX = data[at + 12], posY = data[at + 13], rot = data[at + 14], sclX = data[at + 15], sclY = data[at + 16],
    errors = flags % 2 == 1 and errors and errors[path] or nil,
    holds = flags % 4 >= 2 or nil,
    cuts = flags >= 4 or nil,
  }
end

---The doubles of a block of bytes, as the link gives it.
---@param block ffi.cdata*
---@return ffi.cdata*
function records.doubles(block)
  return ffi.cast(doubles, block)
end

return records
