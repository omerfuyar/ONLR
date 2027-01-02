-- The component type onlr.states: a state machine on its node (DESIGN 10.4). Its events, each a name, the states that it may be fired from and
-- the state that it goes to, are data that the States workspace draws and the inspector lists; a script fires them, and the machine tells its
-- node stateChanged(event, from, to) after each change.
local onlr = require("onlr")

---Finite state machine for the node.
---@class onlr.states : onlr.Component
---@field initial string
---@field events {name: string, from: string, to: string}[]
---@field private state string the state that it is in, empty for none
---@field private goes table<string, table<string, string>> the state that each event goes to, by the event's name and the state that it leaves
---@field private built {name: string, from: string, to: string}[]? the events that goes was made of, to tell when a script changed them
---@field private untold {event: string?, from: string?, to: string}[] the changes that the node is yet to be told of
---@field private telling boolean? the node is being told
---@field private event string? the event that changed the state last, and the states that it left and entered
---@field private from string?
---@field private to string?
local States = {}

States.description = "Finite state machine for the node."

---Starting state name; leave empty for none.
States.initial = onlr.property.string("idle", { description = "Starting state name; leave empty for none." })
---Transition events defined by name, source states, and target state.
States.events = onlr.property.list(onlr.property.group({
  name = onlr.property.string("go", { description = "Event name used when firing transitions" }),
  from = onlr.property.string("idle", { description = "Source states separated by commas, or * for any" }),
  to = onlr.property.string("idle", { description = "Target state after this event fires" }),
}), { description = "Transition events defined by name, source states, and target state." })

-- Whether the events are those that goes was made of, compared without making garbage.
local function same(events, built)
  if not built or #built ~= #events then
    return false
  end
  for i, e in ipairs(events) do
    local b = built[i]
    if b.name ~= e.name or b.from ~= e.from or b.to ~= e.to then
      return false
    end
  end
  return true
end

-- Reads the events again when a script changed them; the state stays.
function States:_fresh()
  if same(self.events, self.built) then
    return
  end
  local goes, built = {}, {}
  for i, e in ipairs(self.events) do
    if e.name == "" then
      error(("onlr.states on %s: event %d has no name"):format(self.node.name, i), 0)
    end
    built[i] = { name = e.name, from = e.from, to = e.to }
    goes[e.name] = goes[e.name] or {}
    -- of two events of one name that leave one state, the last counts; one that names no state to go to cannot be fired
    for from in e.from:gmatch("[^,%s]+") do
      goes[e.name][from] = e.to ~= "" and e.to or nil
    end
  end
  self.goes, self.built = goes, built
end

-- The state that an event goes to from the state now, or nil when it cannot be fired: its own state comes before any, *.
function States:_target(event)
  self:_fresh()
  local to = self.goes[event]
  return to and (to[self.state] or to["*"]) or nil
end

-- Tells the node that the state changed. An event that a component fires in answer is told after this one reached every component, so each
-- hears the changes in their order.
function States:_tell(event, from, to)
  local untold = self.untold
  untold[#untold + 1] = { event = event, from = from, to = to }
  if self.telling then
    return
  end
  self.telling = true
  while untold[1] do
    local change = table.remove(untold, 1)
    self.node:send("stateChanged", change.event, change.from, change.to)
  end
  self.telling = nil
end

-- The state is there when it loads, so another component's start may fire its events already.
function States:load()
  self.state, self.untold = self.initial, {}
  self.event, self.from, self.to = nil, nil, nil
  self:_fresh()
end

-- Tells the node its initial state once every component has loaded and enabled, unless an event already fired (DESIGN 10.4).
function States:start()
  if not self.to and self.state ~= "" then
    self:_tell(nil, nil, self.state)
  end
end

-- A telling that an error ended, which a script caught, does not stop the next one.
function States:update()
  self.telling = nil
end

---Fires an event: the machine goes to the event's state, and its node is told.
---@param event string
---@return boolean fired false when the event does not leave the state that the machine is in
function States:fire(event)
  local to = self:_target(event)
  if not self.goes[event] then
    error(("onlr.states on %s has no event %s"):format(self.node.name, tostring(event)), 2)
  elseif not to then
    return false
  end
  local from = self.state
  self.state = to
  self.event, self.from, self.to = event, from, to
  self:_tell(event, from, to)
  return true
end

---Current state name.
---@return string state empty while it is in none
---@pure
function States:getState()
  return self.state
end

---The last event that changed the state, and the states that it left and entered; nil before the first.
---@return string? event
---@return string? from
---@return string? to
---@pure
function States:getLastChange()
  return self.event, self.from, self.to
end

---Whether the machine is currently in state.
---@param state string
---@return boolean
---@pure
function States:is(state)
  return self.state == state
end

---Whether event can fire in the current state.
---@param event string
---@return boolean
---@pure
function States:can(event)
  return self:_target(event) ~= nil
end

return States
