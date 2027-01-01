-- The game's screen in the preview, which runs no game (DESIGN 12.3): the window that the editor says the game gets, such as a phone's, and the
-- size that the top node's onlr.screen gives the game there; and the pictures of that screen as Play would start it with a node file, the
-- one beside a node view's frames while a camera is among its chosen nodes, and those of a Screens panel, each of another window.
---@diagnostic disable: invisible -- it reads the fields of the nodes that a script does not see, as the engine does

local part = ...
local link = part("link")
local treeview = part("treeview")
local phones = part("phones")
local phone = part("phone")

local onlr = require("onlr")
local data = require("onlr.library.data")
local life = require("onlr.library.life")
local build = require("onlr.library.build")
local window = require("onlr.library.window")

local gamescreen = {}

---A window that the game may get.
---@class onlr.GameWindow
---@field width number
---@field height number
---@field phone onlr.Phone? the phone whose screen it is

---The picture of the game's screen beside a view's frames, while a camera is among the view's chosen nodes (DESIGN 12.3, 13.3): what a
---game that starts with the view's node file shows first, as far as the node view knows. treeview.draw takes it as a view of its own.
---@class onlr.CameraPicture
---@field game true
---@field most { width: integer, height: integer } the most pixels that it may take, as the editor has room for
---@field x number 0, the screen's corner
---@field y number 0
---@field zoom number
---@field width integer
---@field height integer
---@field overlays table no marks
---@field dirty boolean it must be drawn again: the nodes, the choice or the room changed, not the view's place
---@field shown boolean? the editor has one
---@field inFlight integer how many of its frames the editor has not taken yet
---@field memory onlr.memory.region?
---@field slot integer?
---@field canvas love.Canvas?
---@field swapped love.Canvas?
---@field keepOrder boolean
---@field orders table?

---One of the pictures of a Screens panel's frame: a whole window, with the bars beside a game that an onlr.screen scales into it, and what a
---phone hides (DESIGN 12.3, 13.16).
---@class onlr.WindowPicture
---@field key string what the editor knows it by
---@field x integer where it is in the frame, in pixels
---@field y integer
---@field width integer
---@field height integer
---@field window onlr.GameWindow
---@field shot table the game's screen as treeview.render draws it, a view of its own

-- The pictures of a Screens panel are drawn so many times a second at most.
local PICTURES_RATE = 15
-- How often a picture is drawn again while a layout still moves nodes in it: the same nodes stand in each window by turns, and a layout that
-- holds others finds its size a draw later.
local SETTLE = 4

---The views of the preview, by their numbers, which it gives.
---@type table<integer, onlr.View>
gamescreen.views = {}

-- The window that the node views show, as the editor said it; LÖVE's own, which has the manifest's size, until then.
local shown ---@type onlr.GameWindow?
-- The top node's onlr.screen, which the preview never enables, kept for the size that it gives the game (DESIGN 11.10).
local topScreen ---@type onlr.screen?
-- The top node with all under it, around the nodes of the pictures, such as a score that every level shows (DESIGN 12.3): made for the
-- first picture, false when it does not load, and let go when no view has a picture, or when its files change.
local topPath ---@type string?
local topTree ---@type onlr.Node|false|nil

-- What the engine asks of the top node's onlr.screen in the preview. It has no node, so the size holds for each node of a view, which has no
-- top node above it there (onlr.setScreenSize).
local standing = {
  getSafeArea = function()
    return assert(topScreen):getSafeArea()
  end,
  _place = function()
    return assert(topScreen):_place()
  end,
}

-- Makes a window the one that the game gets, so what asks the engine for the screen's size or its safe area gets that window's: a camera's frame
-- shows what the camera shows there, and an onlr.anchor stands at its side (DESIGN 10).
---@param to onlr.GameWindow?
local function use(to)
  if to then
    local left, top, right, bottom = 0, 0, 0, 0
    if to.phone then
      left, top, right, bottom = phones.insets(to.phone, to.width, to.height)
    end
    window.as = { width = to.width, height = to.height, left = left, top = top, right = right, bottom = bottom }
  else
    window.as = nil
  end
  if topScreen then
    local width, height = topScreen:getGameSize()
    onlr.setScreenSize(width, height, standing)
  else
    onlr.setScreenSize(nil, nil)
  end
end

---@param message { width: number, height: number, phone: boolean? }
---@return onlr.GameWindow
local function windowOf(message)
  return { width = message.width, height = message.height, phone = message.phone and phones.of(message.width, message.height) or nil }
end

---Sets the window that the node views show (DESIGN 12.1).
---@param message { width: number, height: number, phone: boolean? }
function gamescreen.setWindow(message)
  shown = windowOf(message)
  use(shown)
end

---The game's screen in the window that the node views show, as their frames tell the editor.
---@return onlr.GameScreen
function gamescreen.screen()
  return treeview.screenOf(shown and shown.phone)
end

-- The top node

