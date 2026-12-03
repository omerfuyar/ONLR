-- The event family of blocks (DESIGN 6.8): an ira-script's functions that the engine calls (DESIGN 6.3), each a block that
-- starts a flow, with what the engine gives the function as its outputs. graph.lua builds each as the type's function of its
-- name, whose arguments are its outputs, and the flow that its output out leads on to as the function's body. A graph holds
-- one block of each event (wires.check), and a value that one gives reaches only the blocks of its own flow (its scope).
-- every is a function of none: it starts its flow from the type's update, each so many seconds, and a graph holds many.

-- A type of an event: the function's name, its label, the submenu of the list of blocks that holds it, its arguments in order,
-- and those of them that are outputs, by kind. A touch's id, which no kind of pin carries, is an argument and no output.
local function event(name, label, group, arguments, kinds)
  local outputs = {}
  for _, argument in ipairs(arguments) do
    if kinds[argument] then
      outputs[#outputs + 1] = { name = argument, kind = kinds[argument] }
    end
  end
  return {
    name = name,
    label = label,
    group = group,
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
local TEXT = { text = "string", start = "integer", length = "integer" }
local MOUSE = { x = "number", y = "number", dx = "number", dy = "number", button = "integer", istouch = "bool",
  presses = "integer" }
local TOUCH = { x = "number", y = "number", dx = "number", dy = "number", pressure = "number" }
local PAD = { joystick = "love.Joystick", button = "string", axis = "string", value = "number" }
local STICK = { joystick = "love.Joystick", button = "integer", axis = "integer", value = "number", hat = "integer",
  direction = "string" }
local WINDOW = { w = "integer", h = "integer", focus = "bool", visible = "bool", index = "integer", orientation = "string",
  file = "love.DroppedFile", path = "string", thread = "love.Thread", errorstr = "string" }

-- Every function that the engine calls in a component (DESIGN 6.3, 7.1), and every callback of LÖVE's, which the engine's
-- loop passes to each component that has it (8.1), under LÖVE's names and with LÖVE's arguments, in the submenus of the list.
-- drawTree, drawTreeEditor and bounds, which take a function or give values, are a script's.
---@type onlr.BlockType[]
return {
  event("load", "Load", "Frame", {}, NONE),
  event("enable", "Enable", "Frame", {}, NONE),
  event("start", "Start", "Frame", {}, NONE),
  event("fixedUpdate", "Fixed Update", "Frame", { "dt" }, DT),
  event("update", "Update", "Frame", { "dt" }, DT),
  event("lateUpdate", "Late Update", "Frame", { "dt" }, DT),
  event("draw", "Draw", "Frame", {}, NONE),
  event("disable", "Disable", "Frame", {}, NONE),
  event("destroy", "Destroy", "Frame", {}, NONE),
  event("keypressed", "Key Pressed", "Keyboard", { "key", "scancode", "isrepeat" }, KEY),
  event("keyreleased", "Key Released", "Keyboard", { "key", "scancode" }, KEY),
  event("textinput", "Text Input", "Keyboard", { "text" }, TEXT),
  event("textedited", "Text Edited", "Keyboard", { "text", "start", "length" }, TEXT),
  event("mousepressed", "Mouse Pressed", "Mouse", { "x", "y", "button", "istouch", "presses" }, MOUSE),
  event("mousereleased", "Mouse Released", "Mouse", { "x", "y", "button", "istouch", "presses" }, MOUSE),
  event("mousemoved", "Mouse Moved", "Mouse", { "x", "y", "dx", "dy", "istouch" }, MOUSE),
  event("wheelmoved", "Wheel Moved", "Mouse", { "x", "y" }, MOUSE),
  event("mousefocus", "Mouse Focus", "Mouse", { "focus" }, WINDOW),
  event("touchpressed", "Touch Pressed", "Touch", { "id", "x", "y", "dx", "dy", "pressure" }, TOUCH),
  event("touchmoved", "Touch Moved", "Touch", { "id", "x", "y", "dx", "dy", "pressure" }, TOUCH),
  event("touchreleased", "Touch Released", "Touch", { "id", "x", "y", "dx", "dy", "pressure" }, TOUCH),
  event("gamepadpressed", "Gamepad Pressed", "Gamepad", { "joystick", "button" }, PAD),
  event("gamepadreleased", "Gamepad Released", "Gamepad", { "joystick", "button" }, PAD),
  event("gamepadaxis", "Gamepad Axis", "Gamepad", { "joystick", "axis", "value" }, PAD),
  event("joystickpressed", "Joystick Pressed", "Joystick", { "joystick", "button" }, STICK),
  event("joystickreleased", "Joystick Released", "Joystick", { "joystick", "button" }, STICK),
  event("joystickaxis", "Joystick Axis", "Joystick", { "joystick", "axis", "value" }, STICK),
  event("joystickhat", "Joystick Hat", "Joystick", { "joystick", "hat", "direction" }, STICK),
  event("joystickadded", "Joystick Added", "Joystick", { "joystick" }, STICK),
  event("joystickremoved", "Joystick Removed", "Joystick", { "joystick" }, STICK),
  event("resize", "Resize", "Window", { "w", "h" }, WINDOW),
  event("focus", "Focus", "Window", { "focus" }, WINDOW),
  event("visible", "Visible", "Window", { "visible" }, WINDOW),
  event("displayrotated", "Display Rotated", "Window", { "index", "orientation" }, WINDOW),
  event("filedropped", "File Dropped", "Window", { "file" }, WINDOW),
  event("directorydropped", "Directory Dropped", "Window", { "path" }, WINDOW),
  event("lowmemory", "Low Memory", "Window", {}, NONE),
  event("threaderror", "Thread Error", "Window", { "thread", "errorstr" }, WINDOW),
  event("quit", "Quit", "Window", {}, NONE),
  event("loadEditor", "Load in Editor", "Editor", {}, NONE),
  event("updateEditor", "Update in Editor", "Editor", { "dt" }, DT),
  event("drawEditor", "Draw in Editor", "Editor", { "chosen" }, { chosen = "bool" }),
  -- a function that node:send names (DESIGN 7.2), such as a package's, by the block's value name; its arguments, which its
  -- option arguments names, "other, nx, ny", are its outputs, of no kind of a graph's, as Lua passes them
  {
    name = "message",
    label = "Message",
    graphs = { "script" },
    event = "message",
    arguments = {},
    options = { { name = "name", kind = "string", default = "" }, { name = "arguments", kind = "string", default = "" } },
    pinsOf = { option = "arguments", rule = "arguments", side = "outputs" },
    inputs = {},
    outputs = {},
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
