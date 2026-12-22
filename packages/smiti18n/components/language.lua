-- The component type smiti18n.language: the game's language (DESIGN 11.16). It loads every file of its folder, one language
-- each, into smiti18n, and gives the engine its translator, so every property declared with translate = true gets the text of
-- its id in the language, and again when a script changes the language (DESIGN 7.4).
local onlr = require("onlr")
local i18n = require("smiti18n")

---Active game language; place it on the top node so it stays loaded while the root node changes.
---@class smiti18n.language : onlr.Component
local Language = {}

Language.description = "Active game language; place it on the top node so it stays loaded while the root node changes."

-- The folder of the languages' files. Each returns a table of one language, { de = { menu = { start = "Starten" } } }.
local FOLDER = "languages"

---Active language name, matching a file in languages/ (such as de for languages/de.lua).
Language.language = onlr.property.string("en", { pick = "name", folder = FOLDER, description = "Active language name, matching a file in languages/ (such as de for languages/de.lua)." })
---Fallback language used when a key is missing in the active language.
Language.fallback = onlr.property.string("en", { pick = "name", folder = FOLDER, description = "Fallback language used when a key is missing in the active language." })

-- The translator that the engine is given: smiti18n's text of an id, with the values of its %{name}s.
local function translator(id, values)
  return i18n.translate(id, values)
end

-- Whether the folder's files were loaded into smiti18n, which keeps them for the whole game.
local loaded = false

function Language:load()
  if not loaded then
    local items = love.filesystem.getDirectoryItems(FOLDER)
    table.sort(items)
    for _, item in ipairs(items) do
      if item:match("%.lua$") then
        i18n.loadFile(FOLDER .. "/" .. item)
      end
    end
    loaded = true
  end
end

---Language names found in languages/, sorted alphabetically.
---@return string[]
---@pure
function Language:getLanguages()
  local names = {}
  for _, item in ipairs(love.filesystem.getDirectoryItems(FOLDER)) do
    names[#names + 1] = item:match("^(.+)%.lua$")
  end
  table.sort(names)
  return names
end

-- Gives smiti18n the language and the fallback, and the engine the translator, which sets every translated text again.
function Language:apply()
  for _, name in ipairs({ self.language, self.fallback }) do
    if not love.filesystem.getInfo(FOLDER .. "/" .. name .. ".lua", "file") then
      error(("smiti18n.language of the node %s: there is no language %s, as %s/%s.lua is not there"):format(self.node.name, tostring(name), FOLDER, tostring(name)), 0)
    end
  end
  i18n.setLocale(self.language)
  i18n.setFallbackLocale(self.fallback)
  self.applied, self.appliedFallback = self.language, self.fallback
  onlr.setTranslator(translator)
end

function Language:enable()
  self:apply()
end

function Language:disable()
  self.applied = nil
  onlr.setTranslator(nil)
end

-- A script that sets language or fallback changes the texts in the next frame (DESIGN 11.3).
function Language:update()
  if self.language ~= self.applied or self.fallback ~= self.appliedFallback then
    self:apply()
    self.node:send("languageChanged", self.language)
  end
end

return Language
