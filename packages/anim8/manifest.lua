-- The package's manifest. Data only: the editor reads it, and the game never loads it.
---@type onlr.Package
return {
  format = 1,
  name = "anim8",
  description = "Sprite sheet animations",
  -- The package's own version, which grows when ONLR changes the package, and the licence of ONLR's files in it.
  version = "0.2.0",
  license = "0BSD",
  -- The library that it wraps, as its author ships it in library/: its version, where it comes from, and its licence.
  library = {
    version = "2.3.1",
    source = "https://github.com/kikito/anim8",
    license = "MIT",
  },
  -- Its component type is the file of components/: components/animation.lua is anim8.animation.
  -- the messages that its components send with node:send, which a graph's Event list offers (DESIGN 6.8, 11.3)
  messages = {
    { name = "animationEnd", arguments = "name: string", doc = "An animation that does not loop reached its last frame" },
  },
}
