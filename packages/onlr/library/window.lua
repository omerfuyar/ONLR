-- The game's window, as the engine and its components ask for it (DESIGN 10): its size, and the part of it that no notch, no rounded
-- corner and no bar of a phone hides. The editor says both where the window that LÖVE has is not the one that the game gets: in the node
-- view's preview, which shows no window, and in a game that plays at a phone's size on a computer (DESIGN 12.1, 12.3).

local window = {}

---A window that the editor stands for.
---@class onlr.WindowAs
---@field width number? its size, or nil for LÖVE's own window's
---@field height number?
---@field left number how much a phone hides at each side
---@field top number
---@field right number
---@field bottom number

---What the runner set, or nil for LÖVE's window as it is.
---@type onlr.WindowAs?
window.as = nil

---The window's size, as love.graphics.getDimensions gives it.
---@return number width, number height
function window.size()
  local as = window.as
  if as and as.width and as.height then
    return as.width, as.height
  end
  return love.graphics.getDimensions()
end

---The part of the window that a phone leaves free, as love.window.getSafeArea gives it: the whole window on a computer.
---@return number x, number y, number width, number height
function window.safe()
  local as = window.as
  if as then
    local width, height = window.size()
    return as.left, as.top, math.max(0, width - as.left - as.right), math.max(0, height - as.top - as.bottom)
  end
  return love.window.getSafeArea()
end

return window
