-- The component type statemachine.machine: a state machine of lua-state-machine on its node (DESIGN 11.17). Its events, each a
-- name, the states that it may be fired from and the state that it goes to, are data that the inspector edits; a script fires
-- them, and the machine tells its node stateChanged(event, from, to) after each transition.
local onlr = require("onlr")
local machine = require("statemachine")

---A state machine: the state that its node is in, and the events that move it from one to another.
---@class statemachine.machine : onlr.Component
---@field private fsm table lua-state-machine's machine
---@field private built table[] the events that the machine was made of, to tell when a script changed them
local Machine = {}

---The state that the machine starts in. Empty is lua-state-machine's none.
Machine.initial = onlr.property.string("idle")
---Each event: its name, the states that it is fired from, one, several parted by commas, or * for any, and the state it goes to.
Machine.events = onlr.property.list(onlr.property.group({
  name = onlr.property.string("go"),
  from = onlr.property.string("idle", { description = "A state, several parted by commas, such as idle, walk, or * for any" }),
  to = onlr.property.string("idle"),
}))

-- The names that lua-state-machine's machine has of its own, which an event's name would hide.
local TAKEN = {
  is = true, can = true, cannot = true, todot = true, transition = true, cancelTransition = true, create = true, current = true,
  events = true, options = true, asyncState = true, currentTransitioningEvent = true, NONE = true, ASYNC = true,
}

-- The states that an event's from names, as lua-state-machine takes them: one, or a list.
local function froms(text)
  local list = {}
  for state in text:gmatch("[^,%s]+") do
    list[#list + 1] = state
  end
  return #list == 1 and list[1] or list
end

-- Makes the machine of the events, in the state given, and keeps a script's own callbacks of the machine before it, such as
-- onbeforesee, which lua-state-machine reads from the machine's fields.
function Machine:build(state)
  local events = {}
  self.built = {}
  for i, e in ipairs(self.events) do
    if e.name == "" or TAKEN[e.name] then
      error(("statemachine.machine of the node %s: the event %d cannot be named %q, which %s"):format(self.node.name, i, e.name,
        e.name == "" and "is empty" or "lua-state-machine's machine has of its own"), 0)
    end
    events[i] = { name = e.name, from = froms(e.from), to = e.to }
    self.built[i] = { name = e.name, from = e.from, to = e.to }
  end
  local old = self.fsm
  self.fsm = machine.create({
    initial = state ~= "" and state or nil,
    events = events,
    callbacks = {
      onstatechange = function(_, event, from, to)
        self.node:send("stateChanged", event, from, to)
      end,
    },
  })
  for key, value in pairs(old or {}) do
    if type(key) == "string" and key:match("^on") and key ~= "onstatechange" and type(value) == "function" then
      self.fsm[key] = value
    end
  end
end

-- Whether a script changed the events since the machine was made, compared without making garbage.
function Machine:changed()
  local built = self.built
  if #built ~= #self.events then
    return true
  end
  for i, e in ipairs(self.events) do
    local b = built[i]
    if b.name ~= e.name or b.from ~= e.from or b.to ~= e.to then
      return true
    end
  end
  return false
end

-- The machine is made when it loads, so another component's start may fire its events already.
function Machine:load()
  self:build(self.initial)
end

-- A script's change of the events makes the machine again, in the state that it is in (DESIGN 11.3).
function Machine:fresh()
  if self:changed() then
    self:build(self.fsm.current)
  end
end

function Machine:update()
  self:fresh()
end

---Fires an event: the machine goes to its state, and tells its node stateChanged(event, from, to). Returns false, and changes
---nothing, when the event cannot be fired from the state that the machine is in, or a callback of lua-state-machine refused it.
---An event that the machine does not have is an error.
---@param event string
---@param ... any what lua-state-machine's callbacks get after event, from and to
---@return boolean fired
function Machine:fire(event, ...)
  self:fresh()
  if not self.fsm.events[event] then
    error(("statemachine.machine of the node %s has no event %s"):format(self.node.name, tostring(event)), 2)
  end
  return self.fsm[event](self.fsm, ...) == true
end

---The state that the machine is in.
---@return string
---@pure
function Machine:getState()
  return self.fsm.current
end

---Whether the machine is in a state.
---@param state string
---@return boolean
---@pure
function Machine:is(state)
  return self.fsm:is(state)
end

---Whether an event can be fired from the state that the machine is in.
---@param event string
---@return boolean
---@pure
function Machine:can(event)
  self:fresh()
  return (self.fsm:can(event))
end

---lua-state-machine's machine, for all of its own functions and callbacks, such as an event's method, onbefore<event> that
---refuses a transition, or onleave<state> that returns ASYNC and waits for transition(event).
---@return table
function Machine:get()
  self:fresh()
  return self.fsm
end

return Machine
