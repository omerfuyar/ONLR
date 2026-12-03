-- The event family of blocks (DESIGN 6.8): an ira-script's functions that the engine calls (DESIGN 6.3), each a block that
-- starts a flow, with what the engine gives the function as its outputs. graph.lua builds each as the type's function of its
-- name, whose arguments are its outputs, and the flow that its output out leads on to as the function's body. A graph holds
-- one block of each event (wires.check), and a value that one gives reaches only the blocks of its own flow (its scope).
-- every is a function of none: it starts its flow from the type's update, each so many seconds, and a graph holds many.

-- A type of an event: the function's name, its label, its arguments in order, and those of them that are outputs, by kind.
-- A touch's id, which no kind of pin carries, is an argument and no output.
local function event(name, label, arguments, kinds)
  local outputs = {}
  for _, argument in ipairs(arguments) do
    if kinds[argument] then
      outputs[#outputs + 1] = { name = argument, kind = kinds[argument] }
    end
  end
  return {
    name = name,
    label = label,
    graphs = { "script" },
    event = name,
    arguments = arguments,
    inputs = {},
    outputs = outputs,
    flowOuts = { "out" },
    scope = "out",
  }
end

local NONE = {}
local DT = { dt = "number" }
local KEY = { key = "string", scancode = "string", isrepeat = "bool" }
local MOUSE = { x = "number", y = "number", button = "integer", istouch = "bool", presses = "integer" }
local TOUCH = { x = "number", y = "number", dx = "number", dy = "number", pressure = "number" }

---@type onlr.BlockType[]
return {
  event("load", "Load", {}, NONE),
  event("enable", "Enable", {}, NONE),
  event("start", "Start", {}, NONE),
  event("fixedUpdate", "Fixed Update", { "dt" }, DT),
  event("update", "Update", { "dt" }, DT),
  event("lateUpdate", "Late Update", { "dt" }, DT),
  event("keypressed", "Key Pressed", { "key", "scancode", "isrepeat" }, KEY),
  event("keyreleased", "Key Released", { "key", "scancode" }, KEY),
  event("mousepressed", "Mouse Pressed", { "x", "y", "button", "istouch", "presses" }, MOUSE),
  event("mousereleased", "Mouse Released", { "x", "y", "button", "istouch", "presses" }, MOUSE),
  event("touchpressed", "Touch Pressed", { "id", "x", "y", "dx", "dy", "pressure" }, TOUCH),
  event("touchmoved", "Touch Moved", { "id", "x", "y", "dx", "dy", "pressure" }, TOUCH),
  event("touchreleased", "Touch Released", { "id", "x", "y", "dx", "dy", "pressure" }, TOUCH),
  event("disable", "Disable", {}, NONE),
  event("destroy", "Destroy", {}, NONE),
  -- a function that node:send names (DESIGN 7.2), such as a package's, by the block's value name; its first argument is its
  -- output value, whose kind the input that it feeds decides, as an any pin's
  {
    name = "message",
    label = "Message",
    graphs = { "script" },
    event = "message",
    arguments = { "value" },
    options = { { name = "name", kind = "string", default = "" } },
    inputs = {},
    outputs = { { name = "value", kind = "any" } },
    flowOuts = { "out" },
    scope = "out",
  },
  -- starts its flow each so many seconds of its component's update, so it waits while its node is paused or the component is
  -- off: no function of its own, but a tick, the lines that the type's update runs for it each frame, before the Update
  -- block's flow. It runs at most once a frame, keeping what is left over, but never more than one wait, so a long frame
  -- makes it run again in the next, not many times at once. A graph holds many, each its own count (DESIGN 6.8).
  {
    name = "every",
    label = "Every",
    graphs = { "script" },
    event = "every",
    arguments = {},
    inputs = { { name = "seconds", kind = "number", default = 1 } },
    outputs = {},
    flowOuts = { "out" },
    scope = "out",
    ---@param ctx onlr.BlockBuild
    tick = function(ctx)
      local field = "self._every_" .. ctx.id
      local seconds = ctx.inputs.seconds
      return {
        ("%s = (%s or 0) + dt"):format(field, field),
        ("if %s >= %s then"):format(field, seconds),
        ("  %s = math.min(%s - %s, %s)"):format(field, field, seconds, seconds),
        { flow = "out", depth = 1 },
        "end",
      }
    end,
  },
}
