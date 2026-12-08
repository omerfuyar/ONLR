---@meta smiti18n

-- The library's definitions, named as the package. A code editor reads them, and the game never does.
-- They are written with the package, since smiti18n ships none.

---The texts of the game in its languages, by dotted ids, as smiti18n keeps them. Called as a function, it is translate.
---@class smiti18n
---@overload fun(key: string, data?: table): string?
local i18n = {}

---The text of an id in the language, or the fallback's, filled in with data's values for its %{name}s, and its plural form by
---data.count. nil when neither language has it, unless data.default gives one.
---@param key string such as "menu.start"
---@param data? table
---@return string?
function i18n.translate(key, data) end

---Sets the language, or a list of them in their order of preference.
---@param locale string|string[]
---@param pluralize? fun(n: number): string
function i18n.setLocale(locale, pluralize) end

---@return string|string[]
function i18n.getLocale() end

---Sets the language whose text shows where the language has none.
---@param locale string
function i18n.setFallbackLocale(locale) end

---@return string
function i18n.getFallbackLocale() end

---Sets one text: the key starts with its language, "de.menu.start".
---@param key string
---@param value string|table
function i18n.set(key, value) end

---Adds texts: a table of languages, each a table of ids, which may nest.
---@param data table
function i18n.load(data) end

---Adds the texts of a Lua file that returns such a table, read with love.filesystem in LÖVE.
---@param path string
function i18n.loadFile(path) end

---Forgets every text and setting.
function i18n.reset() end

---A number written as the language writes it.
---@param number number
---@return string
function i18n.formatNumber(number) end

---An amount of money written as the language writes it.
---@param amount number
---@return string
function i18n.formatPrice(amount) end

---A date written by a pattern, as the language writes it.
---@param pattern string
---@param date? table os.date's table
---@return string
function i18n.formatDate(pattern, date) end

---Sets how numbers, money and dates are written.
---@param formats table
function i18n.configure(formats) end

return i18n
