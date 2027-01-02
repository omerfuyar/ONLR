-- The preview's pictures of ira-shaders (DESIGN 12.2, 13.9): the Preview panel's, the shader on a picture at the panel's size, and a
-- graph panel's, a small picture of each block's value. The graph is read as the editor holds it (data.texts), so a change shows
-- before it is saved. A graph that does not build keeps its last pictures, and the error names its block.

local part = ...
local link = part("link")
local treeview = part("treeview")

local graph = require("onlr.library.graph")
local shaders = require("onlr.library.shader")
local data = require("onlr.library.data")

local shaderview = {}

-- How often a picture whose shader uses time is drawn again, a second: the Preview panel's as a node view's moving nodes
-- (DESIGN 6.5), and the blocks' less often, as there are many.
local RATES = { shader = 30, blocks = 10 }

---A picture that the editor asked for.
---@class onlr.ShaderView
---@field id integer the editor's number for it
---@field kind "shader"|"blocks" the Preview panel's, or a graph panel's blocks'
---@field path string the ira-shader
---@field image string? the picture that the shader draws on, a path of the project; a checker when nil
---@field width integer the picture's size in pixels, or each block's
---@field height integer
---@field blocks string[]? the blocks to draw, by their ids, for the kind blocks
---@field drawn number? when it was drawn last
---@field timed boolean? its shader uses time
---@field dirty boolean it must be drawn again
---@field waiting boolean its last frame was sent, and the editor has not taken it yet
---@field shaders table<string, love.Shader|false>? the built shaders, the whole one by "" and each block's by its id
---@field graph onlr.Graph? the graph that they were built from
---@field failed boolean? the graph does not build now, so the last pictures show, dimmed
---@field canvas love.Canvas?
---@field swapped love.Canvas?

---The time of an ira-shader's pictures: one for each graph, which the Preview panel sets and every picture of the graph shows, the
---Preview panel's and the blocks', so they agree (DESIGN 13.9).
---@class onlr.ShaderClock
---@field time number its seconds
---@field paused boolean it stands still
---@field loop number the seconds after which it starts again at 0; 0 never
---@field ticked number? when it moved last, while a picture of it moves with time

---@type table<string, onlr.ShaderClock>
local clocks = {}

local function clockOf(path)
  local clock = clocks[path]
  if not clock then
    clock = { time = 0, paused = false, loop = 0 }
    clocks[path] = clock
  end
  return clock
end

---@type table<integer, onlr.ShaderView>
local views = {}

local checker ---@type love.Image?

-- The picture that a shader draws on when the user chose none: a checker of greys, as the Preview panel's dropdown names it.
local function checkerImage()
  if not checker then
    local d = love.image.newImageData(64, 64)
    d:mapPixel(function(x, y)
      local light = (math.floor(x / 8) + math.floor(y / 8)) % 2 == 0
      local v = light and 0.8 or 0.55
      return v, v, v, 1
    end)
    checker = love.graphics.newImage(d)
    checker:setFilter("nearest", "nearest")
    d:release()
  end
  return checker
end

local back ---@type love.Image?

-- What a picture is drawn over, so each frame is whole, with no clear pixels, and a colour's alpha shows: a darker checker than the
-- picture's.
local function backImage()
  if not back then
    local d = love.image.newImageData(16, 16)
    d:mapPixel(function(x, y)
      local v = (math.floor(x / 8) + math.floor(y / 8)) % 2 == 0 and 0.3 or 0.22
      return v, v, v, 1
    end)
    back = love.graphics.newImage(d)
    back:setFilter("nearest", "nearest")
    back:setWrap("repeat", "repeat")
    d:release()
  end
  return back
end

local images = {} ---@type table<string, love.Image|false>

local function pictureOf(view)
  if not view.image or view.image == "" then
    return checkerImage()
  end
  if images[view.image] == nil then
    local ok, made = pcall(data.load, "image", view.image)
    images[view.image] = ok and made or false
  end
  return images[view.image] or checkerImage()
