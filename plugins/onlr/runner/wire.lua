-- How the link's messages are written and read (DESIGN 12.2), which both of its ends load: the runner as one of its parts, and the
-- editor with loadfile, so the two never write a message each in its own way. It requires nothing.
-- A message is a Lua table written as text, and may carry a block of bytes after it. Each message starts with a line of two
-- numbers: the size of the text and the size of the block.

local wire = {}

-- The most that a message's first line takes: two numbers and a space and a line's end.
wire.HEADER = 48

-- The runner prints these around what the editor leaves out of the console: LÖVE's own copy of an error that the link carried (DESIGN 12.1).
wire.MUTE, wire.UNMUTE = "\27onlr mute", "\27onlr unmute"

local function escape(c)
  return ("\\%03d"):format(c:byte())
end

-- Lua's words, which a key written as a name cannot be.
local KEYWORDS = {}
for word in ("and break do else elseif end false for function goto if in local nil not or repeat return then true until while"):gmatch("%a+") do
  KEYWORDS[word] = true
end

-- How each key that a text is was written, as a name, such as place=, or in brackets: messages use few keys, many times, such as
-- each node's in a list of bounds, so each is written once (DESIGN 12.2).
local keys = {}

---Writes a value as Lua text: numbers, texts, booleans and tables of them.
---@param value any
---@return string
function wire.write(value)
  local kind = type(value)
  if kind == "number" then
    if value ~= value then
      return "0/0"
    elseif value == math.huge then
      return "math.huge"
    elseif value == -math.huge then
      return "-math.huge"
    elseif value == math.floor(value) and math.abs(value) < 1e14 then
      -- tostring writes a whole number of fewer than 15 digits as it is, and faster than format
      return tostring(value)
    elseif value == math.floor(value) and math.abs(value) < 2 ^ 53 then
      return ("%.0f"):format(value)
    end
    return ("%.17g"):format(value)
  elseif kind == "string" then
    return '"' .. value:gsub('[%c"\\]', escape) .. '"'
  elseif kind == "boolean" then
    return tostring(value)
  elseif kind == "table" then
    local parts = {}
    for i, item in ipairs(value) do
      parts[i] = wire.write(item)
    end
    local count = #parts
    for key, item in pairs(value) do
      local isIndex = type(key) == "number" and key >= 1 and key <= count and key == math.floor(key)
      local written = not isIndex and wire.write(item)
      if written and written ~= "nil" then
        local name = type(key) == "string" and keys[key] or nil
        if not name then
          if type(key) == "string" and key:match("^[%a_][%w_]*$") and not KEYWORDS[key] then
            name = key .. "="
          else
            name = "[" .. wire.write(key) .. "]="
          end
          if type(key) == "string" then
            keys[key] = name
          end
        end
        parts[#parts + 1] = name .. written
      end
    end
    return "{" .. table.concat(parts, ",") .. "}"
  end
  return "nil"
end

---A message as the bytes that are sent.
---The start of a message as it goes, its line of sizes and its text, which its block follows (DESIGN 12.2).
---@param message table
---@param block string?
---@return string
function wire.head(message, block)
  local text = wire.write(message)
  return ("%d %d\n"):format(#text, block and #block or 0) .. text
end

---A message as it goes, with its block.
---@param message table
---@param block string?
---@return string
function wire.pack(message, block)
  return wire.head(message, block) .. (block or "")
end

-- The most bytes that a message's text or its block takes: more is not a message of write's.
local LARGEST = 2 ^ 30

---Reads the first line of what arrived: the sizes of the text and the block, and where the text starts; nil until the line came,
---and false when what arrived is no such line and never will be, so the link that it came on ends (DESIGN 12.2).
---@param head string the start of what arrived, at least HEADER bytes of it when there are so many
---@return integer|false|nil textSize
---@return integer? blockSize
---@return integer? textStart
function wire.header(head)
  local textSize, blockSize, textStart = head:match("^(%d+) (%d+)\n()")
  if not textSize then
    if #head < wire.HEADER and (head:match("^%d*$") or head:match("^%d+ %d*$")) then
      return nil
    end
    return false
  end
  textSize, blockSize = tonumber(textSize), tonumber(blockSize)
  if textSize > LARGEST or blockSize > LARGEST then
    return false
  end
  return textSize, blockSize, textStart
end

local byte, find, match, sub, char = string.byte, string.find, string.match, string.sub, string.char

-- How deep tables may lie in one another in a message: deeper is not one of write's.
local DEPTH = 64

-- Raised when a text is not a message of write's, which read catches.
---@return any
local function wrong()
  error("not a message", 0)
end

local function unescape(digits)
  local code = tonumber(digits) --[[@as integer]]
  if code > 255 then
    wrong()
  end
  return char(code)
end

local readValue

-- A table, from after its {: items, name=value and [key]=value, apart by commas, as write writes them.
local function readTable(text, at, depth)
  if depth > DEPTH then
    wrong()
  end
  local t, count = {}, 0
  if byte(text, at) == 125 then -- }
    return t, at + 1
  end
  while true do
    local value
    local c = byte(text, at)
    if c == 91 then -- [key]=
      local key
      key, at = readValue(text, at + 1, depth)
      if key == nil or key ~= key or byte(text, at) ~= 93 or byte(text, at + 1) ~= 61 then
        return wrong()
      end
      value, at = readValue(text, at + 2, depth)
      t[key] = value
    else
      -- a name starts with a letter or _, which no value but true, false, nil and math.huge does
      local name, after
      if c and (c >= 95 or (c >= 65 and c <= 90)) then
        name, after = match(text, "^([%a_][%w_]*)=()", at)
      end
      if name then
        value, at = readValue(text, after, depth)
        t[name] = value
      else
        value, at = readValue(text, at, depth)
        count = count + 1
        t[count] = value
      end
    end
    c = byte(text, at)
    if c == 44 then -- ,
      at = at + 1
    elseif c == 125 then -- }
      return t, at + 1
    else
      wrong()
    end
  end
end

-- A value at a place of the text, and the place after it.
function readValue(text, at, depth)
  local c = byte(text, at)
  if c == 34 then -- a text, in which write leaves no quote and no backslash, as it writes each as three digits
    local close = find(text, '"', at + 1, true)
    if not close then
      wrong()
    end
    local value = sub(text, at + 1, close - 1)
    if find(value, "\\", 1, true) then
      if find((value:gsub("\\%d%d%d", "")), "\\", 1, true) then
        wrong()
      end
      value = value:gsub("\\(%d%d%d)", unescape)
    end
    return value, close + 1
  elseif c == 123 then -- {
    return readTable(text, at + 1, depth + 1)
  end
  local word, after = match(text, "^([%w_.+-]+)()", at)
  if not word then
    wrong()
  elseif word == "true" then
    return true, after
  elseif word == "false" then
    return false, after
  elseif word == "nil" then
    return nil, after
  elseif word == "math.huge" then
    return math.huge, after
  elseif word == "-math.huge" then
    return -math.huge, after
  elseif word == "0" and sub(text, after, after + 1) == "/0" then
    return 0 / 0, after + 2
  end
  local number = tonumber(word)
  if not number then
    wrong()
  end
  return number, after
end

---Reads a message's text: a table as write writes it, and nothing else. It is read as data and never run, so a text that is not
---a message of write's gives nil, whatever it holds (DESIGN 12.2).
---@param text string
---@return table?
function wire.read(text)
  if byte(text, 1) ~= 123 then
    return nil
  end
  local ok, message, after = pcall(readTable, text, 2, 1)
  return ok and after == #text + 1 and message or nil
end

return wire
