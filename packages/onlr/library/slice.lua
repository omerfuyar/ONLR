-- onlr.slice: a picture over a rectangle whose edge keeps its size while its middle grows with the rectangle, as the frame of a button or
-- of a dialog needs (DESIGN 10). onlr.paint fills a rectangle with one, and suit.theme a widget's box.
---@class onlr.slice
local slice = {}

-- The nine parts of a picture, by the picture and the width of its edge, as quads: three columns of three rows, from the top left.
---@type table<love.Texture, table<number, love.Quad[]>>
local parts = setmetatable({}, { __mode = "k" })

local function partsOf(image, edge)
  local kept = parts[image]
  if not kept then
    kept = {}
    parts[image] = kept
  end
  local quads = kept[edge]
  if not quads then
    quads = {}
    kept[edge] = quads
    local w, h = image:getDimensions()
    local xs, ws = { 0, edge, w - edge }, { edge, w - 2 * edge, edge }
    local ys, hs = { 0, edge, h - edge }, { edge, h - 2 * edge, edge }
    for column = 1, 3 do
      for row = 1, 3 do
        quads[#quads + 1] = love.graphics.newQuad(xs[column], ys[row], ws[column], hs[row], w, h)
      end
    end
  end
  return quads
end

---Draws a picture over a rectangle, in the current colour: its corners keep their size, its sides grow along, and its middle both ways. In
---a rectangle smaller than two of its corners, they shrink to fit.
---@param image love.Texture
---@param x number
---@param y number
---@param width number
---@param height number
---@param edge? number how many of the picture's pixels at each side keep their size, 0 when left out, which stretches the whole picture
---@param scale? number how large each pixel of the edge is drawn, 1 when left out
function slice.draw(image, x, y, width, height, edge, scale)
  local w, h = image:getDimensions()
  -- a pixel of the middle is left, which grows
  edge = math.max(0, math.min(edge or 0, (w - 1) / 2, (h - 1) / 2))
  if edge == 0 then
    love.graphics.draw(image, x, y, 0, width / w, height / h)
    return
  end
  local size = math.min(edge * (scale or 1), width / 2, height / 2)
  local quads = partsOf(image, edge)
  local i = 0
  for column = 1, 3 do
    local px = column == 1 and x or column == 2 and x + size or x + width - size
    local sx = column == 2 and (width - 2 * size) / (w - 2 * edge) or size / edge
    for row = 1, 3 do
      local py = row == 1 and y or row == 2 and y + size or y + height - size
      local sy = row == 2 and (height - 2 * size) / (h - 2 * edge) or size / edge
      i = i + 1
      if sx > 0 and sy > 0 then
        love.graphics.draw(image, quads[i], px, py, 0, sx, sy)
      end
    end
  end
end

return slice
