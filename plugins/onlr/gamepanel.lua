-- The Game panel (DESIGN 13.18): the game plays in it, in a tab beside the node view, unless the Game bar's Window gives it a window of its own.
-- The game's own window, which nobody sees, is as large as the panel; the runner sends each of its frames, and gets the panel's keys and pointer
-- (DESIGN 12.10, runner/panel.lua).

local ecs = require("ecs")
local ui = require("ui")
local draw = require("draw")
local gpu = require("gpu")
local project = require("project")
local fields = require("fields")
local runners = require("runners")

local part = {}

-- The functions of the Game bar, whose keys work while the game has the keyboard too, as the editor has no other way out by a key.
local OWN_KEYS = { ["onlr.play"] = true, ["onlr.playFile"] = true, ["onlr.pause"] = true, ["onlr.step"] = true, ["onlr.stop"] = true }
-- OpenECS's buttons of the mouse in LÖVE's numbers.
local BUTTONS = { 1, 3, 2, 4, 5 }
-- The pointer's shapes, by LÖVE's names, in OpenECS's; a shape that it does not have shows the arrow.
local SHAPES = {
  none = "none", ibeam = "text", hand = "pointer", sizeall = "move", sizewe = "resizeX", sizens = "resizeY", crosshair = "crosshair", no = "notAllowed",
}
-- The panels that share their place with the Game panel in the workspaces without a node view there, whose tab comes back at Stop.
local BEHIND = { "onlr.preview", "onlr.wave" }

---A Game panel.
---@class onlr.editor.GamePanel
---@field panel ecs.Panel
---@field width integer its size, in pixels; 0 before it was drawn
---@field height integer
---@field shown boolean
---@field focus boolean
---@field over boolean whether the pointer is over the game's picture
---@field locked boolean whether the pointer is locked to the panel, as the game asked
---@field at { x: number, y: number, scale: number }? where the picture is in the panel, in pixels
local GamePanel = {}
GamePanel.__index = GamePanel

local panels = {} ---@type table<ecs.Panel, onlr.editor.GamePanel>
-- the one that the game plays in: the last one that the user saw or used
local current ---@type onlr.editor.GamePanel?
-- the game's last frame, and the pointer that the game wants
local picture ---@type any
local width, height = 0, 0
local pointer = { shape = "arrow", relative = false }
local failure ---@type string? why the graphics card did not take a frame
-- the keys that the game holds, each name by its place on the keyboard, and what of a wheel's turn is no whole step yet
local held = {} ---@type table<string, string>
local wheelX, wheelY = 0, 0
-- the last size of a Game panel, and what Play hid, which Stop shows again
local lastWidth, lastHeight = nil, nil ---@type integer?, integer?
local hidden ---@type ecs.Panel?

-- Whether the game that plays, plays in the panel.
local function playing()
  return runners.running.playing and runners.running.panel == true
end

local function redraw()
  for _, each in pairs(panels) do
    if each.shown then
      each.panel:redraw()
    end
  end
end

local function dropPicture()
  if picture then
    picture:free()
    picture = nil
  end
  width, height, failure = 0, 0, nil
end

-- Tells the game something of the panel that it plays in.
local function tell(what, message)
  message = message or {}
  message.type, message.what = "panel", what
  runners.tellGame(message)
end

-- The panel's pointer, as the game wants it while it is over the game.
function GamePanel:setPointer()
  local wanted = self.over and playing() and SHAPES[pointer.shape] or "default"
  if self.panel.cursor ~= wanted then
    self.panel.cursor = wanted
  end
  local lock = playing() and pointer.relative and self.focus
  if lock and not self.locked and self.over then
    self.locked = self.panel:lockPointer() == true
  elseif self.locked and not lock then
    self.panel:unlockPointer()
  end
end

-- The game gets the keys and the typed text while the panel has the focus.
function GamePanel:setKeys()
  self.panel:setTextInput(self.focus and playing())
end

-- Lets go of the keys that the game holds.
local function releaseKeys()
  for place, key in pairs(held) do
    tell("key", { key = key, place = place, down = false })
  end
  held = {}
