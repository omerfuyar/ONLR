-- The package's manifest. Data only, which the editor reads; a game reads its matrices alone (DESIGN 11.2).
-- physics wraps love.physics, LÖVE's own Box2D, so it holds no library: only components (DESIGN 11.4).
---@type onlr.Package
return {
  format = 1,
  name = "physics",
  description = "2D rigid-body physics (bodies, colliders, joints)",
  version = "0.3.1",
  license = "0BSD",
  -- Its component types are the files of components/: components/body.lua is physics.body.
  -- the messages that its components send with node:send, which a graph's Event list offers (DESIGN 6.8, 11.3)
  messages = {
    { name = "contact", arguments = "other: node, nx: number, ny: number", doc = "The body started touching another; nx and ny point away from the other" },
    { name = "contactEnd", arguments = "other: node", doc = "The body stopped touching another" },
  },
  -- the matrices of layers that its components read, which Project settings shows as grids (DESIGN 7.2, 11.2)
  matrices = {
    { name = "collisions", symmetric = true, on = "%s and %s collide", off = "%s and %s pass through each other" },
  },
}
