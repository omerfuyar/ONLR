-- A part of the editor's test (DESIGN 16): the editor was closed with no node view open, so it starts with none (DESIGN 13.2).
local help = dofile("editorhelp.lua")

help.writeSession("kept.lua", help.folder(), {})

return {
  session = "kept.lua",
  run = function(test)
    test.match(help.started(test), "no node view; hierarchy of nothing; graph of nothing", "the layout stays as it was closed")
    help.noFault(test)
  end,
}
