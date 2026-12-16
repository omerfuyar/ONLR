---@meta statemachine

-- The library's definitions, named as the package. A code editor reads them, and the game never does.
-- They are written with the package, since lua-state-machine ships none.

---A machine of states. Each event is also a method of it, such as fsm:warn(), which fires it.
---@class statemachine.Machine
---@field current string the state that it is in
---@field currentTransitioningEvent string? the event whose transition waits, after an ASYNC
local Machine = {}

---Whether it is in a state.
---@param state string
---@return boolean
function Machine:is(state) end

---Whether an event can be fired from its state, and the state that it would go to.
---@param event string
---@return boolean
---@return string? to
function Machine:can(event) end

---Whether an event cannot be fired from its state.
---@param event string
---@return boolean
function Machine:cannot(event) end

---Goes on with the transition of an event that a callback returned ASYNC for.
---@param event string
function Machine:transition(event) end

---Ends the transition of an event that waits, and stays in its state.
---@param event string
function Machine:cancelTransition(event) end

---Writes the machine as a Graphviz graph. ONLR's lua-state-machine: in LÖVE into the save folder.
---@param filename string
function Machine:todot(filename) end

---@class statemachine
local statemachine = {}

---What a callback returns to make its transition wait for transition(event).
statemachine.ASYNC = "async"
statemachine.NONE = "none"

---Makes a machine: { initial = "green", events = { { name = "warn", from = "green", to = "yellow" } }, callbacks = { ... } }.
---A callback is onbefore<event>, onleave<state>, onenter<state> or on<state>, onafter<event> or on<event>, and onstatechange,
---each called with the machine, the event, from and to, and what the event was fired with.
---@param options table
---@return statemachine.Machine
function statemachine.create(options) end

return statemachine
