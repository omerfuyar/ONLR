-- Warns where the engine's own note of what it calls is another component's: after a caught error, and after a drawTree drew its nodes.
local onlr = require("onlr")

---@class warner : onlr.Component
local Warner = {}

function Warner:start()
  self.child = onlr.tree.newNode("Refused", self.node)
  self.quiet = self.child:addComponent("quiet")
  pcall(self.child.addComponent, self.child, "refusing")
  onlr.warn("after a caught error")
end

function Warner:drawTree(nodes)
  nodes()
  onlr.warn("after its nodes were drawn")
end

function Warner:tell()
  self.quiet:help(function()
    onlr.warn("from a function of another's")
  end)
end

return Warner
