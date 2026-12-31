-- The package's manifest. Data only: the editor reads it, and the game never loads it.
---@type onlr.Package
return {
  format = 1,
  name = "anim8",
  description = "Sprite sheet animations",
  -- The package's own version, which grows when ONLR changes the package, and the licence of ONLR's files in it.
  version = "0.3.0",
  license = "0BSD",
  -- The library that it wraps, as its author ships it in library/: its version, where it comes from, and its licence.
  -- commit is after v2.3.1 (PR #36, the %f fix for float frame counts).
  library = {
    version = "2.3.1",
    commit = "c8c9b98349ae36f62785b0d6782f6d71f476a24f",
    source = "https://github.com/kikito/anim8",
    license = "MIT",
  },
  -- Its component type is the file of components/: components/animation.lua is anim8.animation.
  -- the messages that its components send with node:send, which a graph's Event list offers (DESIGN 6.8, 11.3)
  messages = {
    { name = "animationEnd", arguments = "name: string", doc = "An animation that does not loop reached its last frame" },
    { name = "animationMark", arguments = "name: string, mark: string", doc = "An animation came to a frame with a mark" },
  },
}
