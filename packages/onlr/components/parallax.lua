-- The component type onlr.parallax: a draw group that shifts its node and children by a fraction of camera movement
-- (DESIGN 10, 11.7). Works on tile grids, background sprites, or any group of nodes under an onlr.camera.view.
-- At factor { 1, 1 } it moves with the world; at { 0.5, 0.5 } it scrolls at half speed; at { 0, 0 } it stays fixed on screen.
-- Nested parallax nodes multiply their factors, matching Tiled's group layers. In the node view (where drawTree is not called),
-- layers stay at their authored places for editing; its picture of the game's screen shows them shifted (DESIGN 13.3).
local onlr = require("onlr")

---Scrolls its node and children at a fraction of camera movement.
---@class onlr.parallax : onlr.Component
local Parallax = {}

Parallax.description = "Scrolls its node and children at a fraction of camera movement."
Parallax.needs = { { "onlr.camera.view", where = "above" } }

Parallax.factor = onlr.property.vector(0.5, 0.5, {
  description = "Scroll speed relative to the camera (0 = fixed on screen, 1 = normal world speed)",
})
Parallax.origin = onlr.property.vector(0, 0, {
  description = "World point where the parallax offset is zero",
})

---Draws the node and its children offset by the enclosing camera's distance from origin.
---@param draw fun()
function Parallax:drawTree(draw)
  local cam ---@type onlr.camera.view?
  local pfx, pfy = 1, 1
  local ownOnlr = self.node.components.onlr
  local ownView = ownOnlr and ownOnlr.camera and ownOnlr.camera.view --[[@as onlr.camera.view?]]
  if ownView and ownView:isEnabled() then
    cam = ownView
  else
    local n = self.node:getParent()
    while n do
      local onlrComps = n.components.onlr
      if onlrComps then
        local par = onlrComps.parallax --[[@as onlr.parallax?]]
        if par and par:isEnabled() then
          pfx, pfy = pfx * par.factor.x, pfy * par.factor.y
        end
        local view = onlrComps.camera and onlrComps.camera.view --[[@as onlr.camera.view?]]
        if view and view:isEnabled() then
          cam = view
          break
        end
      end
      n = n:getParent()
    end
  end
  if not cam then
    draw()
    return
  end
  local x, y = cam:_point()
  local wx, wy = cam.node:toWorld(x + (cam.shakeX or 0), y + (cam.shakeY or 0))
  local dx = (wx - self.origin.x) * pfx * (1 - self.factor.x)
  local dy = (wy - self.origin.y) * pfy * (1 - self.factor.y)
  love.graphics.push()
  love.graphics.translate(dx, dy)
  draw()
  love.graphics.pop()
end

return Parallax
