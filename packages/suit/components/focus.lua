-- The component type suit.focus: the arrow keys and a gamepad move between the widgets on its node and under it, and Enter, Space or A
-- clicks the one that they chose, which shows as hovered (DESIGN 11.13). So a menu needs no pointer, and a button beside a running game,
-- which is under no suit.focus, takes no key from the player.
local onlr = require("onlr")
local scroll = require("suit.scroll")
local widget = require("suit.widget")

---Moves between the widgets under its node by the keys or a gamepad.
---@class suit.focus : onlr.Component
---@field first onlr.Node?
---@field wrap boolean
---@field _at suit.widget? the widget that it chose last, which shows while the player uses the keys
---@field _held string? the direction that a key, a button or the stick holds
---@field _still (fun(): boolean)? whether it holds it still
---@field _wait number? the seconds until it goes on
---@field _stick string? where the stick points, as its last event said
local Focus = {}

Focus.description = "Lets the arrow keys and a gamepad move between the buttons under this node. Enter, Space or A clicks the chosen one."

Focus.first = onlr.property.node({ description = "The button that is chosen when the menu opens. None is the first one" })
Focus.wrap = onlr.property.bool(true, { description = "Go on from the last button to the first, and back" })

-- Those that run, the last one to start last: it has the keys, so a dialog that opens over a menu takes them, and gives them back.
---@type suit.focus[]
local running = {}

-- Whether the player uses the keys or a gamepad, which show what they chose, and not the pointer. On a phone they come first when used.
---@type boolean?
local byKeys = nil
-- How far the pointer moved since the last key, in pixels, and how far it must before it takes over, as a mouse on a desk trembles.
local moved, MOVES = 0, 5

-- How long a direction is held before it goes on by itself, and how long each further step takes, in seconds.
local DELAY, AGAIN = 0.4, 0.12

-- How far the stick goes to point, and how far back to point no more, from 0 to 1.
local POINTS, RESTS = 0.6, 0.4

local KEYS = { up = "up", down = "down", left = "left", right = "right" }
local PRESSES = { ["return"] = true, kpenter = true, space = true }
local PAD = { dpup = "up", dpdown = "down", dpleft = "left", dpright = "right" }

-- The one that has the keys: the last that started, of those that are not paused.
local function current()
  for i = #running, 1, -1 do
    if not running[i].node:isPaused() then
      return running[i]
    end
  end
end

