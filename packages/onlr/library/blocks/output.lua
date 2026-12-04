-- The output family of blocks (DESIGN 6.8): the colour that an ira-shader gives. A graph has one block of a type that is its
-- result (wires.check), and graph.glsl returns its input from effect.

---@type onlr.BlockType[]
local types = {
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

-- what each type does, which the editor shows as its block's tooltip and its entry's in the list of blocks (DESIGN 13.9)
local DOCS = {
  color = "The colour that the shader draws for each pixel: every ira-shader ends here",
}
for _, t in ipairs(types) do
  t.doc = t.doc or DOCS[t.name]
end

return types
