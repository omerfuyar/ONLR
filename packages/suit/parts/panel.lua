-- The part Panel: a filled box that arranges what is put into it below each other, and is as large as that
-- (DESIGN 11.13).
---@type onlr.NodeFile
return {
  format = 1,
  id = "panel0",
  name = "Panel",
  components = {
    onlr = {
      anchor = { align = "center", valign = "middle" },
      paint = { color = { 0.12, 0.13, 0.16, 0.95 } },
      shape = { height = 216, width = 192 },
    },
    suit = {
      layout = { fit = true, padding = { x = 16, y = 16 } },
    },
  },
}
