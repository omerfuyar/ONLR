---@type onlr.NodeFile
return {
  format = 1,
  id = "st4rt0",
  name = "Start",
  children = {
    {
      id = "d00r00",
      name = "Door",
      components = {
        door = {
          speed = 4,
        },
        watch = {},
      },
      children = {
        {
          id = "ch1ld1",
          name = "A",
        },
        {
          id = "ch1ld2",
          name = "B",
        },
        {
          id = "ch1ld3",
          name = "C",
        },
      },
    },
    {
      id = "t1mer0",
      name = "Timer",
      components = {
        timers = {},
      },
    },
    {
      id = "t1mer1",
      name = "Paused",
      components = {
        timers = {},
      },
    },
    {
      id = "v3ct0r",
      name = "Vectors",
      components = {
        vectors = {},
      },
    },
    {
      id = "l0n3ly",
      name = "Lonely",
      components = {
        broken = {},
      },
    },
  },
}
