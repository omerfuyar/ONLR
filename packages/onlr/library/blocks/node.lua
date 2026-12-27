-- The node family of blocks (DESIGN 6.8): an ira-script's node, its place, its name and its other components, and the tree's
-- root and top, as a script reaches them through self.node and onlr.tree (DESIGN 6.1, 7.2). Each block's input node is the
-- component's own node when no wire gives one, so the same blocks reach a child that a For Each Child gives. A block names
-- what it reaches in its values, its options, which the block shows as fields: a part of the place, a component type, or a
-- message and its arguments.

-- The node's fields that Get Node Field and Set Node Field reach, its place (DESIGN 7.2): each a number, and pos and scl, the
-- vectors of posX and posY and of sclX and sclY.
local PLACE = { "posX", "posY", "pos", "rot", "sclX", "sclY", "scl" }
local VECTORS = { pos = { "posX", "posY" }, scl = { "sclX", "sclY" } }

local NODE = { name = "node", kind = "node" }

-- The part of the place that a block names, or an error that the builder gives with the block.
local function part(ctx)
  local name = ctx.values.name
  for _, p in ipairs(PLACE) do
    if p == name then
      return name
    end
  end
  error(("%s is no part of a node's place: one of %s"):format(tostring(name), table.concat(PLACE, ", ")), 0)
end


---@type onlr.BlockType[]
local types = {
  {
    name = "get",
    label = "Get Node Field",
    graphs = { "script" },
    options = { { name = "name", choices = PLACE, default = "posX" } },
    pinsOf = { option = "name", rule = "field", side = "outputs" },
    inputs = { NODE },
    outputs = {},
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local name, node = part(ctx), ctx.inputs.node
      local fields = VECTORS[name]
      if fields then
        return ("{ x = %s.%s, y = %s.%s }"):format(node, fields[1], node, fields[2])
      end
      return node .. "." .. name
    end,
  },
  {
    name = "set",
    label = "Set Node Field",
    graphs = { "script" },
    options = { { name = "name", choices = PLACE, default = "posX" } },
    pinsOf = { option = "name", rule = "field", side = "inputs" },
    inputs = { NODE },
    outputs = {},
    flowIn = true,
    flowOuts = { "out" },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local name, node, value = part(ctx), ctx.inputs.node, ctx.inputs.value
      local fields = VECTORS[name]
      if fields then
        -- a literal, which no wire gives, is read in brackets: ({ x = 0, y = 0 }).x
        value = ctx.fed.value and value or "(" .. value .. ")"
        return { ("%s.%s, %s.%s = %s.x, %s.y"):format(node, fields[1], node, fields[2], value, value), { flow = "out" } }
      end
      return { node .. "." .. name .. " = " .. value, { flow = "out" } }
    end,
  },
  -- the node's name, a plain field of it, as a script's self.node.name (DESIGN 7.2)
  {
    name = "getName",
    label = "Get Name",
    graphs = { "script" },
    inputs = { NODE },
    outputs = { { name = "name", kind = "string" } },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return ctx.inputs.node .. ".name"
    end,
  },
  {
    name = "setName",
    label = "Set Name",
    graphs = { "script" },
    inputs = { NODE, { name = "name", kind = "string", default = "" } },
    outputs = {},
    flowIn = true,
    flowOuts = { "out" },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return { ctx.inputs.node .. ".name = " .. ctx.inputs.name, { flow = "out" } }
    end,
  },
  -- another component of a node, of the type that the block names, as a script's self.node.components.door: an object of the
  -- type's class, which the property family's Get and Set read and write, and whose methods the calls take (DESIGN 6.8). A
  -- node without that component gives nil, which is an error where it is used, as in a script.
  {
    name = "getComponent",
    label = "Get Component",
    graphs = { "script" },
    options = { { name = "type", kind = "string", default = "", types = true } },
    pinsOf = { option = "type", rule = "component" },
    inputs = { NODE },
    outputs = {},
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local code = ctx.inputs.node .. ".components"
      for piece in (ctx.values.type .. "."):gmatch("([^%.]*)%.") do
        code = code .. "." .. piece
      end
      return code
    end,
  },
  -- the tree's root, its node file and the top node, onlr.tree.root, rootFile and top, as a script reads them (DESIGN 5, 7.2)
  {
    name = "root",
    label = "Root",
    graphs = { "script" },
    inputs = {},
    outputs = { { name = "node", kind = "node" } },
    build = function()
      return "onlr.tree.root"
    end,
  },
  {
    name = "rootFile",
    label = "Root File",
    graphs = { "script" },
    inputs = {},
    outputs = { { name = "file", kind = "string" } },
    build = function()
      return "onlr.tree.rootFile"
    end,
  },
  {
    name = "top",
    label = "Top Node",
    graphs = { "script" },
    inputs = {},
    outputs = { { name = "node", kind = "node" } },
    build = function()
      return "onlr.tree.top"
    end,
  },
  -- node:send (DESIGN 7.2): calls the function of the name in each of the node's components that runs and has it, with its
  -- arguments, which the option arguments names as the block's inputs, as a Message's names its outputs; an input without a
  -- wire passes nil
  {
    name = "send",
    label = "Send",
    graphs = { "script" },
    options = { { name = "name", kind = "string", default = "" }, { name = "arguments", kind = "string", default = "" } },
    pinsOf = { option = "arguments", rule = "arguments", side = "inputs" },
    inputs = { NODE },
    outputs = {},
    flowIn = true,
    flowOuts = { "out" },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local name = ctx.values.name
      if type(name) ~= "string" or name == "" then
        error("names no message", 0)
      end
      local args = { ("%q"):format(name) }
      for _, argument in ipairs(ctx.arguments or {}) do
        args[#args + 1] = ctx.fed[argument] and ctx.inputs[argument] or "nil"
      end
      while args[#args] == "nil" do
        args[#args] = nil
      end
      return { ("%s:send(%s)"):format(ctx.inputs.node, table.concat(args, ", ")), { flow = "out" } }
    end,
  },
}

-- what each type does, which the editor shows as its block's tooltip and its entry's in the list of blocks (DESIGN 13.9)
local DOCS = {
  get = "Gives a node's place: its x, y, turn or scale",
  set = "Changes a node's place: its x, y, turn or scale",
  getName = "Gives a node's name",
  setName = "Changes a node's name",
  getComponent = "Gives a node's component of a type, to get its properties or call its functions",
  root = "The root of the tree, the node of the level that plays",
  rootFile = "The node file of the level that plays, which loadRoot takes to start it again",
  top = "The top node, which the project keeps for the whole game, above every level",
  send = "Calls a function by its name on each component of a node that has it, as node:send",
}
for _, t in ipairs(types) do
  t.doc = t.doc or DOCS[t.name]
end

return types
