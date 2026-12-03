-- The text family of blocks (DESIGN 6.8): an ira-script's work on texts with Lua's patterns, as string.match and string.gsub
-- take them, so Copy as Lua Script gives the same pattern. An ira-shader has no texts, so no text blocks.

local wires = require("onlr.library.wires")

local PATTERN = "(%a+)"

---@param code string
---@return string
local function quoted(code)
  return (("%q"):format(code):gsub("\\\n", "\\n"))
end

---@type onlr.BlockType[]
return {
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
}
