-- The node family of blocks (DESIGN 6.8): an ira-script's node, its place and its other components, as a script reaches them
-- through self.node (DESIGN 6.1, 7.2). Each block's input node is the component's own node when no wire gives one, so the same
-- blocks reach a child that a For Each Child gives. A block names what it reaches in its values, its options, which the block
-- shows as fields: a part of the place, a component type and a property of it, or a message.

-- The parts of a node's place, its plain fields (DESIGN 7.2).
local PLACE = { "posX", "posY", "rot", "sclX", "sclY" }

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

-- The Lua of the property of the component that a block names: node.components.bump.body.speed, as a script reads it
-- (DESIGN 6.1). A node without that component is an error that names the block, as indexing nil is.
local function property(ctx)
  local typeName, name = ctx.values.type, ctx.values.name
  if type(typeName) ~= "string" or typeName == "" then
    error("names no component type", 0)
  elseif type(name) ~= "string" or name == "" then
    error("names no property of " .. typeName, 0)
  end
  local code = ctx.inputs.node .. ".components"
  for piece in (typeName .. "."):gmatch("([^%.]*)%.") do
    if not ctx.isName(piece) then
      error(("%s is no type's name: each part of it is a name in Lua"):format(typeName), 0)
    end
    code = code .. "." .. piece
  end
  return ctx.field(code, name)
end

local COMPONENT = { { name = "type", kind = "string", default = "" }, { name = "name", kind = "string", default = "" } }

---@type onlr.BlockType[]
return {
  {
    name = "get",
    label = "Get Place",
    graphs = { "script" },
    options = { { name = "name", choices = PLACE, default = "posX" } },
    inputs = { NODE },
    outputs = { { name = "value", kind = "number" } },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return ctx.inputs.node .. "." .. part(ctx)
    end,
  },
  {
    name = "set",
    label = "Set Place",
    graphs = { "script" },
    options = { { name = "name", choices = PLACE, default = "posX" } },
    inputs = { NODE, { name = "value", kind = "number", default = 0 } },
    outputs = {},
    flowIn = true,
    flowOuts = { "out" },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return { ctx.inputs.node .. "." .. part(ctx) .. " = " .. ctx.inputs.value, { flow = "out" } }
    end,
  },
  -- a property of another component, of a type that the block names, as a script's self.node.components.door.open
  {
    name = "getComponent",
    label = "Get Component",
    graphs = { "script" },
    options = COMPONENT,
    inputs = { NODE },
    outputs = { { name = "value", kind = "any" } },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return property(ctx)
    end,
  },
  {
    name = "setComponent",
    label = "Set Component",
    graphs = { "script" },
    options = COMPONENT,
    inputs = { NODE, { name = "value", kind = "any", default = 0 } },
    outputs = {},
    flowIn = true,
    flowOuts = { "out" },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return { property(ctx) .. " = " .. ctx.inputs.value, { flow = "out" } }
    end,
  },
  -- node:send (DESIGN 7.2): calls the function of the name in each of the node's components that runs and has it, with the
  -- value when a wire gives one; a graph's Message block of the name is such a function
  {
    name = "send",
    label = "Send",
    graphs = { "script" },
    options = { { name = "name", kind = "string", default = "" } },
    inputs = { NODE, { name = "value", kind = "any", default = 0 } },
    outputs = {},
    flowIn = true,
    flowOuts = { "out" },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local name = ctx.values.name
      if type(name) ~= "string" or name == "" then
        error("names no message", 0)
      end
      local args = ("%q"):format(name)
      if ctx.fed.value then
        args = args .. ", " .. ctx.inputs.value
      end
      return { ("%s:send(%s)"):format(ctx.inputs.node, args), { flow = "out" } }
    end,
  },
}