-- Calls fn with each widget on a node and under it that keys can choose, in the tree's order, until it returns something, which it gives.
-- Those under another suit.focus are that one's.
---@param node onlr.Node
---@param own boolean the node is the suit.focus's own
---@param fn fun(w: suit.widget): any
local function each(node, own, fn)
  if not node:isActive() or node:isDestroyed() then
    return nil
  end
  local parts = rawget(node.components, "suit")
  if parts then
    local other = rawget(parts, "focus")
    if other and not own and other:isEnabled() then
      return nil
    end
    local names = {}
    for name, c in pairs(parts) do
      if type(c) == "table" and c._isSuitWidget and not c._skipped and widget.runs(c) then
        names[#names + 1] = name
      end
    end
    table.sort(names)
    for _, name in ipairs(names) do
      local found = fn(parts[name])
      if found then
        return found
      end
    end
  end
  for _, child in ipairs(node:getChildren()) do
    local found = each(child, false, fn)
    if found then
      return found
    end
  end
end

-- The widget that it has chosen: the last one, if it is there still, else the first. A paused menu keeps the one it had.
---@param self suit.focus
---@return suit.widget?
local function chosenOf(self)
  local at, first = self._at, self.first
  if at and self.node:isPaused() then
    return at
  end
  local one, started
  local found = each(self.node, true, function(w)
    one = one or w
    started = started or (w.node == first and w or nil)
    return w == at and w or nil
  end)
  self._at = found or started or one
  return self._at
end

-- Shows what the one that has the keys chose, or nothing while the player uses the pointer. A list that holds it scrolls to it.
local function show()
  local focus = current()
  local chosen = byKeys and focus and chosenOf(focus) or nil
  if chosen and chosen ~= widget.chosen then
    scroll.reveal(chosen.node)
  end
  widget.chosen = chosen
end

-- A widget's rectangle in the world: its left, top, right and bottom.
---@param w suit.widget
---@return number[]
local function boxOf(w)
  local x, y, width, height = widget.measure(w)
  if not (x and y and width and height) then
    x, y, width, height = 0, 0, 0, 0
  end
  local box = { math.huge, math.huge, -math.huge, -math.huge }
  for i = 0, 3 do
    local px, py = w.node:toWorld(x + (i % 2) * width, y + math.floor(i / 2) * height)
    box[1], box[2] = math.min(box[1], px), math.min(box[2], py)
    box[3], box[4] = math.max(box[3], px), math.max(box[4], py)
  end
  return box
end

-- How far one box is from another in a direction, and how far beside its way it stands; nil for one that is not in that direction: its
-- near side must be past the other's middle, and its far side past the other's.
---@param from number[]
---@param to number[]
---@param direction string
---@return number? ahead, number beside
local function way(from, to, direction)
  local axis = (direction == "left" or direction == "right") and 1 or 2
  local near, far, edge, middle = to[axis], to[axis + 2], from[axis + 2], (from[axis] + from[axis + 2]) / 2
  if direction == "left" or direction == "up" then
    near, far, edge, middle = -far, -near, -from[axis], -middle
  end
  if near <= middle or far <= edge then
    return nil, 0
  end
  local across = 3 - axis
  local apart = math.max(0, to[across] - from[across + 2], from[across] - to[across + 2])
  local middles = math.abs(to[across] + to[across + 2] - from[across] - from[across + 2]) / 2
  return math.max(0, near - edge), apart * 2 + middles / 100
end

local OPPOSITE = { left = "right", right = "left", up = "down", down = "up" }

-- The nearest widget in a direction, or with wrap the farthest one the other way, or nil.
---@param self suit.focus
---@param at suit.widget
---@param direction string
---@param wrap boolean
---@return suit.widget?
local function nextTo(self, at, direction, wrap)
  local from = boxOf(at)
  local nearest, farthest
  local near, far = math.huge, math.huge
  each(self.node, true, function(w)
    if w == at then
      return
    end
    local to = boxOf(w)
    local ahead, beside = way(from, to, direction)
    if ahead and ahead + beside < near then
      nearest, near = w, ahead + beside
    end
    local back, off = way(from, to, OPPOSITE[direction])
    if back and off - back < far then
      farthest, far = w, off - back
    end
  end)
  return nearest or wrap and farthest or nil
end

-- A key came while the player used the pointer: what the keys chose shows from now on, and starts from the widget under the pointer, or
-- from the field that is typed into. Says whether it was seen before the key, so a first key only shows it.
---@param self suit.focus
---@return boolean
local function take(self)
  local seen = byKeys
  byKeys, moved = true, 0
  if not seen then
    local typing = widget.typing
    local over = each(self.node, true, function(w)
      return (w == typing or not typing and w:isHovered()) and w or nil
    end)
    self._at, seen = over or self._at, over ~= nil
  end
  show()
  return seen and widget.chosen ~= nil
end

-- One step in a direction: a slider's own, or to the next widget. A held key does not go round.
---@param self suit.focus
---@param direction string
---@param again boolean
local function go(self, direction, again)
  if love.mouse.isDown(1) or not take(self) then
    return
  end
  local at = widget.chosen --[[@as suit.widget]]
  if widget.typing ~= at and at._move and at:_move(direction) then
    return
  end
  local to = nextTo(self, at, direction, self.wrap and not again)
  if to then
    widget.core:releaseKeyboardFocus()
    self._at = to
    show()
    self.node:send("focused", to.node)
  end
end

---Goes to the next button in a direction, or moves the chosen slider by a step, as an arrow key does. The first call after the pointer
---moved only shows what is chosen.
---@param direction "left"|"right"|"up"|"down"
function Focus:move(direction)
  if not OPPOSITE[direction] then
    error(('suit.focus:move takes "left", "right", "up" or "down", not %s'):format(tostring(direction)), 2)
  end
  go(self, direction, false)
end

---Clicks the chosen button, as Enter does, checks a checkbox, or lets the keyboard type into a field.
function Focus:press()
  if love.mouse.isDown(1) or not take(self) then
    return
  end
  local at = widget.chosen --[[@as suit.widget]]
  if not at._move then
    widget.pressed = at
  end
end

---The node of the button that the keys chose.
---@return onlr.Node? node nil when there is none
function Focus:getFocused()
  local at = chosenOf(self)
  return at and at.node
end

---Chooses the button on a node, for the keys to go on from.
---@param node onlr.Node
function Focus:setFocused(node)
  local w = each(self.node, true, function(w)
    return w.node == node and w or nil
  end)
  if not w then
    error(("suit.focus on %s: %s has no widget under it that can be chosen"):format(tostring(self.node.name), tostring(node and node.name)), 2)
  end
  self._at = w
  show()
end

-- Where a gamepad's left stick points, or nil.
---@param joystick love.Joystick
---@param was string? where it pointed
---@return string?
local function pointsTo(joystick, was)
  local x, y = joystick:getGamepadAxis("leftx"), joystick:getGamepadAxis("lefty")
  if math.max(math.abs(x), math.abs(y)) < (was and RESTS or POINTS) then
    return nil
  elseif math.abs(x) > math.abs(y) then
    return x < 0 and "left" or "right"
  end
  return y < 0 and "up" or "down"
end

-- A direction that a key, a button or the stick begins to hold: one step at once, and more while it is held.
---@param self suit.focus
---@param direction string
---@param still fun(): boolean
local function hold(self, direction, still)
  self._held, self._still, self._wait = direction, still, DELAY
  go(self, direction, false)
end

function Focus:enable()
  if byKeys == nil then
    local os = love.system.getOS()
    byKeys = os ~= "Android" and os ~= "iOS"
  end
  running[#running + 1] = self
  self._at, self._held, self._stick = nil, nil, nil
  -- a stick that walks as the menu opens moves nothing in it until it is let go
  for _, joystick in ipairs(love.joystick and love.joystick.getJoysticks() or {}) do
    self._stick = self._stick or joystick:isGamepad() and pointsTo(joystick) or nil
  end
  show()
end

function Focus:disable()
  for i = #running, 1, -1 do
    if running[i] == self then
      table.remove(running, i)
    end
  end
  show()
end

Focus.nodePaused = show
Focus.nodeResumed = show

function Focus:update(dt)
  if current() ~= self then
    self._held = nil
    return
  end
  show()
  if self._held and not (self._still and self._still()) then
    self._held = nil
  elseif self._held then
    self._wait = (self._wait or 0) - dt
    if self._wait <= 0 then
      self._wait = self._wait + AGAIN
      go(self, self._held, true)
    end
  end
end

function Focus:keypressed(key, _, isrepeat)
  if isrepeat or current() ~= self then
    return
  end
  local direction = KEYS[key]
  -- a field that is typed into takes the keys that it knows: the arrows along its text, Space and Enter
  if widget.typing and widget.runs(widget.typing) and direction ~= "up" and direction ~= "down" then
    return
  elseif direction then
    hold(self, direction, function()
      return love.keyboard.isDown(key)
    end)
  elseif PRESSES[key] then
    self:press()
  end
end

function Focus:gamepadpressed(joystick, button)
  if current() ~= self then
    return
  elseif PAD[button] then
    hold(self, PAD[button], function()
      return joystick:isConnected() and joystick:isGamepadDown(button)
    end)
  elseif button == "a" then
    self:press()
  end
end

function Focus:gamepadaxis(joystick, axis)
  if axis ~= "leftx" and axis ~= "lefty" or current() ~= self then
    return
  end
  local was = self._stick
  local direction = pointsTo(joystick, was)
  self._stick = direction
  if direction and direction ~= was then
    hold(self, direction, function()
      return joystick:isConnected() and pointsTo(joystick, direction) == direction
    end)
  end
end

-- The pointer takes over when the player moves it or presses its button.
function Focus:mousemoved(_, _, dx, dy)
  moved = moved + math.abs(dx) + math.abs(dy)
  if byKeys and moved > MOVES then
    byKeys = false
    show()
  end
end

function Focus:mousepressed()
  if byKeys then
    byKeys = false
    show()
  end
end

return Focus
