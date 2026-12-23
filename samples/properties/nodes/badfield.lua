-- A node file with a wrong field type, which the test loads to check validation.
---@type onlr.NodeFile
return {
  format = 1,
  id = "b4dfld",
  name = "BadField",
  ---@diagnostic disable-next-line: assign-type-mismatch
  posX = "left",
}
