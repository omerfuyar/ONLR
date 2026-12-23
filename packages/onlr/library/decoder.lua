-- The thread of onlr.tree.loadAhead (ahead.lua, DESIGN 7.5): decodes images and sounds, which is most of the time that loading
-- them takes, while the game runs. It draws and plays nothing: the main thread makes the LÖVE objects of what it gives.
-- It ends when no file is left.

require("love.filesystem")
local hasImage, hasSound = pcall(require, "love.image"), pcall(require, "love.sound")

local work, results = ...

while true do
  local item = work:pop()
  if not item then
    break
  end
  local ok, decoded = pcall(function()
    if item.kind == "image" and hasImage then
      if love.image.isCompressed(item.path) then
        return love.image.newCompressedData(item.path)
      end
      return love.image.newImageData(item.path)
    elseif item.kind == "sound" and hasSound then
      return love.sound.newSoundData(item.path)
    end
  end)
  -- a file that does not decode is left to the main thread, whose error says why
  results:push({ index = item.index, decoded = ok and decoded or nil })
end
