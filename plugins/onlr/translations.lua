-- A translated text in the inspector (DESIGN 7.4, 13.4): its field holds an id, such as menu.start, beside it a list of the ids that the
-- game's languages have, each with its text, and under it the text that the game shows. The preview tells the ids (DESIGN 12.5): while it
-- knows none, as in a project without a package of translation, the field is a text's.

local ui = require("ui")
local project = require("project")
local fields = require("fields")

local STYLES = ui.styles()
local ID_LETTERS = 28 -- the most letters that the ids take in the list before their texts start
local TEXT_LETTERS = 60 -- the most letters of a text that the list shows

local translations = {}

-- The list's entries: the ids in their order, each with its text beside it, so the menu's search finds both.
local function items(texts, current, choose)
  local ids, widest = {}, 0
  for id in pairs(texts) do
    ids[#ids + 1] = id
    widest = math.max(widest, #id)
  end
  table.sort(ids)
  widest = math.min(widest, ID_LETTERS)
  local out = {}
  for i, id in ipairs(ids) do
    local text = texts[id]
    local cut = fields.cut((text:gsub("%s+", " ")), TEXT_LETTERS)
    out[i] = { label = id .. (" "):rep(widest - #id) .. "  " .. cut, checked = id == current or nil,
      tooltip = text == "" and "The game's language has no text for it" or cut ~= text and text or nil, onClick = function()
        choose(id)
      end }
  end
  return out
end

-- The line under the field: the text that the game shows, or why it shows the field's own.
local function note(id, texts, value)
  if value == nil or value == "" then
    return nil
  end
  local text = texts[value]
  if text and text ~= "" then
    return ui.text(text, { id = id .. ":note", style = STYLES.note, wrap = true })
  end
  -- a text of words may be meant to show as it is, where one like menu.start is an id that is missing
  local missing = text == nil and value:find("^[%w_%-]+%.[%w_%-%.]+$") ~= nil
  return ui.text(text and "Not in the game's language" or missing and "No language has this id" or "Shown as it is",
    { id = id .. ":note", style = STYLES.note, wrap = true, color = (text or missing) and "warning" or nil })
end

---The control of a text that is translated.
---@param panel ecs.Panel
---@param id string
---@param value string? the id, or nil when the chosen nodes' differ
---@param set fun(id: string)
---@param options { required: boolean?, multiline: boolean? } the property's
---@return ui.Element
function translations.control(panel, id, value, set, options)
  local texts = project.texts()
  local missing = options.required == true and value == ""
  local field = ui.field(value or "", { id = id, grow = 1, valid = not missing, wrap = options.multiline == true,
    tooltip = (value == nil and "Selected nodes differ. " or missing and "Required: " or "")
      .. "An id in languages/, such as menu.start, or a text to show as it is",
    onSubmit = function(new)
      set(new)
    end })
  if not texts then
    return field
  end
  return ui.column({ gap = 4, grow = 1 }, {
    ui.row({ gap = 4, align = "center" }, {
      field,
      fields.pickButton(panel, id, function()
        return fields.pickEntries(value ~= "" and (value or "") or nil, function(chosen)
          set(chosen or "")
        end, items(texts, value, set), options.required ~= true)
      end),
    }),
    note(id, texts, value) or false,
  })
end

return translations
