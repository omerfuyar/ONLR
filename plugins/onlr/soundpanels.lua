-- The panels of the Sound workspace (DESIGN 13.17). Sounds lists the project's sounds by their kinds, and the sound files that nothing uses.
-- Wave shows the chosen sound's file, with marks for the part of it that plays and for where its loop goes back to, and the files that it picks
-- from. Mixer has a fader for each kind of sound, and a bar of how loud it is now. soundstate.lua holds what they show, and the edits.

local ecs = require("ecs")
local ui = require("ui")
local draw = require("draw")
local gpu = require("gpu")
local project = require("project")
local fields = require("fields")
local shared = require("shared")
local format = require("format")
local changes = require("runningchanges")
local runners = require("runners")
local drawn = require("drawn")
local sound = require("soundstate")

local STYLES = ui.styles()
local state = sound.state

-- how near a press finds a border between two files' chances
local NEAR = 6
-- a bar of the drawn wave, and the room to the next
local BAR = 2
-- a channel's width in the mixer
local CHANNEL = 92

-- A file's name without its folders.
local function nameOf(path)
  return path:match("[^/]*$")
end

local function rounded(number, step)
  return math.floor(number / step + 0.5) * step
end

-- A time as the panel writes it: to a hundredth of a second, or as minutes too.
local function seconds(time)
  if time >= 60 then
    return ("%d:%05.2f"):format(math.floor(time / 60), time % 60)
  end
  return ("%.2f s"):format(time)
end

-- Sounds

---@class onlr.editor.SoundsPanel
---@field panel ecs.Panel
---@field closed table<string, true> the kinds that are folded
local Sounds = {}
Sounds.__index = Sounds

function Sounds.create(panel, saved)
  panel:acceptDrops({ "onlr.sound" })
  local closed = {}
  for _, id in ipairs(type(saved) == "table" and saved.closed or {}) do
    closed[id] = true
  end
  return setmetatable({ panel = panel, closed = closed, byKey = {} }, Sounds)
end

-- The row of a sound: its file, and dimmed its node, with a button that plays it at the row's end.
local function soundRow(one, name, place, color)
  local plays = state.heard[one.key] ~= nil
  return {
    id = one.key, label = { { text = name, color = color }, place and { text = "  " .. place, color = "textDim" } or nil },
    marks = { { id = "play", label = { ui.icon(plays and "stop" or "play") }, on = plays, tooltip = plays and "Stop" or "Play, as loud as in the game" } },
  }
end

