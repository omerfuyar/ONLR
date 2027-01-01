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
  -- the ids that the editor offers, each with the text that the game shows before its values are filled in (DESIGN 7.4)
  local ids = assert(require("onlr.library.translate").known())
  check.equal({ ids["menu.title"], ids["hud.score"], ids["hud.tips.jump"] }, { "Welcome", "Score: %{score}", "Jump with Space" }, "the ids and their texts")
  check.ok(ids["menu.nowhere"] == nil and ids.menu == nil, "and no other")

  -- A script changes the language: every translated text follows in the next frame, and the node is told.
  language.language = "de"
  check.frames(2)
  check.equal(text("Title"), "Willkommen", "the language changes the top node's text")
  check.equal(text("Start"), "Starten", "and the root's")
  check.equal(hud.greeting, "Hallo", "and a script's")
  check.equal(onlr.tree.top.components.hud.told, "de", "and the language's node is told languageChanged")
  check.equal(text("Only"), "Only in English", "where the language has no text, the fallback's shows")
  ids = assert(require("onlr.library.translate").known())
  check.equal({ ids["menu.title"], ids["menu.onlyEnglish"] }, { "Willkommen", "Only in English" }, "and so do the ids' texts")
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

  -- A save keeps the ids, so a loaded game shows its texts in the language that it has then; a text that a script set stays (DESIGN 7.3).
  hud.greeting = "Hello, Ada"
  title:addComponent("onlr.saved", { properties = { "onlr.text.text", "hud.greeting", "hud.tips" } })
  local signs = {}
  for i, word in ipairs({ "menu.start", "menu.start" }) do
    signs[i] = onlr.tree.newNode("Sign" .. i, onlr.tree.root)
    signs[i]:addComponent("onlr.saved", { exists = true })
    signs[i]:addComponent("onlr.text", { text = word })
  end
  signs[2].components.onlr.text.text = "This way"
  assert(onlr.tree.find("Start")):addComponent("onlr.saved", { properties = { "onlr.text.text" } })
  local snapshot = onlr.save.snapshot()
  language.language = "de"
  check.frames(2)
  onlr.save.restore(snapshot)
  check.frames(2)
  check.equal({ text("Title"), text("Start"), text("Sign1"), text("Sign2") }, { "Willkommen", "Starten", "Starten", "This way" },
    "a save that was made in another language shows in this one")
  check.equal(hud.greeting, "Hello, Ada", "but for what a script had set")
  language.language = "tr"
  check.frames(2)
  check.equal({ text("Title"), text("Start"), text("Sign1"), text("Sign2") }, { "Hoş geldin", "Başla", "Başla", "This way" },
    "and follows the language from then on")
  hud.greeting = onlr.translate("hud.hello")
  title:removeComponent("onlr.saved")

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

  -- Live reloading of languages/ files (DESIGN 11.16): edited and added files show without restarting, broken files warn
  -- and keep the previous working translations, and reload() refreshes immediately on demand.
  local function cleanup()
    love.filesystem.remove("languages/en.lua")
    love.filesystem.remove("languages/fr.lua")
    love.filesystem.remove("languages")
  end
  cleanup()
  local okLive, liveErr = pcall(function()
    assert(love.filesystem.createDirectory("languages"))
    local topHud = onlr.tree.top.components.hud
    topHud.told = nil

    -- 1. Edit languages/en.lua on disk (via save-dir override): watch picks it up automatically and notifies languageChanged.
    assert(love.filesystem.write("languages/en.lua", [[
return {
  en = {
    menu = { title = "Welcome live!", start = "Go live", onlyEnglish = "Only in English" },
    hud = { hello = "Hello live", score = "Score: %{score}", tips = { jump = "Jump live", run = "Run live" } },
    story = { line = "Live [wave]sea[/wave]." },
  },
}
]]))
    check.frames(35) -- > 0.5 s at 1/60
    check.equal(text("Title"), "Welcome live!", "edited language file live-reloads top node text")
    check.equal(text("Start"), "Go live", "edited language file live-reloads root text")
    check.equal(hud.greeting, "Hello live", "edited language file live-reloads script properties")
    check.equal(hud.tips[2], "Run live", "edited language file live-reloads translated lists")
    check.equal(topHud.told, "en", "live reload sends languageChanged to the language's node")

    -- 2. Save a syntax error: warns and keeps the previous working translations until fixed.
    topHud.told = nil
    assert(love.filesystem.write("languages/en.lua", "return { en = { broken "))
    check.frames(35)
    check.equal(text("Title"), "Welcome live!", "syntax error keeps previous translations")
    check.equal(topHud.told, nil, "failed live reload does not send languageChanged")

    -- 3. Save a valid Lua table with an invalid smiti18n value (a number): rolls back cleanly and keeps previous translations.
    assert(love.filesystem.write("languages/en.lua", "return { en = { bad = 123 } }"))
    check.frames(35)
    check.equal(text("Title"), "Welcome live!", "invalid smiti18n value rolls back and keeps previous translations")

    -- 4. Fix the file: live reload resumes automatically.
    assert(love.filesystem.write("languages/en.lua", [[
return {
  en = {
    menu = { title = "Welcome fixed!", start = "Start", onlyEnglish = "Only in English" },
    hud = { hello = "Hello", score = "Score: %{score}", tips = { jump = "Jump with Space", run = "Run with Shift" } },
    story = { line = "The [wave]sea[/wave] is calm." },
  },
}
]]))
    check.frames(35)
    check.equal(text("Title"), "Welcome fixed!", "fixing the file resumes live reload")
    check.equal(topHud.told, "en", "recovered live reload sends languageChanged")

    -- 5. Add a brand-new language file while running and switch to it.
    assert(love.filesystem.write("languages/fr.lua", [[
return {
  fr = {
    menu = { title = "Bienvenue", start = "Jouer" },
    hud = { hello = "Bonjour" },
  },
}
]]))
    language.language = "fr"
    check.frames(2)
    check.equal(text("Title"), "Bienvenue", "a newly added language file works live without restarting")
    check.equal(text("Only"), "Only in English", "and falls back to the fallback language")
    language.language = "en"
    check.frames(2)

    -- 6. Manual language:reload() reloads immediately even when size and modtime match, and reports errors cleanly.
    assert(love.filesystem.write("languages/en.lua", [[
return {
  en = {
    menu = { title = "Welcome FIXED!", start = "Start", onlyEnglish = "Only in English" },
    hud = { hello = "Hello", score = "Score: %{score}", tips = { jump = "Jump with Space", run = "Run with Shift" } },
    story = { line = "The [wave]sea[/wave] is calm." },
  },
}
]]))
    local okReload = language:reload()
    check.equal(okReload, true, "manual language:reload() succeeds")
    check.equal(text("Title"), "Welcome FIXED!", "manual reload applies same-size edit immediately")

    -- 7. loadEditor() translates in preview when enabled and clears translator when disabled.
    onlr.setTranslator(nil)
    check.equal(text("Title"), "menu.title", "without translator, shows id")
    language:loadEditor()
    check.equal(text("Title"), "Welcome FIXED!", "loadEditor() installs translator for node views")
    language:setEnabled(false)
    language:loadEditor()
    check.equal(text("Title"), "menu.title", "loadEditor() clears translator when disabled")
    language:setEnabled(true)
    language:loadEditor()
    check.equal(text("Title"), "Welcome FIXED!", "loadEditor() restores translator when enabled")

    -- 8. Empty or non-string language/fallback fails validation instead of skipping checks.
    local savedLang, savedFallback = language.language, language.fallback
    language.language = ""
    check.fails(function()
      language:apply()
    end, "there is no language ", "empty language fails validation cleanly")
    language.language = savedLang
    local langAny = language --[[@as any]]
    langAny.fallback = false
    check.fails(function()
      language:apply()
    end, "there is no language false", "invalid fallback fails validation cleanly")
    language.fallback = savedFallback
    language:apply()
  end)
  cleanup()
  if not okLive then
    error(liveErr, 0)
  end

  check.equal(rawget(_G, "i18n"), nil, "the library sets no global")
end)
