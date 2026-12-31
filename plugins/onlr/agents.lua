-- What makes a project ready for an AI agent (DESIGN 13.15): the project settings' button writes .mcp.json, from which an agent such as Claude Code
-- starts ONLR without a window and gets its functions, and ONLR's part of AGENTS.md, which tells any agent what the project is.

local ecs = require("ecs")
local ffi = require("ffi")
local fs = require("fs")
local parse = require("parse")
local cache = require("projectfiles")
local format = require("format")
local project = require("project")

local agents = {}

local SERVERS, NOTES = ".mcp.json", "AGENTS.md"
local FROM, TO = "<!-- onlr -->", "<!-- /onlr -->"

local ABOUT = FROM .. [[

## The game's project

This is a game made with [ONLR](https://github.com/omerfuyar/ONLR), an editor for LÖVE 11.5. The server `onlr` in `.mcp.json` does without a window what
ONLR does with one: it changes nodes, checks the project, plays the game, takes pictures of it and exports it.

- `nodes/` holds the game as trees of nodes with components: levels, characters, menus. Change these files with the server's tools, which know every component and
  keep the names and ids right, not as text.
- `components/` holds scripts in Lua, each a component type. Write them as files. `ira-scripts/` and `ira-shaders/` hold graphs of blocks that do the same,
  `tilesets/` tilesets, and `manifest.lua` the project's settings: `formats.lua` and `tileset.lua` in `packages/onlr/library/` describe their tables.
- `packages/` is ONLR's own: change nothing in it.
- After a change, call `onlr_check`, then `onlr_playGame` with the keys that reach what changed, and look at the picture that it takes.
- An agent without MCP runs the command of `.mcp.json` itself, with a function and its arguments in place of `mcp.serve`, such as `--call onlr.check`;
  `--services` in place of both lists the functions.
]] .. TO

-- The program and what it is given, which start ONLR for an agent. The project is the one that the agent works in, so a copy of it elsewhere, such as
-- another of git's worktrees, is not taken for this one.
local function server()
  return {
    command = ecs.path.full((ecs.path.known("install") or "") .. "OpenECS" .. (ffi.os == "Windows" and ".exe" or "")),
    args = { "--preset", project.home() .. "preset.lua", "--call", "mcp.serve" },
  }
end

-- The text of the server in .mcp.json, from its name on, for a place this many spaces from the left.
local function entryText(entry, indent)
  local pad = (" "):rep(indent)
  local args = {}
  for i, arg in ipairs(entry.args) do
    args[i] = parse.json.write(arg, false)
  end
  return ('"onlr": {\n%s  "command": %s,\n%s  "args": [%s]\n%s}'):format(pad, (parse.json.write(entry.command, false)), pad, table.concat(args, ", "), pad)
end

-- Where the object that opens at a place of a JSON text ends, past the brackets in its texts and comments.
local function closing(text, from)
  local depth, at = 0, from
  while at <= #text do
    local c = text:sub(at, at)
    if c == '"' then
      repeat
        at = at + 1
        c = text:sub(at, at)
        if c == "\\" then
          at = at + 1
        end
      until c == '"' or c == ""
    elseif text:find("^//", at) then
      at = text:find("\n", at, true) or #text
    elseif text:find("^/%*", at) then
      at = select(2, text:find("*/", at + 2, true)) or #text
    elseif c == "{" or c == "[" then
      depth = depth + 1
    elseif c == "}" or c == "]" then
      depth = depth - 1
      if depth == 0 then
        return at
      end
    end
    at = at + 1
  end
end

-- A .mcp.json with ONLR's server in it, and the others as they were written: only its own lines change, as a JSON text that is written again loses its
-- comments and its empty lists.
---@param text string
---@param entry table
---@return string? changed nil when it cannot be told where the server goes
local function withServer(text, entry)
  local ok, data = pcall(parse.json.read, text)
  if not ok or type(data) ~= "table" then
    return nil
  end
  local servers = select(2, text:find('"mcpServers"%s*:%s*{'))
  local changed
  if not servers then
    local first = text:find("{", 1, true)
    changed = first and text:sub(1, first) .. '\n  "mcpServers": {\n    ' .. entryText(entry, 4) .. "\n  }" .. (next(data) ~= nil and "," or "\n") .. text:sub(first + 1)
  else
    local finish = closing(text, servers)
    local from, to = text:find('"onlr"%s*:%s*{', servers)
    if from and finish and from < finish then
      changed = text:sub(1, from - 1) .. entryText(entry, 4) .. text:sub(assert(closing(text, to)) + 1)
    else
      local others = type(data.mcpServers) == "table" and next(data.mcpServers) ~= nil
      changed = text:sub(1, servers) .. "\n    " .. entryText(entry, 4) .. (others and "," or "\n  ") .. text:sub(servers + 1)
    end
  end
  -- the text is right when it reads as the old one with the server
  data.mcpServers = type(data.mcpServers) == "table" and data.mcpServers or {}
  data.mcpServers.onlr = entry
  local readable, again = pcall(parse.json.read, changed or "")
  return readable and format.same(again, data) and changed or nil
end

-- AGENTS.md with ONLR's part in it, in the place that it has, or after what is written there.
local function withAbout(text)
  local from = text:find(FROM, 1, true)
  local _, to = text:find(TO, from or 1, true)
  if from and to then
    return text:sub(1, from - 1) .. ABOUT .. text:sub(to + 1)
  end
  return text .. (text == "" and "" or text:find("\n\n$") and "" or text:find("\n$") and "\n" or "\n\n") .. ABOUT .. "\n"
end

-- What a file of the project says, with the ends of lines that the texts here have; an empty text when it is not there.
local function read(path)
  local whole = cache.absolute(path)
  return ((fs.info(whole) and fs.read(whole) or ""):gsub("\r\n", "\n"))
end

local known ---@type { servers: string, about: string, state: string }? what the two files said last, and what that means

---Whether the project is ready for an agent: "yes", "no", or "old" when what is there is another ONLR's, such as one that was moved since.
---@return string
function agents.state()
  local servers, about = read(SERVERS), read(NOTES)
  if known and known.servers == servers and known.about == about then
    return known.state
  end
  local _, data
  if servers ~= "" then
    _, data = pcall(parse.json.read, servers)
  end
  local there = type(data) == "table" and type(data.mcpServers) == "table" and data.mcpServers.onlr
  known = { servers = servers, about = about, state = not there and "no" or format.same(there, server()) and withAbout(about) == about and "yes" or "old" }
  return known.state
end

---Writes ONLR's server into .mcp.json and its part into AGENTS.md, and leaves what else they hold.
---@return boolean done
---@return string? why
function agents.setUp()
  local before = read(SERVERS)
  local servers = before == "" and ('{\n  "mcpServers": {\n    %s\n  }\n}\n'):format(entryText(server(), 4)) or withServer(before, server())
  if not servers then
    return false, SERVERS .. " cannot be read, so nothing is changed. Correct it, or move it away, and set up again."
  end
  for path, text in pairs({ [SERVERS] = servers, [NOTES] = withAbout(read(NOTES)) }) do
    local done, why = fs.write(cache.absolute(path), text)
    if not done then
      return false, ("%s is not written: %s"):format(path, tostring(why))
    end
  end
  return true
end

-- What the agent is told before it calls anything, and the guide, which it can read: for this run alone, which only an agent or a script starts.
if ecs.app.isHeadless() then
  local home = project.home()
  ecs.setting.setForRun("mcp.instructions", home .. "plugins/onlr/agents.md")
  for _, guide in ipairs({ home .. "GUIDE.md", home .. "docs/GUIDE.md" }) do
    if fs.info(guide) then
      ecs.setting.setForRun("mcp.resources", { guide })
      break
    end
  end
end

return agents
