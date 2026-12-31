-- The project's script templates (DESIGN 13.7): each script in templates/ is one, which New › Script and Add component start a new script from,
-- with the new script's name in the place of the template's.

local fs = require("fs")
local format = require("format")
local cache = require("projectfiles")

local scripttemplates = {}

-- ONLR's own, which every new script starts from while the project has no template
local OWN = [[
-- %s
local onlr = require("onlr")

---@class %s : onlr.Component
local %s = {}

function %s:load()
end

function %s:update(dt)
end

function %s:draw()
end

return %s
]]

---What the menus call ONLR's own template; a templates/empty.lua takes its place.
scripttemplates.EMPTY = "Empty"

---Whether a file is a template, which an export leaves out (DESIGN 14.1).
---@param path string
---@return boolean
function scripttemplates.isTemplate(path)
  return path:match("^templates/.+%.lua$") ~= nil
end

---The project's templates, each by what the menus call it, in the order of these; none while the project has no templates/.
---@return { label: string, path: string? }[] templates ONLR's own, first, has no path
function scripttemplates.list()
  local out, own = {}, true
  if cache.P and fs.info(cache.absolute("templates")) then
    cache.walk("templates", function(path)
      if scripttemplates.isTemplate(path) then
        local parts = {}
        for part in path:match("^templates/(.*)%.lua$"):gmatch("[^/]+") do
          parts[#parts + 1] = format.words(part)
        end
        out[#out + 1] = { label = table.concat(parts, " \u{203A} "), path = path }
        own = own and out[#out].label ~= scripttemplates.EMPTY
      end
    end)
  end
  table.sort(out, function(a, b)
    return a.label:lower() < b.label:lower()
  end)
  if out[1] and own then
    table.insert(out, 1, { label = scripttemplates.EMPTY })
  end
  return out
end

-- The name of a script by its path: its type's, and the last part of it, as the script's own table is called, in small letters and with a capital.
local function namesOf(path)
  local name = path:match("^[^/]+/(.*)%.lua$") or path:match("([^/]*)%.lua$") or "script"
  name = name:gsub("^[%w_]+/components/", ""):gsub("/init$", ""):gsub("/", ".")
  local short = name:match("[^.]*$")
  return name, short, short:sub(1, 1):upper() .. short:sub(2)
end

-- Goes through a script and changes what is no text in quotes or in long brackets, so a text that holds the name, such as a tag, stays.
---@param text string
---@param change fun(code: string): string
---@return string
local function outsideTexts(text, change)
  local out, from, at = {}, 1, 1
  while true do
    local i = text:find("[\"'%[%-]", at)
    if not i then
      break
    end
    local c, stop = text:sub(i, i), nil
    local brackets = text:match("^%-?%-?%[(=*)%[", i)
    local last = brackets and (select(2, text:find("]" .. brackets .. "]", i, true)) or #text)
    if text:sub(i, i + 1) == "--" then
      -- a comment is changed as code is, and its quotes start no text
      at = (last or text:find("\n", i, true) or #text) + 1
    elseif c == "[" then
      stop = last
      at = i + 1
    elseif c == "-" then
      at = i + 1
    else
      stop = i + 1
      while stop <= #text and text:sub(stop, stop) ~= c and text:sub(stop, stop) ~= "\n" do
        stop = stop + (text:sub(stop, stop) == "\\" and 2 or 1)
      end
    end
    if stop then
      out[#out + 1] = change(text:sub(from, i - 1)) .. text:sub(i, stop)
      from, at = stop + 1, stop + 1
    end
  end
  out[#out + 1] = change(text:sub(from))
  return table.concat(out)
end

local function plain(text)
  return (text:gsub("%p", "%%%0"))
end

---The text of a new script.
---@param path string the script's path
---@param template string? the path of the template that it starts from; ONLR's own when left out
---@return string? text nil when the template cannot be read
---@return string? why
function scripttemplates.text(path, template)
  local name, short, class = namesOf(path)
  if not template or template == "" then
    return OWN:format(path, name, class, class, class, class, class)
  end
  local text = fs.info(cache.absolute(template)) and format.readFile(cache.absolute(template))
  if not text then
    return nil, template .. " is not there any more."
  end
  local wasName, wasShort, wasClass = namesOf(template)
  -- the table that the template returns is called after it, or has a name of its own, such as M, which stays
  local returned = text:match("return%s+([%a_][%w_]*)%s*$")
  local called = returned == wasClass and class or returned == wasShort and short or nil
  return outsideTexts(text, function(code)
    code = code:gsub(plain(template), (path:gsub("%%", "%%%%")))
    if called then
      code = code:gsub("%f[%w_]" .. returned .. "%f[^%w_]", called)
    end
    return (code:gsub("%-%-%-@[^\n]*", function(annotation)
      return (annotation:gsub("%f[%w_.]" .. plain(wasName) .. "%f[^%w_.]", name))
    end))
  end)
end

return scripttemplates
