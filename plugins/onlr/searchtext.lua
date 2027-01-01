-- What the search finds inside the project's files (DESIGN 13.8): the lines of its scripts and shaders, the texts that the nodes of its node
-- files hold, and those that the blocks of its graphs hold. The engine's and the packages' files are copies, so they are left out.

local ecs = require("ecs")
local fs = require("fs")
local format = require("format")
local project = require("project")
local cache = require("projectfiles")
local uses = require("projectuses")
local shared = require("shared")

local searchtext = {}

local LONGEST = 2000 -- the most characters of a line that a result has, as a file that a program made may be one line

---A file's texts, each on a line of its own: a script's lines, or a line for each text that a node or a block holds.
---@class onlr.editor.Texts
---@field path string
---@field text string
---@field lower string? the same in small letters, once they are searched
---@field items onlr.editor.Found[]? the results that the lines are, in a node file and a graph; those of a script are made as they are found
---@field lowerLabels string[]? each item's label in small letters, once searched
---@field lowerPlaces string[]? each item's detail and "text" in small letters, once searched

-- What is kept of the files: the scripts' texts by their paths, until a file may have changed on disk; the graphs', until anything changed;
-- and a node file's by its tree, which every change of a component's value makes anew.
local scripts, graphs = {}, {} ---@type table<string, onlr.editor.Texts>, table<string, onlr.editor.Texts>
local nodes = setmetatable({}, { __mode = "k" }) ---@type table<onlr.editor.Tree, onlr.editor.Texts>
for _, name in ipairs({ "onlr.opened", "onlr.closed", "onlr.disk", "onlr.renamed", "files.changed" }) do
  ecs.event.subscribe(name, function()
    scripts, graphs = {}, {}
  end)
end
for _, name in ipairs({ "onlr.changed", "onlr.types" }) do
  ecs.event.subscribe(name, function()
    graphs = {}
  end)
end