local function dropTop()
  if topTree then
    life.finish(topTree, data)
  end
  topTree = nil
end

-- Lets go of the top node around the pictures when no view has one.
local function letGo()
  for _, view in pairs(gamescreen.views) do
    if view.camera or view.pictures then
      return
    end
  end
  dropTop()
end

---Sets the top node's file and its onlr.screen, or neither for a game without one.
---@param path string?
---@param screen onlr.screen?
function gamescreen.setTop(path, screen)
  dropTop()
  topPath, topScreen = path, screen
  use(shown)
end

-- The top node around a view's nodes, or nil for a game without one, and for a view of the top node itself.
local function topOf(view)
  if not topPath or view.path == topPath then
    return nil
  end
  if topTree == nil then
    local ok, root = pcall(build.file, topPath, true)
    topTree = ok and root or false
    for _, entry in ipairs(topTree and treeview.ordered(topTree) or {}) do
      treeview.loadEditor(entry.node)
    end
  end
  return topTree or nil
end

-- Calls draw with the game's tree (DESIGN 5): the top node's, with a view's nodes as its last child while it draws.
---@param view onlr.View
---@param draw fun(root: onlr.Node)
local function withTop(view, draw)
  local root, top = assert(view.root), topOf(view)
  if top then
    root._parent = top
    top._children[#top._children + 1] = root
  end
  draw(top or root)
  if top then
    root._parent = nil
    top._children[#top._children] = nil
  end
end

local function never()
  return false
end

-- The picture of a chosen camera

-- Whether a camera that a game would start with is among a view's chosen nodes: it is on, and its node and those above it are active.
local function cameraChosen(view)
  for path in pairs(view.chosen) do
    local node = view.scope and view.scope.nodes[path]
    for _, r in ipairs(node and node._records or {}) do
      if r.enabled and r.type.name == "onlr.camera.view" then
        local above = node
        while above and above._active do
          above = above._parent
        end
        if not above then
          return true
        end
      end
    end
  end
  return false
end

---Draws the picture of the game's screen of a view, and sends it, or tells the editor that there is none (DESIGN 12.3): the game's tree
---through the cameras, with every node that the user hid in the node view, and none of what only the editor shows.
---@param view onlr.View
function gamescreen.drawCamera(view)
  local camera = assert(view.camera)
  camera.dirty = false
  if not view.root or not cameraChosen(view) then
    if camera.shown then
      camera.shown = false
      link.send({ type = "camera", view = view.id, path = view.path })
    end
    return
  end
  -- the game's screen, as large as the room lets it be
  local width, height = onlr.getScreenSize()
  camera.zoom = math.min(camera.most.width / width, camera.most.height / height)
  camera.width = math.max(1, math.floor(width * camera.zoom + 0.5))
  camera.height = math.max(1, math.floor(height * camera.zoom + 0.5))
  local ok, pixels, failed
  withTop(view, function(root)
    ok, pixels, failed = treeview.guarded(treeview.draw, camera, root, nil, never)
  end)
  if not ok or not pixels then
    return
  end
  camera.shown = true
  camera.inFlight = camera.inFlight + 1
  link.sendFrame(camera, { type = "camera", view = view.id, path = view.path, width = camera.width, height = camera.height }, pixels)
  if failed then
    -- a node that failed only here, as in a camera, shows so in the view
    view.boundsDue = true
  end
end

---Lets go of a view's picture of the game's screen.
---@param view onlr.View
function gamescreen.dropCamera(view)
  if view.camera then
    link.dropMemory(view.camera)
    view.camera = nil
  end
  letGo()
end

---Gives a view the room for its picture of the game's screen that the editor has, or takes the picture away when there is none, as with
---the node view's Marks off (DESIGN 13.3).
---@param view onlr.View
---@param most { width: integer, height: integer }?
function gamescreen.setCamera(view, most)
  local camera = view.camera
  if not most then
    if camera and camera.shown then
      link.send({ type = "camera", view = view.id, path = view.path })
    end
    gamescreen.dropCamera(view)
    return
  end
  if not camera then
    camera = { game = true, x = 0, y = 0, zoom = 1, width = 0, height = 0, overlays = { marks = false }, keepOrder = true, inFlight = 0,
      dirty = true, most = most }
    view.camera = camera
  end
  camera.dirty = camera.dirty or camera.most.width ~= most.width or camera.most.height ~= most.height
  camera.most = most
end

-- The pictures of a Screens panel

---Sets the pictures that a Screens panel's view draws into its frames, as the editor laid them out, or none for a node view's.
---@param view onlr.View
---@param list { key: string, x: integer, y: integer, width: integer, height: integer, window: { width: number, height: number, phone: boolean? } }[]?
function gamescreen.setPictures(view, list)
  if not list then
    return
  end
  local before = {}
  for _, picture in ipairs(view.pictures or {}) do
    before[picture.key] = picture.shot
  end
  view.pictures, view.nextPicture = {}, nil
  for i, asked in ipairs(list) do
    view.pictures[i] = {
      key = asked.key, x = asked.x, y = asked.y, width = asked.width, height = asked.height, window = windowOf(asked.window),
      -- the canvas that it drew into before, while it has that size
      shot = before[asked.key] or { game = true, x = 0, y = 0, overlays = { marks = false }, keepOrder = true },
    }
  end
end

-- Draws a window into a frame's canvas: the game's screen, where an onlr.screen puts it, its bars, and what a phone hides.
---@param view onlr.View
---@param picture onlr.WindowPicture
---@param root onlr.Node
local function drawWindow(view, picture, root)
  local to, shot = picture.window, picture.shot
  use(to)
  local width, height = onlr.getScreenSize()
  local x, y, sx, sy = 0, 0, 1, 1
  if topScreen then
    x, y, sx, sy = topScreen:_place()
  end
  -- the frame's pixels for each of the window's, and the game's screen in the picture, on whole pixels, so no line of the bars' colour is left
  -- between them
  local kx, ky = picture.width / to.width, picture.height / to.height
  local left, top = math.floor(x * kx + 0.5), math.floor(y * ky + 0.5)
  local right, bottom = math.floor((x + width * sx) * kx + 0.5), math.floor((y + height * sy) * ky + 0.5)
  local ok = right > left and bottom > top
  if ok then
    shot.zoom = (right - left) / width
    -- down to a whole pixel, as a row that the game's screen fills in part shows the background under it
    shot.width, shot.height = right - left, math.max(1, math.floor(height * shot.zoom + 0.001))
    -- every picture draws the same nodes, in the same order
    shot.orders = view.orders
    for _ = 1, SETTLE do
      ok = treeview.guarded(treeview.render, shot, root, nil, never)
      if not ok or not shot.arranged then
        break
      end
    end
    view.orders = shot.orders
  end
  local g = love.graphics
  g.push("all")
  g.reset()
  g.setCanvas({ view.canvas, stencil = true })
  g.setScissor(picture.x, picture.y, picture.width, picture.height)
  g.setColor(topScreen and topScreen.borderColor or { 0, 0, 0 })
  g.rectangle("fill", picture.x, picture.y, picture.width, picture.height)
  if ok then
    local canvas = shot.canvas
    g.setColor(1, 1, 1)
    g.setBlendMode("alpha", "premultiplied")
    g.draw(canvas, picture.x + left, picture.y + top, 0, (right - left) / canvas:getWidth(), (bottom - top) / canvas:getHeight())
    g.setBlendMode("alpha")
  end
  if to.phone then
    g.translate(picture.x, picture.y)
    g.scale(kx, ky)
    phone.draw(to.phone, to.width, to.height, true)
  end
  g.pop()
end

---Whether a view's pictures are to be drawn now: some are left of those that a frame has, or a frame is due.
---@param view onlr.View
---@param now number
---@return boolean
function gamescreen.picturesDue(view, now)
  return view.nextPicture ~= nil or view.dirty and now >= (view.picturesAt or 0)
end

---Draws the next of a Screens panel's pictures into its frame, and sends the frame once it has them all (DESIGN 12.3): one at a time, so the
---node views draw in between, and a drag in a large node file stays smooth. When the node file does not load, the frame has no pixels; its node
---view says why.
---@param view onlr.View
---@param now number
function gamescreen.drawPictures(view, now)
  local pictures = assert(view.pictures)
  if not view.nextPicture then
    view.nextPicture, view.dirty = 1, false
    view.picturesAt = now + 1 / PICTURES_RATE
  end
  local w, h = view.width, view.height
  if not view.root or w < 1 or h < 1 then
    view.nextPicture = nil
    link.send({ type = "frame", view = view.id, path = view.path })
    return
  end
  if not view.canvas or view.canvas:getWidth() ~= w or view.canvas:getHeight() ~= h then
    view.canvas, view.swapped = treeview.canvas(w, h), treeview.canvas(w, h)
  end
  local picture = pictures[view.nextPicture]
  if picture then
    withTop(view, function(root)
      drawWindow(view, picture, root)
    end)
    use(shown)
    view.nextPicture = view.nextPicture + 1
  end
  if view.nextPicture <= #pictures then
    return
  end
  view.nextPicture = nil
  local places = {}
  for i, each in ipairs(pictures) do
    places[i] = { key = each.key, x = each.x, y = each.y, width = each.width, height = each.height }
  end
  view.inFlight = view.inFlight + 1
  link.sendFrame(view, { type = "frame", view = view.id, path = view.path, width = w, height = h, pictures = places },
    treeview.swapped(view.canvas, view.swapped))
end

---Lets go of what a closed view had of the pictures.
---@param view onlr.View
function gamescreen.close(view)
  view.pictures, view.nextPicture = nil, nil
  gamescreen.dropCamera(view)
end

return gamescreen
