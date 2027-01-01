-- The input of a game whose window nobody sees (DESIGN 12.8, 12.10): what love.keyboard and love.mouse tell of, and LÖVE's events, as from a user.
-- The one who plays it is in another program: an AI agent or a script, whose runs held.lua gives, or the user of the Game panel, whose keys and
-- pointer panel.lua gives. SDL knows of neither, so the runner keeps what is held here, and stands in for the functions that would ask SDL.
-- A game that plays in a window of its own, and an exported one, have LÖVE's own.

local input = {}

-- the held keys, each by its scancode, as several may be "unknown", a key that LÖVE has no name for
local keys = {} ---@type table<string, string>
local buttons = {} ---@type table<integer, true>
local x, y = 0, 0

---What the game asks of the pointer, which the Game panel gives it: whether it shows, its shape by LÖVE's name, nil for the arrow, or its image, and
---whether the mouse only turns, as love.mouse.setRelativeMode says.
---@type { visible: boolean, relative: boolean, grabbed: boolean, cursor: table? }
input.pointer = { visible = true, relative = false, grabbed = false }

-- Whether one of the names that a function of LÖVE's gets, one by one or in a list, is held.
---@param held fun(name: any): any
local function anyOf(held, ...)
  for _, name in ipairs(type((...)) == "table" and (...) or { ... }) do
    if held(name) then
      return true
    end
  end
  return false
end

local function replaceKeyboard(keyboard)
  local scancodeOf = keyboard.getScancodeFromKey
  function keyboard.isDown(...)
    for _, key in ipairs(type((...)) == "table" and (...) or { ... }) do
      -- LÖVE's own error for a name that is no key's
      scancodeOf(key)
    end
    return anyOf(input.isHeld, ...)
  end
  function keyboard.isScancodeDown(...)
    return anyOf(function(scancode)
      return keys[scancode]
    end, ...)
  end
end

-- A pointer's shape, as LÖVE's Cursor is. SDL makes none without a screen, and the one who sees the pointer is in another program.
---@class onlr.runner.Cursor
---@field name string? LÖVE's name of a system's shape
---@field image love.Image?
local Cursor = {}
Cursor.__index = Cursor

function Cursor:getType()
  return self.name or "image"
end

function Cursor:release()
  return true
end

function Cursor:type()
  return "Cursor"
end

function Cursor:typeOf(name)
  return name == "Cursor" or name == "Object"
end

local SHAPES = { "image", "arrow", "ibeam", "wait", "crosshair", "waitarrow", "sizenwse", "sizenesw", "sizewe", "sizens", "sizeall", "no", "hand" }

local function replaceCursors(mouse)
  local known, made = {}, {}
  for _, name in ipairs(SHAPES) do
    known[name] = true
  end
  function mouse.isCursorSupported()
    return true
  end
  function mouse.getSystemCursor(name)
    if not known[name] or name == "image" then
      error(("Invalid cursor type '%s'."):format(tostring(name)), 2)
    end
    made[name] = made[name] or setmetatable({ name = name }, Cursor)
    return made[name]
  end
  function mouse.newCursor(image, hotX, hotY)
    local data = type(image) == "userdata" and image.typeOf and image:typeOf("ImageData") and image or love.image.newImageData(image)
    return setmetatable({ image = love.graphics.newImage(data), hotX = hotX or 0, hotY = hotY or 0 }, Cursor)
  end
  function mouse.setCursor(cursor)
    input.pointer.cursor = cursor
  end
  function mouse.getCursor()
    return input.pointer.cursor
  end
end

