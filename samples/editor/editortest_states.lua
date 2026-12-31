-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
local help = dofile("editorhelp.lua")
local check, panelOf = help.check, help.panelOf

-- The States workspace (DESIGN 13.13): the diagram of node B's state machine, whose package comes in with it. States and events are made,
-- named, joined and deleted in it, the node file holds what the inspector would write, and while the game plays, a click on an arrow fires its
-- event.
local function statesTest(test)
  -- the machine of B as the editor holds it, each event as "name: from > to"
  local function machine()
    local file = assert(load(test.call("onlr.text", "nodes/start.lua"), "start", "t", {}))()
    for _, node in ipairs(file.children) do
      local held = node.id == "bbbbbb" and node.components.statemachine
      if held then
        local events, places = {}, {}
        for i, event in ipairs(held.machine.events or {}) do
          events[i] = ("%s: %s > %s"):format(event.name, event.from, event.to)
        end
        for state in pairs(held.machine.places or {}) do
          places[#places + 1] = state
        end
        table.sort(places)
        return { events = events, places = places, initial = held.machine.initial }
      end
    end
  end
  local function events()
    return machine().events
  end

  test.call("onlr.choose", "nodes/start.lua", { "bbbbbb" }, false, false)
  test.match(test.call("onlr.typeFile", "statemachine.machine"), "", "the project has no state machines yet")
  test.call("ecs.workspace.switch5")
  test.wait(0.2)
  local id = panelOf(test, "onlr.states", 5)
  local panel = test.rect(id)
  local function state()
    return test.panel(id).test
  end
  local function at(name, across, down)
    local r = state().rects[name]
    check(r ~= nil, "the diagram shows " .. name)
    return panel.x + r.x + r.width * (across or 0.5), panel.y + r.y + r.height * (down or 0.5)
  end
  -- waits until the diagram shows a state or an arrow
  local function shows(name)
    test.waitUntil(function()
      return state().rects[name] ~= nil
    end, 5, "the diagram shows " .. name)
  end
  -- drags an arrow out of a box's edge
  local function connect(from, toX, toY)
    local x, y = at("state:" .. from, 0.5, 1)
    test.press(x, y - 1)
    test.move(x, y + 20)
    test.move(toX, toY)
    test.release(toX, toY)
    test.wait()
  end
  local function typed(text)
    test.text(text)
    test.key("Return")
    test.wait()
  end

  -- a node without a machine: the button adds one, with its package
  test.click(at("add"))
  test.waitUntil(function()
    return state().rects["state:idle"] ~= nil
  end, 30, "the button adds a state machine, whose first state shows")
  check(help.exists("packages/statemachine/init.lua"), "its package came with it")
  test.match(state().states, { "idle" }, "a new machine has its initial state")

  -- a drag from a box's edge to an empty place makes an event and its state, both named as they are typed
  connect("idle", at("board", 0.8, 0.5))
  typed("see")
  test.match({ events(), state().naming }, { { "see: idle > state" }, "state" }, "a drag to an empty place makes an event and a state")
  typed("chase")
  test.match(machine(), { events = { "see: idle > chase" }, places = { "chase" } }, "the state takes the name typed in its box")
  test.key("Ctrl+Z")
  test.match(machine(), { events = {}, places = {} }, "one undo takes the event, its state and its name back")
  test.key("Ctrl+Y")
  test.wait()
  shows("state:chase")
  -- to a box that is there
  connect("chase", at("state:idle"))
  typed("lose")
  test.match(events(), { "see: idle > chase", "lose: chase > idle" }, "a drag to a box makes an event to its state")
  -- a new state at a right click, by the name that is typed into the menu
  local x, y = at("board", 0.5, 0.9)
  test.click(x, y, 3)
  test.text("on patrol")
  test.wait()
  test.choose("New state")
  test.wait()
  shows("state:on_patrol")
  test.match(machine().places, { "chase", "on_patrol" }, "a state's name has no spaces, as they part the names in from")
  -- an event that the machine has takes the new arrow
  connect("on_patrol", at("state:chase"))
  test.choose("see")
  test.wait()
  test.match(events(), { "see: idle, on_patrol > chase", "lose: chase > idle" }, "an event is fired from one more state")
  test.match(#state().arrows, 3, "and shows an arrow for each")

  -- F2 and a double click rename a state in its box
  test.click(at("state:chase"))
  test.key("F2")
  test.wait()
  typed("idle")
  test.match(state().naming, "chase", "a name that another state has is refused")
  test.key("Ctrl+A")
  typed("hunt")
  test.match(events(), { "see: idle, on_patrol > hunt", "lose: hunt > idle" }, "F2 renames a state in every event")
  test.click(at("state:on_patrol"))
  test.click(at("state:on_patrol"))
  test.wait()
  typed("patrol")
  test.match(events()[1], "see: idle, patrol > hunt", "a double click renames a state")

  -- a double click on an arrow renames its event, or gives the arrow another
  local function openArrow(name)
    test.wait(0.6) -- a click soon after another would be its second
    test.click(at(name))
    test.click(at(name))
    test.wait()
  end
  openArrow("see: patrol > hunt")
  test.text("spot")
  test.wait()
  test.choose("Rename to")
  test.wait()
  test.match(events()[1], "spot: idle, patrol > hunt", "Rename to renames the event with all its arrows")
  openArrow("spot: patrol > hunt")
  test.text("hear")
  test.wait()
  test.choose("Rename this arrow to")
  test.wait()
  test.match(events(), { "spot: idle > hunt", "lose: hunt > idle", "hear: patrol > hunt" }, "Rename this arrow to leaves the event's others")

  -- a drag of a box moves it, and only its place is in the file
  local before = state().placed.idle
  local boxX, boxY = at("state:hunt")
  test.drag(boxX, boxY, boxX - 40, boxY - 60)
  test.wait()
  test.match(state().placed.idle, before, "a drag moves no other box")
  test.match(machine().places, { "hunt", "patrol" }, "a state that ONLR placed has no place in the file")

  -- Delete takes an arrow away, and leaves its states; and a state with its arrows
  test.wait(0.6)
  test.click(at("lose: hunt > idle"))
  test.key("Delete")
  test.match({ events(), #state().states }, { { "spot: idle > hunt", "hear: patrol > hunt" }, 3 }, "Delete takes an arrow away")
  test.click(at("state:patrol"))
  test.key("Delete")
  test.wait()
  test.match({ events(), state().states }, { { "spot: idle > hunt" }, { "idle", "hunt" } }, "Delete takes a state and its arrows away")
  -- where the machine starts
  test.click(at("state:hunt", 0.5, 0.5))
  local huntX, huntY = at("state:hunt")
  test.click(huntX, huntY, 3)
  test.choose("Start here")
  test.wait()
  test.match(machine().initial, "hunt", "Start here makes a state the initial one")
  test.key("Ctrl+Z")
  test.wait()
  test.match(machine().initial, nil, "and undo takes it back")
  -- the button puts a box where none is, though the middle is taken
  test.click(at("new"))
  test.wait()
  test.match(state().naming, "state", "New state types its name at once")
  local own = state().rects["state:state"]
  for _, name in ipairs({ "state:idle", "state:hunt" }) do
    local other = state().rects[name]
    check(own.x > other.x + other.width or other.x > own.x + own.width or own.y > other.y + other.height or other.y > own.y + own.height, "on no other box: " .. name)
  end
  test.key("Escape")
  test.key("Ctrl+Z")
  test.wait()
  -- the state of any
  test.click(x, y, 3)
  test.choose("Any state")
  test.wait()
  connect("*", at("state:idle"))
  typed("calm")
  test.match(events(), { "spot: idle > hunt", "calm: * > idle" }, "an event of any state")
  -- the keys leave the nodes alone while the diagram has them
  test.key("Ctrl+D")
  test.wait()
  check(not test.call("onlr.text", "nodes/start.lua"):find('name = "B 2"', 1, true) and #events() == 2, "Ctrl+D duplicates no node")

  -- the inspector shows no row of the boxes' places, and its button opens the diagram
  test.call("ecs.workspace.switch1")
  test.wait(0.2)
  test.match(test.panel(panelOf(test, "onlr.inspector")).test.rects["bbbbbb:statemachine.machine:give:places"], nil, "the inspector leaves the places out")
  test.click(help.inspected(test, "bbbbbb:statemachine.machine:states"))
  test.wait(0.2)
  test.match(state().file .. " " .. state().path, "nodes/start.lua bbbbbb", "the button of its card shows the diagram")
  check(pcall(test.rect, id), "in the States workspace")

  -- while the game plays, its state shows, and a click on an arrow that starts there fires its event
  help.save(test)
  test.call("onlr.play")
  test.waitUntil(function()
    return state().running ~= nil
  end, 30, "the diagram shows the running machine")
  test.match(state().running.state, "idle", "which starts in its initial state")
  test.wait(0.6)
  test.click(at("spot: idle > hunt"))
  test.waitUntil(function()
    return state().running.state == "hunt" and state().running.event == "spot"
  end, 5, "a click on an arrow fires its event")
  test.wait(0.6)
  test.click(at("spot: idle > hunt"))
  test.wait(0.5)
  test.match({ state().running.state, state().chosen }, { "hunt", { "spot: idle > hunt" } }, "one that starts elsewhere is chosen, and fires nothing")
  test.call("onlr.stop")
  test.waitUntil(function()
    return state().running == nil
  end, 10, "Stop ends it")
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    statesTest(test)
    help.noFault(test)
  end,
}