-- The kinds of sound in the mixer's order, then those that only sounds name, and the sounds without one.
function Sounds:groups()
  local list, mixer = sound.list(), sound.mixer()
  local groups, byKind = {}, {}
  local function group(kind, label, tooltip)
    if not byKind[kind] then
      byKind[kind] = { id = "kind:" .. kind, kind = kind, label = label, tooltip = tooltip, children = {} }
      groups[#groups + 1] = byKind[kind]
    end
    return byKind[kind]
  end
  for _, kind in ipairs(mixer and mixer.values.kinds or {}) do
    group(kind.name, kind.name)
  end
  for _, one in ipairs(list.sounds) do
    if one.kind ~= "" then
      group(one.kind, { { text = one.kind, color = "warning" }, { text = "  not in the mixer", color = "textDim" } })
    end
  end
  group("", "No kind")
  self.byKey = {}
  for _, one in ipairs(list.sounds) do
    local more = #one.values.variation.more
    local file = one.file:gsub("^nodes/", ""):gsub("%.lua$", "")
    local children = byKind[one.kind].children
    children[#children + 1] = soundRow(one, one.sound ~= "" and nameOf(one.sound) or "No sound file",
      ("%s%s / %s"):format(more > 0 and "+" .. more .. "  " or "", file, one.node.name ~= "" and one.node.name or "(no name)"), one.sound == "" and "textDim" or nil)
    self.byKey[one.key] = one
  end
  if list.unused[1] then
    local unused = { id = "unused", label = "Not used", children = {} }
    for i, path in ipairs(list.unused) do
      local one = { key = "|" .. path, sound = path, values = {}, kind = "" }
      unused.children[i] = soundRow(one, nameOf(path), path:match("^(.*)/[^/]*$"))
      self.byKey[one.key] = one
    end
    groups[#groups + 1] = unused
  end
  return groups
end

-- The kind that a drop on a row gives: the row's own, or its group's.
function Sounds:kindAt(id)
  if id == nil or id == "unused" then
    return nil
  end
  local one = self.byKey[id]
  if one then
    return one.file and one.kind or nil
  end
  return id:match("^kind:(.*)$")
end

function Sounds:menu(id)
  local one, kind, mixer = self.byKey[id], id and id:match("^kind:(.+)$"), sound.mixer()
  if kind and mixer and not mixer.running and not sound.kindOf(mixer, kind) then
    self.panel:openMenu({ { label = "Add to the mixer", tooltip = "Give this kind a volume of its own", onClick = function()
      sound.addKind(mixer, kind)
    end } })
  end
  if not one then
    return
  end
  local entries = { { label = state.heard[one.key] and "Stop" or "Play", keys = "Space", onClick = function() sound.toggle(one) end } }
  if one.file then
    entries[#entries + 1] = { label = "Show in the Node workspace", onClick = function()
      shared.switchWorkspace("Node")
      project.choose(one.file, { one.path })
    end }
    if mixer then
      entries[#entries + 1] = { label = "Kind", heading = true }
      for _, each in ipairs(mixer.values.kinds) do
        entries[#entries + 1] = { label = each.name, checked = one.kind == each.name, onClick = function() sound.set(one, { kind = each.name }, "Change Kind") end }
      end
      entries[#entries + 1] = { label = "No kind", checked = one.kind == "", onClick = function() sound.set(one, { kind = "" }, "Change Kind") end }
    end
  end
  self.panel:openMenu(entries)
end

function Sounds:view()
  if project.folder() == "" then
    return ui.column({ id = "root", grow = 1, padding = 8 }, { fields.noProject() })
  end
  local groups = self:groups()
  if not next(self.byKey) then
    return ui.column({ id = "root", grow = 1, padding = 8 }, { fields.empty("No sounds yet. Put a WAV, Ogg or MP3 file into the project, then drag it from Files onto a node.") })
  end
  local open = {}
  for _, group in ipairs(groups) do
    open[group.id] = not self.closed[group.id]
  end
  local shown = sound.shown()
  return ui.column({ id = "root", grow = 1, padding = 8, gap = 6 }, {
    ui.tree(groups, {
      id = "sounds", grow = 1, open = open, selected = shown and shown.key or nil,
      tooltip = "Drag a sound onto another kind to give it that one",
      onToggle = function(id, on)
        self.closed[id] = not on or nil
        self.panel:redraw()
      end,
      onSelect = function(id)
        if self.byKey[id] then
          sound.choose(self.byKey[id])
        end
      end,
      onOpen = function(id)
        if self.byKey[id] then
          sound.toggle(self.byKey[id])
        end
      end,
      onMark = function(id)
        if self.byKey[id] then
          sound.toggle(self.byKey[id])
        end
      end,
      onMenu = function(id)
        self:menu(id)
      end,
      onDrag = function(id)
        local one = self.byKey[id]
        if one then
          return "onlr.sound", { file = one.file, path = one.path, sound = one.sound }
        end
      end,
      onDragOver = function(id, _, _, value)
        local kind = self:kindAt(id)
        if not kind then
          return false
        elseif not value.file then
          return false, "No node uses this file. Drag it onto a node in the Node workspace"
        end
        return "into"
      end,
      onDrop = function(id, _, _, value)
        local kind, one = self:kindAt(id), self.byKey[(value.file or "") .. "|" .. (value.path or value.sound)]
        if kind and one and one.file and one.kind ~= kind then
          sound.set(one, { kind = kind }, "Change Kind")
        end
      end,
    }),
  })
end

-- Space plays the shown sound in every panel of the workspace.
local function keyDown(event)
  if event.type == "keyDown" and event.key == "Space" and not (event.ctrl or event.alt or event.shift) then
    local one = sound.shown()
    if one then
      sound.toggle(one)
      return true
    end
  end
  return false
end

function Sounds:event(event)
  return keyDown(event)
end

function Sounds:saveState()
  local closed = {}
  for id in pairs(self.closed) do
    closed[#closed + 1] = id
  end
  return { closed = closed }
end

-- what a test reads of the panel: the rows as they show, each group's with its sounds' keys, in order
function Sounds:testState()
  local groups, rows = {}, {}
  for i, group in ipairs(self:groups()) do
    local keys = {}
    rows[#rows + 1] = "sounds:" .. group.id
    for j, child in ipairs(group.children) do
      keys[j] = child.id
      rows[#rows + 1] = "sounds:" .. child.id
    end
    groups[i] = { id = group.id, sounds = keys }
  end
  return { groups = groups, rects = fields.rects(self.panel, rows) }
end

-- The Wave panels that are open, whose drag of a border Escape ends; a mark and a fader end their own.
local open = {} ---@type table<{ cancel: fun(self: any), drag: any }, true>

local REDRAW = { "onlr.sounds", "onlr.chosen", "onlr.heard", "onlr.state" }

ecs.panel.registerType(ui.panelType({
  name = "sounds", title = "Sounds", category = "Sound", open = "onlr.showSounds", redrawOn = REDRAW, stateVersion = 1,
  create = Sounds.create, view = Sounds.view, event = Sounds.event, saveState = Sounds.saveState, testState = Sounds.testState,
}))

-- Wave

---A mark of the wave: where the part starts, where it ends, and where its loop goes back to.
---@alias onlr.editor.WaveMark "from"|"to"|"loopFrom"

---@class onlr.editor.WavePanel
---@field panel ecs.Panel
---@field drag { border: integer }? the border that a press moves
---@field onBorder boolean? whether the pointer is at a border
---@field part any the part while a mark is dragged, or nil: { from: number, to: number, loopFrom: number }
---@field shares number[]? the chances while a border is dragged
---@field one any the sound that shows, an onlr.editor.Sound, or nil
---@field wave any its onlr.editor.Wave, or nil until it was read
---@field sharesRect any the bar's of chances
local Wave = {}
Wave.__index = Wave

function Wave.create(panel)
  panel:acceptDrops({ "onlr.sound", "file-list" })
  local self = setmetatable({ panel = panel, scale = 1 }, Wave)
  open[self] = true
  return self
end

-- The part that plays, in whole numbers: an end of 0 is the file's.
---@param one onlr.editor.Sound
---@param wave onlr.editor.Wave
---@return { from: number, to: number, loopFrom: number }
local function partOf(one, wave)
  local part = one.values.part or { from = 0, to = 0, loopFrom = 0 }
  local from = math.max(0, math.min(part.from, wave.seconds))
  local to = part.to > part.from and math.min(part.to, wave.seconds) or wave.seconds
  return { from = from, to = to, loopFrom = math.max(from, math.min(part.loopFrom, to)) }
end

-- The chance of each file, the main sound's first, which has what the others leave: together 1 (DESIGN 10.2).
---@param one onlr.editor.Sound
---@return number[] shares
local function sharesOf(one)
  local more, sum = one.values.variation and one.values.variation.more or {}, 0
  for _, item in ipairs(more) do
    sum = sum + (item.chance or 0)
  end
  local shares = { math.max(0, 1 - sum) }
  for i, item in ipairs(more) do
    shares[i + 1] = (item.chance or 0) / math.max(1, sum)
  end
  return shares
end

-- Writes the other files with new chances, each to a hundredth.
---@param one onlr.editor.Sound
---@param more { sound: any, chance: number }[]
---@param label string
local function setMore(one, more, label)
  for _, item in ipairs(more) do
    item.chance = rounded(item.chance, 0.01)
  end
  local variation = format.copy(one.values.variation)
  variation.more = more
  sound.set(one, { variation = variation }, label)
end

-- Adds files that may play in place of the main one, all as often as each other.
---@param one onlr.editor.Sound
---@param paths string[]
local function addMore(one, paths)
  local more = format.copy(one.values.variation.more)
  for _, path in ipairs(paths) do
    more[#more + 1] = { sound = path, chance = 0 }
  end
  for _, item in ipairs(more) do
    item.chance = 1 / (#more + 1)
  end
  setMore(one, more, "Add variation")
end

-- The files that a drop on the panel adds: the sound of a row of the Sounds panel, or dragged files that are sounds.
local function droppedSounds(dataType, value)
  if dataType == "onlr.sound" then
    return value.sound ~= "" and { value.sound } or {}
  end
  local paths, known = {}, {}
  for _, path in ipairs(fields.filesOfKind("sound")) do
    known[project.folder() .. path] = path
  end
  for path in tostring(value):gmatch("[^\n]+") do
    paths[#paths + 1] = known[path]
  end
  return paths
end

-- The row under the wave: the files that the sound picks from, each as wide as it is often, whose borders are dragged.
function Wave:variation(one)
  local more = one.values.variation.more
  local add = ui.button("+", { id = "add", tooltip = "Add a sound file that may play in place of this one, such as another footstep", onClick = function()
    self.panel:openMenu(fields.fileItems(fields.filesOfKind("sound"), nil, function(path)
      addMore(one, { path })
    end))
  end })
  local inTurn = one.values.variation.order == "in turn"
  return ui.row({ id = "variation", padding = 6, gap = 8, align = "center" }, {
    ui.text("Variation", { style = STYLES.note }),
    #more == 0 and ui.text("Plays the same file each time.", { style = STYLES.note, grow = 1 })
      or ui.space({ id = "shares", grow = 1, height = 30, tooltip = inTurn and "The files play one after another" or "How often each file plays. Drag a border; right-click for more" }),
    #more > 0 and ui.dropdown(inTurn and 2 or 1, { "Random", "In turn" }, { id = "order", width = 96, tooltip = "Pick a file by its chance, or play them one after another",
      onChange = function(index)
        local variation = format.copy(one.values.variation)
        variation.order = index == 2 and "in turn" or "random"
        sound.set(one, { variation = variation }, "Change Order")
      end }) or false,
    add,
  })
end

-- The row over the wave: playing, where it is, and the loop.
function Wave:head(one, wave)
  local heard = state.heard[one.key]
  local at = heard and heard[1] and heard[1].at
  local children = {
    ui.button({ ui.icon(heard and "stop" or "play") }, { id = "play", keys = "Space", tooltip = heard and "Stop" or "Play, as loud as in the game", onClick = function()
      sound.toggle(one)
    end }),
  }
  if one.file then
    children[#children + 1] = ui.toggle(one.values.looping == true, { id = "loop", label = "Looping", tooltip = "Loop the sound when it finishes", onChange = function(on)
      sound.set(one, { looping = on }, "Change Looping")
    end })
  end
  children[#children + 1] = ui.text(state.errors[one.key] or state.mixerError and heard and state.mixerError or not wave and "Reading the file…" or wave.error
    or one.file and "Click the wave to play from there. Drag the marks at its ends to play a part." or "No node uses this file.",
    { grow = 1, style = STYLES.note, color = (state.errors[one.key] or wave and wave.error) and "error" or nil })
  children[#children + 1] = ui.text(wave and not wave.error and (at and seconds(at) .. " / " or "") .. seconds(wave.seconds) or "", { style = STYLES.note })
  if one.file and wave and not wave.error and one.values.part and (one.values.part.from > 0 or one.values.part.to > 0 or one.values.part.loopFrom > 0) then
    children[#children + 1] = ui.button("Whole file", { id = "whole", tooltip = "Play the whole file, without the marks", onClick = function()
      sound.set(one, { part = { from = 0, to = 0, loopFrom = 0 } }, "Play the whole file")
    end })
  end
  return ui.row({ padding = 6, gap = 8, align = "center" }, children)
end

function Wave:view(surface)
  self.surface, self.scale = surface, surface.scale
  local one = sound.shown()
  self.one = one
  self.panel.title = one and one.sound ~= "" and "Wave: " .. nameOf(one.sound) or "Wave"
  if not one then
    local file, path = drawn.chosen(drawn.SOUND)
    return ui.column({ id = "root", grow = 1, padding = 8 }, {
      drawn.nothing(drawn.SOUND, file, path, { choose = "Choose a sound in Sounds.", lacks = "has no sound.", add = "Add a sound" }),
    })
  elseif one.sound == "" then
    return ui.column({ id = "root", grow = 1, padding = 8 }, { fields.empty(("%s has no sound file. Choose one in the inspector."):format(one.node.name ~= "" and one.node.name or "The node")) })
  end
  if self.key ~= one.key .. one.sound then
    -- another sound shows whole
    self.key, self.drag, self.part, self.shares = one.key .. one.sound, nil, nil, nil
    ui.fit(self.panel, "wave")
  end
  local wave = sound.wave(one.sound)
  self.wave = wave
  return ui.column({ id = "root", grow = 1 }, {
    self:head(one, wave),
    ui.separator(),
    self:strip(one, wave),
    one.file and ui.separator() or false,
    one.file and self:variation(one) or false,
  })
end

-- The wave on ui's strip of time, with marks for the part that plays, where the sound is a node's.
---@param one onlr.editor.Sound
---@param wave onlr.editor.Wave?
---@return ui.Element
function Wave:strip(one, wave)
  if not wave or wave.error or wave.seconds <= 0 then
    return ui.space({ id = "wave", grow = 1, stretch = true })
  end
  local part, marks, times = self.part or partOf(one, wave), nil, {}
  if one.file then
    marks = {
      { id = "from", at = part.from, label = "from", tooltip = "Where the sound starts" },
      { id = "to", at = part.to, label = "to", before = true, tooltip = "Where the sound ends" },
    }
    if one.values.looping then
      table.insert(marks, 2, { id = "loopFrom", at = part.loopFrom, label = "loop", color = "info", tooltip = "Where each round after the first starts" })
    end
  end
  for _, playing in ipairs(state.heard[one.key] or {}) do
    if playing.file == one.sound then
      times[#times + 1] = playing.at
    end
  end
  return ui.timeline(marks, {
    id = "wave", grow = 1, length = wave.seconds, at = times,
    onDraw = function(surface, room)
      self:drawBars(surface, room, wave, self.part or partOf(one, wave))
    end,
    onSeek = function(time, dragging)
      if not dragging then
        self:playFrom(time)
      end
    end,
    onChange = function(mark, time)
      self:moveMark(mark, time)
      sound.hearChange(one, { part = self:written() })
    end,
    onSubmit = function()
      local now = self:written()
      self.part = nil
      sound.set(one, { part = now }, "Change Part")
    end,
    -- what plays goes on as before
    onCancel = function()
      self.part = nil
      sound.hearChange(one, { part = one.values.part })
    end,
  })
end

-- Draws the wave's bars in the strip's room, those outside the part dimmed.
---@param surface ecs.Surface
---@param room ui.Room
---@param wave onlr.editor.Wave
---@param part { from: number, to: number, loopFrom: number }
function Wave:drawBars(surface, room, wave, part)
  local data, rate = wave.bars, wave.rate
  local middle, half = room.y + room.height / 2, room.height / 2 - 4
  local each = (BAR + 1) / room.zoom
  for x = 0, room.width - 1, BAR + 1 do
    local a = room.left + x / room.zoom
    local b = a + each
    if b > 0 and a < wave.seconds then
      local loudest = 0
      for i = math.max(0, math.floor(a * rate)), math.min(#data - 1, math.max(math.floor(a * rate), math.ceil(b * rate) - 1)) do
        local value = data:byte(i + 1)
        loudest = value > loudest and value or loudest
      end
      local high = math.max(0.5, loudest / 255 * half)
      gpu.fill(surface, room.x + x, middle - high, BAR, high * 2, (a >= part.from and a < part.to) and "accent" or "textDim")
    end
  end
end

-- Plays the sound from a time of the file, which never leaves the part.
---@param time number
function Wave:playFrom(time)
  local one, wave = assert(self.one), assert(self.wave)
  local part = one.file and partOf(one, wave) or { from = 0, to = wave.seconds }
  sound.play(one, math.max(part.from, math.min(time, part.to - 0.001)))
end

-- The bar of the files' chances, each with its name while there is room.
function Wave:drawShares(surface, one)
  local r = ui.rect(self.panel, "shares")
  self.sharesRect, self.borders = r, {}
  if not r then
    return
  end
  local inTurn = one.values.variation.order == "in turn"
  local shares = self.shares or sharesOf(one)
  local font, _, note = draw.font("ui"), fields.textSizes()
  local x = r.x
  for i, share in ipairs(shares) do
    local width = inTurn and r.width / #shares or share * r.width
    local file = i == 1 and one.sound or sound.pathOf(one.values.variation.more[i - 1].sound)
    gpu.fill(surface, x, r.y, math.max(0, width - 1), r.height, i == 1 and "selected" or "field")
    local text = (file ~= "" and nameOf(file) or "No file") .. (inTurn and "" or ("  %d%%"):format(math.floor(share * 100 + 0.5)))
    if width > 16 then
      gpu.clip(surface, x, r.y, width - 4, r.height, function()
        local _, height = font:measure(text, note, self.scale)
        gpu.text(surface, font, text, x + 6, r.y + (r.height - height) / 2, note, "text")
      end)
    end
    x = x + width
    if i < #shares and not inTurn then
      self.borders[i] = x
      gpu.fill(surface, x - 2, r.y, 3, r.height, "textDim")
    end
  end
end

function Wave:afterShow()
  local surface, one = self.surface, self.one
  self.surface = nil
  if one and one.file then
    self:drawShares(surface, one)
  end
end

-- The border between two files' chances at a place.
---@return integer?
function Wave:borderAt(x, y)
  local r = self.sharesRect
  if r and y >= r.y and y < r.y + r.height then
    for i, border in pairs(self.borders) do
      if math.abs(border - x) <= NEAR then
        return i
      end
    end
  end
end

-- Moves the dragged mark to a time, where it stays in its order, and lets what plays follow.
function Wave:moveMark(mark, time)
  local one, wave = assert(self.one), assert(self.wave)
  local part = self.part or partOf(one, wave)
  local least = math.min(0.001, wave.seconds)
  if mark == "from" then
    part.from = math.max(0, math.min(time, part.to - least))
    part.loopFrom = math.max(part.from, part.loopFrom)
  elseif mark == "to" then
    part.to = math.min(wave.seconds, math.max(time, part.from + least))
    part.loopFrom = math.min(part.loopFrom, part.to)
  else
    part.loopFrom = math.max(part.from, math.min(time, part.to - least))
  end
  self.part = part
end

-- The part as the component keeps it: to a thousandth of a second, an end at the file's as 0, and a loop that starts with the part as 0 too.
function Wave:written()
  local part, wave = self.part, self.wave
  local from = rounded(part.from, 0.001)
  return {
    from = from, to = part.to < wave.seconds and rounded(part.to, 0.001) or 0,
    loopFrom = part.loopFrom > part.from and rounded(part.loopFrom, 0.001) or 0,
  }
end

function Wave:moveBorder(border, x)
  local r, shares = self.sharesRect, self.shares or sharesOf(self.one)
  local before = 0
  for i = 1, border - 1 do
    before = before + shares[i]
  end
  local both = shares[border] + shares[border + 1]
  local first = math.max(0, math.min(both, rounded((x - r.x) / r.width - before, 0.01)))
  shares[border], shares[border + 1] = first, both - first
  self.shares = shares
end

function Wave:shareMenu(x)
  local one, r = self.one, self.sharesRect
  local shares, at = sharesOf(one), (x - r.x) / r.width
  local inTurn, index = one.values.variation.order == "in turn", #sharesOf(one)
  for i, share in ipairs(shares) do
    at = at - (inTurn and 1 / #shares or share)
    if at < 0 then
      index = i
      break
    end
  end
  local more = format.copy(one.values.variation.more)
  self.panel:openMenu({
    { label = "Same chance for all", enabled = not inTurn, tooltip = "Play every file as often as the others", onClick = function()
      for _, item in ipairs(more) do
        item.chance = 1 / (#more + 1)
      end
      setMore(one, more, "Change chances")
    end },
    { line = true },
    { label = "Remove", enabled = index > 1, tooltip = index == 1 and "The main sound stays; change its file in the inspector" or nil, onClick = function()
      table.remove(more, index - 1)
      setMore(one, more, "Remove variation")
    end },
  })
end

-- Ends a border's drag, whose chances are written as one change; Escape writes nothing.
function Wave:endDrag(keep)
  local one, shares = assert(self.one), self.shares
  self.drag, self.shares = nil, nil
  if shares and keep then
    local more = format.copy(one.values.variation.more)
    for i, item in ipairs(more) do
      item.chance = shares[i + 1]
    end
    setMore(one, more, "Change chances")
  end
end

-- The bar of chances takes its presses itself, as it is the panel's own drawing; the strip's are ui's.
function Wave:beforeEvent(event)
  local x, y = (event.x or 0) / self.scale, (event.y or 0) / self.scale
  local r = self.one and self.sharesRect
  if event.type == "pointerMove" and self.drag then
    self:moveBorder(self.drag.border, x)
  elseif event.type == "pointerUp" and self.drag then
    self:endDrag(true)
  elseif not r then
    return false
  elseif event.type == "pointerDown" and event.button == 3 and x >= r.x and x < r.x + r.width and y >= r.y and y < r.y + r.height then
    self:shareMenu(x)
  else
    local border = (event.type == "pointerMove" or event.type == "pointerDown" and event.button == 1) and self:borderAt(x, y) or nil
    if event.type == "pointerMove" and (border ~= nil) ~= (self.onBorder or false) then
      self.onBorder, self.panel.cursor = border ~= nil, border and "resizeX" or "default"
    end
    if not border or event.type == "pointerMove" then
      return false
    end
    self.drag = { border = border }
  end
  self.panel:redraw()
  return true
end

-- Escape leaves the dragged border as it was.
function Wave:cancel()
  if self.drag then
    self:endDrag(false)
    self.panel:redraw()
  end
end

-- A press on the wave plays from there, and F shows the whole file.
function Wave:event(event)
  local room = ui.room(self.panel, "wave")
  if event.type == "pointerDown" and event.button == 1 and room then
    local x, y = event.x / self.scale, event.y / self.scale
    if x < room.x or x >= room.x + room.width or y < room.y or y >= room.y + room.height then
      return false
    end
    self:playFrom(room.left + (x - room.x) / room.zoom)
  elseif event.type == "keyDown" and event.key == "F" and not (event.ctrl or event.alt or event.shift) then
    ui.fit(self.panel, "wave")
  elseif event.type == "drop" and self.one and self.one.file then
    local paths = droppedSounds(event.dataType, event.value)
    if not paths[1] then
      return false
    end
    addMore(self.one, paths)
  else
    return keyDown(event)
  end
  self.panel:redraw()
  return true
end

function Wave:destroy()
  open[self] = nil
end

-- what a test reads of the panel: where the marks' lines and flags and the borders of the chances are, in layout units
function Wave:testState()
  local room = ui.room(self.panel, "wave")
  local out = { room = room, zoom = room and room.zoom, borders = self.borders, read = self.wave ~= nil,
    rects = fields.rects(self.panel, { "wave", "wave:from", "wave:to", "wave:loopFrom", "shares", "play", "loop", "add", "whole", "order" }) }
  if room and self.one and self.wave and not self.wave.error then
    local part = partOf(self.one, self.wave)
    out.seconds, out.marks = self.wave.seconds, {}
    for name, time in pairs(part) do
      out.marks[name] = room.x + (time - room.left) * room.zoom
    end
  end
  out.shares = self.one and self.one.file and sharesOf(self.one) or nil
  out.heard = self.one and state.heard[self.one.key] or nil
  out.error = self.one and state.errors[self.one.key] or nil
  return out
end

ecs.panel.registerType(ui.panelType({
  name = "wave", title = "Wave", category = "Sound", open = "onlr.showWave", surface = "gpu", redrawOn = REDRAW,
  create = Wave.create, view = Wave.view, afterShow = Wave.afterShow, beforeEvent = Wave.beforeEvent, event = Wave.event, testState = Wave.testState,
  destroy = Wave.destroy,
}))

-- Mixer

---A fader of the mixer.
---@class onlr.editor.Channel
---@field id string
---@field name string
---@field volume number
---@field kind integer? its place in the mixer's kinds; the master has none
---@field single boolean?

---@class onlr.editor.MixerPanel
---@field panel ecs.Panel
---@field drag {id: string, value: number}? the fader that moves, and its volume
---@field channels onlr.editor.Channel[]
---@field mixer any the onlr.editor.Mixer that shows, or nil
local Mixer = {}
Mixer.__index = Mixer

local watching = {} ---@type table<onlr.editor.MixerPanel, true> the Mixer panels that show, for which the game tells what sounds

local function watch()
  runners.watchSounds(next(watching) ~= nil)
end

function Mixer.create(panel)
  return setmetatable({ panel = panel, channels = {} }, Mixer)
end

-- The mixer's kinds with one changed, as its list is written whole.
---@param mixer onlr.editor.Mixer
---@param index integer
---@param field string
---@param value any
local function kindsWith(mixer, index, field, value)
  local kinds = format.copy(mixer.values.kinds)
  kinds[index][field] = value
  return { kinds = kinds }
end

-- Sets the volume of a channel.
function Mixer:setVolume(kind, value, live)
  local mixer = self.mixer
  value = math.max(0, math.min(1, rounded(value, 0.01)))
  sound.setMixer(mixer, kind and kindsWith(mixer, kind, "volume", value) or { master = value }, "Change volume", live)
end

-- What stands in place of the faders while the project has no mixer: a button that puts one on the top node, which stays from level to level.
function Mixer:nothing()
  if project.folder() == "" then
    return fields.noProject()
  end
  local top = sound.topFile()
  if not top then
    return fields.empty("A mixer sets the volumes of kinds of sound, such as music and effects. It belongs on the top node, which stays from level to level. Choose one in Project settings.")
  end
  return fields.empty("A mixer sets the volumes of kinds of sound, such as music and effects.", {
    label = "Add a mixer", id = "addMixer", tooltip = ("Add %s to the top node, in %s"):format(drawn.MIXER, top), onClick = function()
      sound.addMixer(top)
    end,
  })
end

function Mixer:addKind()
  self.panel:openMenu({
    { label = "New kind", named = true, tooltip = "Type a name, such as music, then choose this", onClick = function()
      local name = (ecs.menu.search() or ""):match("^%s*(.-)%s*$")
      if name == "" or sound.kindOf(self.mixer, name) then
        ecs.log.warn("Type a new kind's name into the menu's search.")
        return
      end
      sound.addKind(self.mixer, name)
    end },
  })
end

-- A channel: its name, its fader with how loud it is now, its volume as a number, and for a kind, whether it plays one sound at a time.
---@param channel onlr.editor.Channel
---@param level number
function Mixer:channel(channel, level)
  local kind = channel.kind
  local shown = self.drag and self.drag.id == channel.id and self.drag.value or channel.volume
  return ui.column({
    id = "channel:" .. channel.id, width = CHANNEL, stretch = true, padding = 6, gap = 6, align = "center", background = "card",
    onMenu = kind and function()
      self.panel:openMenu({ { label = "Remove kind", onClick = function()
        if self.mixer.running then
          changes.removeItem(self.mixer.running, drawn.MIXER, { "kinds", kind })
        else
          local kinds = format.copy(self.mixer.values.kinds)
          table.remove(kinds, kind)
          sound.setMixer(self.mixer, { kinds = kinds }, "Remove a kind of sound")
        end
      end } })
    end or nil,
  }, {
    ui.text(channel.name, { tooltip = kind and "The sounds whose Kind is " .. channel.name or "Every sound" }),
    ui.slider(channel.volume, { id = "fader:" .. channel.id, vertical = true, grow = 1, step = 0.01, reset = 1, level = math.min(1, level),
      tooltip = "Drag to change the volume; double-click for 100%",
      onChange = function(value)
        self.drag = { id = channel.id, value = value }
        self:setVolume(kind, value, true)
      end,
      -- a press that moved nothing is no change
      onSubmit = function(value)
        if self.drag then
          self.drag = nil
          self:setVolume(kind, value)
        end
      end,
      onCancel = function()
        if self.drag then
          self.drag = nil
          self:setVolume(kind, channel.volume, self.mixer.running == nil)
        end
      end }),
    ui.number(math.floor(shown * 100 + 0.5), { id = "volume:" .. channel.id, width = 64, min = 0, max = 100, step = 1, unit = "%", tooltip = "Volume",
      onChange = function(value, dragging)
        if dragging then
          self:setVolume(kind, value / 100, true)
        end
      end,
      onSubmit = function(value)
        self:setVolume(kind, value / 100)
      end }),
    kind and ui.toggle(channel.single == true, { id = "single:" .. channel.id, label = "Single",
      tooltip = "One at a time: a sound of this kind that starts stops the one before, such as the next song", onChange = function(on)
        sound.setMixer(self.mixer, kindsWith(self.mixer, kind, "single", on), "Change Single")
      end }) or ui.space({ height = 18, grow = 0 }),
  })
end

function Mixer:view()
  local mixer = sound.mixer()
  self.mixer, self.channels = mixer, {}
  if not mixer then
    return ui.column({ id = "root", grow = 1, padding = 8 }, { self:nothing() })
  end
  self.channels[1] = { id = "master", name = "Master", volume = mixer.values.master }
  for i, kind in ipairs(mixer.values.kinds) do
    self.channels[i + 1] = { id = tostring(i), name = kind.name, volume = kind.volume, kind = i, single = kind.single }
  end
  local row, levels, whole = {}, sound.levels()
  for i, channel in ipairs(self.channels) do
    local volume = self.drag and self.drag.id == channel.id and self.drag.value or channel.volume
    row[i] = self:channel(channel, channel.kind and (levels[channel.name] or 0) or whole * volume)
  end
  row[#row + 1] = ui.column({ grow = 0 }, {
    ui.button("+", { id = "addKind", tooltip = "Add a kind of sound, such as music", onClick = function() self:addKind() end }),
  })
  local kept, why = sound.unkept(mixer)
  return ui.column({ id = "root", grow = 1, padding = 8, gap = 6 }, {
    mixer.running and ui.row({ gap = 8, align = "center" }, {
      ui.text("You hear each change in the running game. It is gone at Stop, unless you keep it.", { grow = 1, style = STYLES.note }),
      kept and ui.button("Keep", { id = "keep", disabled = why ~= nil, tooltip = why or ("Write the volumes into %s"):format(mixer.file or ""), onClick = function()
        sound.keep(mixer)
      end }) or false,
    }) or false,
    ui.scroll({ id = "channels", grow = 1, horizontal = true }, { ui.row({ id = "row", grow = 1, gap = 6 }, row) }),
  })
end

function Mixer:event(event)
  if event.type == "shown" or event.type == "hidden" then
    watching[self] = event.type == "shown" or nil
    watch()
    self.panel:redraw()
    return
  end
  return keyDown(event)
end

function Mixer:destroy()
  watching[self] = nil
  watch()
end

-- what a test reads of the panel: the channels, their faders' places, and how loud each is
function Mixer:testState()
  local ids = { "addMixer", "addKind", "keep" }
  for _, channel in ipairs(self.channels) do
    ids[#ids + 1] = "fader:" .. channel.id
  end
  local levels, whole = sound.levels()
  return { channels = self.channels, levels = levels, whole = whole, running = self.mixer ~= nil and self.mixer.running ~= nil,
    rects = fields.rects(self.panel, ids) }
end

ecs.panel.registerType(ui.panelType({
  name = "mixer", title = "Mixer", category = "Sound", open = "onlr.showMixer",
  redrawOn = { "onlr.sounds", "onlr.heard", "onlr.state", "onlr.runningSounds" },
  create = Mixer.create, view = Mixer.view, event = Mixer.event, testState = Mixer.testState, destroy = Mixer.destroy,
}))

-- more particular than the Escape of every panel of ONLR's
ecs.key.bind("onlr.wave", "Escape", "onlr.cancelSound")

local part = {}

part.functions = {
  cancelSound = { sig = "void()", doc = "Leave a dragged mark of a wave as it was, or else what cancelPick ends", fn = function()
    for panel in pairs(open) do
      if panel.drag then
        panel:cancel()
        return
      end
    end
    ecs.service.get("onlr.cancelPick")()
  end },
  openSound = { sig = "void(string file, string path)", doc = "Show the sound of a node in the Sound workspace", fn = function(file, path)
    part.open(file, path)
  end },
}

---Shows the sound of a node in the Sound workspace, where the node is chosen, so the inspector shows it beside its wave.
---@param file string
---@param path string
function part.open(file, path)
  shared.switchWorkspace("Sound")
  shared.show("onlr.wave")
  project.choose(file, { path })
end

return part
