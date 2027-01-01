-- The part Row: arranges what is put into it side by side (DESIGN 11.13). Two buttons fit.
---@type onlr.NodeFile
return {
  format = 1,
  id = "row000",
  name = "Row",
  components = {
    onlr = {
      anchor = { align = "center", valign = "middle" },
      shape = { height = 40, width = 336 },
    },
    suit = {
      layout = { direction = "row", gap = 16 },
    },
  },
}
