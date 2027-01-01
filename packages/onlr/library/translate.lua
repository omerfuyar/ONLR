-- Translated properties (DESIGN 6.2, 7.4): a string property declared with translate = true keeps an id in the node file, such
-- as menu.start, and its component gets the text of that id from the translator that a package gives, such as smiti18n's
-- language. When the translator changes, as when the language does, every such property is set again from its id.
-- The engine knows no library: without a translator, a component gets the id as it is.

local property = require("onlr.library.property")

local translate = {}

-- The function that turns an id into a text, or nil.
---@type (fun(id: string, ...): string?)?
local translator
-- The function that gives the ids that the translator knows, each with its text, or nil.
---@type (fun(): table<string, string>)?
local known
-- The function that reloads the translator when a file changes on disk while the game plays, or nil.
---@type (fun(path: string): boolean?, string?)?
local reloader

-- Each component with translated properties: by its property's name, the value of ids that it was given, and the value of texts
-- that the engine set from them, to tell whether a script has set its own since.
local given = setmetatable({}, { __mode = "k" })

---Whether a declaration translates: a string with translate, or a group or a list that holds one.
---@param decl onlr.Declaration
---@return boolean
function translate.has(decl)
  if decl.kind == "string" then
    return decl.options.translate == true
  end
  if decl.kind == "list" then
    return translate.has(decl.item)
  end
  for _, field in pairs(decl.kind == "group" and decl.fields or {}) do
    if translate.has(field) then
      return true
    end
  end
  return false
end

---The text of an id, from the translator, or the id when there is none or it knows no such id. An empty id is an empty text.
---@param id string
---@param ... any what the translator takes beside the id, such as smiti18n's values for the %{name} in a text
---@return string
function translate.text(id, ...)
  if type(id) ~= "string" or id == "" or not translator then
    return id
  end
  local text = translator(id, ...)
  return type(text) == "string" and text or id
end

---The ids that the translator knows, each with its text, an empty one where the game's language has none, for the editor's list; nil
---when there is no translator, or it does not say (DESIGN 7.4, 13.4).
---@return table<string, string>?
function translate.known()
  return known and known() or nil
end

-- A value of ids, as the declaration holds them, turned into one of texts.
local function texts(decl, value)
  if decl.kind == "string" then
    return decl.options.translate == true and translate.text(value) or value
  end
  if type(value) ~= "table" then
    return value
  end
  if decl.kind == "list" then
    local out = {}
    for i, item in ipairs(value) do
      out[i] = texts(decl.item, item)
    end
    return out
  end
  local out = {}
  for k, v in pairs(value) do
    out[k] = decl.fields and decl.fields[k] and texts(decl.fields[k], v) or v
  end
  return out
end

local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then
    return a == b
  end
  for k, v in pairs(a) do
    if not same(v, b[k]) then
      return false
    end
  end
  for k in pairs(b) do
    if a[k] == nil then
      return false
    end
  end
  return true
end

---The untranslated ids last given to a component's property, or nil.
---@param c table
---@param name string
---@return any
function translate.ids(c, name)
  local entry = given[c] and given[c][name]
  return entry and entry.ids or nil
end

---What a save keeps of a component's translated property (DESIGN 7.3): the ids while it shows the engine's own texts, or its texts when a
---script has set them.
---@param c table
---@param name string
---@return any value
---@return boolean own whether they are a script's texts
function translate.source(c, name)
  local entry = given[c] and given[c][name]
  if entry and same(c[name], entry.shown) then
    return entry.ids, false
  end
  return c[name], true
end

---Sets a component's translated property from the ids that it holds now, and notes them, so a new translator sets it again.
---The engine calls it when it gives a component its values.
---@param c table the component
---@param name string the property's name
---@param decl onlr.Declaration
function translate.give(c, name, decl)
  local ids = property.copy(c[name])
  local value = texts(decl, ids)
  c[name] = value
  given[c] = given[c] or {}
  given[c][name] = { decl = decl, ids = ids, shown = property.copy(value) }
end

---Sets the function that turns an id into a text, or nil for none, and sets every translated property of the game again from its
---ids, but those that a script has set since the engine did. A package calls it, as smiti18n.language does when its language
---changes (DESIGN 7.4).
---@param fn (fun(id: string, ...): string?)?
---@param ids (fun(): table<string, string>)? gives the ids that fn knows, each with its text, which the editor offers
---@param reload (fun(path: string): boolean?, string?)? called by the runner when a project file changes on disk (DESIGN 12.7); returns true if reloaded, false and an error if reloading failed, or nil if the file is not a translation file
function translate.set(fn, ids, reload)
  if fn ~= nil and type(fn) ~= "function"
    or ids ~= nil and type(ids) ~= "function"
    or reload ~= nil and type(reload) ~= "function" then
    error("onlr.setTranslator takes functions (or nil) for translator, ids, and reload", 2)
  end
  translator, known, reloader = fn, fn and ids or nil, fn and reload or nil
  for c, props in pairs(given) do
    for name, g in pairs(props) do
      if same(c[name], g.shown) then
        local value = texts(g.decl, g.ids)
        c[name] = value
        g.shown = property.copy(value)
      end
    end
  end
end

---Asks the registered translator to reload when a project file changes on disk while the game plays (DESIGN 7.4, 12.7).
---Returns nil when no translator handles the file, true when it reloaded, or false and an error when reloading failed.
---@param path string
---@return boolean? ok
---@return string? err
function translate.reload(path)
  if not reloader then
    return nil
  end
  return reloader(path)
end

return translate
