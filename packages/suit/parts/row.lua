-- The part Row: arranges what is put into it side by side, and is as large as that (DESIGN 11.13).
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
      layout = { direction = "row", fit = true, gap = 16 },
    },
  },
}
