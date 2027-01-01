-- The screens that the game is tried on (DESIGN 12.1): the sizes that the Game bar and the Screens panel offer, and the one that the user
-- chose in either, which the project's editor settings keep. Play gives the game's window that size, and every node view draws the game's
-- frame for it, with what stands at its sides, so one choice holds for all.

local ecs = require("ecs")
local project = require("project")

local screens = {}

---What a phone hides of its screen, and how much of it (runner/phones.lua), which the runners draw over the game, and a node view over its frame.
---@type onlr.phones
screens.phones = assert(loadfile(ecs.plugin.folder .. "runner/phones.lua"))()

---A screen that the game may get.
---@class onlr.editor.Screen
---@field key string what the setting playSize keeps, such as "390x844", or "manifest" for the manifest's own window, for which it keeps nothing
---@field label string its size and what it is: "game" for the manifest's own window
---@field width number
---@field height number
---@field phone boolean? whether it is a phone's, so what the phone hides of it shows

-- The sizes to try a game on beside the manifest's window, each led by its size, which the Game bar's narrow dropdown shows first (DESIGN 13.1).
-- Those of a phone are in runner/phones.lua too.
local SIZES = {
  { width = 1920, height = 1080 },
  { width = 1280, height = 720 },
  { width = 360, height = 800, what = "phone" },
  { width = 390, height = 844, what = "phone" },
  { width = 800, height = 360, what = "phone" },
  { width = 768, height = 1024, what = "tablet" },
}

---The screens to choose from, the manifest's window first. A size of SIZES that is the manifest's too is not in it twice.
---@return onlr.editor.Screen[]
function screens.list()
  local window = project.windowSize()
  local function labelOf(width, height, what)
    return ("%d×%d%s"):format(width, height, what and " " .. what or "")
  end
  local list = { { key = "manifest", label = labelOf(window.width, window.height, "game"), width = window.width, height = window.height } }
  for _, size in ipairs(SIZES) do
    local phone = size.what == "phone" or nil
    if phone or size.width ~= window.width or size.height ~= window.height then
      list[#list + 1] = { key = ("%dx%d"):format(size.width, size.height), label = labelOf(size.width, size.height, size.what), width = size.width,
        height = size.height, phone = phone }
    end
  end
  return list
end

---The chosen one's place in a list of screens.list: the manifest's, unless the user chose another that the list has.
---@param list onlr.editor.Screen[]
---@return integer
function screens.index(list)
  local chosen = project.setting("playSize")
  for i, screen in ipairs(list) do
    if screen.key == chosen then
      return i
    end
  end
  return 1
end

---Whether the Game bar's Turn is on, which puts the chosen screen on its side (DESIGN 14.3).
---@return boolean
function screens.turned()
  return project.setting("playTurned") == true
end

---A screen on its side, as Turn puts it.
---@param screen onlr.editor.Screen
---@return onlr.editor.Screen
function screens.turn(screen)
  return { key = screen.key, label = screen.label, width = screen.height, height = screen.width, phone = screen.phone }
end

---The screen that the game gets, on its side when Turn is on.
---@return onlr.editor.Screen
function screens.chosen()
  local list = screens.list()
  local screen = list[screens.index(list)]
  return screens.turned() and screens.turn(screen) or screen
end

---Chooses a screen by its key.
---@param key string
function screens.choose(key)
  project.setSetting("playSize", key ~= "manifest" and key or nil)
end

---Puts the chosen screen on its side, or upright again.
---@param on boolean
function screens.setTurned(on)
  project.setSetting("playTurned", on or nil)
end

---The part of the game's screen that a phone leaves free, which an onlr.anchor on the screen keeps to (DESIGN 10): all of it without a phone.
---@param screen { width: number, height: number, window: { width: number, height: number }, phone: { x: number, y: number, scaleX: number, scaleY: number }? } the game's screen, as the preview tells a node view
---@return number[] area x, y, width and height, in the game's units
function screens.free(screen)
  local on, window = screen.phone, screen.window
  local of = on and screens.phones.of(window.width, window.height)
  if not on or not of then
    return { 0, 0, screen.width, screen.height }
  end
  local left, top, right, bottom = screens.phones.insets(of, window.width, window.height)
  local x, y = math.max(0, on.x + left * on.scaleX), math.max(0, on.y + top * on.scaleY)
  return { x, y, math.min(screen.width, on.x + (window.width - right) * on.scaleX) - x, math.min(screen.height, on.y + (window.height - bottom) * on.scaleY) - y }
end

return screens
