-- The package's manifest. Data only, which the editor reads; a game reads its matrices alone (DESIGN 11.2).
---@type onlr.Package
return {
  format = 1,
  name = "astar",
  description = "Grid pathfinding and path-following movers",
  -- The package's own version, which grows when ONLR changes the package, and the licence of ONLR's files in it.
  version = "0.3.0",
  license = "0BSD",
  -- The library that it wraps, as its author ships it in library/, changed by ONLR as library/ONLR.md says. Its binary heap is
  -- Thijs Schreijer's binaryheap.lua, MIT, which the library ships beside it.
  library = {
    version = "0684717",
    commit = "068471746b746f0a62c421d13311c5206ec4080b",
    source = "https://github.com/xiejiangzhi/astar",
    license = "MIT",
  },
  -- Its component types are the files of components/: components/finder.lua is astar.finder.
  -- the messages that its components send with node:send, which a graph's Event list offers (DESIGN 6.8, 11.3)
  messages = {
    { name = "arrived", arguments = "", doc = "The mover reached the end of its path" },
    { name = "pathBlocked", arguments = "", doc = "A tile changed and no path remains to the destination" },
  },
  -- the properties of a tile that its components read, which the tileset's Add property offers (DESIGN 11.2, 13.10)
  tileProperties = {
    { name = "cost", value = 1, doc = "What a step onto the tile costs a path, such as 4 for mud" },
  },
}
