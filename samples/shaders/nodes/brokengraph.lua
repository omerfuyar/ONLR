-- A node whose ira-shader cannot be built, which the test spawns to read the error (DESIGN 6.7, 6.8).
---@type onlr.NodeFile
return {
  format = 1,
  id = "br0kgr",
  name = "Broken graph",
  components = {
    onlr = {
      shader = {
        passes = { { shader = "ira-shaders/broken.lua" } },
      },
    },
  },
}
