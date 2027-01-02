-- What the Sound workspace's panels share (DESIGN 13.17): the sounds of the project by their kinds, the one that they show, the waves of sound
-- files, what is heard, and the game's mixer. The preview plays a sound with the project's own component, so it sounds as in the game
-- (runner/sounds.lua). The panels are in soundpanels.lua.

local ecs = require("ecs")
local ffi = require("ffi")
local project = require("project")
local edits = require("projectedits")
local runners = require("runners")
local format = require("format")
local console = require("console")
local shared = require("shared")
local fields = require("fields")
local uses = require("projectuses")
local drawn = require("drawn")
local rows = require("inspectorrows")
local changes = require("runningchanges")
local inspectorrunning = require("inspectorrunning")

local SOUND, MIXER = drawn.SOUND, drawn.MIXER

local sound = {}

---A sound of the project: of a component of a node, or a file that none of them uses.
---@class onlr.editor.Sound
---@field key string the editor's name for it, which the preview has too
---@field sound string its file, "" for none
---@field file string? the node file, and the path of the node in it
---@field path string?
---@field node onlr.editor.Node?
---@field values table<string, any> the component's
---@field kind string

---The wave of a sound file, as the preview read it.
---@class onlr.editor.Wave
---@field seconds number
---@field rate number how many bars a second has
---@field bars string each bar's loudest sample, a byte from 0 to 255
---@field error string?

---The onlr.audio.mixer, which holds the volumes of the kinds of sound: the node file's, or the running game's.
---@class onlr.editor.Mixer
---@field values table<string, any>
---@field file string? the node file, and the path of the node in it
---@field path string?
---@field running table? the running node

local state = {
  asset = nil, ---@type string? a file that no node uses, chosen in the list; else the chosen node's sound shows
  heard = {}, ---@type table<string, table[]> what sounds of each sound that the preview plays, by its key
  errors = {}, ---@type table<string, string> why one does not play
  mixerError = nil, ---@type string?
}
sound.state = state

ecs.event.declare("sounds", "What the Sound workspace shows changed (DESIGN 13.17)")
ecs.event.declare("heard", "What the preview plays for the Sound workspace, and where in it")

local function changed()
  ecs.event.emit("onlr.sounds")
end

---The file of a sound property's value.
---@param value any
---@return string path "" for none
local function pathOf(value)
  if type(value) == "table" then
    value = value.path
  end
  return type(value) == "string" and value or ""
end
sound.pathOf = pathOf

-- A component's values with its type's defaults for those that it lacks, in its groups too.
---@param decls table[]
---@param values table<string, any>?
---@return table<string, any>
local function whole(decls, values)
  local out = {}
  for name, value in pairs(values or {}) do
    out[name] = value
  end
  for _, decl in ipairs(decls) do
    if decl.kind == "group" then
      out[decl.name] = whole(decl.fields, out[decl.name])
    elseif out[decl.name] == nil then
      out[decl.name] = decl.default
    end
  end
  return out
end

---@param info table? what the preview answered of the type
---@param values table<string, any>
---@return table<string, any>
local function valuesOf(info, values)
  return whole(info and info.properties or {}, values)
end

---@param file string
---@param path string
---@return onlr.editor.Sound?
local function ofNode(file, path)
  local node = drawn.nodeAt(file, path)
  local component, info = drawn.componentOf(node, SOUND)
  if not component then
    return nil
  end
  local values = valuesOf(info, component.values)
  return { key = file .. "|" .. path, sound = pathOf(values.sound), file = file, path = path, node = node, values = values, kind = values.kind or "" }
end

-- The project's sounds, kept until something of it changes.
local listed ---@type { sounds: onlr.editor.Sound[], unused: string[] }?

