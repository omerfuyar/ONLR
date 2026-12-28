-- A node file cannot hold itself, also not where a change of an instance in it adds it.
---@type onlr.NodeFile
return {
  format = 1,
  id = "4dd3r0",
  name = "Adder",
  children = {
    {
      id = "c0in01",
      instance = {
        base = "nodes/coin.lua",
        changes = {
          ["c0in7x"] = {
            children = {
              {
                id = "s3lf01",
                instance = {
                  base = "nodes/adder.lua",
                },
              },
            },
          },
        },
      },
    },
  },
}
