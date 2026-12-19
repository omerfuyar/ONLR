-- A node whose needy lacks the log that it needs: loading the file is an error, as the game adds no need (DESIGN 6.6).
---@type onlr.NodeFile
return {
  format = 1,
  id = "l4ck1n",
  name = "Lacking",
  components = {
    needy = {},
  },
}
