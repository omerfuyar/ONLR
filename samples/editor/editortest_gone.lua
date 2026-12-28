-- A part of the editor's test (DESIGN 16): the files that the panels showed when the editor was closed are gone. The panels show none, the start node
-- shows in a node view, and nothing asks for the files (DESIGN 13.2).
local help = dofile("editorhelp.lua")

help.writeSession("kept.lua", help.folder(), { "nodes/elsewhere.lua" }, "ira-scripts/elsewhere.lua")

return {
  session = "kept.lua",
  run = function(test)
    test.match(help.started(test), "nodes/start.lua at 1; hierarchy nodes/start.lua; graph of nothing", "the panels let the files go")
    for _, entry in ipairs(test.call("console.entries")) do
      help.check(entry.source ~= "fs" and not entry.text:find("elsewhere", 1, true), "nothing asks for a file that is gone: " .. entry.text)
    end
    help.noFault(test)
  end,
}
