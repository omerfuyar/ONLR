-- The event family of blocks (DESIGN 6.8): an ira-script's functions that the engine calls (DESIGN 6.3), each a block that
-- starts a flow, with what the engine gives the function as its outputs. graph.lua builds each as the type's function of its
-- name, whose arguments are its outputs, and the flow that its output out leads on to as the function's body. A graph holds
-- one block of each event (wires.check), and a value that one gives reaches only the blocks of its own flow (its scope).
-- every, which starts a flow each so many seconds, comes with milestone 9.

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
}
