-- The property family of blocks (DESIGN 6.8): a graph's own properties. A block names one in its values' name, and its pin
-- of the kind "property" has that property's kind (wires.lua). In an ira-script a property is a field of the component, which
-- the engine's functions reach as self, as a script's are (DESIGN 6.2); in an ira-shader it is a value of the shader, which
-- its code names (DESIGN 6.7). set, which a flow runs, comes with the flow's blocks.

---@type onlr.BlockType[]
return {
  {
    name = "get",
    label = "Get",
    graphs = { "script", "shader" },
    property = true,
    inputs = {},
    outputs = { { name = "value", kind = "property" } },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local name = ctx.values.name
      if ctx.graph == "shader" then
        -- a whole number's value is a float in the built GLSL, as the pins' numbers are
        return ctx.property.kind == "integer" and "float(" .. name .. ")" or name
      end
      if name:match("^[%a_][%w_]*$") then
        return "self." .. name
      end
      return ("self[%q]"):format(name)
    end,
  },
}
