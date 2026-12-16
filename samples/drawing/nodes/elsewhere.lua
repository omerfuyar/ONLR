-- Two nodes that draw at their place: the first gives bounds far out of a view of it, the second none (DESIGN 12.4).
---@type onlr.NodeFile
return {
  format = 1,
  id = "e1sewh",
  name = "Elsewhere",
  components = {
    elsewhere = {},
  },
  children = {
    {
      id = "n0bnds",
      name = "No bounds",
      posX = 16,
      posY = 16,
      components = {
        elsewhere = {
          far = false,
        },
      },
    },
  },
}
