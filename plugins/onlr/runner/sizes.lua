-- The engine's own component types that have a size, in the order that the node view draws their handles, each with the properties that
-- its Shape tool drags (DESIGN 13.3). The editor knows the engine, so these stand here. A package's component and a script mark none:
-- they take their node's onlr.shape. The runner and the editor both load this file, as wire.lua, and it requires nothing.

return {
  { type = "onlr.camera.limits", x = true, y = true, width = true, height = true },
  { type = "onlr.text", width = true },
  { type = "onlr.shape", width = true, height = true, radius = true, points = true, origin = true },
}
