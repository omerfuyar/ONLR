-- The flow family of blocks (DESIGN 6.8): an ira-script's blocks that go on by a condition, run several flows in turn, or go
-- over a node's children, or wait. A flow block's build gives its lines, Lua statements, and in their places the flows that
-- its outputs lead on to, { flow = "ifTrue", depth = 1 }, each that many levels deeper than the block. graph.lua builds the
-- blocks that a flow leads on to there, so the code reads in the order that it runs. A type that waits across frames, as
-- delay, has a tick too: the lines that the type's update runs for it each frame (DESIGN 6.8).

---@type onlr.BlockType[]
local types = {
  -- goes on by ifTrue while its condition holds, else by ifFalse
  {
    name = "branch",
    label = "Branch",
    graphs = { "script" },
    inputs = { { name = "condition", kind = "bool", default = false } },
    outputs = {},
    flowIn = true,
    flowOuts = { "ifTrue", "ifFalse" },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local lines = { "if " .. ctx.inputs.condition .. " then", { flow = "ifTrue", depth = 1 } }
      if ctx.leads.ifFalse then
        lines[#lines + 1] = "else"
        lines[#lines + 1] = { flow = "ifFalse", depth = 1 }
      end
      lines[#lines + 1] = "end"
      return lines
    end,
  },
  -- runs its outputs one after another, as two jobs at one event need, since a graph holds one block of each event
  {
    name = "sequence",
    label = "Sequence",
    graphs = { "script" },
    inputs = {},
    outputs = {},
    flowIn = true,
    flowOuts = { "then1", "then2", "then3", "then4" },
    build = function()
      return { { flow = "then1" }, { flow = "then2" }, { flow = "then3" }, { flow = "then4" } }
    end,
  },
  -- runs do once for each child of a node, its own when no wire gives one, with the child and its index, from 1, then done.
  -- node:getChildren() gives a copy of the list as it stood when the loop started, so moving a child with node:setParent
  -- during do still visits every child (DESIGN 7.2).
  {
    name = "forEach",
    label = "For Each Child",
    graphs = { "script" },
    inputs = { { name = "node", kind = "node" } },
    outputs = { { name = "child", kind = "node" }, { name = "index", kind = "integer" } },
    flowIn = true,
    flowOuts = { "do", "done" },
    scope = "do",
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return {
        ("for %s, %s in ipairs(%s:getChildren()) do"):format(ctx.output("index"), ctx.output("child"), ctx.inputs.node),
        { flow = "do", depth = 1 },
        "end",
        { flow = "done" },
      }
    end,
  },
  -- goes on by done after so many seconds of its component's update, so it waits while its node is paused or the component
  -- is off. Started again while it waits, it does not start over (similar to Unreal's Delay). Its done is a function that it keeps on
  -- the component, which its tick calls (DESIGN 6.8).
  {
    name = "delay",
    label = "Delay",
    graphs = { "script" },
    inputs = { { name = "seconds", kind = "number", default = 1 } },
    outputs = {},
    flowIn = true,
    flowOuts = { "done" },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local field = "self._delay_" .. ctx.id
      return {
        ("if not %s then"):format(field),
        ("  %s = { left = %s }"):format(field, ctx.inputs.seconds),
        ("  %s.done = function()"):format(field),
        { flow = "done", depth = 2 },
        "  end",
        "end",
      }
    end,
    ---@param ctx onlr.BlockBuild
    tick = function(ctx)
      local field = "self._delay_" .. ctx.id
      return {
        ("if %s then"):format(field),
        ("  %s.left = %s.left - dt"):format(field, field),
        ("  if %s.left <= 0 then"):format(field),
        ("    local done = %s.done"):format(field),
        ("    %s = nil"):format(field),
        "    done()",
        "  end",
        "end",
      }
    end,
  },
}

-- what each type does, which the editor shows as its block's tooltip and its entry's in the list of blocks (DESIGN 13.9)
local DOCS = {
  branch = "Goes on by ifTrue when its condition holds, else by ifFalse, as Lua's if",
  sequence = "Runs then1, then then2, and so on, one after another",
  forEach = "Runs do once for each child of a node, its own when no wire gives one, then done",
  delay = "Waits so many seconds, then goes on by done. Started again while it waits, it does not start over",
}
for _, t in ipairs(types) do
  t.doc = t.doc or DOCS[t.name]
end

return types
