-- What the Animation workspace's panels share (DESIGN 13.14): the node whose animations they show, the chosen animation and its chosen frames,
-- which frame its picture shows as it plays, and the edits, which go through the project as any value of a component does, so Undo, the
-- inspector and the node views follow them. The panels are in animationpanels.lua, and the animations as data in animationmodel.lua.

local ecs = require("ecs")
local project = require("project")
local format = require("format")
local console = require("console")
local tile = require("tile")
local drawn = require("drawn")
local rows = require("inspectorrows")
local model = require("animationmodel")
local drawings = require("drawings")

local animation = {}

local state = {
  file = nil, ---@type string? the node file, and the path of the node in it, whose animations show
  path = nil, ---@type string?
  index = 1, ---@type integer the chosen animation's place in the component's list
  name = nil, ---@type string? its name, by which it is found again when an Aseprite file's tags change
  chosen = {}, ---@type table<integer, true> its chosen frames' places
  anchor = nil, ---@type integer? the frame that Shift chooses from
  onList = false, -- whether the list of animations was pressed last, so Delete and Duplicate act on the animation, not on its frames
  renaming = nil, ---@type { index: integer, merge: string? }? the animation whose name is typed in the list
  copied = nil, ---@type onlr.editor.Frame[]? the frames that Copy took
  playing = true,
  shown = 1, ---@type integer the frame that the picture shows, and its time so far
  time = 0,
}
local made = 0 -- how many animations were made here, so a new one and the name typed for it are one change

ecs.event.declare("frames", "What the Animation workspace shows or has chosen changed (DESIGN 13.14)")
ecs.event.declare("frameShown", "The picture of the Animation workspace came to another frame")

local function changed()
  ecs.event.emit("onlr.frames")
end

---What the panels read; only this file writes it.
animation.state = state

---Shows the animations of a node.
---@param file string?
---@param path string?
function animation.show(file, path)
  if state.file ~= file or state.path ~= path then
    state.file, state.path, state.index, state.name = file, path, 1, nil
    state.chosen, state.anchor, state.renaming, state.shown, state.time = {}, nil, nil, 1, 0
    local sheet = animation.sheet()
    state.index = sheet and model.first(sheet) or 1
    changed()
  end
end

---The component that the panels show, whole, with its node; no component when the node has none. Over an Aseprite file, its frames and tags
---are in it.
---@return onlr.editor.Sheet? sheet
---@return onlr.editor.Node? node
function animation.sheet()
  local node = drawn.nodeAt(state.file, state.path)
  local component, info = drawn.componentOf(node, drawn.ANIMATION)
  local sheet = component and model.read(component.values, info) or nil
  local _, path = animation.image(node, true)
  local drawing = sheet and path and drawings.is(path) and tile.texture(path).drawing
  if sheet and drawing then
    model.follow(sheet, drawing)
  end
  return sheet, node
end

---The name of the Aseprite file that holds the shown animations' frames; nil for a sheet, whose frames the component holds.
---@param sheet onlr.editor.Sheet?
---@return string?
function animation.owner(sheet)
  local _, path = animation.image(drawn.nodeAt(state.file, state.path), true)
  return sheet and sheet.drawing and path and path:match("[^/]*$") or nil
end

-- Says in the console that an edit is made in Aseprite; true when the frames are an Aseprite file's.
---@param sheet onlr.editor.Sheet?
---@return boolean
local function isOwned(sheet)
  local owner = animation.owner(sheet)
  if owner then
    console.add(("The frames and the animations are those of %s. Change them in Aseprite: they follow here when you save."):format(owner), "info", nil, "onlr")
  end
  return owner ~= nil
end

