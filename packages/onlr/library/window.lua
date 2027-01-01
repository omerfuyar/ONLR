-- The game's window, as the engine and its components ask for it (DESIGN 10): its size, and the part of it that no notch, no rounded
-- corner and no bar of a phone hides. Both are LÖVE's own in a game. The node view's preview has no window of the game's, so there the
-- editor's runner says which one the game gets (DESIGN 12.3).

local window = {}

---A window that the preview stands for.
---@class onlr.WindowAs
---@field width number
---@field height number
---@field left number how much a phone hides at each side
---@field top number
---@field right number
---@field bottom number

---What the preview's runner set, or nil for LÖVE's window as it is.
---@type onlr.WindowAs?
window.as = nil

---The window's size, as love.graphics.getDimensions gives it.
---@return number width, number height
function window.size()
  local as = window.as
  if as then
    return as.width, as.height
  end
  return love.graphics.getDimensions()
end

---The part of the window that a phone leaves free, as love.window.getSafeArea gives it: the whole window on a computer.
---@return number x, number y, number width, number height
function window.safe()
  local as = window.as
  if as then
    return as.left, as.top, math.max(0, as.width - as.left - as.right), math.max(0, as.height - as.top - as.bottom)
  end
  return love.window.getSafeArea()
end

return window