local function replaceMouse(mouse)
  local pointer = input.pointer
  function mouse.isDown(...)
    return anyOf(input.isPressed, ...)
  end
  function mouse.getPosition()
    return x, y
  end
  function mouse.getX()
    return x
  end
  function mouse.getY()
    return y
  end
  function mouse.setPosition(toX, toY)
    x, y = toX, toY
  end
  function mouse.setX(toX)
    x = toX
  end
  function mouse.setY(toY)
    y = toY
  end
  function mouse.setVisible(on)
    pointer.visible = on and true or false
  end
  function mouse.isVisible()
    return pointer.visible
  end
  function mouse.setGrabbed(on)
    pointer.grabbed = on and true or false
  end
  function mouse.isGrabbed()
    return pointer.grabbed
  end
  function mouse.setRelativeMode(on)
    pointer.relative = on and true or false
    return true
  end
  function mouse.getRelativeMode()
    return pointer.relative
  end
  replaceCursors(mouse)
end

---Stands in for what LÖVE tells of the keys and the pointer.
function input.stand()
  if love.keyboard then
    replaceKeyboard(love.keyboard)
  end
  if love.mouse then
    replaceMouse(love.mouse)
  end
end

---Whether a key is held, by LÖVE's name.
---@param key string
---@return boolean
function input.isHeld(key)
  for _, name in pairs(keys) do
    if name == key then
      return true
    end
  end
  return false
end

---The keys that are held, each by its scancode.
---@return table<string, string>
function input.held()
  local list = {}
  for scancode, key in pairs(keys) do
    list[scancode] = key
  end
  return list
end

---Presses a key. One that is held already repeats, which a game gets only when it asked for it, as from LÖVE.
---@param key string LÖVE's name, or "unknown"
---@param scancode string LÖVE's too
function input.press(key, scancode)
  local again = keys[scancode] ~= nil
  keys[scancode] = key
  if not again or love.keyboard.hasKeyRepeat() then
    love.event.push("keypressed", key, scancode, again)
  end
end

---Lets a key go; one that is not held does nothing.
---@param scancode string
function input.release(scancode)
  local key = keys[scancode]
  if key then
    keys[scancode] = nil
    love.event.push("keyreleased", key, scancode)
  end
end

---Types a text, a character at a time, while the game takes one.
---@param text string
function input.type(text)
  if love.keyboard and love.keyboard.hasTextInput() then
    for character in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
      love.event.push("textinput", character)
    end
  end
end

---Moves the pointer.
---@param toX number
---@param toY number
---@param dx number? how far the mouse moved, when it moved the pointer otherwise, as in the relative mode
---@param dy number?
function input.move(toX, toY, dx, dy)
  dx, dy = dx or toX - x, dy or toY - y
  if dx ~= 0 or dy ~= 0 then
    x, y = toX, toY
    love.event.push("mousemoved", x, y, dx, dy, false)
  end
end

---Where the pointer is.
---@return number x
---@return number y
function input.place()
  return x, y
end

---Presses a mouse button where the pointer is, or lets it go.
---@param button integer LÖVE's number: 1 left, 2 right, 3 middle
---@param down boolean
---@param clicks integer? the press's place in a row of quick ones
function input.button(button, down, clicks)
  if down ~= (buttons[button] == true) then
    buttons[button] = down or nil
    love.event.push(down and "mousepressed" or "mousereleased", x, y, button, false, clicks or 1)
  end
end

---Whether a mouse button is held.
---@param button integer
---@return boolean
function input.isPressed(button)
  return buttons[button] == true
end

---Lets go of every key and button, as the system does for a window that loses the keyboard.
function input.releaseAll()
  for scancode in pairs(input.held()) do
    input.release(scancode)
  end
  for button in pairs(buttons) do
    input.button(button, false)
  end
end

---Draws the game's own pointer, an image, over the picture that is shown, as the system would (runner/overlay.lua).
function input.drawPointer()
  local cursor = input.pointer.cursor
  if cursor and cursor.image and input.pointer.visible and not input.pointer.relative then
    love.graphics.setColor(1, 1, 1)
    love.graphics.draw(cursor.image, x - cursor.hotX, y - cursor.hotY)
  end
end

return input
