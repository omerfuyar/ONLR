-- The component type smiti18n.language: the game's language (DESIGN 11.16). It loads every file of its folder, one language
-- each, into smiti18n, and gives the engine its translator, so every property declared with translate = true gets the text of
-- its id in the language, and again when a script changes the language or edits a language file on disk (DESIGN 7.4).
local onlr = require("onlr")
local i18n = require("smiti18n")

---Active game language; place it on the top node so it stays loaded while the root node changes.
---@class smiti18n.language : onlr.Component
---@field private applied string?
---@field private appliedFallback string?
---@field private _watch number?
local Language = {}

Language.description = "Active game language; place it on the top node so it stays loaded while the root node changes."

-- The folder of the languages' files. Each returns a table of one language, { de = { menu = { start = "Starten" } } }.
local FOLDER = "languages"
-- How often (in seconds) an unpacked game checks languages/ for added, removed, or edited files.
local WATCH_INTERVAL = 0.5

---Active language name, matching a file in languages/ (such as de for languages/de.lua).
Language.language = onlr.property.string("en", { pick = "name", folder = FOLDER, description = "Active language name, matching a file in languages/ (such as de for languages/de.lua)." })
---Fallback language used when a key is missing in the active language.
Language.fallback = onlr.property.string("en", { pick = "name", folder = FOLDER, description = "Fallback language used when a key is missing in the active language." })

-- The translator that the engine is given: smiti18n's text of an id, with the values of its %{name}s.
local function translator(id, values)
  return i18n.translate(id, values)
end

-- Module-level state for what is currently loaded into smiti18n (shared across root loads).
local loaded = false
local lastSnapshot ---@type string?
local lastLoaded ---@type table<string, table>?

local function copyTable(t)
  if type(t) ~= "table" then
    return t
  end
  local out = {}
  for k, v in pairs(t) do
    out[k] = copyTable(v)
  end
  return out
end

-- Every id of the files, each with its text in the last of the languages that has it, before any value is filled in, or an empty one
-- when none of them has: what the editor offers for a translated property (DESIGN 7.4). A plural's text is its other form.
---@param languages string[] the fallback, then the language
---@return table<string, string>
local function textsOf(languages)
  local out = {}
  local function add(tree, at, shown)
    for key, value in pairs(tree) do
      if type(key) == "string" then
        local id = at and (at .. "." .. key) or key
        local text = type(value) == "table" and type(value.other) == "string" and value.other or value
        if type(text) == "string" then
          out[id] = shown and text or out[id] or ""
        elseif type(text) == "table" then
          add(text, id, shown)
        end
      end
    end
  end
  local function each(name, shown)
    for _, file in pairs(lastLoaded or {}) do
      for language, tree in pairs(file) do
        if (name == nil or language == name) and type(tree) == "table" then
          add(tree, nil, shown)
        end
      end
    end
  end
  each(nil, false)
  for _, name in ipairs(languages) do
    -- a language of a region, such as pt-BR, has pt's texts below its own, as smiti18n looks them up
    for at in (name .. "-"):gmatch("()%-") do
      each(name:sub(1, at - 1), true)
    end
  end
  return out
end

-- Only unpacked project folders poll languages/ on disk; fused binaries and packed .love archives stay static.
local function canWatch()
  if love.filesystem.isFused() then
    return false
  end
  local source = love.filesystem.getSource()
  return type(source) ~= "string" or not source:lower():match("%.love$")
end

-- Whether a project path is a Lua file directly inside languages/.
local function isLanguageFile(path)
  return type(path) == "string" and path:match("^" .. FOLDER .. "/[^/]+%.lua$") ~= nil
end

