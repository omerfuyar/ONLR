-- The gallery in the editor (DESIGN 16): an OpenECS test that opens every node file and every graph of the demonstration, and checks
-- that the preview draws each, that no panel fails and that the console says nothing is wrong, so what the engine and its packages offer
-- opens in the editor too. test.sh runs it on a copy of the sample, in build/tests/work/gallery/; samples/editor's tests share their
-- helpers with it.
local help = dofile("../../../../samples/editor/editorhelp.lua")
local check, panelOf = help.check, help.panelOf

-- The .lua files of a folder of the project and its subfolders, sorted.
local function files(test, folder)
  local found = {}
  local function gather(path)
    for _, entry in ipairs(assert(test.call("fs.list", help.here(test) .. path, ""))) do
      if entry.type == "folder" then
        gather(path .. entry.name .. "/")
      elseif entry.name:find("%.lua$") then
        found[#found + 1] = path .. entry.name
      end
    end
  end
  gather(folder .. "/")
  table.sort(found)
  check(#found > 0, folder .. " holds files")
  return found
end

-- What a panel of a type that shows a file gives a test, or nil while none shows it.
local function showing(test, type, path)
  for _, panel in ipairs(test.panels()) do
    if panel.type == type then
      local state = test.panel(panel.id).test
      if state and state.file == path then
        return state
      end
    end
  end
end

-- Adds a line for each two blocks of a graph that lie on each other, as a demonstration's graph is there to be read.
local function overlaps(lines, path, blocks, rects)
  for i, a in ipairs(blocks) do
    for j = i + 1, #blocks do
      local b = blocks[j]
      local p, q = rects[a.id], rects[b.id]
      if p and q and p.x < q.x + q.width and q.x < p.x + p.width and p.y < q.y + q.height and q.y < p.y + p.height then
        lines[#lines + 1] = ("%s: %s (%s) on %s (%s)"):format(path, a.type, a.id, b.type, b.id)
      end
    end
  end
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    -- the checks draw with no graphics card, where the first frame of the room of lights takes longer than the editor waits for
    test.setSetting("onlr.previewTimeout", 30)
    check(help.waitUntil(test, function()
      return test.call("onlr.previewReady")
    end, 60), "the preview runs")

    for _, path in ipairs(files(test, "nodes")) do
      test.call("onlr.openFile", path)
      check(help.waitUntil(test, function()
        local view = showing(test, "onlr.view", path)
        return view and (view.drawn or view.error)
      end, 60), "the preview draws " .. path)
      local view = assert(showing(test, "onlr.view", path))
      check(not view.error, path .. " shows an error: " .. tostring(view.error))
      help.noFault(test)
    end

    local lying = {}
    for _, folder in ipairs({ "ira-scripts", "ira-shaders" }) do
      for _, path in ipairs(files(test, folder)) do
        local blocks = dofile(path).blocks
        test.call("onlr.openGraph", path)
        check(help.waitUntil(test, function()
          local graph = showing(test, "onlr.graph", path)
          return graph and graph.rects[blocks[1].id] and (folder == "ira-scripts" or graph.pictures > 0)
        end, 20), "the graph panel shows " .. path)
        help.noFault(test)
        local graph = assert(showing(test, "onlr.graph", path))
        check(not graph.problem, path .. " cannot be built: " .. tostring(graph.problem))
        local block, warning = next(graph.warnings)
        check(not block, ("%s warns of %s: %s"):format(path, tostring(block), tostring(warning)))
        overlaps(lying, path, blocks, graph.rects)
      end
    end
    test.screenshot("gallery.png")
    check(#lying == 0, "blocks lie on each other:\n" .. table.concat(lying, "\n"))

    -- the preview said nothing, neither an error of a node nor a warning
    local console = test.panel(panelOf(test, "console.log")).test
    check((console.sources.preview or 0) == 0, "the preview says nothing is wrong:\n" .. table.concat(console.order, "\n"))
  end,
}
