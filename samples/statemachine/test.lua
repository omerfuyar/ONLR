-- Checks the statemachine package (DESIGN 11.17): a machine of the node file's events starts in its initial state, fires
-- events from the states that they name, refuses others, tells its node stateChanged, takes a script's change of its events,
-- says what changed it last, and hands scripts lua-state-machine's own callbacks; ONLR's copy of the library fixes can of an unknown
-- event and todot.
local check = require("check")
local onlr = require("onlr")
local statemachine = require("statemachine")

check.fixedTime(1 / 60)

check.run(function()
  check.frames(1)
  local guard = assert(onlr.tree.find("Guard"))
  local machine = guard.components.statemachine.machine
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
  check.fails(function()
    machine:fire("fly")
  end, "has no event fly", "an event that the machine lacks is an error")

  -- lua-state-machine's own callbacks, through get(): one that returns false refuses the transition.
  local fsm = machine:get()
  fsm.onbeforeheal = function()
    return false
  end
  check.equal(machine:fire("heal"), false, "a callback that refuses keeps the state")
  check.equal(machine:getState(), "hurt", "hurt still")
  fsm.onbeforeheal = nil
  check.equal(machine:fire("heal"), true, "and without it the event fires")

  -- A transition that waits: onleave returns ASYNC, and transition goes on.
  fsm.onleaveidle = function()
    return statemachine.ASYNC
  end
  machine:fire("see")
  check.equal(machine:getState(), "idle", "an ASYNC leave waits in its state")
  fsm:transition("see")
  check.equal(machine:getState(), "chase", "and transition goes on")
  fsm.onleaveidle = nil

  -- A script adds an event: the machine is made again, in its state, and keeps the script's callbacks.
  fsm.onbeforelose = function() end
  local events = machine.events
  events[#events + 1] = { name = "rest", from = "chase", to = "sleep" }
  check.equal(machine:can("rest"), true, "an event that a script adds can be fired")
  check.equal(machine:getState(), "chase", "in the state that the machine was in")
  check.equal(machine:getLastChange(), "see", "whose last change stays the last")
  check.ok(machine:get().onbeforelose ~= nil, "a script's callback is kept")
  check.equal(machine:fire("rest"), true, "and fires")
  check.equal(machine:getState(), "sleep", "to its state")

  -- A name that lua-state-machine's machine has of its own is an error.
  events[#events + 1] = { name = "is", from = "*", to = "idle" }
  check.fails(function()
    machine:fire("rest")
  end, "cannot be named \"is\"", "an event named as the machine's own function")
  events[#events] = nil

  -- A machine with an empty initial state sends no initial stateChanged.
  local blank = onlr.tree.newNode("Blank")
  local blankGuard = blank:addComponent("guard")
  blank:addComponent("statemachine.machine", { initial = "", events = { { name = "go", from = "none", to = "on" } } })
  check.frames(1)
  check.equal(#blankGuard.heard, 0, "an empty initial state sends no initial stateChanged")
  blank:destroy()

  -- A script firing an event before start() suppresses a duplicate initial stateChanged.
  local early = onlr.tree.newNode("Early")
  local earlyGuard = early:addComponent("guard")
  local earlyFsm = early:addComponent("statemachine.machine", {
    initial = "idle",
    events = { { name = "go", from = "idle", to = "run" } },
  })
  earlyFsm:fire("go")
  check.frames(1)
  check.equal(earlyGuard.heard, { "go:idle>run" }, "firing before start() suppresses stale initial stateChanged")
  early:destroy()

  -- ONLR's lua-state-machine: can of an unknown event is false, and todot writes in the save folder.
  local raw = statemachine.create({ initial = "a", events = { { name = "go", from = "a", to = "b" } } })
  check.equal((raw:can("nothing")), false, "can of an event that a machine lacks is false")
  raw:todot("machine.dot")
  check.ok((love.filesystem.read("machine.dot") or ""):find("a -> b [label=go];", 1, true) ~= nil, "todot writes in the save folder")
  love.filesystem.remove("machine.dot")
  check.equal(rawget(_G, "machine"), nil, "the library sets no global")
end)
