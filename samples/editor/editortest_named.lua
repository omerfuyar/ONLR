-- A part of the editor's test (DESIGN 16): the command line names another project than the one that was open when the editor was closed. It opens in the
-- layout that the user left, whose panels let the other project's files go, and the node view shows the start node (DESIGN 13.2).
local help = dofile("editorhelp.lua")

-- the project that was open, with an engine of its own, so the editor opens it without a question
os.execute("mkdir other")
os.execute("cp -r packages nodes components other")
help.write("other/manifest.lua", (help.read("manifest.lua"):gsub('"nodes/start.lua"', '"nodes/elsewhere.lua"')))
help.write("other/nodes/elsewhere.lua", help.read("nodes/part.lua"))
help.writeSession("kept.lua", help.folder() .. "other/", { "nodes/elsewhere.lua" })

return {
  session = "kept.lua",
  files = { "manifest.lua" },
  run = function(test)
    test.match(help.started(test), "nodes/start.lua at 1; hierarchy nodes/start.lua; graph of nothing", "the one node view shows the start node")
    help.check(test.call("onlr.recent")[2] == help.here(test) .. "other/", "the other project was open first")
    for _, entry in ipairs(test.call("console.entries")) do
      help.check(entry.source ~= "fs" and not entry.text:find("elsewhere", 1, true), "nothing asks for the other project's file: " .. entry.text)
    end
    help.noFault(test)
  end,
}
