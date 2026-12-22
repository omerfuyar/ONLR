-- The package's manifest. Data only: the editor reads it, and the game never loads it.
-- It wraps LÖVE's own sound, love.audio, so it holds no library and names no source (DESIGN 11.2).
---@type onlr.Package
return {
  format = 1,
  name = "audio",
  description = "Sound sources, listener, and volume mixer",
  version = "0.2.0",
  license = "0BSD",
  -- Its component types are the files of components/: components/source.lua is audio.source.
  -- the messages that its components send with node:send, which a graph's Event list offers (DESIGN 6.8, 11.3)
  messages = {
    { name = "soundEnd", arguments = "", doc = "The sound played to its end" },
  },
}