end

local function send(message, block)
  link.send(message, block)
end

-- Sends each value's start, its default or the engine's, and what the engine fills, to a built shader, as the engine does for a
-- component that sets none (DESIGN 6.7): the values are read from the graph's externs, so the two never disagree. Gives whether it has time.
local function sendValues(s, g, time)
  for _, value in ipairs(shaders.values(graph.externs(g))) do
    local start = shaders.start(value)
    if start ~= nil and s:hasUniform(value.name) then
      pcall(shaders.sendValue, s, value, start)
    end
  end
  shaders.fill(s, time)
  return shaders.has(s, "time")
end

-- The block that a line of LÖVE's message names, through the lines that graph.glsl gave.
local function blockOfError(message, lines)
  local line = tonumber(tostring(message):match("[Ll]ine (%d+)"))
  return line and lines and graph.blockOf(lines, line) or nil
end

-- Builds a view's shaders from its graph: the whole shader for the Preview panel, or each block's for the blocks. A graph that does
-- not build sends its error, which names its block, and keeps the shaders that the view had.
local function build(view)
  local ok, g = pcall(function()
    return (graph.read(view.path))
  end)
  if not ok then
    send({ type = "shaderError", id = view.id, message = tostring(g) })
    return
  end
  local made = {}
  -- a block's picture that does not compile shows none
  local function compile(key, blockSource)
    local done, made1 = pcall(love.graphics.newShader, blockSource)
    made[key] = done and made1 or false
  end
  -- the whole shader is built for both kinds, as its error names the block that a graph panel marks
  local source, lines = graph.glsl(g)
  if not source then
    view.failed = view.shaders ~= nil
    send({ type = "shaderError", id = view.id, message = tostring(lines and lines.message), block = lines and lines.block })
    return
  end
  local whole, s = pcall(love.graphics.newShader, source)
  if not whole then
    view.failed = view.shaders ~= nil
    send({ type = "shaderError", id = view.id, message = tostring(s), block = blockOfError(s, lines) })
    return
  end
  view.graph = g
  view.failed = false
  if view.kind == "shader" then
    made[""] = s
  else
    for _, id in ipairs(view.blocks or {}) do
      local source = graph.blockGlsl(g, id)
      if source then
        compile(id, source)
      else
        made[id] = false
      end
    end
  end
  view.shaders = made
  send({ type = "shaderError", id = view.id })
end

-- Draws a picture with a shader into the view's canvas at x, y, fitted inside w by h and keeping its shape.
local function drawWith(view, s, x, y, w, h)
  local picture = pictureOf(view)
  local pw, ph = picture:getDimensions()
  local fit = math.min(w / pw, h / ph)
  local dw, dh = pw * fit, ph * fit
  love.graphics.draw(backImage(), love.graphics.newQuad(0, 0, w, h, 16, 16), x, y)
  view.timed = sendValues(s, view.graph, clockOf(view.path).time) or view.timed
  love.graphics.setShader(s)
  love.graphics.draw(picture, x + (w - dw) / 2, y + (h - dh) / 2, 0, fit, fit)
  love.graphics.setShader()
  if view.failed then
    love.graphics.setColor(0, 0, 0, 0.55)
    love.graphics.rectangle("fill", x, y, w, h)
    love.graphics.setColor(1, 1, 1, 1)
  end
end

