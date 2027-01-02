-- Aseprite files in the editor (DESIGN 6.9, 13.14), read with the engine's own reader, library/aseprite.lua, so a sheet's frames stand in the
-- editor as they do in the game. std's image reads such files too, for the files panel and the viewer, but gives neither their tags nor a sheet.

local compress = require("compress")
local fs = require("fs")

local aseprite = assert(loadfile(require("ecs").plugin.folder .. "../../packages/onlr/library/aseprite.lua"))()

local drawings = {}

drawings.is, drawings.cell = aseprite.is, aseprite.cell

---Reads an Aseprite file.
---@param path string its whole path
---@return onlr.Drawing? drawing nil for another file, and for one that cannot be read
---@return any pixels the sheet's, a uint8_t array of red, green, blue and alpha; or why the file cannot be read
---@return integer width the sheet's
---@return integer height
function drawings.read(path)
  if not aseprite.is(path) then
    return nil, "it is no Aseprite file", 0, 0
  end
  local data, why = fs.read(path)
  if not data then
    return nil, why, 0, 0
  end
  return aseprite.read(data, function(packed)
    return (compress.zlib.unpack(packed))
  end)
end

---Whether a file holds more than one picture: frames that play, or tags that name them.
---@param drawing onlr.Drawing
---@return boolean
function drawings.plays(drawing)
  return drawing.count > 1 or drawing.tags[2] ~= nil or drawing.tags[1].name ~= aseprite.ALL
end

return drawings