---The sounds of the node files' nodes, in the files' order, and the sound files that nothing of the project names. A node of an instance is
---there when the file that holds the instance changes the sound, as its own file shows it else.
---@return { sounds: onlr.editor.Sound[], unused: string[] }
function sound.list()
  if listed then
    return listed
  end
  listed = { sounds = {}, unused = {} }
  for _, file in ipairs(project.nodeFiles()) do
    local tree = project.tree(file)
    local paths = {}
    for path, node in pairs(tree and tree.index or {}) do
      local component = drawn.componentOf(node, SOUND)
      if component and (node.own or next(component.changed or {})) then
        paths[#paths + 1] = path
      end
    end
    table.sort(paths, function(a, b)
      local nameA, nameB = tree.index[a].name or "", tree.index[b].name or ""
      return nameA < nameB or nameA == nameB and a < b
    end)
    for _, path in ipairs(paths) do
      listed.sounds[#listed.sounds + 1] = ofNode(file, path)
    end
  end
  local files = {}
  for _, path in ipairs(fields.filesOfKind("sound")) do
    if not path:match("^packages/") then
      files[#files + 1] = path
    end
  end
  local named = uses.ofAll(files)
  for _, path in ipairs(files) do
    if not named[path][1] then
      listed.unused[#listed.unused + 1] = path
    end
  end
  return listed
end

---The sound that the workspace shows: the chosen node's, or the file that was chosen in the list.
---@return onlr.editor.Sound?
function sound.shown()
  if state.asset then
    return { key = "|" .. state.asset, sound = state.asset, values = {}, kind = "" }
  end
  local file, path = drawn.chosen(SOUND)
  return file and path and ofNode(file, path) or nil
end

---Chooses a sound of the list: its node, which the inspector then shows, or its file.
---@param one { file: string?, path: string?, sound: string }
function sound.choose(one)
  if one.file then
    project.choose(one.file, { one.path })
  else
    shared.chooseFile(one.sound)
    state.asset = one.sound
  end
  changed()
end

-- Waves

local waves = {} ---@type table<string, onlr.editor.Wave>

---The wave of a sound file, which the preview is asked for once; nil until it answered.
---@param path string
---@return onlr.editor.Wave?
function sound.wave(path)
  if path ~= "" and not waves[path] then
    runners.askWave(path)
  end
  return waves[path]
end

---How loud a file is about a time, from 0 to 1.
---@param path string?
---@param at number in seconds
---@return number
function sound.loudness(path, at)
  local wave = path and sound.wave(path)
  if not wave or wave.error or #wave.bars == 0 then
    return 0
  end
  local top, first = 0, math.floor(at * wave.rate)
  for i = math.max(0, first - 1), math.min(#wave.bars - 1, first + math.ceil(wave.rate / 20)) do
    top = math.max(top, wave.bars:byte(i + 1))
  end
  return top / 255
end

-- The mixer

-- The first node of a file with a mixer.
---@param file string
---@return onlr.editor.Mixer?
local function mixerIn(file)
  local found
  for path, node in pairs((project.tree(file) or {}).index or {}) do
    local component, info = drawn.componentOf(node, MIXER)
    if component and (not found or path < found.path) then
      found = { file = file, path = path, values = valuesOf(info, component.values) }
    end
  end
  return found
end

---The node file of the project's top node, where the mixer belongs, as it stays from level to level (DESIGN 10.2).
---@return string?
function sound.topFile()
  local top = (project.manifest() or {}).topNode
  return type(top) == "string" and shared.isThere(top, "node") and top or nil
end

---The game's mixer: the running game's while it plays, else that of the top node's file, or of another node file.
---@return onlr.editor.Mixer?
function sound.mixer()
  local running = runners.running.sounds
  local node = running and running.node
  if node then
    local values, info = drawn.componentOf(node, MIXER)
    if values then
      return { values = valuesOf(info, values), running = node, file = node.file, path = node.path }
    end
  end
  local top = sound.topFile()
  local found = top and mixerIn(top)
  for _, file in ipairs(not found and project.nodeFiles() or {}) do
    found = found or mixerIn(file)
  end
  return found
end

-- A node file with one node and one of the sound components, which the preview makes of it.
---@param name "source"|"mixer"
---@param values table<string, any>
---@return string
local function textOf(name, values)
  values = format.copy(values)
  values.enabled = nil
  return format.write({ format = 1, id = "heard0", name = "Heard", components = { onlr = { audio = { [name] = values } } } }, "node")
end

-- Gives the preview the mixer, with its volumes as the editor has them, so what it plays is as loud as in the game.
local function sendMixer()
  local mixer = sound.mixer()
  runners.setHearMixer(mixer and textOf("mixer", { master = mixer.values.master, kinds = mixer.values.kinds }) or nil)
end

---Sets values of the mixer, which the running game and what is heard get at once: in a node file as one change of the history, and while the game
---plays in the game alone, until Keep.
---@param mixer onlr.editor.Mixer
---@param values table<string, any> whole properties
---@param label string
---@param live boolean? a drag goes on
function sound.setMixer(mixer, values, label, live)
  runners.hearChange(nil, values)
  if mixer.running then
    changes.set("mixer", mixer.running, { values = { [MIXER] = values } }, live)
  elseif not live then
    for name in pairs(values) do
      if rows.hasLockedAtOrInside(mixer.file, { mixer.path }, MIXER .. "." .. name) then
        console.add(("%s is locked in the inspector, so the volumes do not change."):format(format.words(name)), "warn", nil, "onlr")
        sendMixer()
        return
      end
    end
    project.setValues(mixer.file, { mixer.path }, MIXER, values, label)
  end
  changed()
end

---The place of a kind in a mixer's list, or nil when it lacks it.
---@param mixer onlr.editor.Mixer
---@param name string
---@return integer?
function sound.kindOf(mixer, name)
  for i, kind in ipairs(mixer.values.kinds) do
    if kind.name == name then
      return i
    end
  end
end

---Adds a kind of sound to the mixer, in the running game while one plays.
---@param mixer onlr.editor.Mixer
---@param name string
function sound.addKind(mixer, name)
  local item = { name = name, volume = 1, single = false }
  if mixer.running then
    changes.addItem(mixer.running, MIXER, { "kinds", #mixer.values.kinds + 1 }, item)
  else
    local kinds = format.copy(mixer.values.kinds)
    kinds[#kinds + 1] = item
    sound.setMixer(mixer, { kinds = kinds }, "Add a kind of sound")
  end
end

---Gives the first node of a node file a mixer, with the kinds that the project's sounds name, as one change: a sound whose kind the mixer lacks
---is an error in the game (DESIGN 10.2).
---@param file string
function sound.addMixer(file)
  local first = (project.tree(file) or {}).first
  local kinds, seen = {}, { [""] = true }
  local function add(kind)
    if type(kind) == "string" and not seen[kind] then
      seen[kind] = true
      kinds[#kinds + 1] = { name = kind, volume = 1, single = false }
    end
  end
  for _, one in ipairs(sound.list().sounds) do
    add(one.kind)
  end
  -- a text that types itself has a sound of its own, which the list leaves out
  for _, each in ipairs(project.nodeFiles()) do
    for _, node in pairs((project.tree(each) or {}).index or {}) do
      local typing = node.components["onlr.typing"]
      add(typing and typing.values.kind)
    end
  end
  if first then
    edits.addComponent(file, { first.path }, MIXER, nil, { kinds = kinds })
  end
end

---What the user changed in the running mixer, as project.setNodes takes it, and why Keep cannot write it.
---@param mixer onlr.editor.Mixer
---@return table? kept nil when nothing changed
---@return string? why
function sound.unkept(mixer)
  local node = mixer.running
  if not node then
    return nil
  end
  local held, noFile = changes.heldBy(node)
  local unkept = changes.unkept(node, held)
  local keys = {}
  for key in pairs(unkept.values[MIXER] or {}) do
    keys[#keys + 1] = key
  end
  return inspectorrunning.kept(node, held, unkept, MIXER, keys, noFile)
end

---Writes the running mixer's volumes into its node file.
---@param mixer onlr.editor.Mixer
function sound.keep(mixer)
  local kept, why = sound.unkept(mixer)
  if kept and not why then
    project.setNodes(mixer.file, { [mixer.path] = { values = { [MIXER] = kept } } }, "Keep volumes")
  end
end

-- Hearing

-- What of a sound the preview may change while it plays, as no file is loaded for it.
local LIVE = { "part", "looping", "volume", "pitch", "fade", "kind" }
local sent = {} ---@type table<string, table<string, any>> the values that the preview plays each sound with

---Plays a sound from its start, or from a time of its file.
---@param one onlr.editor.Sound
---@param at number?
function sound.play(one, at)
  if one.sound == "" then
    state.errors[one.key] = "It has no sound file yet."
    changed()
    return
  end
  local values = one.file and format.copy(one.values) or { sound = one.sound }
  if type(values.place) == "table" then
    -- at the listener, as nobody walks around in the editor
    values.place.positional = false
  end
  state.errors[one.key], state.mixerError = nil, nil
  state.heard[one.key], sent[one.key] = {}, format.copy(values)
  sendMixer()
  runners.hear(one.key, textOf("source", values), at)
  changed()
end

---@param key string
function sound.stop(key)
  state.heard[key], sent[key] = nil, nil
  runners.hear(key, nil)
  changed()
end

---Ends all that is heard, or plays the shown sound.
---@param one onlr.editor.Sound
function sound.toggle(one)
  if state.heard[one.key] then
    sound.stop(one.key)
  else
    sound.play(one)
  end
end

---Gives the preview values of a sound that it plays, such as a part that is dragged.
---@param one onlr.editor.Sound
---@param values table<string, any>
function sound.hearChange(one, values)
  if state.heard[one.key] then
    runners.hearChange(one.key, values)
  end
end

---Sets values of a sound's component, as one change of the history.
---@param one onlr.editor.Sound
---@param values table<string, any> whole properties
---@param label string
function sound.set(one, values, label)
  for name in pairs(values) do
    if rows.hasLockedAtOrInside(one.file, { one.path }, SOUND .. "." .. name) then
      console.add(("%s of %s is locked in the inspector, so it does not change."):format(format.words(name), one.node.name), "warn", nil, "onlr")
      sound.hearChange(one, { part = one.values.part })
      return
    end
  end
  project.setValues(one.file, { one.path }, SOUND, values, label)
end

-- What is heard goes on with the values that the user changed, in the inspector too.
local function follow()
  if not next(state.heard) then
    return
  end
  sendMixer()
  for key, had in pairs(sent) do
    local file, path = key:match("^(.-)|(.*)$")
    local one = file ~= "" and ofNode(file, path)
    local now, values = one and one.values or had, {}
    for _, name in ipairs(LIVE) do
      if not format.same(had[name], now[name]) then
        values[name], had[name] = now[name], format.copy(now[name])
      end
    end
    if next(values) then
      runners.hearChange(key, values)
    end
  end
end

-- How loud the kinds of sound are now, in the game and in what is heard: "" for those of none, and all of them together.
---@return table<string, number> levels from 0 to 1 and above, by kind
---@return number whole
function sound.levels()
  local sums, whole = {}, 0
  local function add(playing)
    for _, one in ipairs(playing) do
      local level = sound.loudness(one.file, one.at) * one.volume
      sums[one.kind or ""] = (sums[one.kind or ""] or 0) + level * level
      whole = whole + level * level
    end
  end
  add((runners.running.sounds or { playing = {} }).playing)
  for _, playing in pairs(state.heard) do
    add(playing)
  end
  for kind, sum in pairs(sums) do
    sums[kind] = math.sqrt(sum)
  end
  return sums, math.sqrt(whole)
end

function runners.onSound(kind, message, block, size)
  if kind == "wave" then
    waves[message.path] = { seconds = message.seconds or 0, rate = message.rate or 1, error = message.error, bars = block and ffi.string(block, size) or "" }
  elseif kind == "heard" then
    local heard = {}
    for _, one in ipairs(message.sounds) do
      heard[one.key] = one.playing
    end
    for key in pairs(sent) do
      sent[key] = heard[key] and sent[key]
    end
    state.heard = heard
    ecs.event.emit("onlr.heard")
    return
  elseif kind == "heardError" then
    if message.key then
      state.errors[message.key] = message.message
    else
      state.mixerError = message.message
    end
  elseif kind == "gone" then
    state.heard, sent = {}, {}
  end
  changed()
end

for _, name in ipairs({ "onlr.changed", "onlr.types", "onlr.disk", "onlr.renamed", "onlr.packages", "onlr.opened", "onlr.closed" }) do
  ecs.event.subscribe(name, function(_, value)
    listed = nil
    if name == "onlr.opened" or name == "onlr.closed" then
      waves, state.asset, state.errors, state.mixerError, state.heard, sent = {}, nil, {}, nil, {}, {}
    elseif name == "onlr.disk" and value and value.path then
      waves[value.path] = nil
    end
    follow()
    changed()
  end)
end

ecs.event.subscribe("onlr.chosen", function()
  state.asset = nil
  changed()
end)

return sound
