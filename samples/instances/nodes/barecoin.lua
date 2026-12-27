-- A variant that takes away the files and the node that its base names: an empty text names nothing.
---@type onlr.NodeFile
return {
  format = 1,
  id = "b4r3c0",
  instance = {
    base = "nodes/coin.lua",
    changes = {
      ["c0in7x"] = {
        name = "Bare coin",
        components = {
          coin = {
            box = {
              shown = "",
            },
            glint = "",
            next = "",
          },
        },
      },
    },
  },
}
