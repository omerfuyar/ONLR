-- The value family of blocks (DESIGN 6.8): a value typed once, which its output gives to as many wires as take it, so a number
-- that three blocks use is changed in one place. Each holds its value in a field that no wire feeds, a fixed input, and builds
-- as that value, a literal.

-- A Value block of a kind: its label, the kinds of graph that offer it and the value of a new block.
local function value(name, label, kind, graphs, default)
  return {
    name = name,
    label = label,
    graphs = graphs,
    inputs = { { name = "value", kind = kind, default = default, fixed = true } },
    outputs = { { name = name, kind = kind } },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return ctx.inputs.value
    end,
  }
end

---@type onlr.BlockType[]
local types = {
  value("number", "Number", "number", { "script", "shader" }, 0),
  value("text", "Text", "string", { "script" }, ""),
  value("toggle", "Toggle", "bool", { "script", "shader" }, false),
  value("vector", "Vector", "vector", { "script", "shader" }, { 0, 0 }),
  value("color", "Color", "color", { "script", "shader" }, { 1, 1, 1, 1 }),
}

-- what each type does, which the editor shows as its block's tooltip and its entry's in the list of blocks (DESIGN 13.9)
local DOCS = {
  number = "A number typed once, for as many blocks as use it",
  text = "A text typed once, for as many blocks as use it",
  toggle = "A toggle set once, for as many blocks as use it",
  vector = "A vector typed once, for as many blocks as use it",
  color = "A color chosen once, for as many blocks as use it",
}
for _, t in ipairs(types) do
  t.doc = t.doc or DOCS[t.name]
end

return types
