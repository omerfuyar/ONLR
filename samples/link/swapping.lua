-- What a file keeps when the running game gets its new code or data (DESIGN 12.7), by runner/swap.lua and runner/assets.lua alone, on
-- files of LÖVE's save folder: the editor's tests (samples/editor/editortest_swap.lua and editortest_swapfiles.lua) run them in Play.
local check = require("check")
local editor = require("editor")

---@param file string
---@param text string
local function write(file, text)
  love.filesystem.createDirectory(assert(file:match("^(.*)/")))
  assert(love.filesystem.write(file, text))
end

return function()
  local loader = #package.loaders
  local swap = assert(loadfile(editor.root .. "/plugins/onlr/runner/swap.lua"))(function() end)
  swap.start()

  -- writes the file with one text in the place of another, and gives what the swap says of it
  local function change(file, from, to)
    local text = love.filesystem.read(file)
    local first, last = text:find(from, 1, true)
    write(file, text:sub(1, assert(first, from) - 1) .. to .. text:sub(last + 1))
    return swap.file(file)
  end

  -- a class: its instances run the new methods, also those that a local function helps, and what it counted stays
  write("swapped/enemy.lua", [[
    local Enemy = {}
    Enemy.__index = Enemy
    Enemy.count = 0
    local all, onKill = {}, function() return "none" end
    local function power(self) return Enemy.count + self.hp end
    function Enemy.new(hp)
      Enemy.count = Enemy.count + 1
      all[#all + 1] = setmetatable({ hp = hp }, Enemy)
      return all[#all]
    end
    function Enemy:hit() return power(self) end
    function Enemy.onKill(fn) onKill = fn end
    function Enemy.kill() return onKill(), #all end
    return Enemy
  ]])
  local Enemy = require("swapped.enemy")
  local enemy = Enemy.new(5)
  Enemy.onKill(function() return "the game's" end)
  check.equal(change("swapped/enemy.lua", "return power(self)", "return power(self) * 2"), "swapped", "a file that the game loaded is swapped")
  check.equal(enemy:hit(), 12, "an instance has the new method")
  Enemy.new(1)
  check.equal({ enemy:hit(), Enemy.count, Enemy.kill() }, { 14, 2, "the game's", 2 }, "the count, the list and the function that the game gave stay")
  change("swapped/enemy.lua", "Enemy.count + self.hp", "Enemy.count + self.hp * 10")
  check.equal(enemy:hit(), 104, "a local function is new too")

  -- a table of values: what the game changed stays, and what the file changed is the file's
  write("swapped/config.lua", [[return { speed = 5, enemies = { fast = { hp = 3, tags = { "a" } }, slow = { hp = 9 } }, bag = {} }]])
  local config = require("swapped.config")
  local fast = config.enemies.fast
  config.bag[1], config.speed, fast.tags[2] = "sword", 7, "b"
  change("swapped/config.lua", "hp = 3", "hp = 4")
  check.equal({ fast.hp, config.speed, config.bag, fast.tags }, { 4, 7, { "sword" }, { "a", "b" } }, "one value of the file's changes alone")
  change("swapped/config.lua", "speed = 5", "speed = 6")
  change("swapped/config.lua", ", slow = { hp = 9 }", ", big = { hp = 20 }")
  check.equal({ config.speed, config.enemies }, { 6, { fast = fast, big = { hp = 20 } } }, "the file's new values come, and what it lost goes")

  -- local variables: a constant is the file's, a counter the game's, also in a function that is new
  write("swapped/state.lua", [[
    local MOST, count, current = 3, 0, nil
    local state = {}
    function state.set(value) current, count = value, count + 1 end
    function state.get() return { MOST, count, current } end
    return state
  ]])
  local state = require("swapped.state")
  state.set("sword")
  change("swapped/state.lua", "MOST, count, current = 3", "MOST, count, current = 4")
  check.equal(state.get(), { 4, 1, "sword" }, "a constant changes, and what the game counted stays")
  change("swapped/state.lua", "return state", "function state.next() return count + 1 end return state")
  state.set(nil)
  check.equal({ state.next(), state.get()[2] }, { 3, 2 }, "a new function shares the file's variables")

  -- a file with a mistake changes nothing, whether it cannot be read or fails as it runs
  local what, err = change("swapped/state.lua", "local MOST", "local = MOST")
  check.ok(what == nil and err and err:find("^swapped/state.lua:1: "), "a mistake is told with its line: " .. tostring(err))
  what, err = change("swapped/state.lua", "local = MOST", "local MOST = nothing.here local MOST")
  check.ok(what == nil and err and err:find("^swapped/state.lua:1: "), "so is a file that fails: " .. tostring(err))
  check.equal(state.get()[2], 2, "the game goes on with the code that it had")

  -- another module in the place of one: neither module's table is touched
  write("swapped/one.lua", [[return { name = "one" }]])
  write("swapped/two.lua", [[return { name = "two", more = true }]])
  write("swapped/user.lua", [[local other = require("swapped.one") return { other = other, name = function() return other.name end }]])
  local user = require("swapped.user")
  change("swapped/user.lua", "swapped.one", "swapped.two")
  check.equal({ user.name(), user.other.name, require("swapped.one") }, { "two", "two", { name = "one" } }, "a file may take another module")

  -- what the game has only at the next Play, and what it never loaded
  write("swapped/double.lua", "return function(x) return x * 2 end")
  require("swapped.double")
  check.equal({ change("swapped/double.lua", "2", "3"), swap.file("main.lua") }, { "later", "later" }, "a file that gives no table waits")
  write("swapped/unused.lua", "return {}")
  check.equal({ swap.file("swapped/unused.lua"), swap.file("swapped/none.lua") }, {}, "a file that the game did not load changes nothing")

  check.equal(#package.loaders, loader + 1, "one loader")
  table.remove(package.loaders, 2)

  -- onlr.readData files and translator reloads via runner/assets.lua (DESIGN 12.7)
  local savedPath = package.path
  package.path = editor.root .. "/packages/?.lua;" .. editor.root .. "/packages/?/init.lua;" .. savedPath
  local onlr = require("onlr")
  local assets = assert(loadfile(editor.root .. "/plugins/onlr/runner/assets.lua"))(function() end)
  assets.start()
  local okAssets, errAssets = pcall(function()
    local function changeData(file, from, to)
      local text = love.filesystem.read(file)
      local first, last = text:find(from, 1, true)
      write(file, text:sub(1, assert(first, from) - 1) .. to .. text:sub(last + 1))
      return assets.file(file)
    end

    write("swapped/data.lua", [[return { difficulty = 1, enemies = { bat = { hp = 10, damage = 3, tags = { "fly" } }, slime = { hp = 5 } }, bag = {} }]])
    local stats = onlr.readData("swapped/data.lua")
    local stats2 = onlr.readData("swapped/data.lua")
    local bat = stats.enemies.bat
    stats.difficulty, bat.hp, stats.bag[1], bat.tags[2] = 2, 99, "key", "night"

    -- saving the exact same text swaps nothing
    check.equal(assets.file("swapped/data.lua"), nil, "unchanged readData file reports no swap")

    -- changing one field keeps runtime edits and sub-table identity, and updates both live tables independently
    check.equal(changeData("swapped/data.lua", "damage = 3", "damage = 5"), "swapped", "edited readData file swaps")
    check.equal({ bat.damage, bat.hp, stats.difficulty, stats.bag, bat.tags }, { 5, 99, 2, { "key" }, { "fly", "night" } }, "readData keeps runtime edits and sub-table identity")
    check.equal(stats.enemies.bat == bat, true, "nested table identity is kept")
    check.equal(stats2.enemies.bat.damage, 5, "a second live table of the same file swaps too")

    -- adding a new sub-table gives each live table its own copy (no aliasing), and removing a key drops it
    check.equal(changeData("swapped/data.lua", ", slime = { hp = 5 }", ", orc = { hp = 30 }"), "swapped", "added and removed keys swap")
    check.equal({ stats.enemies.slime, stats.enemies.orc.hp, stats2.enemies.orc.hp }, { nil, 30, 30 }, "added key appears and removed key goes")
    stats.enemies.orc.hp = 40
    check.equal(stats2.enemies.orc.hp, 30, "two live tables do not alias newly inserted sub-tables")

    -- changing a field that the game had edited updates it because the file itself changed
    check.equal(changeData("swapped/data.lua", "hp = 10", "hp = 20"), "swapped", "file-changed field overrides previous runtime edit")
    check.equal(bat.hp, 20, "new file value replaces runtime edit")

    -- a broken file or non-table return changes nothing and keeps the previous note intact
    local dWhat, dErr = changeData("swapped/data.lua", "return {", "return { broken")
    check.ok(dWhat == nil and dErr and dErr:find("swapped/data.lua", 1, true), "broken readData reports error: " .. tostring(dErr))
    check.equal(bat.hp, 20, "broken readData keeps existing values")
    write("swapped/data.lua", "return 42")
    dWhat, dErr = assets.file("swapped/data.lua")
    check.ok(dWhat == nil and dErr and dErr:find("returns a table", 1, true), "non-table readData reports error: " .. tostring(dErr))
    write("swapped/data.lua", [[return { difficulty = 1, enemies = { bat = { hp = 20, damage = 8, tags = { "fly" } }, orc = { hp = 30 } }, bag = {} }]])
    check.equal(assets.file("swapped/data.lua"), "swapped", "recovered readData swaps again")
    check.equal({ bat.damage, stats.difficulty }, { 8, 2 }, "previous runtime edits still survive after recovery")

    -- cyclic readData table swaps without infinite recursion
    write("swapped/cycle.lua", [[local t = { n = 1 }; t.self = t; return t]])
    local cyc = onlr.readData("swapped/cycle.lua")
    check.equal(changeData("swapped/cycle.lua", "n = 1", "n = 2"), "swapped", "cyclic readData swaps")
    check.equal({ cyc.n, cyc.self == cyc }, { 2, true }, "cyclic reference stays intact")

    -- dropped tables are collected weakly so their file stops swapping
    write("swapped/temp.lua", "return { a = 1 }")
    do
      local temp = onlr.readData("swapped/temp.lua")
      check.equal(temp.a, 1, "temp readData loaded")
    end
    collectgarbage("collect")
    collectgarbage("collect")
    check.equal(changeData("swapped/temp.lua", "a = 1", "a = 2"), nil, "collected readData table does not swap")

    -- translator reload callback via onlr.setTranslator(fn, ids, reload)
    local reloadedPath
    onlr.setTranslator(function(id) return id end, nil, function(path)
      if path == "languages/en.lua" then
        reloadedPath = path
        return true
      elseif path == "languages/bad.lua" then
        return false, "languages/bad.lua: syntax error"
      end
      return nil
    end)
    check.equal(assets.file("languages/en.lua"), "swapped", "translator reload returning true reports swapped")
    check.equal(reloadedPath, "languages/en.lua", "translator reload receives the changed path")
    local tWhat, tErr = assets.file("languages/bad.lua")
    check.equal({ tWhat, tErr }, { nil, "languages/bad.lua: syntax error" }, "translator reload returning false reports error")
    check.equal(assets.file("other/unloaded.lua"), nil, "translator reload returning nil falls through")
    onlr.setTranslator(nil)
  end)
  assets.stop()
  onlr.setTranslator(nil)
  package.path = savedPath
  if not okAssets then
    error(errAssets, 0)
  end
end
