-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
local help = dofile("editorhelp.lua")
local read, write, check, panelOf = help.read, help.write, help.check, help.panelOf

local ENEMY = [[
-- templates/enemy.lua: a foe that walks
local onlr = require("onlr")

---@class enemy : onlr.Component
---@field home number where the Enemy's walk starts
local Enemy = {
  properties = { speed = 40 },
}

function Enemy:load()
  self.home = self.node.posX -- it's the enemy's
  self.node:addTag("enemy")
end

---@param other enemy
function Enemy:meet(other)
  print('Enemy "\'meets" Enemy', [=[ Enemy ]=], other)
end

return Enemy
]]

local BAT = [[
-- components/caves/bat.lua: a foe that walks
local onlr = require("onlr")

---@class caves.bat : onlr.Component
---@field home number where the Bat's walk starts
local Bat = {
  properties = { speed = 40 },
}

function Bat:load()
  self.home = self.node.posX -- it's the enemy's
  self.node:addTag("enemy")
end

---@param other caves.bat
function Bat:meet(other)
  print('Enemy "\'meets" Enemy', [=[ Enemy ]=], other)
end

return Bat
]]

-- The project's script templates (DESIGN 13.7): New › Script and Add component offer each script of templates/, and the new script has its own
-- name in the place of the template's.
local function templatesTest(test)
  -- the entries of New › Script in the files panel, whose menu stays open
  local filesPanel = panelOf(test, "files.tree")
  local function newScript()
    local rect = help.showTab(test, "files.tree", "console.log", 30)
    test.click(rect.x + rect.width - 30, rect.y + rect.height - 20, 3)
    test.choose("New")
    test.choose("Script")
    test.wait()
    local labels = {}
    for i, entry in ipairs(test.menu() or {}) do
      labels[i] = entry.label
    end
    return labels
  end
  test.match(newScript(), {}, "without templates, New › Script asks for the name at once")
  test.key("Escape")

  help.makeFolder(test, "templates/foes")
  write("templates/enemy.lua", ENEMY)
  write("templates/foes/big_boss.lua", "local M = {}\n\nreturn M\n")
  local labels
  test.waitUntil(function()
    labels = newScript()
    if not labels[1] then
      test.key("Escape")
    end
    return labels[1] ~= nil
  end, 5, "New › Script lists the templates")
  test.match(labels, { "Empty", "Enemy", "Foes \u{203A} Big boss" }, "with ONLR's own as Empty")
  test.choose("Enemy")
  test.wait()
  test.text("caves/bat")
  test.key("Return")
  test.waitUntil(function()
    return help.exists("components/caves/bat.lua")
  end, 5, "New makes components/caves/bat.lua")
  check(read("components/caves/bat.lua") == BAT, "with its own name in the place of the template's, and no text changed:\n" .. read("components/caves/bat.lua"))
  test.waitUntil(function()
    return test.panel(filesPanel).test.selected == "components/caves/bat.lua"
  end, 5, "the files panel shows it")

  -- Add component has the templates too, and the search finds them, each with what was typed after it
  test.call("onlr.choose", "nodes/start.lua", { "aaaaaa" }, false, false)
  test.wait(0.2)
  test.click(help.inspected(test, "aaaaaa:addComponent"))
  test.text("rat")
  test.wait()
  local found = {}
  for _, entry in ipairs(test.menu() or {}) do
    found[#found + 1] = entry.label:match("^New Lua script.*") and entry.place == "\u{201C}rat\u{201D}" and entry.label or nil
  end
  test.match(found, { "New Lua script: Empty", "New Lua script: Enemy", "New Lua script: Foes \u{203A} Big boss" }, "Add component offers each template")
  test.choose("New Lua script: Enemy")
  test.waitUntil(function()
    return help.exists("components/rat.lua")
  end, 5, "it makes components/rat.lua")
  check(read("components/rat.lua"):find("---@class rat : onlr.Component", 1, true) and read("components/rat.lua"):find("return Rat\n", 1, true), read("components/rat.lua"))
  help.waitText(test, "rat = {}", 5, "nodes/start.lua")

  -- a template that is gone is not offered any more, and empty.lua takes the place of ONLR's own
  help.remove(test, "templates/foes")
  write("templates/empty.lua", "return { properties = {} }\n")
  test.waitUntil(function()
    labels = newScript()
    test.key("Escape")
    test.key("Escape")
    test.key("Escape")
    return #labels == 2
  end, 5, "New › Script follows the folder")
  test.match(labels, { "Empty", "Enemy" }, "with the project's own Empty")
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    test.setSetting("console.editor", "true {file}")
    templatesTest(test)
    help.noFault(test)
  end,
}
