-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
local help = dofile("editorhelp.lua")
local read, check, panelOf, showTab = help.read, help.check, help.panelOf, help.showTab

-- The Git panel (DESIGN 13.12, OpenECS-std DESIGN 35): the project's copy becomes a repository of its own, and a changed node file shows in
-- Changes, with its letter, and as a mark in the files panel, a dot on its folder; the project's unsaved files are what the panel asks about.
-- The copy's .git goes at the end.
local function gitTest(test)
  local here = test.call("onlr.folder")
  local function git(...)
    local out, code = test.call("process.run", { "git", ... }, here, {}, "")
    check(code == 0, "git " .. table.concat({ ... }, " ") .. ": " .. tostring(out))
  end
  local gitPanel, filesPanel = panelOf(test, "git.view"), panelOf(test, "files.tree")
  local function state()
    return test.panel(gitPanel).state
  end
  local function settled(condition)
    for _ = 1, 200 do
      if state().idle and condition() then
        return true
      end
      test.wait(0.05)
    end
    return false
  end
  git("init", "-q")
  git("config", "user.name", "Tester")
  git("config", "user.email", "tester@example.com")
  git("config", "commit.gpgsign", "false")
  git("add", "-A")
  git("commit", "-q", "-m", "The sample")
  test.call("git.refresh")
  check(settled(function()
    return state().found and #state().changes == 0
  end), "the project is a repository with nothing changed")

  local start = read("nodes/start.lua")
  local file = assert(io.open("nodes/start.lua", "wb"))
  file:write(start .. "\n")
  file:close()
  test.call("git.refresh")
  check(settled(function()
    local changes = state().changes
    return #changes == 1 and changes[1].path == "nodes/start.lua" and changes[1].letter == "M"
  end), "Changes shows the node file, changed")
  showTab(test, "files.tree", "console.log", 30)
  -- the grid shows the project's top, with nodes/ and its dot, or nodes/ itself, where the chosen nodes' file is, with its letter
  local function marks()
    return test.panel(filesPanel).state.marks or {}
  end
  check(settled(function()
    return marks().nodes == "•" or marks()["nodes/start.lua"] == "M"
  end), "the files panel marks the node file, or the folder that holds it: " .. tostring(test.panel(filesPanel).state.dir))
  check(#test.call("onlr.unsavedFiles") == 0, "the project has no unsaved files")

  file = assert(io.open("nodes/start.lua", "wb"))
  file:write(start)
  file:close()
  test.wait(1)
  os.execute(("rm -rf '%s.git'"):format(here))
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    gitTest(test)
    help.noFault(test)
  end,
}
