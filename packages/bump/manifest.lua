-- The package's manifest. Data only, which the editor reads; a game reads its matrices alone (DESIGN 11.2).
---@type onlr.Package
return {
  format = 1,
  name = "bump",
  description = "Lightweight 2D box collision",
  -- The package's own version, which grows when ONLR changes the package, and the licence of ONLR's files in it.
  version = "0.2.1",
  license = "0BSD",
  -- The library that it wraps, as its author ships it in library/: its version, where it comes from, and its licence.
  library = {
    version = "3.1.7",
    commit = "72d6b13dfa525564f6e1a533d71eaa8235a5e96c",
    source = "https://github.com/kikito/bump.lua",
    license = "MIT",
  },
  -- Its component types are the files of components/: components/world.lua is bump.world.
  -- the messages that its components send with node:send, which a graph's Event list offers (DESIGN 6.8, 11.3)
  messages = {
    { name = "contact", arguments = "other: node, nx: number, ny: number", doc = "The body touched another; nx and ny point away from the other" },
  },
  -- the matrices of layers that its components read, which Project settings shows as grids (DESIGN 7.2, 11.2)
  matrices = {
    { name = "collisions", symmetric = true, on = "%s and %s collide", off = "%s and %s pass through each other" },
  },
}