-- A text on one line, without the spaces around it.
local function onOneLine(text)
  return (text:sub(1, LONGEST):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

-- The names of a table's fields, sorted.
local function namesOf(values)
  local names = {}
  for name in pairs(values) do
    names[#names + 1] = type(name) == "string" and name or nil
  end
  table.sort(names)
  return names
end

-- Goes through every text of a value that shows something: a list's in their order, and a group's by the names of its fields.
---@param value any
---@param visit fun(text: string)
local function eachText(value, visit)
  if type(value) == "string" and value:find("%S") then
    visit(value)
  elseif type(value) == "table" then
    for _, item in ipairs(value) do
      eachText(item, visit)
    end
    for _, name in ipairs(namesOf(value)) do
      eachText(value[name], visit)
    end
  end
end

-- A text that a node or a block holds, as a result: Title: "Take every coin".
---@return onlr.editor.Found
local function held(name, text, detail, place)
  return { kind = "Text", label = ("%s: \"%s\""):format(name, onOneLine(text)), detail = detail, place = place }
end

---@param path string
---@param items onlr.editor.Found[]
---@return onlr.editor.Texts
local function ofItems(path, items)
  local lines = {}
  for i, item in ipairs(items) do
    lines[i] = item.label
  end
  return { path = path, text = table.concat(lines, "\n"), items = items }
end

-- The texts that a node file writes in the components of its nodes, each once for a property, which is named after the file, as a function is after
-- its graph. A text that names a node of the file is its id, and a grid's cells are the numbers of its tiles, so neither is one to find.
---@param path string
---@return onlr.editor.Texts
local function ofNodes(path)
  local tree = cache.tree(path)
  if nodes[tree] then
    return nodes[tree]
  end
  local items = {} ---@type onlr.editor.Found[]
  for _, node in ipairs(tree.order) do
    for _, typeName in ipairs(cache.ordered(node.components, node.componentOrder)) do
      local written = uses.written(node, typeName)
      for _, name in ipairs(namesOf(written)) do
        local known = {}
        eachText(not (typeName == "onlr.grid" and name == "cells") and written[name], function(text)
          if not known[text] and not tree.index[text] then
            known[text] = true
            items[#items + 1] = held(node.name or "(no name)", text, path .. "  " .. format.words(name), { file = path, node = node.path })
          end
        end)
      end
    end
  end
  nodes[tree] = ofItems(path, items)
  return nodes[tree]
end

-- The texts that a graph's blocks hold, but for one that a block's own name has, as the search finds the block by it.
---@param path string
---@return onlr.editor.Texts
local function ofBlocks(path)
  local items = {} ---@type onlr.editor.Found[]
  for _, block in ipairs(shared.graphBlocks(path)) do
    eachText(block.values, function(text)
      if not block.label:find(text, 1, true) then
        items[#items + 1] = held(block.label, text, block.place, { file = path, block = block.id })
      end
    end)
  end
  return ofItems(path, items)
end

---The texts of a file of the project's own that the search looks inside; nil for any other file.
---@param path string
---@return onlr.editor.Texts?
function searchtext.of(path)
  if path:match("^packages/") or path:match("^build/") then
    return nil
  elseif project.isNodeFile(path) then
    return project.file(path) and ofNodes(path) or nil
  elseif project.graphKind(path) then
    graphs[path] = graphs[path] or ofBlocks(path)
    return graphs[path]
  end
  return searchtext.ofScript(path)
end

---The texts of one of the project's own scripts or shaders; nil for any other file.
---@param path string
---@return onlr.editor.Texts?
function searchtext.ofScript(path)
  if path:match("^packages/") or path:match("^build/") or not shared.isCode(path) or cache.isEditorsFile(path) then
    return nil
  end
  if not scripts[path] then
    local text = fs.read(project.folder() .. path) or ""
    scripts[path] = { path = path, text = text:find("\r", 1, true) and text:gsub("\r\n?", "\n") or text }
  end
  return scripts[path]
end

-- The result that a line of a file is.
---@param texts onlr.editor.Texts
---@param number integer the line's
---@param first integer where it starts in the text
---@param last integer
---@return onlr.editor.Found
local function resultOf(texts, number, first, last)
  if texts.items then
    return texts.items[number]
  end
  return { kind = "Text", label = onOneLine(texts.text:sub(first, last):match("^%s*(.*)$")), detail = ("%s:%d"):format(texts.path, number),
    place = { file = texts.path, line = number } }
end

---A result that was found before, by its name and its place, while the file still holds it there.
---@param label string
---@param detail string
---@return onlr.editor.Found?
function searchtext.again(label, detail)
  local path, line = detail:match("^(.+):(%d+)$")
  local texts = project.folder() ~= "" and searchtext.of(path or detail:match("^(.-)  ") or detail) or nil
  local number, first = 0, 1
  while texts and first <= #texts.text do
    local last = texts.text:find("\n", first, true) or #texts.text + 1
    number = number + 1
    if not line or tonumber(line) == number then
      local item = resultOf(texts, number, first, last - 1)
      if item.label == label and item.detail == detail then
        return item
      end
    end
    first = last + 1
  end
end

-- Whether a line holds each of some words.
local function holds(line, words)
  for _, word in ipairs(words) do
    if not line:find(word, 1, true) then
      return false
    end
  end
  return true
end

---The texts of files that hold what is typed: first those that hold it as it is, then those that hold each of its words, then those whose place
---holds the other words, as player coins finds a line about coins of components/player.lua. Those as close stand in the files' order.
---@param query string in small letters, without spaces around it
---@param paths string[] the project's files, in their order
---@param limit integer the most results
---@param known table<string, boolean> the places of what was found by its name, such as a function's line, which is not found again
---@return onlr.editor.Found[]
function searchtext.find(query, paths, limit, known)
  local all = {}
  for word in query:gmatch("%S+") do
    all[#all + 1] = word
  end
  local groups = { {}, {}, {} } ---@type onlr.editor.Found[][]
  for _, path in ipairs(paths) do
    local texts = #groups[1] < limit and searchtext.of(path) or nil
    if texts and texts.items then
      local labels, places = texts.lowerLabels, texts.lowerPlaces
      if not labels or not places then
        labels, places = {}, {}
        for i, item in ipairs(texts.items) do
          labels[i] = item.label:lower()
          places[i] = item.detail:lower() .. "\ntext"
        end
        texts.lowerLabels, texts.lowerPlaces = labels, places
      end
      for i, item in ipairs(texts.items) do
        local label, place = labels[i], places[i]
        local group
        if label:find(query, 1, true) then
          group = groups[1]
        elseif holds(label, all) then
          group = groups[2]
        else
          local words = {}
          for _, word in ipairs(all) do
            words[#words + 1] = not place:find(word, 1, true) and word or nil
          end
          words = words[1] and words or all
          if holds(label, words) then
            group = groups[3]
          end
        end
        if group and #group < limit then
          group[#group + 1] = not known[item.detail] and item or nil
        end
      end
    elseif texts then
      -- the words that a line must hold: those that its place does not, or all when the place holds each
      local place, words = path:lower() .. "\ntext", {}
      for _, word in ipairs(all) do
        words[#words + 1] = not place:find(word, 1, true) and word or nil
      end
      words = words[1] and words or all
      -- only the lines with the longest word are looked at, as few hold it
      local longest = words[1]
      for _, word in ipairs(words) do
        longest = #word > #longest and word or longest
      end
      local lower, number, first = texts.lower or texts.text:lower(), 1, 1
      texts.lower = lower
      local at = lower:find(longest, 1, true)
      while at do
        -- the line that holds the place, whose number counts the lines before it
        local stop = lower:find("\n", first, true)
        while stop and stop < at do
          number, first = number + 1, stop + 1
          stop = lower:find("\n", first, true)
        end
        local last = (stop or #lower + 1) - 1
        local line = lower:sub(first, last)
        local group = line:find(query, 1, true) and groups[1] or holds(line, all) and groups[2] or holds(line, words) and groups[3]
        if group and #group < limit then
          local item = resultOf(texts, number, first, last)
          group[#group + 1] = not known[item.detail] and item or nil
        end
        at = lower:find(longest, last + 1, true)
      end
    end
  end
  local found = {}
  for _, group in ipairs(groups) do
    for _, item in ipairs(group) do
      found[#found + 1] = #found < limit and item or nil
    end
  end
  return found
end

return searchtext
