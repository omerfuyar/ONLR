-- The call family (DESIGN 6.8): a block that calls a function of LÖVE's, the engine's or the project's, which the list
-- offers from their annotations (annotations.lua). The block keeps its call, its code and its pins, in its file, so the
-- engine builds it without reading annotations. A call is a flow block, which runs where its flow puts it and whose outputs
-- reach the blocks after it; a pure call, such as love.math.noise, is a value block, as Add is. An ira-shader calls the GLSL
-- functions of the project's shared/, each a value block, whose file the built shader holds.

-- The Lua of a call: its code and its arguments, a method's first input being its object. A parameter that may be left out
-- and has no wire and no value is nil, and nils at the end are left out, as LÖVE counts its arguments.
local function callCode(ctx, call)
  local args = {}
  for i, pin in ipairs((ctx.form or call).inputs) do
    local value = ctx.values[pin.name]
    if pin.optional and not ctx.fed[pin.name] and (value == nil or value == "") then
      args[i] = "nil"
    else
      args[i] = ctx.inputs[pin.name]
    end
  end
  while args[#args] == "nil" do
    args[#args] = nil
  end
  if call.method then
    local object = table.remove(args, 1) or "nil"
    -- a method needs its object, which no default gives: an error with the block, not Lua's nil:get (DESIGN 6.8)
    if object == "nil" then
      local pin = (ctx.form or call).inputs[1]
      error(("%s needs its %s: wire a Get Component of %s into it"):format(call.label, pin and pin.name or "object",
        pin and pin.kind or "its type"), 0)
    end
    return ("%s:%s(%s)"):format(object, call.code, table.concat(args, ", "))
  end
  return ("%s(%s)"):format(call.code, table.concat(args, ", "))
end

---@type onlr.BlockType[]
return {
  {
    name = "function",
    label = "Call",
    graphs = { "script", "shader" },
    -- the list offers each call of the annotations in its place, not this type, whose pins are the call's (wires.typeOf)
    listed = false,
    pinsOf = { rule = "call" },
    inputs = {},
    outputs = {},
    flowIn = true,
    flowOuts = { "out" },
    scope = "out",
    ---@param ctx onlr.BlockBuild
    build = function(ctx)
      local call = ctx.call --[[@as onlr.Call]]
      local code = callCode(ctx, call)
      -- a function of several forms gives the chosen form's values (DESIGN 6.8)
      local outputs = (ctx.form or call).outputs
      if call.pure then
        if #outputs == 1 then
          return code
        end
        local out = {}
        for i, pin in ipairs(outputs) do
          out[pin.name] = ("(select(%d, %s))"):format(i, code)
        end
        return out
      end
      local names = {}
      for i, pin in ipairs(outputs) do
        names[i] = ctx.output(pin.name)
      end
      -- its outputs are declared before the values that it takes, which a do holds, so the blocks after it reach them
      return { names[1] and ("%s = %s"):format(table.concat(names, ", "), code) or code, { flow = "out" }, declares = names }
    end,
  },
}
