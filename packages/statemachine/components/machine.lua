-- The component type statemachine.machine: a state machine of lua-state-machine on its node (DESIGN 11.17). Its events, each a
-- name, the states that it may be fired from and the state that it goes to, are data that the inspector edits; a script fires
-- them, and the machine tells its node stateChanged(event, from, to) after each transition.
local onlr = require("onlr")
local machine = require("statemachine")

---Finite state machine for the node.
---@class statemachine.machine : onlr.Component
---@field private fsm table lua-state-machine's machine
---@field private built table[] the events that the machine was made of, to tell when a script changed them
---@field private _notified boolean? whether stateChanged has been sent at least once
---@field private _event string? the event that changed the state last, and the states that it left and entered
---@field private _from string?
---@field private _to string?
local Machine = {}

Machine.description = "Finite state machine for the node."
-- the editor's States workspace draws its states and events, and lights the running one's (DESIGN 6.5, 13.13)
Machine.editorStates = true

---Starting state name; leave empty for none.
Machine.initial = onlr.property.string("idle", { description = "Starting state name; leave empty for none." })
---Transition events defined by name, source states, and target state.
Machine.events = onlr.property.list(onlr.property.group({
  name = onlr.property.string("go", { description = "Event name used when firing transitions" }),
  from = onlr.property.string("idle", { description = "Source states separated by commas, or * for any" }),
  to = onlr.property.string("idle", { description = "Target state after this event fires" }),
}), { description = "Transition events defined by name, source states, and target state." })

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
        self._notified = true
        self._event, self._from, self._to = event, from, to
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
  self._notified = false
  self:build(self.initial)
end

-- Tells the node its initial state once every component has loaded and enabled, unless an event already fired (DESIGN 11.17).
function Machine:start()
  if not self._notified and self.initial ~= "" then
    self._notified = true
    self.node:send("stateChanged", nil, nil, self.fsm.current)
  end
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

---Fires an event and runs its transition if valid.
---@param event string
---@param ... any Extra arguments passed to transition callbacks
---@return boolean
function Machine:fire(event, ...)
  self:fresh()
  if not self.fsm.events[event] then
    error(("statemachine.machine of the node %s has no event %s"):format(self.node.name, tostring(event)), 2)
  end
  return self.fsm[event](self.fsm, ...) == true
end

---Current state name.
---@return string
---@pure
function Machine:getState()
  return self.fsm.current
end

---The last event that changed the state, and the states that it left and entered; nil before the first.
---@return string? event
---@return string? from
---@return string? to
---@pure
function Machine:getLastChange()
  return self._event, self._from, self._to
end

---Whether the machine is currently in state.
---@param state string
---@return boolean
---@pure
function Machine:is(state)
  return self.fsm:is(state)
end

---Whether event can fire in the current state.
---@param event string
---@return boolean
---@pure
function Machine:can(event)
  self:fresh()
  return (self.fsm:can(event))
end

---Underlying lua-state-machine instance.
---@return table
function Machine:get()
  self:fresh()
  return self.fsm
end

return Machine
