-- A hero drawn in Aseprite, whose file brings the animations idle and walk; the component adds a mark to one.
---@type onlr.NodeFile
return {
  format = 1,
  id = "h3r000",
  name = "Hero",
  components = {
    onlr = {
      animation = { animations = { { name = "walk", marks = { { frame = 3, name = "step" } } } } },
      sprite = { image = "images/hero.aseprite", origin = { x = 8, y = 8 } },
    },
    probe = {},
  },
}
