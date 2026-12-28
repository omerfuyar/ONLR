-- Collects the text that ONLR shows its users into one file, for the owner to read before a release (DESIGN 17): tooltips, labels,
-- titles, descriptions, placeholders, empty states, notices, console messages, message boxes, error hints, the functions' docs, and the
-- names of ONLR's icons, each with a link to its line. It changes nothing, and reads Lua's text only: a string joined with a value shows
-- the value as …, and a text built in another way is missed.
-- Run from the repository: luajit .github/scripts/strings.lua [out], which writes build/strings.md by default.

local out = arg[1] or "build/strings.md"

-- The files that hold what a user sees: the editor's plugin, and the engine's and the packages' components and blocks.
local function list(command)
  local found = {}
  local pipe = assert(io.popen(command))
  for line in pipe:lines() do
    found[#found + 1] = line
  end
  pipe:close()
  table.sort(found)
  return found
end
local files = list("find plugins/onlr packages/*/components packages/onlr/library/blocks packages/*/manifest.lua -name '*.lua' 2>/dev/null")

-- The props whose string a user reads; message is also the name that a text has before a box or the console shows it. Then the calls whose
-- first text is, each with its kind; a message box also shows its second, the message, and its third, the buttons.
local KEYS = { tooltips = true, tooltip = true, label = true, title = true, description = true, placeholder = true, heading = true, note = true,
  doc = true, message = true }
local CALLS = {
  { "console%.add%(", "console.add" }, { "%f[%w_]say%(", "say" }, { "fields%.empty%(", "fields.empty" }, { "ui%.text%(", "ui.text" },
  { "ui%.button%(", "ui.button" }, { "ui%.notice%(%s*\"%w+\"%s*,", "ui.notice" }, { "ui%.notice%(%s*'%w+'%s*,", "ui.notice" },
  { "%f[%w_]refuse%(", "message box" }, { "dialog%.showMessage%(", "message box", 3 },
}

-- A string literal at i, in quotes or long brackets: its text and the position after it, or nil.
local function literal(text, i)
  local quote = text:sub(i, i)
  if quote == '"' or quote == "'" then
    local j, parts = i + 1, {}
    while j <= #text do
      local c = text:sub(j, j)
      if c == "\\" then
        local n = text:sub(j + 1, j + 1)
        parts[#parts + 1] = n == "n" and "\\n" or n
        j = j + 2
      elseif c == quote then
        return table.concat(parts), j + 1
      elseif c == "\n" then
        return nil
      else
        parts[#parts + 1] = c
        j = j + 1
      end
    end
  elseif text:find("^%[=*%[", i) then
    local open = text:match("^%[(=*)%[", i)
    local close = "]" .. open .. "]"
    local s, e = text:find(close, i, true)
    if s then
      return text:sub(i + #open + 2, s - 1), e + 1
    end
  end
end

-- The position after a value at i, such as a name, a call or an index, at its depth: where a .. or the expression's end is.
local function skipValue(text, i)
  local depth = 0
  while i <= #text do
    local c = text:sub(i, i)
    if c == "(" or c == "[" or c == "{" then
      depth = depth + 1
    elseif c == ")" or c == "]" or c == "}" then
      if depth == 0 then
        return i
      end
      depth = depth - 1
    elseif depth == 0 and (c == "," or c == "\n" or text:find("^%.%.", i)) then
      return i
    elseif c == '"' or c == "'" then
      local _, after = literal(text, i)
      if not after then
        return i
      end
      i = after - 1
    end
    i = i + 1
  end
  return i
end

-- A string expression at i: literals joined with .., a value between them shown as …; nil when it starts with no literal.
local function expression(text, i)
  local value, after = literal(text, i)
  if not value then
    return nil
  end
  local parts = { value }
  while true do
    local _, e = text:find("^%s*%.%.%s*", after)
    if not e then
      break
    end
    local next, nextAfter = literal(text, e + 1)
    if next then
      parts[#parts + 1], after = next, nextAfter
    else
      if parts[#parts] ~= "…" then
        parts[#parts + 1] = "…"
      end
      after = skipValue(text, e + 1)
    end
  end
  return table.concat(parts)
end

-- The texts of a value at i, up to its end: the expression's when it starts with a string, else each string in it, as in
-- ("%s is missing"):format(name), a condition's two texts, or a list of tooltips, joined with " / ".
local function texts(text, i)
  local joined = expression(text, i)
  if joined then
    return joined
  end
  local stop, found, j = skipValue(text, i), {}, i
  if text:sub(i, i) == "{" or text:sub(i, i) == "(" then
    -- a table or a bracketed value: up to its closing bracket
    local depth, k = 0, i
    while k <= #text do
      local c = text:sub(k, k)
      if c == "(" or c == "{" or c == "[" then
        depth = depth + 1
      elseif c == ")" or c == "}" or c == "]" then
        depth = depth - 1
        if depth == 0 then
          break
        end
      elseif c == '"' or c == "'" then
        local _, after = literal(text, k)
        k = after and after - 1 or k
      end
      k = k + 1
    end
    stop = math.max(stop, skipValue(text, k + 1))
  end
  -- a value that others are joined to, as in named(value) .. "is missing", goes on to the end of the last
  while true do
    local _, e = text:find("^%s*%.%.%s*", stop)
    if not e then
      break
    end
    local _, after = literal(text, e + 1)
    stop = after or skipValue(text, e + 1)
  end
  while j < stop do
    local c = text:sub(j, j)
    if c == '"' or c == "'" then
      local value = expression(text, j)
      local _, after = literal(text, j)
      -- an icon's name, as in ui.icon("play"), is no text
      local icon = text:sub(math.max(1, j - 8), j - 1):match("icon%(%s*$")
      if value and value:find("%a") and not icon then
        -- a value that it is joined to, before it
        found[#found + 1] = (text:sub(i, j - 1):find("%.%.%s*$") and "…" or "") .. value
      end
      -- skip the rest of that expression
      j = after or j + 1
      while true do
        local _, e = text:find("^%s*%.%.%s*", j)
        if not e then
          break
        end
        local _, litAfter = literal(text, e + 1)
        j = litAfter or skipValue(text, e + 1)
      end
    else
      j = j + 1
    end
  end
  return #found > 0 and table.concat(found, " / ") or nil
end

-- Where a call's next argument starts, after the one at i, or nil when that is the last.
local function nextArgument(text, i)
  local depth = 0
  while i <= #text do
    local c = text:sub(i, i)
    if c == "(" or c == "[" or c == "{" then
      depth = depth + 1
    elseif c == ")" or c == "]" or c == "}" then
      depth = depth - 1
      if depth < 0 then
        return nil
      end
    elseif c == "," and depth == 0 then
      return text:match("^%s*()", i + 1)
    elseif c == '"' or c == "'" then
      local _, after = literal(text, i)
      i = after and after - 1 or i
    end
    i = i + 1
  end
end

local function lineOf(text, i)
  local _, count = text:sub(1, i):gsub("\n", "")
  return count + 1
end

local sections = {}
local total = 0
for _, path in ipairs(files) do
  local file = io.open(path, "rb")
  local text = file and file:read("*a") or ""
  if file then
    file:close()
  end
  local entries = {}
  local function add(i, kind, value)
    -- what a message or a line of the console says is a sentence; one word there, such as "center", is a value of the code
    local sentence = kind ~= "message" and kind ~= "say" or value and value:gsub(" / ", "\n"):find("%S %S")
    if value and sentence and value:gsub("\\n", ""):find("%a") then
      entries[#entries + 1] = { line = lineOf(text, i), kind = kind, text = value }
    end
  end
  if path:match("/library/blocks/") then
    -- what each block does stands in one table, by the blocks' names (DESIGN 6.8)
    local start, docs = text:match("()local DOCS = (%b{})")
    for at, value in (docs or ""):gmatch('()\n%s*[%w_%.%[%]"]+ = "([^\n]*)",') do
      add(start + at + 14, "block", (value:gsub('\\"', '"')))
    end
  end
  if path:match("icons%.lua$") then
    for start, name in text:gmatch("()\n%s*([%w_]+)%s*=%s*%[%[<svg") do
      add(start + 1, "icon", name)
    end
  elseif path:match("hints%.lua$") then
    for start, value in text:gmatch('(),%s*\n%s*"([^"\n]+)"%s*}') do
      add(start, "hint", value)
    end
  end
  if path:match("^packages/") then
    -- Doc comments (`---`) in package components and manifests become tooltips in the inspector and graph calls (DESIGN 6.8, 13.4).
    local offset = 1
    local docParts, docStart
    local function flushDoc()
      if docParts and #docParts > 0 then
        add(docStart, "docComment", table.concat(docParts, " "))
      end
      docParts, docStart = nil, nil
    end
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
      local body = line:match("^%s*%-%-%-%s*(.-)%s*$")
      if body then
        local tag, rest = body:match("^@([%w_]+)%s*(.-)%s*$")
        if not tag then
          if body ~= "" then
            docParts = docParts or {}
            docStart = docStart or offset
            docParts[#docParts + 1] = body
          else
            flushDoc()
          end
        else
          flushDoc()
          if tag == "param" then
            local name, typ, desc = rest:match("^([%w_%.%?]+)%s+(%S+)%s*(.-)%s*$")
            if desc and desc:find("%a") then
              add(offset, "param " .. name, desc)
            end
          elseif tag == "return" then
            local typ, desc = rest:match("^(%S+)%s*(.-)%s*$")
            if desc and desc:find("%a") then
              add(offset, "return", desc)
            end
          end
        end
      else
        flushDoc()
      end
      offset = offset + #line + 1
    end
    flushDoc()
  end
  for key in pairs(KEYS) do
    local at = 1
    while true do
      local s, e = text:find("[^%w_]" .. key .. "%s*=%s*", at)
      if not s then
        break
      end
      add(s + 1, key, texts(text, e + 1))
      at = e + 1
    end
  end
  for _, call in ipairs(CALLS) do
    local at = 1
    while true do
      local s, e = text:find(call[1] .. "%s*", at)
      if not s then
        break
      end
      local argument = e + 1 ---@type integer?
      for _ = 1, call[3] or 1 do
        add(argument or s, call[2], argument and texts(text, argument))
        argument = argument and nextArgument(text, argument)
      end
      at = e + 1
    end
  end
  table.sort(entries, function(a, b)
    return a.line < b.line or (a.line == b.line and a.kind < b.kind)
  end)
  if #entries > 0 then
    sections[#sections + 1] = { path = path, entries = entries }
    total = total + #entries
  end
end

os.execute("mkdir -p \"$(dirname '" .. out .. "')\"")
local file = assert(io.open(out, "wb"))
local up = ("../"):rep(select(2, out:gsub("/", "")))
file:write("# ONLR's text\n\n")
file:write(("%d texts in %d files, by file and line, as `.github/scripts/strings.lua` found them on %s. A link opens the line. ")
:format(total,
  #sections, os.date("%Y-%m-%d")))
file:write(
"A value joined into a text shows as …. OpenECS-std's panels, such as Files, Console and Git, keep theirs in OpenECS-std.\n")
for _, section in ipairs(sections) do
  file:write(("\n## %s\n\n"):format(section.path))
  for _, entry in ipairs(section.entries) do
    local shown = entry.text:gsub("|", "\\|"):gsub("\n", " ")
    file:write(("- [%d](%s%s#L%d) **%s** %s\n"):format(entry.line, up, section.path, entry.line, entry.kind, shown))
  end
end
file:close()
print(("%d texts in %d files: %s"):format(total, #sections, out))
