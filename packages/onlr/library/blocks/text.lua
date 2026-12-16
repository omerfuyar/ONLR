-- The text family of blocks (DESIGN 6.8): an ira-script's work on texts with Lua's patterns, as string.match, string.find,
-- string.gmatch and string.gsub take them, so Copy as Lua script gives the same pattern. An ira-shader has no texts, so no
-- text blocks.

local wires = require("onlr.library.wires")

local PATTERN = "(%a+)"

---@param code string
---@return string
local function quoted(code)
  return (("%q"):format(code):gsub("\\\n", "\\n"))
end

---@type onlr.BlockType[]
local types = {
  -- a pattern's captures, each an output, capture1 and on: a text, or a place for (); found tells whether it matched at all
  {
    name = "match",
    label = "Match",
    graphs = { "script" },
    options = { { name = "pattern", kind = "string", default = PATTERN } },
    pinsOf = { option = "pattern", rule = "captures" },
    inputs = { { name = "text", kind = "string", default = "" } },
    outputs = { { name = "found", kind = "bool" } },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local pattern = quoted(ctx.values.pattern or PATTERN)
      local call = ("string.match(%s, %s)"):format(ctx.inputs.text, pattern)
      local out = { found = ("string.find(%s, %s) ~= nil"):format(ctx.inputs.text, pattern) }
      -- a capture that does not match is an empty text, or 0 for a place, so the blocks after it get a value of its kind
      local kinds = wires.captures(ctx.values.pattern or PATTERN) or {}
      for n, kind in ipairs(kinds) do
        out["capture" .. n] = ("(select(%d, %s) or %s)"):format(n, call, kind == "number" and "0" or '""')
      end
      return out
    end,
  },
  -- the text with each match of the pattern replaced, and how many were
  {
    name = "replace",
    label = "Replace",
    graphs = { "script" },
    options = { { name = "pattern", kind = "string", default = PATTERN } },
    pinsOf = { option = "pattern", rule = "pattern" },
    inputs = { { name = "text", kind = "string", default = "" }, { name = "replacement", kind = "string", default = "%1" } },
    outputs = { { name = "text", kind = "string" }, { name = "count", kind = "integer" } },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local call = ("string.gsub(%s, %s, %s)"):format(ctx.inputs.text, quoted(ctx.values.pattern or PATTERN),
        ctx.inputs.replacement)
      return { text = "(" .. call .. ")", count = "select(2, " .. call .. ")" }
    end,
  },
  -- where the pattern is in the text, from init, as string.find gives it: its captures, whether it is there, and the places of
  -- its first and last letters, 0 when it is not
  {
    name = "find",
    label = "Find",
    graphs = { "script" },
    options = { { name = "pattern", kind = "string", default = PATTERN } },
    pinsOf = { option = "pattern", rule = "captures" },
    inputs = { { name = "text", kind = "string", default = "" }, { name = "init", kind = "integer", default = 1 } },
    outputs = { { name = "found", kind = "bool" }, { name = "first", kind = "integer" }, { name = "last", kind = "integer" } },
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local call = ("string.find(%s, %s, %s)"):format(ctx.inputs.text, quoted(ctx.values.pattern or PATTERN), ctx.inputs.init)
      local out = { found = call .. " ~= nil", first = ("(%s or 0)"):format(call),
        last = ("(select(2, %s) or 0)"):format(call) }
      for n, kind in ipairs(wires.captures(ctx.values.pattern or PATTERN) or {}) do
        out["capture" .. n] = ("(select(%d, %s) or %s)"):format(n + 2, call, kind == "number" and "0" or '""')
      end
      return out
    end,
  },
  -- runs its do once for each match of the pattern in the text, as string.gmatch gives them, with its captures, or the whole
  -- match when the pattern has none, and index, from 1, as For Each Child does; then done
  {
    name = "forEachMatch",
    label = "For Each Match",
    graphs = { "script" },
    options = { { name = "pattern", kind = "string", default = PATTERN } },
    pinsOf = { option = "pattern", rule = "captures", whole = true },
    inputs = { { name = "text", kind = "string", default = "" } },
    outputs = { { name = "index", kind = "integer" } },
    flowIn = true,
    flowOuts = { "do", "done" },
    scope = "do",
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local names = {}
      local kinds = wires.captures(ctx.values.pattern or PATTERN) or {}
      for n = 1, #kinds do
        names[n] = ctx.output("capture" .. n)
      end
      if not names[1] then
        names[1] = ctx.output("match")
      end
      local index = ctx.output("index")
      return {
        "do",
        ("  local %s = 0"):format(index),
        ("  for %s in string.gmatch(%s, %s) do"):format(table.concat(names, ", "), ctx.inputs.text,
          quoted(ctx.values.pattern or PATTERN)),
        ("    %s = %s + 1"):format(index, index),
        { flow = "do", depth = 2 },
        "  end",
        "end",
        { flow = "done" },
      }
    end,
  },
}

-- what each type does, which the editor shows as its block's tooltip and its entry's in the list of blocks (DESIGN 13.9)
local DOCS = {
  match = "Finds a Lua pattern in a text and gives its captures, and whether it was found",
  replace = "Replaces each match of a Lua pattern in a text, and gives how many it replaced",
  find = "Where a text or a pattern first is in a text",
  forEachMatch = "Runs do once for each match of a Lua pattern in a text, with its captures, then done",
}
for _, t in ipairs(types) do
  t.doc = t.doc or DOCS[t.name]
end

return types
