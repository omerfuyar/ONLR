-- ONLR's editor plugin (DESIGN 13.1).
---@type ecs.Manifest
return {
  name = "onlr",
  version = "0.1.0",
  api = 10,
  type = "lua",
  description = "ONLR editor panels, runners, preview link, and project exporter",
  depends = {
    console = "0.1", files = "0.1", git = "0.1", viewer = "0.1", ui = "0.1", draw = "0.1", gpu = "0.1", fs = "0.1", process = "0.1", net = "0.1",
    compress = "0.1", image = "0.1", hash = "0.1", web = "0.1", history = "0.1", settings = "0.1",
    parse = "0.1", mcp = "0.1",
  },
}
