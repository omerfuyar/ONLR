-- The editor's test of a script saved while the game plays (DESIGN 12.7, 16): the game goes on where it is and runs the new functions, with
-- the values that it has. Runs beside editortest.lua on a copy of the sample of its own.

local help = dofile("editorhelp.lua")
local check, waitUntil = help.check, help.waitUntil

local WALKER, SCORE, GRAPH = "components/walker.lua", "shared/score.lua", "ira-scripts/greet.lua"

local score = [[
local score = { coins = 0, worth = 1, names = {} }

local added = 0

function score.add()
  added = added + 1
  score.coins = score.coins + score.worth
  score.names[added] = "coin " .. added
end

function score.text()
  return ("%d coins of %d, %d names, %d added"):format(score.coins, score.worth, #score.names, added)
end

return score
]]

-- it counts to five, and says what it has when that changes
local walker = [[
local onlr = require("onlr")
local score = require("shared.score")

local STEP = 1
local count, last, seen = 0, nil, {}

local Walker = {}

Walker.speed = onlr.property.number(10)
Walker.power = onlr.property.number(1)
Walker.jump = onlr.property.group({ height = onlr.property.number(4) })
Walker.made = 0

local function text(self)
  return ("first: step %d, count %d, seen %d, last %s"):format(STEP, count, #seen, tostring(last))
end

function Walker:load()
  Walker.made = Walker.made + 1
  self.loads = (self.loads or 0) + 1
end

function Walker:update()
  if count < 5 then
    count = count + STEP
    last = "mark " .. count
    seen[count] = last
    score.add()
  end
  local said = text(self) .. "; " .. score.text()
    .. ("; speed %d, power %d, height %d, made %d, loads %d"):format(self.speed, self.power, self.jump.height, self.made, self.loads)
    .. "; the graph has " .. self.node.components.greet.got
  if said ~= self.said then
    self.said = said
    print(said)
  end
end

return Walker
]]

-- an ira-script that sets its property at each frame
local graph = [[
---@type onlr.Graph
return {
  format = 1,
  properties = { { name = "got", kind = "number", default = 0 } },
  blocks = {
    { id = "upd4t0", type = "event.update", x = 0, y = 0, flow = { out = "s3tg00" } },
    { id = "s3tg00", type = "property.set", x = 400, y = 0, values = { name = "got", value = 3 } },
  },
}
]]

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    local function said(text)
      return waitUntil(test, function()
        for _, entry in ipairs(test.call("console.entries")) do
          if entry.text:find(text, 1, true) then
            return true
          end
        end
        return false
      end, 10)
    end
    local function lines()
      local out = {}
      for _, entry in ipairs(test.call("console.entries")) do
        out[#out + 1] = entry.text
      end
      return "\n" .. table.concat(out, "\n")
    end
    local function change(text, from, to)
      local at, last = text:find(from, 1, true)
      return text:sub(1, assert(at, from) - 1) .. to .. text:sub(last + 1)
    end

    help.makeFolder(test, "shared")
    help.makeFolder(test, "ira-scripts")
    help.write(WALKER, walker)
    help.write(SCORE, score)
    help.write(GRAPH, graph)
    local start = help.read("nodes/start.lua")
    help.write("nodes/start.lua", change(start, "    marker = {},\n", "    greet = {},\n    marker = {},\n    walker = { power = 7 },\n"))
    help.ready(test)
    help.waitTypes(test, { "walker", "greet" })
    test.key("F5")
    check(said("first: step 1, count 5, seen 5, last mark 5; 5 coins of 1, 5 names, 5 added; speed 10, power 7, height 4, made 1, loads 1; the graph has 3"),
      "the game runs: " .. lines())

    -- a saved script: its functions, its constant, the default that no node file sets and its new properties are there at the next frame,
    -- while what the game counted stays, in the component, in the type's table and in the file's local variables
    walker = change(walker, "first:", "second:")
    walker = change(walker, "local STEP = 1", "local STEP = 3")
    walker = change(walker, "number(10)", "number(20)")
    walker = change(walker, "height = onlr.property.number(4)", "height = onlr.property.number(4), air = onlr.property.number(6)")
    walker = change(walker, "Walker.made = 0", "Walker.lift = onlr.property.number(8)\nWalker.made = 0")
    walker = change(walker, "self.jump.height, self.made", "self.jump.height + self.jump.air + self.lift, self.made")
    walker = change(walker, "return Walker", "function Walker:lateUpdate()\n  if not self.late then\n    self.late = true\n    print(\"late\")\n  end\nend\n\nreturn Walker")
    help.write(WALKER, walker)
    check(said("second: step 3, count 5, seen 5, last mark 5; 5 coins of 1, 5 names, 5 added; speed 20, power 7, height 18, made 1, loads 1"),
      "the new code runs, with the game's values: " .. lines())
    check(said("late"), "a new function of the frame's is called")
    check(said("components/walker.lua is in the game now."), "the console says so")

    -- a module that the scripts share: whoever required it has the new functions, and its table has the values
    score = change(score, "worth = 1", "worth = 2")
    score = change(score, "%d coins", "now %d coins")
    help.write(SCORE, score)
    check(said("second: step 3, count 5, seen 5, last mark 5; now 5 coins of 2, 5 names, 5 added;"), "the shared module's code runs: " .. lines())

    -- an ira-script is swapped as a script is
    help.write(GRAPH, change(graph, "value = 3", "value = 4"))
    check(said("5 added; speed 20, power 7, height 18, made 1, loads 1; the graph has 4"), "the graph's code runs: " .. lines())

    -- a file with a mistake leaves the game with the code that it had, and one that is mended goes in
    help.write(WALKER, change(walker, "return Walker", "retrun Walker"))
    check(said("The game goes on with the code that it had."), "the mistake shows: " .. lines())
    check(test.call("onlr.running").tree ~= nil and lines():find("components/walker.lua:%d+: "), "with its line")
    help.write(WALKER, change(walker, "Walker.speed = onlr.property.number(20)", "Walker.speed = 5\nWalker.node = onlr.property.number(1)"))
    check(said("a property cannot be named node"), "a type that is refused shows too: " .. lines())
    walker = change(walker, "second:", "third:")
    help.write(WALKER, walker)
    check(said("third: step 3, count 5, seen 5, last mark 5; now 5 coins of 2"), "the mended file is in the game: " .. lines())

    -- what the game reads only when it starts
    help.write("main.lua", help.read("main.lua") .. "\n")
    check(said("The game takes main.lua at the next Play."), "main.lua waits: " .. lines())
    test.key("Shift+F5")
    check(waitUntil(test, function() return not test.call("onlr.running").playing end, 10), "the game stops")
    help.noFault(test)
  end,
}
