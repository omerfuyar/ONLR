-- The package's manifest. Data only, which the editor reads; a game reads its matrices alone (DESIGN 11.2).
---@type onlr.Package
return {
  format = 1,
  name = "shadows",
  description = "2D dynamic lights and shadows",
  -- The library's own version, where it comes from, and its licence. Shädows names no version: this is the commit
  -- that ONLR's copy was made from, changed as library/ONLR.md says.
  -- The package's own version, which grows when ONLR changes the package, and the licence of ONLR's files in it.
  version = "0.3.1",
  license = "0BSD",
  -- The library that it wraps, as its author ships it in library/: its version, where it comes from, and its licence.
  library = {
    version = "2567484",
    commit = "25674842492553b0fe9e8acc66e05373cff89889",
    source = "https://github.com/matiasah/shadows",
    license = "MIT",
  },
  -- Its component types are the files of components/: components/world.lua is shadows.world, and
  -- components/shape/box.lua is shadows.shape.box.
  -- the matrices of layers that its components read, which Project settings shows as grids (DESIGN 7.2, 11.2)
  matrices = {
    { name = "shadows", rows = "light", columns = "shape, normal map", on = "A light on %s casts the shadows of shapes on %s, and shades its normal maps",
      off = "A light on %s shines through shapes on %s, and leaves its normal maps flat" },
  },
}