end

-- Makes a panel the one that the game plays in, or none, as when nobody sees any.
---@param panel onlr.editor.GamePanel?
local function use(panel)
  if current == panel then
    return
  end
  releaseKeys()
  current = panel
  if panel and panel.width > 0 then
    tell("room", { width = panel.width, height = panel.height })
  end
  tell("seen", { on = panel ~= nil })
  tell("focus", { on = panel ~= nil and panel.focus })
end

function GamePanel.create(panel)
  local self = setmetatable({ panel = panel, width = 0, height = 0, shown = false, focus = false, over = false, locked = false }, GamePanel)
  panels[panel] = self
  return self
end

function GamePanel:destroy()
  ui.forget(self.panel)
  panels[self.panel] = nil
  if current == self then
    use(nil)
  end
end

-- What the panel says in place of the game.
local function note()
  if project.folder() == "" then
    return "No project is open."
  elseif runners.loveMissing() then
    return "The game plays once LÖVE is downloaded: the Game bar's button downloads it."
  elseif failure then
    return "The panel cannot show the game: " .. failure
  elseif runners.running.playing then
    return playing() and "The game starts…" or "The game plays in a window of its own, as Window in the Game bar says."
  end
  return project.setting("playWindow") == true and "Play shows the game in a window of its own, as Window in the Game bar says."
    or ecs.key.text("Play shows the game here ({onlr.play}).")
end

function GamePanel:draw(surface)
  if surface.width ~= self.width or surface.height ~= self.height then
    self.width, self.height = surface.width, surface.height
    lastWidth, lastHeight = surface.width, surface.height
    if current == self then
      tell("room", { width = self.width, height = self.height })
    end
  end
  gpu.clear(surface, "background")
  self.at = nil
  if picture and playing() then
    -- a game's own size, or a screen of the Game bar's list, larger than the panel shows whole; a smaller one stays sharp, at its own pixels
    local scale = math.min(1, self.width / width, self.height / height)
    local x, y = math.floor((self.width - width * scale) / 2), math.floor((self.height - height * scale) / 2)
    self.at = { x = x, y = y, scale = scale }
    gpu.image(surface, picture, x / surface.scale, y / surface.scale, width * scale / surface.scale, height * scale / surface.scale)
    return
  end
  local size = fields.textSizes()
  local text = fields.breakText(note(), size, self.width / surface.scale - 24, surface.scale)
  gpu.text(surface, draw.font("ui"), text, 12, 12, size, "textDim")
end

-- The keys of the Game bar's functions, such as "f5" and "shift+f5", read when the panel gets the focus.
local ownKeys = {} ---@type table<string, string>
local function readOwnKeys()
  ownKeys = {}
  for _, binding in ipairs(ecs.key.list()) do
    if binding.active and binding.scope == nil and OWN_KEYS[binding["function"]] then
      ownKeys[binding.key:lower()] = binding["function"]
    end
  end
end

-- A key that the game gets. A plain key runs nothing of the editor's, as in a field; one with Ctrl, Alt or Super comes only when it runs nothing.
function GamePanel:key(event)
  local place = event.place ~= "" and event.place or event.key
  if event.type == "keyUp" then
    if held[place] then
      held[place] = nil
      tell("key", { key = event.key, place = event.place, down = false })
    end
    return
  end
  local own = ownKeys[((event.shift and "shift+" or "") .. event.key):lower()]
  if own and not (event.ctrl or event.alt or event.super) then
    if not held[place] then
      ecs.service.get(own)()
    end
    return
  end
  held[place] = event.key
  tell("key", { key = event.key, place = event.place, down = true })
end

local MODIFIERS = { ctrl = "Ctrl", shift = "Shift", alt = "Alt" }

-- Lets go of a modifier that the event says is not held any more, as its release went to the core, such as that of Alt in Alt+W.
local function syncModifiers(event)
  for name, key in pairs(MODIFIERS) do
    if not event[name] then
      for _, side in ipairs({ "Left ", "Right " }) do
        if held[side .. key] and not (event.type == "keyDown" and event.place == side .. key) then
          tell("key", { key = held[side .. key], place = side .. key, down = false })
          held[side .. key] = nil
        end
      end
    end
  end
