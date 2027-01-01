-- A game that the user plays in the editor's Game panel (DESIGN 12.10). The game has a window that nobody sees, as large as the panel, and the
-- editor shows each of its frames there, and gives it the keys and the pointer of the panel. For the game, the panel is the whole screen.
-- It is LÖVE as an exported game has it but for what SDL would ask a screen for, which stands in here and in input.lua.

local part = ...
local link = part("link")
local input = part("input")
local window = part("window")
local ffi = require("ffi")

local panel = {}

-- How many frames a second a game gets that waits for the screen, as its window.vsync says: there is no screen to wait for.
local RATE = 60

-- the panel's size, and whether the game's window follows it: not with a screen of the Game bar's list, or a size that the game gave its window
local room = { width = 0, height = 0 }
local follows = true
-- what the game set of its window, which LÖVE has not
---@type { fullscreen: boolean, fullscreentype: string, vsync: any }
local asked = { fullscreen = false, fullscreentype = "desktop", vsync = 1 }
-- whether the panel has the keyboard, and the pointer
local focus, over = false, false
-- the frames on their way to the editor, as a view's; and whether anyone sees the panel
local view = { id = "window", inFlight = 0 }
local seen = true
local due = 0
local said ---@type string? what the editor was told of the pointer last

-- LÖVE's name of a key or of its place, from SDL's of it, as OpenECS gives it: "Left Shift" is lshift, "Keypad 1" kp1 and "PageUp" pageup.
---@param name string
---@param known fun(name: string): any LÖVE's function that fails for a name that it does not know
local function named(name, known)
  name = name:lower():gsub("^keypad ", "kp"):gsub("^(%a)%a+ (%a+)$", function(side, key)
    key = (key == "windows" or key == "command" or key == "super") and "gui" or key == "option" and "alt" or key
    return side .. key
  end):gsub(" ", "")
  return pcall(known, name) and name or "unknown"
end

-- Swaps red and blue, as the graphics card of the editor has them (DESIGN 12.4): the picture is the window's own, which no shader can draw once
-- more. A picture of 1920 by 1080 takes a millisecond.
---@param pixels love.ImageData
local function swapColors(pixels)
  local bytes = ffi.cast("uint8_t *", pixels:getFFIPointer())
  for i = 0, pixels:getSize() - 4, 4 do
    bytes[i], bytes[i + 2] = bytes[i + 2], bytes[i]
  end
end

local handlers = {}

-- The panel's size: the game's window gets it, as from a user who drags its edge.
local function fit()
  if follows and room.width >= 1 and room.height >= 1 then
    local _, _, flags = love.window.getMode()
    local width, height = math.max(room.width, flags.minwidth or 1), math.max(room.height, flags.minheight or 1)
    if width ~= love.graphics.getWidth() or height ~= love.graphics.getHeight() then
      window.resize(width, height)
    end
  end
end

function handlers.room(message)
  room.width, room.height = message.width, message.height
  fit()
end

-- Whether anyone sees the panel: a game behind another tab goes on, and draws into its own window alone.
function handlers.seen(message)
  seen = message.on
  love.event.push("visible", seen)
end

function handlers.key(message)
  local key = named(message.key, love.keyboard.getScancodeFromKey)
  local scancode = named(message.place ~= "" and message.place or message.key, love.keyboard.getKeyFromScancode)
  if scancode == "unknown" and key ~= "unknown" then
    ---@cast key love.KeyConstant
    scancode = love.keyboard.getScancodeFromKey(key)
  end
  if message.down then
    input.press(key, scancode)
  else
    input.release(scancode)
  end
end

function handlers.typed(message)
  input.type(message.text)
end

function handlers.move(message)
  local x, y = input.place()
  if input.pointer.relative then
    -- the mouse only turns: its place stays, and each move says how far it went
    input.move(x, y, message.dx, message.dy)
  else
    input.move(message.x, message.y)
  end
end

function handlers.button(message)
  input.button(message.button, message.down, message.clicks)
end

function handlers.wheel(message)
  love.event.push("wheelmoved", message.x, message.y)
end

function handlers.focus(message)
  if focus ~= message.on then
    focus = message.on
    if not focus then
      input.releaseAll()
    end
    love.event.push("focus", focus)
  end
end

function handlers.over(message)
  if over ~= message.on then
    over = message.on
    love.event.push("mousefocus", over)
  end
end

-- The editor took a frame.
function handlers.shown()
  view.inFlight = math.max(0, view.inFlight - 1)
end

---Takes what the editor says of the panel.
---@param message table
function panel.take(message)
  local handler = handlers[message.what]
  if handler then
    handler(message)
  end
end

