-- Instances of a node with tags: one that keeps the base's, one whose own list takes their place, and one with none.
---@type onlr.NodeFile
return {
  format = 1,
  id = "c4ve00",
  name = "Cave",
  children = {
    {
      id = "b4t111",
      instance = {
        base = "nodes/bat.lua",
      },
    },
    {
      id = "b4t222",
      instance = {
        base = "nodes/bat.lua",
        changes = {
          ["b4t000"] = {
            name = "Boss",
            tags = {
              "boss",
              "enemy",
            },
          },
        },
      },
    },
    {
      id = "b4t333",
      instance = {
        base = "nodes/bat.lua",
        changes = {
          ["b4t000"] = {
            name = "Tame",
            tags = {},
          },
        },
      },
    },
  },
}
