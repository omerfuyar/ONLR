-- A part of the editor's test (DESIGN 16): a folder that is no project does not open, and a message box says why, whether the command line named it or
-- the user chose it with Open project; a folder inside a project opens the project (DESIGN 13.2).
local help = dofile("editorhelp.lua")
local above = help.folder():match("^(.*)/[^/]+/$")

return {
  preset = "../../../../preset.lua",
  files = { above .. "/nowhere" },
  run = function(test)
    -- waits for the box, reads it and closes it
    local function told(message, name)
      help.check(help.waitUntil(test, function()
        return test.dialog() ~= nil
      end), name .. ": a box shows")
      local box = test.dialog()
      test.match({ box.title, box.message, #box.buttons }, { "Open project", message, 1 }, name)
      test.key("Return")
      help.check(help.waitUntil(test, function()
        return test.dialog() == nil
      end), name .. ": the box closes")
      test.match(test.call("onlr.folder"), "", name .. ": no project is open")
    end
    -- clicks the Start panel's Open project, and answers the system's dialog with a folder
    local function choose(folder)
      local start = assert(help.panelOf(test, "onlr.start"), "the Start panel shows")
      local place, button = test.rect(start), test.panel(start).test.rects.open
      test.click(place.x + button.x + button.width / 2, place.y + button.y + button.height / 2)
      help.check(help.waitUntil(test, function()
        return test.fileDialog() ~= nil
      end), "Open project asks for a folder")
      test.fileDialog({ folder })
    end

    told("There is no folder " .. above .. "/nowhere.", "a folder that the command line names and is not there")
    choose(above)
    told(above .. " is not an ONLR project: it has no manifest.lua.", "a folder without a manifest")
    choose(help.folder() .. "nodes")
    help.check(help.waitUntil(test, function()
      return test.call("onlr.folder") == help.here(test)
    end), "a folder inside a project opens the project")
    help.noFault(test)
  end,
}
