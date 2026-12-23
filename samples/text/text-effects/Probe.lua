-- An effect for the test, [probe]: moves, colours and turns a letter by its values, and keeps what it was called with.

---@class probe : onlr.TextEffect
local Probe = {}

Probe.values = { x = 0, y = 0, turn = 0, label = "none" }

---@type { text: string, index: integer, age: number, time: number, label: string }[]
Probe.seen = {}

function Probe.apply(letter, values, time)
  Probe.seen[#Probe.seen + 1] = { text = letter.text, index = letter.index, age = letter.age, time = time, label = values.label }
  letter.x, letter.y = letter.x + values.x, letter.y + values.y
  letter.g, letter.b = 0, 0
  letter.rot = letter.rot + values.turn
end

return Probe
