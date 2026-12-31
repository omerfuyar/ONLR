-- The editor's test of translated texts (DESIGN 7.4, 13.4, 16): a property with translate = true is a text's field while the project has no
-- translator; with one that says which ids it knows, the field has a list of them, which typing searches by their texts too, and a line under
-- it, the text that the game shows.
-- Runs beside editortest.lua on a copy of the sample of its own.
local help = dofile("editorhelp.lua")
local check, waitUntil = help.check, help.waitUntil

-- a component of the project's own that gives the engine a translator, as a package of translation does
help.write("components/words.lua", [[
local onlr = require("onlr")

local Words = {}
local TEXTS = { ["menu.start"] = "Start game", ["menu.quit"] = "Leave", ["hud.stars"] = "%{count} stars", ["menu.new"] = "" }

function Words:loadEditor()
  onlr.setTranslator(function(id)
    return TEXTS[id]
  end, function()
    return TEXTS
  end)
end

return Words
]])
help.write("nodes/top.lua", [[
return { format = 1, id = "t0p000", name = "Top", components = { words = {} } }
]])
help.write("nodes/sign.lua", [[
---@type onlr.NodeFile
return {
  format = 1,
  id = "s1gn00",
  name = "Sign",
  components = {
    onlr = { text = { text = "menu.start" } },
  },
}
]])

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    local inspector = help.panelOf(test, "onlr.inspector")
    local function rects()
      return test.panel(inspector).test.rects or {}
    end
    test.call("onlr.openFile", "nodes/sign.lua")
    test.call("onlr.choose", "nodes/sign.lua", { "s1gn00" }, false, false)
    local TEXT = "s1gn00:onlr.text:text"
    check(waitUntil(test, function()
      return rects()[TEXT] ~= nil
    end, 10), "the inspector shows the text's field")
    check(not rects()[TEXT .. ":list"] and not rects()[TEXT .. ":note"], "a project without a translator has a text's field")

    -- the top node of the manifest gives the translator, whose ids the preview tells
    local manifest = help.read("manifest.lua")
    help.write("manifest.lua", (manifest:gsub('startNode = ', 'topNode = "nodes/top.lua",\n  startNode = ')))
    check(waitUntil(test, function()
      return rects()[TEXT .. ":list"] ~= nil and rects()[TEXT .. ":note"] ~= nil
    end, 15), "with a translator the field has a list of its ids, and the text under it")

    -- the list has the ids in their order, each with its text, and its search finds a text
    test.click(help.inspected(test, TEXT .. ":list"))
    test.wait(0.2)
    local labels = {}
    for _, entry in ipairs(assert(test.menu(), "the list is open")) do
      labels[#labels + 1] = entry.label ~= "" and entry.label or nil
    end
    test.match(labels, { "None", "hud.stars   %{count} stars", "menu.new    ", "menu.quit   Leave", "menu.start  Start game" }, "the list's entries")
    test.text("leave")
    test.wait(0.1)
    test.key("Return")
    check(help.waitText(test, 'text = "menu.quit"', 4, "nodes/sign.lua"), "the id of the text that the search found: " .. test.call("onlr.text", "nodes/sign.lua"))

    -- None empties the field, whose line goes; an id that no language has keeps a line, which says so
    test.click(help.inspected(test, TEXT .. ":list"))
    test.choose("None")
    check(waitUntil(test, function()
      return rects()[TEXT .. ":note"] == nil
    end), "an empty text has no line under it")
    help.typeInto(test, TEXT, "menu.nowhere")
    check(waitUntil(test, function()
      return rects()[TEXT .. ":note"] ~= nil
    end), "an id that no language has says so")
    help.noFault(test)
  end,
}
