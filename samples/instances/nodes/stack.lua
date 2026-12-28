-- Two instances of one node file, the second under the first, where a change adds it.
---@type onlr.NodeFile
return {
  format = 1,
  id = "st4ck0",
  name = "Stack",
  children = {
    {
      id = "l0w3r0",
      instance = {
        base = "nodes/coin.lua",
        changes = {
          ["c0in7x"] = {
            children = {
              {
                id = "upp3r0",
                instance = {
                  base = "nodes/coin.lua",
                  changes = {
                    ["c0in7x"] = {
                      posY = -24,
                    },
                  },
                },
              },
            },
          },
        },
      },
    },
  },
}
