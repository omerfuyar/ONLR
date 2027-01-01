-- The part Button: a button with a text (DESIGN 11.13).
---@type onlr.NodeFile
return {
  format = 1,
  id = "button",
  name = "Button",
  components = {
    onlr = {
      anchor = { align = "center", valign = "middle" },
      shape = { height = 40, width = 160 },
    },
    suit = {
      button = {},
    },
  },
}
