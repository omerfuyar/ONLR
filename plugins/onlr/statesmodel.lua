-- The state machine that the States workspace draws (DESIGN 13.13), as data: the states and the arrows that a component's events make, their
-- places, and the changes that the diagram makes of them. It knows no panel and no project, so a test calls it alone.

local format = require("format")
local resolve = require("resolve")

local model = {}

-- The state that an event names in its from for every state.
model.ANY = "*"

---A state machine's values, each event whole.
---@class onlr.editor.Machine
---@field initial string
---@field events onlr.editor.MachineEvent[]
---@field places table<string, { x: number, y: number }> where the user put the boxes of states, by the states' names, which the game does not read
---@field gone table<string, true> the states that a change took away or renamed

---@class onlr.editor.MachineEvent
---@field name string
---@field from string the states that it is fired from, parted by commas
---@field to string

---An arrow of the diagram: an event, from one of the states that it names.
---@class onlr.editor.MachineArrow
---@field id string
---@field event integer which event it is of
---@field name string
---@field from string
---@field to string
---@field hidden boolean? a later event of its name leaves the same state, so the game never takes this one

---Reads a component's values, with its type's defaults for those that it lacks.
---@param values table<string, any>?
---@param info table? what the preview answered of its type
---@return onlr.editor.Machine
function model.read(values, info)
  local whole, defaults = resolve.withDefaults(values, info), {}
  for _, decl in ipairs(info and info.properties or {}) do
    for _, field in ipairs(decl.name == "events" and decl.item and decl.item.fields or {}) do
      defaults[field.name] = field.default
    end
  end
  local events = {}
  for i, event in ipairs(type(whole.events) == "table" and whole.events or {}) do
    events[i] = format.copy(event)
    for _, name in ipairs({ "name", "from", "to" }) do
      events[i][name] = tostring(event[name] or defaults[name] or "")
    end
  end
  return { initial = tostring(whole.initial or ""), events = events, places = format.copy(type(whole.places) == "table" and whole.places or {}), gone = {} }
end

