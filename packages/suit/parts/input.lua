-- The part Text field: a line that the player types in (DESIGN 11.13).
---@type onlr.NodeFile
return {
  format = 1,
  id = "input0",
  name = "Text field",
  components = {
    onlr = {
      anchor = { align = "center", valign = "middle" },
      shape = { height = 32, width = 160 },
    },
    suit = {
      input = {},
    },
  },
}
