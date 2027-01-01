-- The part Column: arranges what is put into it below each other, and is as large as that (DESIGN 11.13).
---@type onlr.NodeFile
return {
  format = 1,
  id = "column",
  name = "Column",
  components = {
    onlr = {
      anchor = { align = "center", valign = "middle" },
      shape = { height = 184, width = 160 },
    },
    suit = {
      layout = { fit = true },
    },
  },
}
