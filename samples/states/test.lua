-- Checks onlr.states (DESIGN 10.4): a machine of the node file's events starts in its initial state, fires events from the states that they
-- name, refuses others, tells its node stateChanged, takes a script's change of its events, says what changed it last, and tells every
-- component the changes in their order.
local check = require("check")
local onlr = require("onlr")

check.fixedTime(1 / 60)

check.run(function()
  check.frames(1)
  local guard = assert(onlr.tree.find("Guard"))
  local machine = guard.components.onlr.states
  local heard = guard.components.guard.heard

  check.equal(machine:getState(), "idle", "the machine starts in its initial state")
  check.equal(heard[1], ":>idle", "its node is told stateChanged(nil, nil, initial) on start")
  check.equal(machine:getLastChange(), nil, "and no event has changed it")
  check.equal(machine:can("lose"), false, "an event that its state does not name cannot be fired")
  check.equal(machine:fire("lose"), false, "and fire refuses it")
  check.equal(machine:getState(), "idle", "and stays")

  check.equal(machine:fire("see"), true, "an event of a list of states is fired from one of them")
  check.equal(machine:getState(), "chase", "and goes to its state")
  check.equal(heard[2], "see:idle>chase", "its node is told stateChanged(event, from, to)")
  check.ok(machine:is("chase"), "is says the state")
  check.equal({ machine:getLastChange() }, { "see", "idle", "chase" }, "getLastChange gives the last event and its states")

  check.equal(machine:fire("hit"), true, "an event from * is fired from any state")
  check.equal(machine:getState(), "hurt", "to its state")
  check.equal(machine:can("fly"), false, "an event that the machine lacks cannot be fired")
  check.fails(function()
    machine:fire("fly")
  end, "onlr.states on Guard has no event fly", "and firing it is an error")
  machine:fire("heal")
  machine:fire("see")

  -- A script adds an event: the machine takes it, in its state.
  local events = machine.events
  events[#events + 1] = { name = "rest", from = "chase", to = "sleep" }
  check.equal(machine:can("rest"), true, "an event that a script adds can be fired")
  check.equal(machine:getState(), "chase", "in the state that the machine was in")
  check.equal(machine:getLastChange(), "see", "whose last change stays the last")
  check.equal(machine:fire("rest"), true, "and fires")
  check.equal(machine:getState(), "sleep", "to its state")

  -- An event of one name may leave several states, each to its own, and its own state comes before *.
  events[#events + 1] = { name = "wake", from = "*", to = "idle" }
  events[#events + 1] = { name = "wake", from = "sleep", to = "patrol" }
  machine:fire("wake")
  check.equal(machine:getState(), "patrol", "the event's own state comes before any")
  machine:fire("wake")
  check.equal(machine:getState(), "idle", "and * is for the others")

  -- An event that goes to no state yet cannot be fired, and one without a name is an error.
  events[#events + 1] = { name = "later", from = "*", to = "" }
  check.equal(machine:fire("later"), false, "an event that names no state to go to changes nothing")
  events[#events + 1] = { name = "", from = "*", to = "idle" }
  check.fails(function()
    machine:fire("see")
  end, ("onlr.states on Guard: event %d has no name"):format(#events), "an event without a name")
  events[#events] = nil

  -- A component that fires an event in answer: every component hears the first change, then the second.
  local pair = onlr.tree.newNode("Pair")
  local eager = pair:addComponent("guard")
  local after = pair:addComponent("onlr.states", { initial = "a", events = { { name = "go", from = "a", to = "b" }, { name = "on", from = "b", to = "c" } } })
  eager.answer = function(event)
    if event == "go" then
      check.equal(after:fire("on"), true, "an event fires while its node is told of another")
      check.equal(after:getState(), "c", "and the state is there at once")
    end
  end
  local other = pair:addComponent("listener")
  check.frames(1)
  after:fire("go")
  check.equal(other.heard, { ":>a", "go:a>b", "on:b>c" }, "a component below the one that answered hears the changes in their order")
  pair:destroy()

  -- A machine with an empty initial state is in none, until an event from any state, and sends no initial stateChanged.
  local blank = onlr.tree.newNode("Blank")
  local blankGuard = blank:addComponent("guard")
  local none = blank:addComponent("onlr.states", { initial = "", events = { { name = "go", from = "*", to = "on" } } })
  check.frames(1)
  check.equal(#blankGuard.heard, 0, "an empty initial state sends no initial stateChanged")
  check.equal(none:getState(), "", "and is no state")
  none:fire("go")
  check.equal(blankGuard.heard, { "go:>on" }, "which an event from any state leaves")
  blank:destroy()

  -- A script firing an event before start() suppresses a duplicate initial stateChanged.
  local early = onlr.tree.newNode("Early")
  local earlyGuard = early:addComponent("guard")
  local earlyMachine = early:addComponent("onlr.states", {
    initial = "idle",
    events = { { name = "go", from = "idle", to = "run" } },
  })
  earlyMachine:fire("go")
  check.frames(1)
  check.equal(earlyGuard.heard, { "go:idle>run" }, "firing before start() suppresses stale initial stateChanged")
  early:destroy()
end)
