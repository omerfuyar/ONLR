-- A node that a script spawns, which a save spawns again where it was.
---@type onlr.NodeFile
return {
  format = 1,
  id = "bu11et",
  name = "Bullet",
  components = {
    trace = { tag = "bullet" },
    onlr = {
      saved = {},
      shape = { kind = "circle", radius = 2 },
      paint = {},
    },
  },
}