---The chosen animation, and its frames.
---@param sheet onlr.editor.Sheet?
---@return onlr.editor.Animation? item
---@return onlr.editor.Frame[] frames
---@return string? wrong what of its frames cannot be read
function animation.item(sheet)
  local list = sheet and sheet.animations or {}
  if sheet and sheet.drawing and state.name and (list[state.index] or {}).name ~= state.name then
    for i, one in ipairs(list) do
      state.index = one.name == state.name and i or state.index
    end
  end
  state.index = math.max(1, math.min(state.index, #list))
  local item = list[state.index]
  if not item then
    return nil, {}
  end
  state.name = item.name
  return item, model.frames(item)
end

---The image that the node's sprite shows, which is the sheet, with its texture.
---@param node onlr.editor.Node?
---@param pathOnly boolean? without the texture
---@return { texture: gpu.texture?, width: integer, height: integer, drawing: onlr.Drawing?, error: string? }?
---@return string? path
function animation.image(node, pathOnly)
  local sprite = node and node.components["onlr.sprite"]
  local path = sprite and sprite.values.image
  if type(path) ~= "string" or path == "" then
    return nil
  end
  return not pathOnly and tile.texture(path) or nil, path
end

-- Edits

---Makes one change of the component: its values that became others, as one record of the project's history.
---@param label string
---@param change fun(sheet: onlr.editor.Sheet)
---@param merge string? a key that joins changes, as of a new animation and its name
---@return boolean
function animation.change(label, change, merge)
  local sheet, node = animation.sheet()
  if not (sheet and node) then
    return false
  end
  local before, values = assert(animation.sheet()), {}
  change(sheet)
  sheet.animations, before.animations = model.kept(sheet), model.kept(before)
  for _, name in ipairs({ "animations", "first" }) do
    if not format.same(sheet[name], before[name]) then
      values[name] = sheet[name]
      if rows.hasLockedAtOrInside(state.file, { state.path }, drawn.ANIMATION .. "." .. name) then
        console.add(("%s of %s is locked in the inspector, so the frames do not change."):format(format.words(name), node.name), "warn", nil, "onlr")
        return false
      end
    end
  end
  return next(values) ~= nil and project.setValues(state.file, { state.path }, drawn.ANIMATION, values, label, merge)
end

---Makes one change of the chosen animation's frames. Those of an Aseprite file change in Aseprite, but for their marks.
---@param label string
---@param change fun(frames: onlr.editor.Frame[]): table<integer, true>? gives the frames that are chosen then; without one, the same are
---@param marks boolean? it changes only the marks
---@return boolean
function animation.edit(label, change, marks)
  local chosen
  if not marks and isOwned((animation.sheet())) then
    return false
  end
  local done = animation.change(label, function(sheet)
    local item, frames, wrong = animation.item(sheet)
    if item and not wrong then
      chosen = change(frames)
      item.frames, item.marks = model.write(frames), model.marksOf(frames, sheet.drawing and item.marks)
    end
  end)
  if done and chosen then
    state.chosen, state.anchor = chosen, next(chosen)
  end
  changed()
  return done
end

-- Frames

local function last(chosen)
  local at
  for i in pairs(chosen) do
    at = math.max(at or i, i)
  end
  return at
end

---How many frames are chosen, and the first of them.
---@return integer count
---@return integer? first
function animation.count()
  local count, first = 0, nil
  for i in pairs(state.chosen) do
    count, first = count + 1, math.min(first or i, i)
  end
  return count, first
end

---Adds frames of the sheet to the chosen animation, after its chosen frames, or at its end, each for the time of the frame before; a
---component without animations gets its first.
---@param cells { column: integer, row: integer }[]
function animation.addFrames(cells)
  local added
  if isOwned((animation.sheet())) then
    return
  end
  local done = animation.change(#cells == 1 and "Add Frame" or "Add Frames", function(sheet)
    if not sheet.animations[1] then
      state.index = model.add(sheet, "idle")
    end
    local item, frames, wrong = animation.item(sheet)
    if not item or wrong then
      return
    end
    local after = math.min(last(state.chosen) or #frames, #frames)
    local before = frames[after] or frames[#frames]
    local new = {}
    for i, cell in ipairs(cells) do
      new[i] = { column = cell.column, row = cell.row, duration = before and before.duration or 0.1, mark = "" }
    end
    added = model.insert(frames, after, new)
    item.frames, item.marks = model.write(frames), model.marksOf(frames)
  end)
  if done and added then
    state.chosen, state.anchor, state.onList = added, next(added), false
  end
  changed()
end

---Chooses frames of the chosen animation; while it does not play, the picture shows the first of them.
---@param chosen table<integer, true>
---@param anchor integer?
function animation.choose(chosen, anchor)
  state.chosen, state.anchor, state.onList = chosen, anchor, false
  local _, first = animation.count()
  if not state.playing and first then
    state.shown, state.time = first, 0
  end
  changed()
end

---Chooses a frame as a list's item is chosen: alone, with Ctrl too, or with Shift all from the last one.
---@param index integer
---@param how "toggle"|"range"|nil
function animation.press(index, how)
  local chosen = {}
  if how == "toggle" then
    for i in pairs(state.chosen) do
      chosen[i] = true
    end
    chosen[index] = not chosen[index] or nil
  elseif how == "range" and state.anchor then
    for i = math.min(state.anchor, index), math.max(state.anchor, index) do
      chosen[i] = true
    end
    animation.choose(chosen, state.anchor)
    return
  else
    chosen[index] = true
  end
  animation.choose(chosen, index)
end

---Chooses the frame before or after the chosen one, and stops there to show it.
---@param by integer
function animation.step(by)
  local _, frames = animation.item((animation.sheet()))
  if #frames == 0 then
    return
  end
  local _, first = animation.count()
  local from = by > 0 and last(state.chosen) or first or state.shown
  local index = (from - 1 + by) % #frames + 1
  state.playing = false
  animation.choose({ [index] = true }, index)
end

---Gives the chosen frames a time, or a frame alone.
---@param seconds number
---@param index integer? a frame that is not chosen
function animation.setTime(seconds, index)
  local which = index and { [index] = true } or state.chosen
  animation.edit(index == nil and animation.count() > 1 and "Change Frame Times" or "Change Frame Time", function(frames)
    for i in pairs(which) do
      if frames[i] then
        frames[i].duration = seconds
      end
    end
  end)
end

---Gives the chosen frames a mark, or none with an empty text.
---@param mark string
function animation.setMark(mark)
  animation.edit(mark == "" and "Remove Mark" or "Mark Frame", function(frames)
    for i in pairs(state.chosen) do
      if frames[i] then
        frames[i].mark = mark
      end
    end
  end, true)
end

---Moves a frame's mark to another frame, and the mark of that one, if it has one, back, so none is lost.
---@param from integer
---@param to integer
function animation.moveMark(from, to)
  if from ~= to then
    animation.edit("Move Mark", function(frames)
      frames[from].mark, frames[to].mark = frames[to].mark, frames[from].mark
    end, true)
    animation.press(to)
  end
end

---Moves the chosen frames between two others.
---@param gap integer after which frame; 0 for the start
function animation.moveTo(gap)
  animation.edit(animation.count() == 1 and "Move Frame" or "Move Frames", function(frames)
    return model.move(frames, state.chosen, gap)
  end)
end

function animation.reverse()
  animation.edit("Reverse Frames", function(frames)
    model.reverse(frames, state.chosen)
  end)
end

-- Animations

---Chooses an animation of the component, which plays from its start.
---@param index integer
function animation.chooseItem(index)
  if index ~= state.index then
    state.index, state.name, state.chosen, state.anchor, state.shown, state.time = index, nil, {}, nil, 1, 0
  end
  state.onList = true
  changed()
end

---Adds an animation, whose name is typed next: an empty one, or a copy of the chosen one.
---@param copy boolean
function animation.add(copy)
  if isOwned((animation.sheet())) then
    return
  end
  made = made + 1
  local merge, at = "onlr.animation" .. made, nil
  local done = animation.change(copy and "Duplicate Animation" or "New Animation", function(sheet)
    local item = copy and animation.item(sheet)
    at = model.add(sheet, item and item.name or "animation", item and state.index or nil)
  end, merge)
  if done and at then
    animation.chooseItem(at)
    state.renaming = { index = at, merge = merge }
    changed()
  end
end

---Gives the animation whose name is typed that name; false keeps typing, when another has it, or it is empty. No name leaves it.
---@param name string?
---@return boolean?
function animation.named(name)
  local renaming, sheet = state.renaming, animation.sheet()
  local item = renaming and sheet and sheet.animations[renaming.index]
  name = name and name:match("^%s*(.-)%s*$")
  if renaming and sheet and item and name and name ~= item.name then
    for _, other in ipairs(sheet.animations) do
      if name == "" or other.name == name then
        return false
      end
    end
    animation.change("Rename Animation", function(s)
      model.rename(s, renaming.index, name)
    end, renaming.merge)
  end
  state.renaming = nil
  changed()
end

---Makes the chosen animation the one that the game plays first.
function animation.playFirst()
  animation.change("Change First Animation", function(sheet)
    local item = animation.item(sheet)
    sheet.first = item and item.name or sheet.first
  end)
end

---@param on boolean
function animation.setLoop(on)
  animation.change("Change Loop", function(sheet)
    local item = animation.item(sheet)
    if item then
      item.loop = on
    end
  end)
end

-- Playing

---@param on boolean
function animation.play(on)
  state.playing = on
  changed()
end

---Shows a frame, and holds it.
---@param index integer
function animation.scrub(index)
  if state.playing or state.shown ~= index then
    state.playing, state.shown, state.time = false, index, 0
    changed()
  end
end

---Goes on in time, as the panels' timer says; the picture's frame is another then at times.
---@param dt number
function animation.advance(dt)
  local _, frames = animation.item((animation.sheet()))
  if not state.playing or #frames == 0 then
    return
  end
  local before = state.shown
  state.shown = math.min(state.shown, #frames)
  state.time = state.time + dt
  -- an animation of very short frames goes round once at most
  for _ = 1, #frames do
    local duration = math.max(0.001, frames[state.shown].duration)
    if state.time < duration then
      break
    end
    state.time, state.shown = state.time - duration, state.shown % #frames + 1
  end
  if state.shown ~= before then
    ecs.event.emit("onlr.frameShown")
  end
end

-- What the keys and the menu Edit do while one of the panels has the focus, as they do in a graph (nodeview.lua): they act on the chosen
-- frames, or on the animation when the list was pressed last.

---@type onlr.editor.Diagram
animation.actions = {
  deleteChosen = function()
    if state.onList then
      -- what the component holds for a tag that is gone may go; a tag goes in Aseprite
      local sheet = animation.sheet()
      local item = animation.item(sheet)
      if item and not item.lost and isOwned(sheet) then
        return
      end
      local gone = animation.change("Delete Animation", function(sheet)
        if animation.item(sheet) then
          model.drop(sheet, state.index)
        end
      end)
      if gone then
        state.chosen, state.anchor, state.shown, state.time = {}, nil, 1, 0
      end
      changed()
    elseif next(state.chosen) then
      animation.edit(animation.count() == 1 and "Delete Frame" or "Delete Frames", function(frames)
        model.remove(frames, state.chosen)
        return {}
      end)
    end
  end,
  copyChosen = function()
    local _, frames = animation.item((animation.sheet()))
    local copied = {}
    for i, frame in ipairs(frames) do
      copied[#copied + 1] = state.chosen[i] and format.copy(frame) or nil
    end
    state.copied = copied[1] and copied or state.copied
  end,
  paste = function()
    if state.copied then
      animation.edit(#state.copied == 1 and "Paste Frame" or "Paste Frames", function(frames)
        return model.insert(frames, math.min(last(state.chosen) or #frames, #frames), state.copied)
      end)
    end
  end,
  duplicateChosen = function()
    if state.onList then
      animation.add(true)
    elseif next(state.chosen) then
      animation.edit(animation.count() == 1 and "Duplicate Frame" or "Duplicate Frames", function(frames)
        local new = {}
        for i, frame in ipairs(frames) do
          new[#new + 1] = state.chosen[i] and frame or nil
        end
        return model.insert(frames, assert(last(state.chosen)), new)
      end)
    end
  end,
  selectAll = function()
    local _, frames = animation.item((animation.sheet()))
    local all = {}
    for i in ipairs(frames) do
      all[i] = true
    end
    animation.choose(all, 1)
  end,
  selectWithChildren = function() end,
  renameChosen = function()
    local sheet = animation.sheet()
    if animation.item(sheet) and not isOwned(sheet) then
      state.renaming = { index = state.index }
      changed()
    end
  end,
}

-- The project's events

local function follow()
  local file, path = drawn.chosen(drawn.ANIMATION)
  if not file then
    return
  end
  if not drawn.componentOf(drawn.nodeAt(file, path), drawn.ANIMATION) then
    -- of chosen nodes without animations, the last with a sprite, whose part Sheet picks
    for _, other in ipairs(project.chosen().paths) do
      local node = drawn.nodeAt(file, other)
      path = node and node.components["onlr.sprite"] and other or path
    end
  end
  animation.show(file, path)
end
ecs.event.subscribe("onlr.chosen", follow)
animation.follow = follow

-- an undo, another panel or Aseprite may have taken chosen frames away
local function forgetGone()
  local _, frames = animation.item((animation.sheet()))
  for i in pairs(state.chosen) do
    if i > #frames then
      state.chosen[i] = nil
    end
  end
end
ecs.event.subscribe("onlr.changed", forgetGone)
ecs.event.subscribe("onlr.disk", forgetGone)

ecs.event.subscribe("onlr.renamed", function(_, value)
  if state.file == value.from or state.file and state.file:sub(1, #value.from + 1) == value.from .. "/" then
    state.file = value.to .. state.file:sub(#value.from + 1)
  end
end)

ecs.event.subscribe("onlr.closed", function()
  animation.show(nil, nil)
end)

return animation
