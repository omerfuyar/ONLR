-- The package's manifest. Data only, which the editor reads; a game reads its matrices alone (DESIGN 11.2).
---@type onlr.Package
return {
  format = 1,
  name = "moonshine",
  description = "Screen effects as shader files: blur, glow, CRT, vignette, and more",
  -- The package's own version, which grows when ONLR changes the package, and the licence of ONLR's files in it.
  version = "0.4.1",
  license = "0BSD",
  -- The library that its shaders come from. ONLR's ports, in effects/, are GLSL files that onlr.shader's passes take, and
  -- library/ holds moonshine's licence; library/ONLR.md says how they were made. moonshine names no version: this is its
  -- last commit.
  library = {
    version = "d39271e",
    commit = "d39271e0c000e2fedbc2e3ad286b78b5a5146065",
    source = "https://github.com/vrld/moonshine",
    license = "MIT",
  },
}