---The states that an event's from names.
---@param text string
---@return string[]
function model.froms(text)
  local list = {}
  for state in text:gmatch("[^,%s]+") do
    list[#list + 1] = state
  end
  return list
end

---The machine's states, the initial one first, then each as an event or a place names it, the any state among them when one is fired from it.
---@param machine onlr.editor.Machine
---@return string[]
function model.states(machine)
  local list, seen = {}, {}
  local function add(state)
    if state ~= "" and not seen[state] then
      seen[state] = true
      list[#list + 1] = state
    end
  end
  add(machine.initial)
  for _, event in ipairs(machine.events) do
    for _, from in ipairs(model.froms(event.from)) do
      add(from)
    end
    add(event.to)
  end
  local placed = {}
  for state in pairs(machine.places) do
    placed[#placed + 1] = tostring(state)
  end
  table.sort(placed)
  for _, state in ipairs(placed) do
    add(state)
  end
  return list
end

---The arrows of the machine's events, one for each state that an event is fired from, and the names of the events that have none, as they
---name no state to be fired from or none to go to.
---@param machine onlr.editor.Machine
---@return onlr.editor.MachineArrow[] arrows
---@return string[] loose
function model.arrows(machine)
  local arrows, loose, seen, last = {}, {}, {}, {}
  for i, event in ipairs(machine.events) do
    local froms = event.to ~= "" and model.froms(event.from) or {}
    for _, from in ipairs(froms) do
      local id = ("%s: %s > %s"):format(event.name, from, event.to)
      local key = event.name .. "\n" .. from
      if not seen[id] then
        seen[id] = true
        local arrow = { id = id, event = i, name = event.name, from = from, to = event.to }
        if last[key] then
          last[key].hidden = true
        end
        arrows[#arrows + 1], last[key] = arrow, arrow
      end
    end
    if #froms == 0 then
      loose[#loose + 1] = event.name
    end
  end
  return arrows, loose
end

---The arrows that can be taken from a state, by their ids, as the game takes them: an event's own arrow from the state comes before the one
---from any.
---@param arrows onlr.editor.MachineArrow[]
---@param state string?
---@return table<string, true>
function model.ready(arrows, state)
  local own, ready = {}, {}
  for _, arrow in ipairs(arrows) do
    own[arrow.name] = own[arrow.name] or arrow.from == state
  end
  for _, arrow in ipairs(arrows) do
    if not arrow.hidden and (arrow.from == state or arrow.from == model.ANY and not own[arrow.name]) then
      ready[arrow.id] = true
    end
  end
  return ready
end

-- Places

-- How far apart the boxes that ONLR places are at least, how high one is, and how much wider than its letters.
local STEP_X, STEP_Y, HEIGHT, LETTER, ROOM = 176, 96, 36, 8, 40
-- The places around a box that the next one may take, in the order that they are tried: at its right first, then below and above.
local AROUND = {}
for dx = -3, 4 do
  for dy = -4, 4 do
    if dx ~= 0 or dy ~= 0 then
      AROUND[#AROUND + 1] = { dx, dy, math.abs(dx - 1) * 2 + math.abs(dy) * 1.5 + (dx < 0 and 3 or 0) + (dy < 0 and 0.5 or 0) }
    end
  end
end
table.sort(AROUND, function(a, b)
  if a[3] ~= b[3] then
    return a[3] < b[3]
  end
  return a[1] ~= b[1] and a[1] > b[1] or a[1] == b[1] and a[2] < b[2]
end)

local function widthOf(state)
  return #state * LETTER + ROOM
end

-- Whether two boxes touch, with some room between them.
local function touch(a, b)
  return a.x < b.x + b.width + 12 and b.x < a.x + a.width + 12 and a.y < b.y + HEIGHT + 12 and b.y < a.y + HEIGHT + 12
end

-- Whether the line between the middles of two boxes goes through a third.
local function passes(from, to, box)
  local x, y = from.x + from.width / 2, from.y + HEIGHT / 2
  local dx, dy = to.x + to.width / 2 - x, to.y + HEIGHT / 2 - y
  local first, last = 0, 1
  for _, side in ipairs({ { dx, box.x - 6 - x, box.x + box.width + 6 - x }, { dy, box.y - 6 - y, box.y + HEIGHT + 6 - y } }) do
    local d, low, high = side[1], side[2], side[3]
    if math.abs(d) < 1e-6 then
      if low > 0 or high < 0 then
        return false
      end
    else
      first, last = math.max(first, math.min(low / d, high / d)), math.min(last, math.max(low / d, high / d))
    end
  end
  return first < last
end

---The places of the states' boxes: where the user put them, else where they were placed before, else beside the state that an arrow joins
---them to, where no arrow goes under a box (DESIGN 13.13).
---@param machine onlr.editor.Machine
---@param states string[]
---@param arrows onlr.editor.MachineArrow[]
---@param kept table<string, { x: number, y: number }>? the places that it gave before, which stay, so an edit moves no other box
---@return table<string, { x: number, y: number }>
function model.places(machine, states, arrows, kept)
  local boxes, waiting, widest = {}, {}, STEP_X
  for _, arrow in ipairs(arrows) do
    widest = math.max(widest, #arrow.name * LETTER + math.max(widthOf(arrow.from), widthOf(arrow.to)) + 32)
  end
  local stepX = math.ceil(widest / 16) * 16
  for _, state in ipairs(states) do
    local place = machine.places[state] or kept and kept[state]
    if type(place) == "table" and type(place.x) == "number" and type(place.y) == "number" then
      boxes[state] = { x = place.x, y = place.y, width = widthOf(state) }
    else
      waiting[#waiting + 1] = state
    end
  end
  -- what is wrong with a place: a box there, or an arrow under a box
  local function wrong(state, box)
    local count = 0
    for name, other in pairs(boxes) do
      if touch(box, other) then
        return math.huge
      end
      for _, arrow in ipairs(arrows) do
        local from, to = arrow.from == state and box or boxes[arrow.from], arrow.to == state and box or boxes[arrow.to]
        if from and to and arrow.from ~= arrow.to then
          local mine = from == box or to == box
          if mine and other ~= from and other ~= to and passes(from, to, other) or not mine and name == arrow.from and passes(from, to, box) then
            count = count + 1
          end
        end
      end
    end
    return count
  end
  for _, state in ipairs(waiting) do
    local beside
    for _, arrow in ipairs(arrows) do
      local other = arrow.to == state and arrow.from or arrow.from == state and arrow.to or nil
      beside = beside or other and boxes[other]
    end
    beside = beside or select(2, next(boxes)) and boxes[states[1]]
    if not beside then
      for _, each in ipairs(states) do
        beside = beside or boxes[each]
      end
    end
    local best, least
    if not beside then
      best = { x = 0, y = 0, width = widthOf(state) }
    end
    for _, around in ipairs(beside and AROUND or {}) do
      local box = { x = beside.x + around[1] * stepX, y = beside.y + around[2] * STEP_Y, width = widthOf(state) }
      local count = wrong(state, box)
      if not least or count < least then
        best, least = box, count
      end
      if count == 0 then
        break
      end
    end
    boxes[state] = best
  end
  local places = {}
  for state, box in pairs(boxes) do
    places[state] = { x = box.x, y = box.y }
  end
  return places
end

---A place for a new box as near as there is to the one wanted, on no box and under no arrow.
---@param places table<string, { x: number, y: number }> where the boxes are
---@param arrows onlr.editor.MachineArrow[]
---@param x number
---@param y number
---@return number x
---@return number y
function model.freePlace(places, arrows, x, y)
  local boxes = {}
  for state, place in pairs(places) do
    boxes[state] = { x = place.x, y = place.y, width = widthOf(state) }
  end
  local function free(box)
    for _, other in pairs(boxes) do
      if touch(box, other) then
        return false
      end
    end
    for _, arrow in ipairs(arrows) do
      local from, to = boxes[arrow.from], boxes[arrow.to]
      if from and to and from ~= to and passes(from, to, box) then
        return false
      end
    end
    return true
  end
  -- rings of places around it, each a step farther
  for ring = 0, 12 do
    for down = ring, -ring, -1 do
      for right = -ring, ring, (down == ring or down == -ring) and 1 or math.max(1, 2 * ring) do
        local box = { x = x + right * STEP_Y / 2, y = y + down * STEP_Y / 2, width = widthOf("state") }
        if free(box) then
          return box.x, box.y
        end
      end
    end
  end
  return x, y
end

-- Changes, each of the machine itself

---Changes a machine, and keeps the states that lost their last arrow by it, each at the place of its box, as only an event or a place names a
---state.
---@param machine onlr.editor.Machine
---@param places table<string, { x: number, y: number }> where the boxes are
---@param change fun(machine: onlr.editor.Machine)
function model.change(machine, places, change)
  local before = model.states(machine)
  change(machine)
  local after = {}
  for _, state in ipairs(model.states(machine)) do
    after[state] = true
  end
  for _, state in ipairs(before) do
    if not after[state] and not machine.gone[state] and places[state] then
      machine.places[state] = { x = places[state].x, y = places[state].y }
    end
  end
end

---A text as a state's name: an event's from parts its states by commas and spaces, so a name has neither.
---@param text string
---@return string? name nil for a text that can be none
function model.stateName(text)
  local name = text:gsub("^%s+", ""):gsub("%s+$", ""):gsub("[,%s]+", "_")
  return name ~= "" and name ~= model.ANY and name or nil
end

local function has(list, item)
  for i, each in ipairs(list) do
    if each == item then
      return i
    end
  end
end

---Adds a state that no event names yet, at a place, and gives its name: the one given, or state and a number.
---@param machine onlr.editor.Machine
---@param x number
---@param y number
---@param name string?
---@return string? name nil when there is one of the name
function model.addState(machine, x, y, name)
  local states = model.states(machine)
  if name and has(states, name) then
    return nil
  end
  local number = 1
  while not name do
    local free = "state" .. (number == 1 and "" or number)
    name, number = not has(states, free) and free or nil, number + 1
  end
  machine.places[name] = { x = x, y = y }
  if machine.initial == "" and name ~= model.ANY then
    machine.initial = name
  end
  return name
end

---@param machine onlr.editor.Machine
---@param old string
---@param new string
---@return boolean renamed false when there is a state of the new name
function model.renameState(machine, old, new)
  if has(model.states(machine), new) then
    return false
  end
  if machine.initial == old then
    machine.initial = new
  end
  for _, event in ipairs(machine.events) do
    local froms = model.froms(event.from)
    local at = has(froms, old)
    if at then
      froms[at] = new
      event.from = table.concat(froms, ", ")
    end
    event.to = event.to == old and new or event.to
  end
  machine.places[old], machine.places[new], machine.gone[old] = nil, machine.places[old], true
  return true
end

---Takes an arrow away: its state from the event's from, and the event with its last.
---@param machine onlr.editor.Machine
---@param name string the event's
---@param from string
---@param to string
function model.disconnect(machine, name, from, to)
  for i = #machine.events, 1, -1 do
    local event = machine.events[i]
    local froms = model.froms(event.from)
    local at = event.name == name and event.to == to and has(froms, from)
    if at then
      table.remove(froms, at)
      event.from = table.concat(froms, ", ")
      if #froms == 0 then
        table.remove(machine.events, i)
      end
    end
  end
end

---Puts an arrow in: into the event of the name that goes to the same state, else as a new event. An event goes from a state to one other, so an
---arrow of the event that left the state before goes.
---@param machine onlr.editor.Machine
---@param name string the event's
---@param from string
---@param to string
function model.connect(machine, name, from, to)
  local into
  for i = #machine.events, 1, -1 do
    local event = machine.events[i]
    if event.name == name and event.to == to then
      into = event
    elseif event.name == name then
      model.disconnect(machine, name, from, event.to)
    end
  end
  if not into then
    machine.events[#machine.events + 1] = { name = name, from = from, to = to }
  elseif not has(model.froms(into.from), from) then
    into.from = into.from == "" and from or into.from .. ", " .. from
  end
end

---Takes the places away that the user gave, so ONLR places the boxes anew; a state that no event names stays by its place, so it keeps one.
---@param machine onlr.editor.Machine
function model.arrange(machine)
  local places = machine.places
  machine.places = {}
  local named = {}
  for _, state in ipairs(model.states(machine)) do
    named[state] = true
  end
  for state, place in pairs(places) do
    machine.places[state] = not named[state] and place or nil
  end
end

---Renames an event, every arrow of it.
---@param machine onlr.editor.Machine
---@param old string
---@param new string
function model.renameEvent(machine, old, new)
  for _, event in ipairs(machine.events) do
    event.name = event.name == old and new or event.name
  end
end

---Takes a state away, with the arrows that leave it and reach it. When it was the initial one, the first that stays is, as a machine without
---one starts nowhere.
---@param machine onlr.editor.Machine
---@param state string
function model.removeState(machine, state)
  for i = #machine.events, 1, -1 do
    local event = machine.events[i]
    local froms = model.froms(event.from)
    local at = has(froms, state)
    if at then
      table.remove(froms, at)
      event.from = table.concat(froms, ", ")
    end
    if event.to == state or at and #froms == 0 then
      table.remove(machine.events, i)
    end
  end
  machine.places[state], machine.gone[state] = nil, true
  if machine.initial == state then
    machine.initial = ""
    for _, other in ipairs(model.states(machine)) do
      if machine.initial == "" and other ~= model.ANY then
        machine.initial = other
      end
    end
  end
end

---The names of the machine's events, each once, in their order.
---@param machine onlr.editor.Machine
---@return string[]
function model.eventNames(machine)
  local list = {}
  for _, event in ipairs(machine.events) do
    if not has(list, event.name) then
      list[#list + 1] = event.name
    end
  end
  return list
end

---A name for a new event that no event has: event and a number.
---@param machine onlr.editor.Machine
---@return string
function model.freeEvent(machine)
  local names, number = model.eventNames(machine), 1
  while has(names, "event" .. (number == 1 and "" or number)) do
    number = number + 1
  end
  return "event" .. (number == 1 and "" or number)
end

return model
