-- The save sample's top node: settings that a save keeps beside the root's nodes.
---@type onlr.NodeFile
return {
  format = 1,
  id = "t0p000",
  name = "Top",
  children = {
    {
      id = "s3tt1n",
      name = "Settings",
      components = {
        settings = {},
        onlr = {
          saved = {
            place = false,
            properties = { "settings.volume", "settings.name", "settings.tint" },
          },
        },
      },
    },
  },
}
