-- The package's manifest. Data only: the editor reads it, and the game never loads it.
-- It wraps LÖVE's own particle systems, so it holds no library and names no source (DESIGN 11.2).
---@type onlr.Package
return {
  format = 1,
  name = "particles",
  description = "2D particle emitter component",
  version = "0.3.0",
  license = "0BSD",
  -- Its component type is the file of components/: components/emitter.lua is particles.emitter.
  -- the messages that its components send with node:send, which a graph's Event list offers (DESIGN 6.8, 11.3)
  messages = {
    { name = "particlesEnd", arguments = "", doc = "The emitter stopped and its last particle died" },
  },
}
