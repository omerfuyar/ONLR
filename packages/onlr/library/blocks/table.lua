-- The table family of blocks (DESIGN 6.8): a list's items, by their index from 1, as in Lua, and a table's fields, by a text
-- key. A table says nothing of what it holds, so an item's pin is any: it takes the kind of the first input that it feeds, as
-- the owner chose on 2026-12-22, and what the table holds is checked against that kind as the game runs. The blocks call
-- library/tables.lua, whose errors name them. Set, Add, Insert and Remove change the table that they are given, as Lua's
-- table.insert does, so a property's list keeps the change.

local HEAD = { 'local onlr_tables = require("onlr.library.tables")' }

local function heads()
  return HEAD
end

local TABLE = { name = "table", kind = "table" }
local INDEX = { name = "index", kind = "integer", default = 1 }
local KEY = { name = "key", kind = "string", default = "" }
local ITEM = { name = "item", kind = "any" }
local VALUE = { name = "item", kind = "any", default = 0 }

-- The Lua of a call of tables.lua: the table first, then the codes given, then the kind that a wire decided for the item,
-- when kept is true. A block without a table is an error with the block, as a method without its object is (call.lua).
local function call(ctx, fn, codes, kept)
  if not ctx.fed.table then
    error("needs its table: wire one into it, such as a list property's Get Property", 0)
  end
  local args = { ctx.inputs.table }
  for _, code in ipairs(codes or {}) do
    args[#args + 1] = code
  end
  if kept and ctx.decided then
    args[#args + 1] = ("%q"):format(ctx.decided)
  end
  return ("onlr_tables.%s(%s)"):format(fn, table.concat(args, ", "))
end

---@type onlr.BlockType[]
local types = {
  {
    name = "item",
    label = "Get Item",
    graphs = { "script" },
    inputs = { TABLE, INDEX },
    outputs = { ITEM },
    objects = true,
    heads = heads,
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return call(ctx, "item", { ctx.inputs.index }, true)
    end,
  },
  {
    name = "length",
    label = "Table Length",
    graphs = { "script" },
    inputs = { TABLE },
    outputs = { { name = "length", kind = "integer" } },
    heads = heads,
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return call(ctx, "length")
    end,
  },
  -- runs do once for each item of a list, with the item and its index, then done, as For Each Child goes over children
  {
    name = "forEach",
    label = "For Each Item",
    graphs = { "script" },
    inputs = { TABLE },
    outputs = { ITEM, { name = "index", kind = "integer" } },
    flowIn = true,
    flowOuts = { "do", "done" },
    scope = "do",
    objects = true,
    heads = heads,
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return {
        ("for %s, %s in %s do"):format(ctx.output("index"), ctx.output("item"), call(ctx, "each", nil, true)),
        { flow = "do", depth = 1 },
        "end",
        { flow = "done" },
      }
    end,
  },
  {
    name = "find",
    label = "Find Item",
    graphs = { "script" },
    inputs = { TABLE, VALUE },
    outputs = { { name = "index", kind = "integer" } },
    objects = true,
    heads = heads,
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return call(ctx, "find", { ctx.inputs.item }, true)
    end,
  },
  -- a new list of as many items as its option count says, each an input, all of one kind
  {
    name = "make",
    label = "Make List",
    graphs = { "script" },
    options = { { name = "count", choices = { "0", "1", "2", "3", "4", "5", "6", "7", "8" }, default = "2" } },
    pinsOf = { option = "count", rule = "items", side = "inputs" },
    inputs = {},
    outputs = { TABLE },
    objects = true,
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local items = {}
      for i = 1, tonumber(ctx.values.count) or 2 do
        items[i] = ctx.inputs["item" .. i]
      end
      return items[1] and "{ " .. table.concat(items, ", ") .. " }" or "{}"
    end,
  },
  {
    name = "set",
    label = "Set Item",
    graphs = { "script" },
    inputs = { TABLE, INDEX, VALUE },
    outputs = {},
    flowIn = true,
    flowOuts = { "out" },
    objects = true,
    heads = heads,
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return { call(ctx, "set", { ctx.inputs.index, ctx.inputs.item }), { flow = "out" } }
    end,
  },
  {
    name = "add",
    label = "Add Item",
    graphs = { "script" },
    inputs = { TABLE, VALUE },
    outputs = {},
    flowIn = true,
    flowOuts = { "out" },
    objects = true,
    heads = heads,
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return { call(ctx, "add", { ctx.inputs.item }), { flow = "out" } }
    end,
  },
  {
    name = "insert",
    label = "Insert Item",
    graphs = { "script" },
    inputs = { TABLE, INDEX, VALUE },
    outputs = {},
    flowIn = true,
    flowOuts = { "out" },
    objects = true,
    heads = heads,
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return { call(ctx, "insert", { ctx.inputs.index, ctx.inputs.item }), { flow = "out" } }
    end,
  },
  -- its item, what it took out, reaches the blocks after it, as a call's outputs do
  {
    name = "remove",
    label = "Remove Item",
    graphs = { "script" },
    inputs = { TABLE, INDEX },
    outputs = { ITEM },
    flowIn = true,
    flowOuts = { "out" },
    scope = "out",
    objects = true,
    heads = heads,
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local item = ctx.output("item")
      return { item .. " = " .. call(ctx, "remove", { ctx.inputs.index }, true), { flow = "out" }, declares = { item } }
    end,
  },
  {
    name = "field",
    label = "Get Field",
    graphs = { "script" },
    inputs = { TABLE, KEY },
    outputs = { { name = "value", kind = "any" } },
    objects = true,
    heads = heads,
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return call(ctx, "field", { ctx.inputs.key }, true)
    end,
  },
  {
    name = "hasField",
    label = "Has Field",
    graphs = { "script" },
    inputs = { TABLE, KEY },
    outputs = { { name = "has", kind = "bool" } },
    heads = heads,
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return call(ctx, "has", { ctx.inputs.key })
    end,
  },
  {
    name = "setField",
    label = "Set Field",
    graphs = { "script" },
    inputs = { TABLE, KEY, { name = "value", kind = "any", default = 0 } },
    outputs = {},
    flowIn = true,
    flowOuts = { "out" },
    objects = true,
    heads = heads,
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      return { call(ctx, "setField", { ctx.inputs.key, ctx.inputs.value }), { flow = "out" } }
    end,
  },
}

-- what each type does, which the editor shows as its block's tooltip and its entry's in the list of blocks (DESIGN 13.9)
local DOCS = {
  item = "Gives an item of a list by its index, from 1",
  length = "Gives how many items a list has",
  forEach = "Runs do once for each item of a list, then done",
  find = "Gives the index of the first item that equals a value, or 0 when there is none",
  make = "Makes a new list of the items given",
  set = "Changes an item of a list",
  add = "Adds an item at the end of a list",
  insert = "Puts an item into a list at an index, before the item that was there",
  remove = "Takes an item out of a list, and gives it",
  field = "Gives a field of a table by its name",
  hasField = "Tells whether a table has a field of a name",
  setField = "Changes a field of a table, or adds it",
}
for _, t in ipairs(types) do
  t.doc = t.doc or DOCS[t.name]
end

return types
