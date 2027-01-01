-- The event family of blocks (DESIGN 6.8): an ira-script's functions that the engine calls (DESIGN 6.3), each a block that
-- starts a flow, with what the engine gives the function as its outputs. graph.lua builds each as the type's function of its
-- name, whose arguments are its outputs, and the flow that its output out leads on to as the function's body. A graph holds
-- one block of each event (wires.check), and a value that one gives reaches only the blocks of its own flow (its scope).
-- every is a function of none: it starts its flow from the type's update, each so many seconds, and a graph holds many.

-- A type of an event: the function's name, its label, the submenu of the list of blocks that holds it, its arguments in order,
-- and those of them that are outputs, by kind. A touch's id, which no kind of pin carries, is an argument and no output.
local function event(name, label, group, arguments, kinds, doc)
  local outputs = {}
  for _, argument in ipairs(arguments) do
    if kinds[argument] then
      outputs[#outputs + 1] = { name = argument, kind = kinds[argument] }
    end
  end
  return {
    name = name,
    label = label,
    doc = doc,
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
-- drawTree, drawTreeEditor, cutsTree and bounds, which take a function or give values, are a script's.
---@type onlr.BlockType[]
local types = {
  event("load", "Load", "Frame", {}, NONE, "Runs once, when the component is made, before its node is in the tree"),
  event("enable", "Enable", "Frame", {}, NONE, "Runs each time the component is turned on, and when it starts on"),
  event("start", "Start", "Frame", {}, NONE, "Runs once, before the component's first update"),
  event("fixedUpdate", "Fixed Update", "Frame", { "dt" }, DT, "Runs at the project's fixed rate, as many times a second as Fixed rate says, with that step's seconds: for physics"),
  event("update", "Update", "Frame", { "dt" }, DT, "Runs every frame, with the seconds since the last frame (dt)"),
  event("lateUpdate", "Late Update", "Frame", { "dt" }, DT, "Runs every frame after every component's update, as for a camera that follows"),
  event("draw", "Draw", "Frame", {}, NONE, "Runs every frame to draw, at the node's place, turn and scale"),
  event("disable", "Disable", "Frame", {}, NONE, "Runs each time the component is turned off"),
  event("nodePaused", "Node Paused", "Frame", {}, NONE, "Runs when its node, or a node above it, is paused while the component runs: hold what runs by itself, such as a sound"),
  event("nodeResumed", "Node Resumed", "Frame", {}, NONE, "Runs when its node is resumed after Node Paused"),
  event("destroy", "Destroy", "Frame", {}, NONE, "Runs once, when the component or its node is destroyed"),
  event("keypressed", "Key Pressed", "Keyboard", { "key", "scancode", "isrepeat" }, KEY, "Runs when a key is pressed: LÖVE's love.keypressed"),
  event("keyreleased", "Key Released", "Keyboard", { "key", "scancode" }, KEY, "Runs when a key is released: LÖVE's love.keyreleased"),
  event("textinput", "Text Input", "Keyboard", { "text" }, TEXT, "Runs when text is typed, a letter at a time as the keyboard's layout gives it: LÖVE's love.textinput"),
  event("textedited", "Text Edited", "Keyboard", { "text", "start", "length" }, TEXT, "Runs while an input method composes text: LÖVE's love.textedited"),
  event("mousepressed", "Mouse Pressed", "Mouse", { "x", "y", "button", "istouch", "presses" }, MOUSE, "Runs when a mouse button is pressed, at the pointer's place on the screen: LÖVE's love.mousepressed"),
  event("mousereleased", "Mouse Released", "Mouse", { "x", "y", "button", "istouch", "presses" }, MOUSE, "Runs when a mouse button is released: LÖVE's love.mousereleased"),
  event("mousemoved", "Mouse Moved", "Mouse", { "x", "y", "dx", "dy", "istouch" }, MOUSE, "Runs when the pointer moves, with its place and how far it moved: LÖVE's love.mousemoved"),
  event("wheelmoved", "Wheel Moved", "Mouse", { "x", "y" }, MOUSE, "Runs when the mouse wheel turns: LÖVE's love.wheelmoved"),
  event("mousefocus", "Mouse Focus", "Mouse", { "focus" }, WINDOW, "Runs when the pointer enters or leaves the window: LÖVE's love.mousefocus"),
  event("touchpressed", "Touch Pressed", "Touch", { "id", "x", "y", "dx", "dy", "pressure" }, TOUCH, "Runs when a finger touches the screen: LÖVE's love.touchpressed"),
  event("touchmoved", "Touch Moved", "Touch", { "id", "x", "y", "dx", "dy", "pressure" }, TOUCH, "Runs when a finger moves on the screen: LÖVE's love.touchmoved"),
  event("touchreleased", "Touch Released", "Touch", { "id", "x", "y", "dx", "dy", "pressure" }, TOUCH, "Runs when a finger leaves the screen: LÖVE's love.touchreleased"),
  event("gamepadpressed", "Gamepad Pressed", "Gamepad", { "joystick", "button" }, PAD, "Runs when a gamepad's button is pressed, by its name such as a: LÖVE's love.gamepadpressed"),
  event("gamepadreleased", "Gamepad Released", "Gamepad", { "joystick", "button" }, PAD, "Runs when a gamepad's button is released: LÖVE's love.gamepadreleased"),
  event("gamepadaxis", "Gamepad Axis", "Gamepad", { "joystick", "axis", "value" }, PAD, "Runs when a gamepad's stick or trigger moves: LÖVE's love.gamepadaxis"),
  event("joystickpressed", "Joystick Pressed", "Joystick", { "joystick", "button" }, STICK, "Runs when a joystick's button is pressed, by its number: LÖVE's love.joystickpressed"),
  event("joystickreleased", "Joystick Released", "Joystick", { "joystick", "button" }, STICK, "Runs when a joystick's button is released: LÖVE's love.joystickreleased"),
  event("joystickaxis", "Joystick Axis", "Joystick", { "joystick", "axis", "value" }, STICK, "Runs when a joystick's axis moves: LÖVE's love.joystickaxis"),
  event("joystickhat", "Joystick Hat", "Joystick", { "joystick", "hat", "direction" }, STICK, "Runs when a joystick's hat moves: LÖVE's love.joystickhat"),
  event("joystickadded", "Joystick Added", "Joystick", { "joystick" }, STICK, "Runs when a joystick is plugged in: LÖVE's love.joystickadded"),
  event("joystickremoved", "Joystick Removed", "Joystick", { "joystick" }, STICK, "Runs when a joystick is unplugged: LÖVE's love.joystickremoved"),
  event("resize", "Resize", "Window", { "w", "h" }, WINDOW, "Runs when the window changes size: LÖVE's love.resize"),
  event("focus", "Focus", "Window", { "focus" }, WINDOW, "Runs when the window gets or loses the keyboard's focus: LÖVE's love.focus"),
  event("visible", "Visible", "Window", { "visible" }, WINDOW, "Runs when the window is minimized or shown again: LÖVE's love.visible"),
  event("displayrotated", "Display Rotated", "Window", { "index", "orientation" }, WINDOW, "Runs when a phone turns: LÖVE's love.displayrotated"),
  event("filedropped", "File Dropped", "Window", { "file" }, WINDOW, "Runs when a file is dropped on the window: LÖVE's love.filedropped"),
  event("directorydropped", "Directory Dropped", "Window", { "path" }, WINDOW, "Runs when a folder is dropped on the window: LÖVE's love.directorydropped"),
  event("lowmemory", "Low Memory", "Window", {}, NONE, "Runs when a phone runs low on memory: LÖVE's love.lowmemory"),
  event("threaderror", "Thread Error", "Window", { "thread", "errorstr" }, WINDOW, "Runs when a thread fails: LÖVE's love.threaderror"),
  event("quit", "Quit", "Window", {}, NONE, "Runs when the game is about to close: LÖVE's love.quit"),
  event("loadEditor", "Load in Editor", "Editor", {}, NONE, "Runs once in the editor's preview, not in the game, when the component is made"),
  event("updateEditor", "Update in Editor", "Editor", { "dt" }, DT, "Runs every frame in the editor's preview, not in the game"),
  event("drawEditor", "Draw in Editor", "Editor", { "chosen" }, { chosen = "bool" }, "Draws how the component looks in the editor's preview; chosen says whether the node is chosen"),
  event("drawMarks", "Draw Marks", "Editor", { "chosen" }, { chosen = "bool" }, "Draws what only the editor shows, such as a camera's frame, unless the node view's Marks are off; chosen says whether the node is chosen"),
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

-- what each type does, which the editor shows as its block's tooltip and its entry's in the list of blocks (DESIGN 13.9)
local DOCS = {
  message = "Runs when node:send names it, with the values sent, as a function of a script",
  every = "Runs its flow every so many seconds, while its node plays, as a timer that repeats",
}
for _, t in ipairs(types) do
  t.doc = t.doc or DOCS[t.name]
end

return types
