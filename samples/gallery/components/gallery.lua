-- The gallery's script, on the top node: the rooms are the node files of a folder, in the order of their names, and
-- Page Up, Page Down or the bar's buttons load the room before or after as the root. A new room is a new file there.
-- While a room shows, the files of the one after it load, so going on does not stop the game to read them.
local onlr = require("onlr")

---@class gallery : onlr.Component
---@field rooms string[]
---@field places table<string, integer> each room's place in rooms, by its file
---@field ahead onlr.LoadAhead? the load of the room after this one
local Gallery = {}

Gallery.folder = onlr.property.string("nodes/rooms", { description = "The folder of the rooms' node files" })
Gallery.title = onlr.property.component("suit.label", { description = "The label that shows the room's title" })
Gallery.about = onlr.property.component("suit.label", { description = "The label that shows what the room shows" })

function Gallery:load()
  self.rooms = {}
  for _, name in ipairs(love.filesystem.getDirectoryItems(self.folder)) do
    if name:match("%.lua$") then
      self.rooms[#self.rooms + 1] = self.folder .. "/" .. name
    end
  end
  table.sort(self.rooms)
  self.places = {}
  for i, file in ipairs(self.rooms) do
    self.places[file] = i
  end
end

-- The place of the room that shows, also when a save loaded it, or the editor's Play this node: 0 for a root that is no room.
function Gallery:place()
  return self.places[onlr.tree.rootFile] or 0
end

function Gallery:start()
  self:loadNext(self:place())
end

-- Loads the files of the room after the one at a place while that one shows.
---@param place integer
function Gallery:loadNext(place)
  self.ahead = onlr.tree.loadAhead(self.rooms[place % #self.rooms + 1])
end

-- Loads the room a step away: 1 is the next, -1 the one before. The ends go round.
---@param step integer
function Gallery:go(step)
  local place = (self:place() - 1 + step) % #self.rooms + 1
  onlr.tree.loadRoot(self.rooms[place])
  -- a room that was loaded ahead and is not the one to show is let go
  if step ~= 1 and self.ahead then
    self.ahead:cancel()
  end
  self:loadNext(place)
end

function Gallery:keypressed(key)
  if key == "pagedown" then
    self:go(1)
  elseif key == "pageup" then
    self:go(-1)
  end
end

-- The bar shows the room's own title and text, which its root's room component holds.
function Gallery:lateUpdate()
  local root = onlr.tree.root
  local room = root and root.components.room
  if self.title then
    local title = room and room.title or root and root.name or ""
    self.title.text = self:place() > 0 and ("%d of %d   %s"):format(self:place(), #self.rooms, title) or title
  end
  if self.about then
    self.about.text = room and room.about or ""
  end
end

return Gallery
