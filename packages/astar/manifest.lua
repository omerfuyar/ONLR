-- The package's manifest. Data only: the editor reads it, and the game never loads it.
---@type onlr.Package
return {
  format = 1,
  name = "astar",
  description = "Pathfinding: the cheapest path through a Tiled map's tiles, and walkers that follow it",
  -- The package's own version, which grows when ONLR changes the package, and the licence of ONLR's files in it.
  version = "0.2.0",
  license = "0BSD",
  -- The library that it wraps, as its author ships it in library/, changed by ONLR as library/ONLR.md says. Its binary heap is
  -- Thijs Schreijer's binaryheap.lua, MIT, which the library ships beside it.
  library = {
    version = "0684717",
    source = "https://github.com/xiejiangzhi/astar",
    license = "MIT",
  },
  -- Its component types are the files of components/: components/finder.lua is astar.finder.
}
