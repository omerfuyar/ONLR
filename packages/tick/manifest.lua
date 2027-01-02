-- The package's manifest. Data only, which the editor reads; a game reads its matrices alone (DESIGN 11.2).
---@type onlr.Package
return {
  format = 1,
  name = "tick",
  description = "Delayed and repeating timers",
  -- The package's own version, which grows when ONLR changes the package, and the licence of ONLR's files in it.
  version = "0.2.1",
  license = "0BSD",
  -- The library that it wraps, as its author ships it in library/: its version, where it comes from, and its licence.
  library = {
    version = "0.1.1",
    commit = "4708b24b44554a1bc410c618737bfcac66bcc943",
    source = "https://github.com/rxi/tick",
    license = "MIT",
  },
  -- Its component type is the file of components/: components/timers.lua is tick.timers.
}
