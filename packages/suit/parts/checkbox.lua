-- The part Checkbox: a box that a click ticks, with a text beside it (DESIGN 11.13).
---@type onlr.NodeFile
return {
  format = 1,
  id = "check0",
  name = "Checkbox",
  components = {
    onlr = {
      anchor = { align = "center", valign = "middle" },
      shape = { height = 24, width = 160 },
    },
    suit = {
      checkbox = {},
    },
  },
}
