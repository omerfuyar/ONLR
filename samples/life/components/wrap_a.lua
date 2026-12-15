-- One of two types that draw their node as a group, in the game and in the node view: each notes when it starts and ends, so the
-- test reads that the first in the node's order is outermost (DESIGN 6.5).
local log = require("shared.log")

---@class wrap_a : onlr.Component
local Wrap = {}

function Wrap:drawTree(draw)
  log.add("a tree")
  draw()
  log.add("a tree end")
end

function Wrap:drawTreeEditor(draw)
  log.add("a editor")
  draw()
  log.add("a editor end")
end

return Wrap
