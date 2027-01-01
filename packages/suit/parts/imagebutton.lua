-- The part Picture button: a button of a picture, which the package's own stands for until the author picks one (DESIGN 11.13).
---@type onlr.NodeFile
return {
  format = 1,
  id = "imgbtn",
  name = "Picture button",
  components = {
    onlr = {
      anchor = { align = "center", valign = "middle" },
      shape = { height = 64, width = 64 },
    },
    suit = {
      imagebutton = { image = "packages/suit/images/picture.png" },
    },
  },
}
