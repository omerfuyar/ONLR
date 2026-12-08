-- Checks translation (DESIGN 7.4, 11.16): smiti18n.language loads the files of languages/, and gives the engine its translator, so
-- every property declared with translate = true gets the text of its id in the language, and again when a script changes it.
local check = require("check")
local onlr = require("onlr")

check.fixedTime(1 / 60)

check.run(function()
  check.frames(1)
  local language = assert(onlr.tree.findComponent("smiti18n.language"))
  local title = assert(onlr.tree.find("Title"))
  local text = function(name)
    return assert(onlr.tree.find(name)).components.onlr.text.text
  end
  local hud = title.components.hud

  check.equal(text("Title"), "Welcome", "a text of the top node, which loads before the language starts, is translated")
  check.equal(text("Start"), "Start", "a text of the root is translated when it loads")
  check.equal(hud.greeting, "Hello", "a script's translated property, from its default")
  check.equal(hud.tips[2], "Run with Shift", "a list of translated texts")
  check.equal(hud.code, "hud.hello", "a string without translate keeps its text")
  check.equal(text("Missing"), "menu.nowhere", "an id that no language has shows as it is")
  check.equal(language:getLanguages()[2], "en", "getLanguages names the folder's files")

  -- A script changes the language: every translated text follows in the next frame, and the node is told.
  language.language = "de"
  check.frames(2)
  check.equal(text("Title"), "Willkommen", "the language changes the top node's text")
  check.equal(text("Start"), "Starten", "and the root's")
  check.equal(hud.greeting, "Hallo", "and a script's")
  check.equal(onlr.tree.top.components.hud.told, "de", "and the language's node is told languageChanged")
  check.equal(text("Only"), "Only in English", "where the language has no text, the fallback's shows")
  check.equal(text("Story"), "Das Meer ist [wave]ruhig[/wave].", "a translation moves its marks with its words")
  check.equal(hud.tips[1], "Jump with Space", "a list falls back too")

  -- What a script sets stays, and what it makes is translated as a node file's is.
  assert(onlr.tree.find("Start")).components.onlr.text.text = "Go!"
  local made = onlr.tree.newNode("Made")
  made:addComponent("onlr.text", { text = "menu.start" })
  check.equal(made.components.onlr.text.text, "Starten", "addComponent's ids are translated")
  language.language = "tr"
  check.frames(2)
  check.equal(text("Start"), "Go!", "a text that a script set stays when the language changes")
  check.equal(text("Title"), "Hoş geldin", "the others follow")
  check.equal(made.components.onlr.text.text, "Başla", "and what a script made")
  check.equal(onlr.translate("hud.score", { score = 5 }), "Score: 5", "onlr.translate fills in values, from the fallback where the language has none")

  -- A level loaded after is in the language at once.
  onlr.tree.loadRoot("nodes/start.lua")
  check.frames(1)
  check.equal(text("Start"), "Başla", "a new root's texts are in the language")

  -- A language that the folder lacks is an error that names it.
  language.language = "xx"
  check.fails(function()
    language:update()
  end, "there is no language xx, as languages/xx.lua is not there", "a missing language")
  language.language = "en"
  check.frames(2)
  check.equal(text("Title"), "Welcome", "back in English")

  -- Without a translator, the engine gives the ids.
  language:setEnabled(false)
  check.equal(text("Title"), "menu.title", "a language turned off leaves the ids")
  check.equal(onlr.translate("menu.start"), "menu.start", "and onlr.translate gives the id")
  language:setEnabled(true)
  check.equal(text("Title"), "Welcome", "turned on, the texts come back")

  check.equal(rawget(_G, "i18n"), nil, "the library sets no global")
end)