-- Draws a view and sends it: the Preview panel's picture as one frame, or the blocks' pictures in a row, each width by height.
local function draw(view)
  view.dirty = false
  if not view.shaders then
    return
  end
  local count = view.kind == "shader" and 1 or #(view.blocks or {})
  local w, h = view.width, view.height * count
  if view.width < 1 or view.height < 1 or count < 1 then
    return
  end
  if not view.canvas or view.canvas:getWidth() ~= w or view.canvas:getHeight() ~= h then
    view.canvas = treeview.canvas(w, h)
    view.swapped = treeview.canvas(w, h)
  end
  view.timed = false
  love.graphics.push("all")
  love.graphics.reset()
  love.graphics.setCanvas(view.canvas)
  love.graphics.clear(0, 0, 0, 0)
  if view.kind == "shader" then
    drawWith(view, view.shaders[""], 0, 0, view.width, view.height)
  else
    for i, id in ipairs(view.blocks) do
      local s = view.shaders[id]
      if s then
        drawWith(view, s, 0, (i - 1) * view.height, view.width, view.height)
      end
    end
  end
  love.graphics.pop()
  view.drawn = love.timer.getTime()
  view.waiting = true
  local pixels = treeview.swapped(view.canvas, view.swapped)
  send({ type = "shaderFrame", id = view.id, width = w, height = h, time = clockOf(view.path).time, blocks = view.kind == "blocks" and view.blocks or nil },
    pixels:getString())
  pixels:release()
end

---What the editor asks: a picture of an ira-shader, its size, its picture, whether time stands still, and for a graph panel the
---blocks in view; or closed.
---@param message table
function shaderview.view(message)
  local view = views[message.id]
  if message.closed then
    views[message.id] = nil
    return
  end
  if not view then
    view = { id = message.id, path = message.path, kind = message.kind == "blocks" and "blocks" or "shader", width = 0, height = 0, dirty = true, waiting = false }
    views[message.id] = view
  end
  local rebuild = view.path ~= message.path or (view.kind == "blocks" and message.blocks ~= nil)
  view.path = message.path or view.path
  view.image = message.image
  view.width, view.height = math.floor(message.width or view.width), math.floor(message.height or view.height)
  if message.blocks then
    view.blocks = message.blocks
  end
  if rebuild or not view.shaders then
    build(view)
  end
  view.dirty = true
end

---What the Preview panel sets of a graph's time: whether it stands still, its loop, and its seconds when the user set them, such as 0 at
---its reset. Every picture of the graph is drawn again at that time.
---@param message table
function shaderview.clock(message)
  local clock = clockOf(message.path)
  clock.paused = message.paused == true
  clock.loop = math.max(0, tonumber(message.loop) or 0)
  if tonumber(message.time) then
    clock.time = math.max(0, tonumber(message.time))
  end
  if clock.loop > 0 then
    clock.time = clock.time % clock.loop
  end
  clock.ticked = nil
  for _, view in pairs(views) do
    if view.path == message.path then
      view.dirty = true
    end
  end
end

---The editor has taken a view's last frame.
function shaderview.shown(message)
  if views[message.id] then
    views[message.id].waiting = false
  end
end

---A file that the editor sent, or that changed on disk: the views of that graph, or of that picture, are made again.
---@param path string
function shaderview.changed(path)
  images[path] = nil
  for _, view in pairs(views) do
    if view.path == path then
      build(view)
      view.dirty = true
    elseif view.image == path then
      view.dirty = true
    end
  end
end

---Draws the views that are due, and gives whether one moves with time, so the loop wakes for it.
---@param now number
---@return boolean busy one was drawn
---@return boolean moving one moves with time
function shaderview.step(now)
  local busy, moving = false, false
  -- each graph's time moves on once a frame while a picture of it moves with time, and starts again at 0 after its loop
  local running = {}
  for _, view in pairs(views) do
    if view.timed and not clockOf(view.path).paused then
      running[view.path] = true
    end
  end
  for path, clock in pairs(clocks) do
    if running[path] then
      clock.time = clock.time + (now - (clock.ticked or now))
      if clock.loop > 0 then
        clock.time = clock.time % clock.loop
      end
      clock.ticked = now
    else
      clock.ticked = nil
    end
  end
  for _, view in pairs(views) do
    if running[view.path] then
      moving = true
      local due = 1 / RATES[view.kind]
      if not view.waiting and now - (view.drawn or now) >= due then
        view.dirty = true
      end
    end
    if view.dirty and not view.waiting then
      draw(view)
      busy = true
    end
  end
  return busy, moving
end

return shaderview
