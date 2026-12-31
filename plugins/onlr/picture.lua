-- How a panel that draws a picture of its own moves and zooms it (DESIGN 13.10): the palette and the Animation workspace's sheet alike. The
-- panel's object holds scrollX, scrollY and zoom, layout units for each pixel of the picture, and zoomed once the user chose a zoom.

local fields = require("fields")

local picture = {}

---Whether a press starts to move the picture: the middle button's, or the first one's with Alt.
---@param event ecs.PanelEvent
---@return boolean
function picture.isPan(event)
  return event.button == 2 or event.button == 1 and event.alt == true
end

---The drag that moves the picture, from a press.
---@param self { scrollX: number, scrollY: number }
---@param x number
---@param y number
function picture.pan(self, x, y)
  return { kind = "pan", startX = x, startY = y, scrollX = self.scrollX, scrollY = self.scrollY }
end

---@param self { scrollX: number, scrollY: number }
---@param drag table picture.pan's
---@param x number
---@param y number
function picture.moved(self, drag, x, y)
  self.scrollX, self.scrollY = drag.scrollX - (x - drag.startX), drag.scrollY - (y - drag.startY)
end

---The wheel scrolls up and down, and across with Shift, as every panel's does; with Ctrl it zooms around the pointer by whole steps, so the
---pixels stay sharp, and by halves below the picture's own size.
---@param self { scrollX: number, scrollY: number, zoom: number, zoomed: boolean? }
---@param event ecs.PanelEvent
---@param x number the pointer's place in the picture's view
---@param y number
---@param smallest number the least zoom
function picture.wheel(self, event, x, y, smallest)
  local across, down = event.scrollX or 0, event.scrollY or 0
  if event.ctrl and down ~= 0 then
    local px, py = (x + self.scrollX) / self.zoom, (y + self.scrollY) / self.zoom
    local z = self.zoom
    if down > 0 then
      z = z < 1 and z * 2 or z + 1
    else
      z = z <= 1 and z / 2 or math.ceil(z) - 1
    end
    self.zoom, self.zoomed = math.max(smallest, math.min(8, z < 1 and z or math.floor(z))), true
    self.scrollX, self.scrollY = px * self.zoom - x, py * self.zoom - y
  elseif not event.ctrl then
    local step = fields.wheelStep()
    self.scrollY = math.max(0, self.scrollY - down * step)
    self.scrollX = math.max(0, self.scrollX + across * step)
  end
end

return picture