end

-- Where a place of the panel is in the game's window, and whether it is in it.
function GamePanel:toGame(x, y)
  local at = self.at
  if not at then
    return 0, 0, false
  end
  local gameX, gameY = (x - at.x) / at.scale, (y - at.y) / at.scale
  return gameX, gameY, gameX >= 0 and gameY >= 0 and gameX < width and gameY < height
end

function GamePanel:pointerEvent(event)
  local kind = event.type
  local x, y, inside = self:toGame(event.x, event.y)
  if inside ~= self.over and not self.locked then
    self.over = inside
    tell("over", { on = inside })
    self:setPointer()
  end
  if self.locked then
    tell("move", { dx = event.moveX or 0, dy = event.moveY or 0, x = x, y = y })
  elseif inside or self.pressed then
    tell("move", { x = x, y = y, dx = event.moveX or 0, dy = event.moveY or 0 })
  end
  local button = BUTTONS[event.button]
  if kind == "pointerDown" and button and (inside or self.locked) then
    self.pressed = (self.pressed or 0) + 1
    tell("button", { button = button, down = true, clicks = event.clicks })
    self:setPointer()
  elseif kind == "pointerUp" and button and self.pressed then
    self.pressed = self.pressed > 1 and self.pressed - 1 or nil
    tell("button", { button = button, down = false, clicks = event.clicks })
  end
end

function GamePanel:wheel(event)
  local x, y = event.scrollX, event.scrollY
  if event.shift and y == 0 then
    -- OpenECS turns a wheel with Shift sideways, which LÖVE does not
    x, y = 0, -x
  end
  -- LÖVE gives whole steps, so a smooth wheel's parts add up to them
  wheelX, wheelY = wheelX + x, wheelY + y
  local stepsX, stepsY = wheelX - math.fmod(wheelX, 1), wheelY - math.fmod(wheelY, 1)
  wheelX, wheelY = wheelX - stepsX, wheelY - stepsY
  if stepsX ~= 0 or stepsY ~= 0 then
    tell("wheel", { x = stepsX, y = stepsY })
  end
end

function GamePanel:event(event)
  local kind = event.type
  if kind == "shown" then
    self.shown = true
    use(self)
  elseif kind == "hidden" then
    self.shown = false
    if current == self then
      use(nil)
    end
  elseif kind == "focused" then
    self.focus = true
    use(self)
    readOwnKeys()
    self:setKeys()
    tell("focus", { on = true })
    self:setPointer()
  elseif kind == "unfocused" then
    self.focus = false
    self:setKeys()
    if current == self then
      releaseKeys()
      tell("focus", { on = false })
    end
    self:setPointer()
  elseif kind == "pointerUnlocked" then
    self.locked = false
  elseif kind == "pointerLeave" then
    self.pressed = nil
    if self.over then
      self.over = false
      tell("over", { on = false })
    end
  elseif current == self and playing() then
    syncModifiers(event)
    if kind == "keyDown" or kind == "keyUp" then
      self:key(event)
    elseif kind == "text" then
      tell("typed", { text = event.text })
    elseif kind == "pointerDown" or kind == "pointerMove" or kind == "pointerUp" then
      self:pointerEvent(event)
    elseif kind == "wheel" and self.over then
      self:wheel(event)
    end
  end
end

-- what a test reads of the panel, which no session keeps (OpenECS DESIGN 4.1): the game's picture and where it is, or what the panel says instead
function GamePanel:testState()
  local shows = picture ~= nil and playing()
  return { width = shows and width or 0, height = shows and height or 0, at = self.at, note = not shows and note() or nil, locked = self.locked,
    cursor = self.panel.cursor, focus = self.focus }
end

ecs.panel.registerType({
  name = "gameview",
  title = "Game",
  category = "Node",
  open = "onlr.showGamePanel",
  surface = "gpu",
  redrawOn = { "onlr.opened", "onlr.closed", "onlr.state", "onlr.settings" },
  create = GamePanel.create,
  draw = GamePanel.draw,
  event = GamePanel.event,
  testState = GamePanel.testState,
  destroy = GamePanel.destroy,
})

