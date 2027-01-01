-- The part Slider: a number that the player drags (DESIGN 11.13).
---@type onlr.NodeFile
return {
  format = 1,
  id = "slider",
  name = "Slider",
  components = {
    onlr = {
      anchor = { align = "center", valign = "middle" },
      shape = { height = 20, width = 160 },
    },
    suit = {
      slider = {},
    },
  },
}
