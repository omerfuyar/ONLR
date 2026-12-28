-- A part of the editor's test (DESIGN 16): the command line names the project that was open when the editor was closed. It opens once, in the layout
-- that the user left, and not in an older one that the project keeps for itself (DESIGN 13.2).
local help = dofile("editorhelp.lua")

help.writeSession("kept.lua", help.folder(), { "nodes/outer.lua", "nodes/part.lua" })

return {
  session = "kept.lua",
  files = { "manifest.lua" },
  run = function(test)
    local shown = "nodes/outer.lua at 1, nodes/part.lua at 2; hierarchy nodes/part.lua; graph of nothing"
    test.match(help.started(test), shown, "the panels show what they showed, and the hierarchy the file of the node view in front, though the console "
      .. "has the focus")

    -- the Start panel, shown with the project open, goes when that project is opened again from it, and the rest stays
    test.call("onlr.showStart")
    test.wait(0.2)
    local start = help.panelOf(test, "onlr.start")
    local place, card = test.rect(start), test.panel(start).test.rects.recent1
    test.click(place.x + card.x + card.width / 2, place.y + card.y + card.height / 2)
    help.check(help.waitUntil(test, function() return not help.hasPanel(test, "onlr.start") end, 4), "the Start panel goes")
    test.match(help.started(test), shown, "the project's panels stay as they are")
    help.noFault(test)
  end,
}
