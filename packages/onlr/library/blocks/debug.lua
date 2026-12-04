-- The debug family of blocks (DESIGN 6.8): print, which writes a value as Lua's print does. Played from the editor, each line
-- that the game prints shows in its console (DESIGN 12.1).

---@type onlr.BlockType[]
local types = {
  {
    name = "print",
    label = "Print",
    graphs = { "script" },
    inputs = { { name = "value", kind = "any", default = 0 } },
    outputs = {},
    flowIn = true,
    flowOuts = { "out" },
    -- a vector prints as its x and y, and a colour as its four numbers, not as a table's address
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local value = ctx.inputs.value
      -- a field's vector is a table's literal, which Lua indexes only in brackets
      local indexed = value:sub(1, 1) == "{" and "(" .. value .. ")" or value
      local line
      if ctx.any == "vector" then
        line = ("print(%s.x, %s.y)"):format(indexed, indexed)
      elseif ctx.any == "color" then
        line = ("print(unpack(%s))"):format(value)
      else
        line = ("print(%s)"):format(value)
      end
      return { line, { flow = "out" } }
    end,
  },
}

-- what each type does, which the editor shows as its block's tooltip and its entry's in the list of blocks (DESIGN 13.9)
local DOCS = {
  print = "Prints a value in the console",
}
for _, t in ipairs(types) do
  t.doc = t.doc or DOCS[t.name]
end

return types