-- What the game sends

-- The game is there: it hears what the panel is now, which changed since it was started.
function runners.onGameReady()
  if current then
    tell("room", { width = current.width, height = current.height })
    tell("focus", { on = current.focus })
  end
  tell("seen", { on = current ~= nil })
end

function runners.onWindow(message, block, size)
  if not block or type(message.width) ~= "number" or type(message.height) ~= "number" or size ~= message.width * message.height * 4 then
    return
  end
  if picture and (width ~= message.width or height ~= message.height) then
    picture:free()
    picture = nil
  end
  local why
  if picture then
    _, why = picture:update(block)
  else
    picture, why = gpu.texture(message.width, message.height, block)
  end
  width, height = message.width, message.height
  failure = why ~= "" and why or nil
  redraw()
end

function runners.onPointer(message)
  pointer.shape, pointer.relative = message.shape, message.relative == true
  if current then
    current:setPointer()
  end
end

-- Play and Stop

-- Whether a panel is seen: its place has no window while it is a tab behind another.
local function isSeen(panel)
  return panel.place.windowWidth > 0
end

---Whether Play shows the game in a window of its own, as the Game bar's Window says.
---@return boolean
function part.inWindow()
  return project.setting("playWindow") == true
end

---The size that the game gets in the panel, in pixels: the shown panel's, or the one that it will have in front of the node view.
---@param viewWidth number? the size of this workspace's node view, which shares its place with the panel
---@param viewHeight number?
---@return integer width
---@return integer height
function part.size(viewWidth, viewHeight)
  local window = project.windowSize()
  if current and current.width > 0 then
    return current.width, current.height
  end
  return math.max(1, math.floor(viewWidth or lastWidth or window.width)), math.max(1, math.floor(viewHeight or lastHeight or window.height))
end

---Brings the Game panel of the shown workspace to the front, or opens one beside its node view, and gives it the focus, as Play does.
---@param behind ecs.Panel? the node view that the workspace shows
function part.bringUp(behind)
  local here = ecs.workspace.getCurrent()
  local panel = ecs.layout.findByType("onlr.gameview")
  for _, typeName in ipairs(BEHIND) do
    local other = ecs.layout.findByType(typeName)
    if not behind and other and other.workspace == here and isSeen(other) then
      behind = other
    end
  end
  if panel and panel.workspace == here then
    if not isSeen(panel) then
      hidden = behind
    end
    ecs.layout.focus(panel)
    return
  end
  local made, message = ecs.layout.open("onlr.gameview", nil, behind, behind and "center" or nil)
  if made then
    hidden = behind
    ecs.layout.focus(made)
  else
    require("console").add(message or "The Game panel cannot open.", "warn", nil, "onlr")
  end
end

-- At the game's end, the panel that Play hid comes back, unless the user went elsewhere.
local function goBack()
  local behind = hidden
  hidden = nil
  if not behind or not current or behind.workspace ~= ecs.workspace.getCurrent() or isSeen(behind) then
    return
  end
  local focus = ecs.layout.getFocus()
  ecs.layout.focus(behind)
  if focus and focus ~= current.panel then
    ecs.layout.focus(focus)
  end
end

local wasPlaying = false
ecs.event.subscribe("onlr.state", function()
  local now = playing()
  if now and not wasPlaying then
    dropPicture()
  end
  if now ~= wasPlaying then
    wasPlaying = now
    held = {}
    pointer.shape, pointer.relative = "arrow", false
    for _, each in pairs(panels) do
      each.pressed = nil
      each:setKeys()
      each:setPointer()
    end
    if not now then
      dropPicture()
      goBack()
    end
  end
end)

part.functions = {
  showGamePanel = { sig = "void()", doc = "Show the Game panel, where the game plays", fn = function()
    local panel, message = ecs.layout.openOrFocus("onlr.gameview")
    if not panel then
      require("console").add(message or "The Game panel cannot open.", "warn", nil, "onlr")
    end
  end },
}

return part
