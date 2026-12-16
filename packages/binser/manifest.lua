-- The package's manifest. Data only: the editor reads it, and the game never loads it.
---@type onlr.Package
return {
  format = 1,
  name = "binser",
  description = "Saving the game: what onlr.saved keeps, as bytes in the save folder",
  -- The package's own version, which grows when ONLR changes the package, and the licence of ONLR's files in it.
  version = "0.1.0",
  license = "0BSD",
  -- The library that it wraps, as its author ships it in library/, changed by ONLR as library/ONLR.md says.
  library = {
    version = "0.0-8",
    commit = "30e59591ce0e3c949312578ea67820bed10516c3",
    source = "https://github.com/bakpakin/binser",
    license = "MIT",
  },
  -- It has no component types: onlr.saved, the engine's, says what a save keeps, and save.lua writes and reads it (DESIGN 11.15).
}
