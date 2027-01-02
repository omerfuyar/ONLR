-- The package's manifest. Data only, which the editor reads; a game reads its matrices alone (DESIGN 11.2).
---@type onlr.Package
return {
  format = 1,
  name = "flux",
  description = "Property tweening over time",
  -- The package's own version, which grows when ONLR changes the package, and the licence of ONLR's files in it.
  version = "0.3.2",
  license = "0BSD",
  -- The library that it wraps, as its author ships it in library/: its version, where it comes from, and its licence.
  library = {
    version = "0.1.5",
    commit = "bb330231b87eabf84fbd68322f13a6320db30a41",
    source = "https://github.com/rxi/flux",
    license = "MIT",
  },
  -- Its component type is the file of components/: components/tweens.lua is flux.tweens.
}
