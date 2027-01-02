---@type onlr.Project
return {
  format = 1,
  name = "Physics",
  id = "org.onlr.samples.physics",
  gameVersion = "0.1.0",
  loveVersion = "11.5",
  startNode = "nodes/start.lua",
  window = {
    height = 240,
    width = 320,
  },
  layers = { "default", "player", "enemy", "bullet", "coin" },
  matrices = {
    collisions = {
      player = { bullet = false },
      bullet = { coin = false },
      enemy = { coin = false },
    },
  },
}