-- Tells the editor how the game wants the pointer: its shape, hidden, or locked to the panel, as the mouse only turns something.
local function tellPointer()
  local pointer = input.pointer
  local cursor = pointer.cursor
  -- an image that the game gave the pointer is drawn into the picture, so the panel shows none of its own
  local shape = pointer.visible and not (cursor and cursor.image) and (cursor and cursor.name or "arrow") or "none"
  local now = shape .. (pointer.relative and " relative" or "")
  if now ~= said then
    said = now
    link.send({ type = "pointer", shape = shape, relative = pointer.relative })
  end
end

---Called once in each turn of the loop, before the link is read: waits as a screen's vsync would, and takes a picture of the frame that this
---turn draws, for the editor, while fewer than two are on their way.
function panel.turn()
  if asked.vsync ~= 0 then
    local now = love.timer.getTime()
    if due > now then
      love.timer.sleep(due - now)
    end
    due = math.max(due, now - 1 / RATE) + 1 / RATE
  end
  tellPointer()
  if seen and view.inFlight < link.IN_FLIGHT and love.graphics.isActive() then
    view.inFlight = view.inFlight + 1
    love.graphics.captureScreenshot(function(pixels)
      swapColors(pixels)
      link.sendFrame(view, { type = "window", width = pixels:getWidth(), height = pixels:getHeight() }, pixels)
    end)
  end
end

-- What LÖVE tells of the window, as a game on a screen would have it. A size that the game gives its window is the game's, and the panel shows all of
-- it; fullscreen is the panel.
local function standWindow()
  local w = love.window
  local setMode, updateMode, getMode = w.setMode, w.updateMode, w.getMode
  function w.hasFocus()
    return focus
  end
  function w.hasMouseFocus()
    return over
  end
  function w.isVisible()
    return seen
  end
  function w.getDesktopDimensions()
    return room.width, room.height
  end
  function w.getFullscreenModes()
    return { { width = room.width, height = room.height } }
  end
  function w.getFullscreen()
    return asked.fullscreen, asked.fullscreentype
  end
  function w.setFullscreen(on, kind)
    asked.fullscreen, asked.fullscreentype = on and true or false, kind or asked.fullscreentype
    follows = follows or asked.fullscreen
    fit()
    return true
  end
  function w.getVSync()
    return asked.vsync
  end
  function w.setVSync(vsync)
    asked.vsync = vsync
  end
  function w.getMode()
    local width, height, flags = getMode()
    flags.fullscreen, flags.fullscreentype, flags.vsync = asked.fullscreen, asked.fullscreentype, asked.vsync
    return width, height, flags
  end
  local function change(set, width, height, flags, whole)
    local given = {}
    for name, value in pairs(flags or {}) do
      given[name] = value
    end
    for name in pairs(asked) do
      if given[name] ~= nil then
        asked[name] = given[name]
      elseif whole then
        asked[name] = ({ fullscreen = false, fullscreentype = "desktop", vsync = 1 })[name]
      end
    end
    asked.vsync = asked.vsync == true and 1 or asked.vsync == false and 0 or asked.vsync
    given.fullscreen, given.vsync = false, 0
    if width or asked.fullscreen then
      follows = asked.fullscreen or width == 0 or height == 0
    end
    if not follows and not width then
      width, height = love.graphics.getDimensions()
    elseif follows then
      width, height = room.width, room.height
    end
    local done = set(width, height, given)
    -- on Windows LÖVE may have made the window again, which shows
    window.hide()
    return done
  end
  function w.setMode(width, height, flags)
    return change(setMode, width, height, flags, true)
  end
  function w.updateMode(width, height, flags)
    if type(width) == "table" then
      width, height, flags = nil, nil, width
    end
    return change(updateMode, width, height, flags, false)
  end
end

---Notes what the manifest asks of the window, which the runner takes from LÖVE: called from onlr.conf.
---@param t table what love.conf gets
---@param size string the panel's size, "WIDTHxHEIGHT"
---@param fixed boolean whether the user chose another screen than the game's own window
function panel.conf(t, size, fixed)
  local width, height = size:match("^(%d+)x(%d+)$")
  room.width, room.height, follows = tonumber(width), tonumber(height), not fixed
  local vsync = t.window.vsync
  asked.fullscreen, asked.fullscreentype = t.window.fullscreen and true or false, t.window.fullscreentype or "desktop"
  asked.vsync = vsync == true and 1 or vsync == false and 0 or vsync or 1
  if follows then
    t.window.width = math.max(room.width, t.window.minwidth or 1)
    t.window.height = math.max(room.height, t.window.minheight or 1)
  end
end

---Called from onlr.start.
function panel.start()
  window.hide()
  input.stand()
  if love.window then
    standWindow()
  end
end

return panel