-- Lists every .lua file in languages/, sorted alphabetically.
local function listFiles()
  local files = {}
  for _, item in ipairs(love.filesystem.getDirectoryItems(FOLDER)) do
    if item:match("%.lua$") then
      files[#files + 1] = item
    end
  end
  table.sort(files)
  return files
end

-- Metadata signature of languages/*.lua: file names, byte sizes, and modtimes.
local function snapshot()
  local parts = {}
  for _, item in ipairs(listFiles()) do
    local info = love.filesystem.getInfo(FOLDER .. "/" .. item, "file")
    if info then
      parts[#parts + 1] = ("%s:%s:%s"):format(item, tostring(info.size or -1), tostring(info.modtime or -1))
    end
  end
  return table.concat(parts, "\n")
end

-- Parses every file in languages/ first, then resets smiti18n and loads them all together.
-- On any read, syntax, or schema error, restores the previous working translations and returns false, err.
---@param requiredNames? string[]
---@return boolean ok
---@return string? err
local function loadFiles(requiredNames)
  local files = listFiles()
  local present = {}
  for _, item in ipairs(files) do
    present[item:match("^(.+)%.lua$")] = true
  end
  for _, name in ipairs(requiredNames or {}) do
    if not present[name] then
      return false, ("%s/%s.lua is missing"):format(FOLDER, tostring(name))
    end
  end

  local parsed = {}
  local copies = {}
  for _, item in ipairs(files) do
    local path = FOLDER .. "/" .. item
    local ok, tbl = pcall(onlr.readData, path)
    if not ok then
      return false, tostring(tbl)
    end
    parsed[#parsed + 1] = { path = path, data = tbl }
    copies[path] = copyTable(tbl)
  end

  local prevLocale = i18n.getLocale()
  local prevFallback = i18n.getFallbackLocale()
  i18n.reset()
  for _, entry in ipairs(parsed) do
    local ok, err = pcall(i18n.load, entry.data)
    if not ok then
      i18n.reset()
      if lastLoaded then
        for _, prev in pairs(lastLoaded) do
          pcall(i18n.load, copyTable(prev))
        end
      end
      if prevLocale then
        pcall(i18n.setLocale, prevLocale)
      end
      if prevFallback then
        pcall(i18n.setFallbackLocale, prevFallback)
      end
      return false, ("%s: %s"):format(entry.path, tostring(err))
    end
  end
  if prevLocale then
    pcall(i18n.setLocale, prevLocale)
  end
  if prevFallback then
    pcall(i18n.setFallbackLocale, prevFallback)
  end
  loaded = true
  lastLoaded = copies
  return true
end

function Language:load()
  local snap = snapshot()
  if not loaded or snap ~= lastSnapshot then
    local ok, err = loadFiles()
    if not ok then
      error(err, 0)
    end
    lastSnapshot = snap
  end
  self._watch = 0
end

---Language names found in languages/, sorted alphabetically.
---@return string[]
---@pure
function Language:getLanguages()
  local names = {}
  for _, item in ipairs(listFiles()) do
    names[#names + 1] = item:match("^(.+)%.lua$")
  end
  return names
end

-- Gives smiti18n the language and the fallback, and the engine the translator, which sets every translated text again.
function Language:apply()
  local function checkLanguage(name)
    if type(name) ~= "string" or name == "" or not love.filesystem.getInfo(FOLDER .. "/" .. name .. ".lua", "file") then
      error(("smiti18n.language of the node %s: there is no language %s, as %s/%s.lua is not there"):format(self.node.name, tostring(name), FOLDER, tostring(name)), 0)
    end
  end
  checkLanguage(self.language)
  checkLanguage(self.fallback)
  i18n.setLocale(self.language)
  i18n.setFallbackLocale(self.fallback)
  self.applied, self.appliedFallback = self.language, self.fallback
  local languages = { self.fallback, self.language }
  onlr.setTranslator(translator, function()
    return textsOf(languages)
  end, function(path)
    if not isLanguageFile(path) then
      return nil
    end
    return self:reload(true)
  end)
end

---Reloads every Lua file in languages/, refreshes translated properties, and notifies the node with languageChanged.
---Keeps the previous working translations and logs a warning if any file fails to load (unless quiet is true).
---@param quiet? boolean
---@return boolean ok
---@return string? err
function Language:reload(quiet)
  local snap = snapshot()
  local required = self.applied and { self.language, self.fallback } or nil
  local ok, err = loadFiles(required)
  if not ok then
    lastSnapshot = snap
    if not quiet then
      onlr.warn(("could not reload %s/: %s"):format(FOLDER, tostring(err)))
    end
    return false, err
  end
  lastSnapshot = snap
  if self:isEnabled() and self.applied then
    self:apply()
    self.node:send("languageChanged", self.language)
  end
  return true
end

function Language:enable()
  self:apply()
end

function Language:disable()
  self.applied = nil
  onlr.setTranslator(nil)
end

-- In the editor's preview, manifest.topNode runs loadEditor before building node views, so views show translated text and
-- refresh automatically whenever languages/ files change on disk (DESIGN 7.4, 11.16, 12.3).
function Language:loadEditor()
  if not self:isEnabled() then
    onlr.setTranslator(nil)
    return
  end
  local snap = snapshot()
  local ok, err = loadFiles()
  if not ok then
    onlr.warn(("could not reload %s/: %s"):format(FOLDER, tostring(err)))
    return
  end
  lastSnapshot = snap
  local okApply, applyErr = pcall(self.apply, self)
  if not okApply then
    onlr.warn(tostring(applyErr))
  end
end

-- A script that sets language or fallback changes the texts in the next frame (DESIGN 11.3).
-- Unpacked runs also check languages/ periodically so edited or added language files show live without restarting (DESIGN 11.16).
function Language:update(dt)
  if canWatch() then
    self._watch = (self._watch or 0) + (dt or 0)
    if self._watch >= WATCH_INTERVAL then
      self._watch = 0
      local snap = snapshot()
      if snap ~= lastSnapshot then
        self:reload()
      end
    end
  end
  if self.language ~= self.applied or self.fallback ~= self.appliedFallback then
    if canWatch() then
      local snap = snapshot()
      if snap ~= lastSnapshot then
        local ok, err = loadFiles()
        if not ok then
          onlr.warn(("could not reload %s/: %s"):format(FOLDER, tostring(err)))
        else
          lastSnapshot = snap
        end
      end
    end
    self:apply()
    self.node:send("languageChanged", self.language)
  end
end

return Language
