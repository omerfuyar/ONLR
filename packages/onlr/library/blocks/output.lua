-- The output family of blocks (DESIGN 6.8): the colour that an ira-shader gives. A graph has one block of a type that is its
-- result (wires.check), and graph.glsl returns its input from effect.

---@type onlr.BlockType[]
return {
  {
    name = "color",
    label = "Output",
    graphs = { "shader" },
    result = true,
    inputs = { { name = "color", kind = "color", default = { 1, 1, 1, 1 } } },
    outputs = {},
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return ctx.inputs.color
    end,
  },
}
