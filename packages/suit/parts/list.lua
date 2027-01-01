-- The part List: a filled box of one size that arranges what is put into it below each other, and scrolls what does not fit (DESIGN 11.13).
---@type onlr.NodeFile
return {
  format = 1,
  id = "l1st00",
  name = "List",
  components = {
    onlr = {
      anchor = { align = "center", valign = "middle" },
      paint = { color = { 0.12, 0.13, 0.16, 0.95 } },
      shape = { height = 216, width = 192 },
    },
    suit = {
      layout = { padding = { x = 16, y = 16 }, scroll = true },
    },
  },
}
