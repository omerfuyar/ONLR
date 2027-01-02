---@type onlr.Project
return {
  format = 1,
  name = "Lights",
  id = "org.onlr.samples.lights",
  gameVersion = "0.1.0",
  loveVersion = "11.5",
  startNode = "nodes/start.lua",
  window = {
    height = 120,
    width = 160,
  },
  layers = { "default", "torch", "wall", "ghost" },
  matrices = {
    shadows = {
      torch = { wall = false },
      default = { ghost = false },
    },
  },
}
