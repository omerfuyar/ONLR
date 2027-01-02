-- The package's manifest. Data only, which the editor reads; a game reads its matrices alone (DESIGN 11.2).
---@type onlr.Package
return {
  format = 1,
  name = "baton",
  description = "Input action mapping for keyboard, mouse, and gamepads",
  -- The package's own version, which grows when ONLR changes the package, and the licence of ONLR's files in it.
  version = "0.2.0",
  license = "0BSD",
  -- The library that it wraps, as its author ships it in library/: its version, where it comes from, and its licence.
  library = {
    version = "1.0.2",
    commit = "3defe19f8f0da1a457ba86095e6f6a3c7ee6a8e9",
    source = "https://github.com/tesselode/baton",
    license = "MIT",
  },
  -- Its component type is the file of components/: components/input.lua is baton.input.
}
