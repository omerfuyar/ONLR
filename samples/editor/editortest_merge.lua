-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
local help = dofile("editorhelp.lua")
local read, write, check, panelOf = help.read, help.write, help.check, help.panelOf

-- Two branches that both changed the project's files (DESIGN 4.4, 13.12): a merge in a terminal stops where they changed neighbouring lines,
-- and the Git panel puts them together by the nodes' ids; what both changed in different ways shows by its name in words, with both values
-- to click. The copy's .git goes at the end.
local function mergeTest(test)
  local here = test.call("onlr.folder")
  local function run(...)
    return test.call("process.run", { "git", ... }, here, {}, "")
  end
  local function git(...)
    local out, code = run(...)
    check(code == 0, "git " .. table.concat({ ... }, " ") .. ": " .. tostring(out))
  end
  local gitPanel = panelOf(test, "git.view")
  local function state()
    return test.panel(gitPanel).test
  end
  local function wait(condition, what)
    test.waitUntil(function()
      return state().idle and condition()
    end, 10, what)
  end
  -- replaces texts of a file, each found once
  local function change(path, ...)
    local text = read(path)
    for _, pair in ipairs({ ... }) do
      local from, to = text:find(pair[1], 1, true)
      check(from and not text:find(pair[1], to, true), pair[1] .. " is in " .. path .. " once")
      text = text:sub(1, from - 1) .. pair[2] .. text:sub(to + 1)
    end
    write(path, text)
  end
  -- a node of its own at the end of the root's children
  local function added(id, name)
    return { "      },\n    },\n  },\n}\n", ("      },\n    },\n    {\n      id = %q,\n      name = %q,\n    },\n  },\n}\n"):format(id, name) }
  end
  -- what each branch changes, then their merge as a terminal does it, which stops at a conflict
  local function both(theirs, mine)
    git("switch", "-q", "-C", "theirs")
    theirs()
    git("commit", "-q", "-a", "-m", "Theirs")
    git("switch", "-q", "main")
    mine()
    git("commit", "-q", "-a", "-m", "Mine")
    local _, code = run("merge", "-q", "theirs")
    check(code ~= 0, "git stops at a conflict")
    test.call("git.refresh")
  end
  git("init", "-q", "-b", "main")
  git("config", "user.name", "Tester")
  git("config", "user.email", "tester@example.com")
  git("config", "commit.gpgsign", "false")
  git("config", "core.autocrlf", "false")
  git("add", "-A")
  git("commit", "-q", "-m", "The sample")

  -- one renames a node and adds one, the other moves the same node and adds another: nothing to ask
  both(function()
    change("nodes/start.lua", { 'name = "B"', 'name = "Bee"' }, added("cccccc", "C"))
  end, function()
    change("nodes/start.lua", { "posX = 120", "posX = 130" }, added("dddddd", "D"))
  end)
  wait(function()
    return state().merging and #state().conflicts == 0
  end, "the Git panel merges the node file")
  local text = read("nodes/start.lua")
  check(text:find('name = "Bee",\n      posX = 130', 1, true), "both changes of one node are in the file: " .. text)
  check(text:find('name = "D".*name = "C"') and not text:find("<<<<", 1, true), "and both new nodes, the user's first")
  help.waitText(test, 'name = "C"', 5, "nodes/start.lua")
  git("commit", "-q", "-a", "-m", "Merge")

  -- both set the same values, and one deletes a node that the other changes: each shows with both sides
  both(function()
    change("nodes/start.lua", { "posX = 40", "posX = 64" }, { "speed = 25", "speed = 120" }, { 'name = "C"', 'name = "Coin"' })
  end, function()
    change("nodes/start.lua", { "posX = 40", "posX = 90" }, { "speed = 25", "speed = 30" }, { '    {\n      id = "cccccc",\n      name = "C",\n    },\n', "" })
  end)
  wait(function()
    return #state().clashes == 3
  end, "what both changed shows")
  test.match(state().clashes, {
    { label = "A \u{203A} thing \u{203A} Speed", mine = "30", theirs = "120" },
    { label = "A \u{203A} Position X", mine = "90", theirs = "64" },
    { label = "Coin", mine = "deleted", theirs = "changed" },
  }, "the values that both changed, in words")
  help.showTab(test, "git.view", "files.tree", 222)
  local function choose(key, half)
    local box, rect = test.rect(gitPanel), state().rects["clash:nodes/start.lua:" .. key]
    check(rect, "the Git panel shows " .. key)
    test.click(box.x + rect.x + rect.width * (half == "mine" and 0.25 or 0.75), box.y + rect.y + rect.height / 2)
    test.waitUntil(function()
      return state().idle
    end, 10, "the choice of " .. key)
  end
  choose("aaaaaa:components.thing.speed", "theirs")
  choose("aaaaaa:posX", "mine")
  choose("cccccc::deleted", "mine")
  wait(function()
    return #state().conflicts == 0
  end, "the last choice resolves the file")
  text = read("nodes/start.lua")
  check(text:find("posX = 90", 1, true) and text:find("speed = 120", 1, true) and not text:find("cccccc", 1, true), "the chosen sides: " .. text)
  help.waitText(test, "speed = 120", 5, "nodes/start.lua")
  help.remove(test, ".git")
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    mergeTest(test)
    help.noFault(test)
  end,
}
