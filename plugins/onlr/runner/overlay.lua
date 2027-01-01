-- What the editor draws over the window of the game that it plays: what the phone at whose size it plays hides (DESIGN 14.3), and a small graph
-- at the top right, of the times of the last frames, while the setting onlr.frameTimesInGame is on (DESIGN 12.6). No project holds the
-- runner's files, so an exported game never shows either.

local part = ...
local phone = part("phone")

local overlay = {}

-- A bar for each frame, a second of them at 60 frames a second, each as many units wide; the graph's height, whose top is two frames of
-- 60 a second and whose middle is one, which the line marks; and the room around the graph.
local BARS, BAR, HEIGHT, PAD, MARGIN = 60, 2, 40, 6, 8
local TOP = 2000 / 60
-- The colours of update and draw, as the editor's Frame times panel has them.
local UPDATE, DRAW = { 0.153, 0.667, 0.882 }, { 0.933, 0.42, 0.678 }

local font

---@param updates number[] the time of update in each of the last frames, in milliseconds, the oldest first
---@param draws number[] the time of draw in each
local function drawTimes(updates, draws)
  local g = love.graphics
  font = font or g.newFont(12)
  g.setFont(font)
  local text = ("%d fps"):format(love.timer.getFPS())
  -- the text has room for three digits, so the graph stays where it is as they change
  local textWidth = math.max(font:getWidth("000 fps"), font:getWidth(text))
  local width = PAD + BARS * BAR + PAD + textWidth + PAD
  local x, y = g.getWidth() - MARGIN - width, MARGIN
  g.setColor(0, 0, 0, 0.65)
  g.rectangle("fill", x, y, width, HEIGHT + 2 * PAD, 3)
  local bottom, count = y + PAD + HEIGHT, #updates
  for i = math.max(1, count - BARS + 1), count do
    local left = x + PAD + (BARS - count + i - 1) * BAR
    local update = math.min(updates[i] / TOP, 1) * HEIGHT
    local draw = math.min(draws[i] / TOP * HEIGHT, HEIGHT - update)
    g.setColor(UPDATE)
    g.rectangle("fill", left, bottom - update, BAR, update)
    g.setColor(DRAW)
    g.rectangle("fill", left, bottom - update - draw, BAR, draw)
  end
  g.setColor(1, 1, 1, 0.5)
  g.rectangle("fill", x + PAD, bottom - HEIGHT / 2, BARS * BAR, 1)
  g.setColor(1, 1, 1)
  g.printf(text, x + PAD + BARS * BAR + PAD, y + PAD + (HEIGHT - font:getHeight()) / 2, textWidth, "right")
end

---Draws over what the game drew, and leaves the game's state of drawing as it was.
---@param on onlr.Phone? the phone at whose size the game plays
---@param updates number[]? the time of update in each of the last frames, in milliseconds, the oldest first; nil for no graph
---@param draws number[]? the time of draw in each
---@param pointer fun()? draws the game's own pointer, where no screen shows it
function overlay.draw(on, updates, draws, pointer)
  local g = love.graphics
  -- the game may have left anything set, so each state that touches this drawing is set by hand: reset would also change LÖVE's default filter
  g.push("all")
  g.origin()
  g.setCanvas()
  g.setShader()
  g.setScissor()
  g.setStencilTest()
  g.setDepthMode()
  g.setMeshCullMode("none")
  g.setColorMask()
  g.setWireframe(false)
  g.setBlendMode("alpha")
  if pointer then
    pointer()
  end
  if on then
    phone.draw(on, g.getDimensions())
  end
  if updates and draws then
    drawTimes(updates, draws)
  end
  g.pop()
end

return overlay
