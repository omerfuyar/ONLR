-- The property family of blocks (DESIGN 6.8): a graph's own properties, and in an ira-script another component's, which a
-- wire into its input component gives, from a Get Component, as a script reads self.open or door.open. A block names one in
-- its values' name, and its pin of the kind "property" has that property's kind (wires.lua), or another component's, which
-- the editor keeps in its values' kind. In an ira-script a property is a field of the component, which
-- the engine's functions reach as self, as a script's are (DESIGN 6.2); in an ira-shader it is a value of the shader, which
-- its code names (DESIGN 6.7). set, which a flow runs, is an ira-script's only.

-- the component whose property it is: its own when no wire gives one, as a node input is its own node; an ira-script's only
local COMPONENT = { name = "component", kind = "onlr.Component", graphs = { "script" } }

---@type onlr.BlockType[]
return {
  {
    name = "get",
    label = "Get",
    graphs = { "script", "shader" },
    property = true,
    inputs = { COMPONENT },
    outputs = { { name = "value", kind = "property" } },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local name = ctx.values.name
      if ctx.graph == "shader" then
        -- a whole number's value is a float in the built GLSL, as the pins' numbers are
        return ctx.property.kind == "integer" and "float(" .. name .. ")" or name
      end
      return ctx.field(ctx.inputs.component, name)
    end,
  },
  {
    name = "set",
    label = "Set",
    graphs = { "script" },
    property = true,
    inputs = { COMPONENT, { name = "value", kind = "property" } },
    outputs = {},
    flowIn = true,
    flowOuts = { "out" },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return { ctx.field(ctx.inputs.component, ctx.values.name) .. " = " .. ctx.inputs.value, { flow = "out" } }
    end,
  },
}
