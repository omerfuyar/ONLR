-- Pathfinding: a level's Tiled map of walls, a swamp and a road, whose astar.finder finds the cheapest path, and a walker whose
-- astar.mover walks it: round the swamp, whose tiles cost 4 times open ground, and along the road, whose tiles cost half.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m24",
  name = "Paths",
  components = {
    room = {
      about = "astar reads the Tiled map: a click walks the ball there, round collidable walls and the swamp, whose tiles cost 4, along the road, which costs 0.5. A right click puts or takes a wall.",
      title = "Paths",
    },
  },
  children = {
    {
      id = "l3v3l4",
      name = "Level",
      posX = 32,
      posY = 64,
      components = {
        astar = { finder = {} },
        sti = { map = { map = "maps/paths.lua" } },
        walls = {},
      },
    },
    {
      id = "wa1k24",
      name = "Walker",
      posX = 44,
      posY = 76,
      components = {
        onlr = {
          paint = { color = { 1, 0.8, 0.3, 1 } },
          shape = { kind = "circle", radius = 8 },
        },
        astar = { mover = { speed = 140 } },
        walkto = {},
      },
    },
  },
}
