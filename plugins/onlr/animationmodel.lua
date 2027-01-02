-- The animations that the Animation workspace draws (DESIGN 13.14), as data: a sheet's grid, the frames of each animation, one after another,
-- and the changes that the workspace makes of them. It knows no panel and no project, so a test calls it alone.
-- The component holds frames as runs, such as columns 1-4 of row 1 for 0.1 seconds each, and marks by their frames' numbers (DESIGN 10.3); here
-- each frame stands alone with its mark, and write and marksOf make runs and marks of them again, as few runs as there can be.
-- Over an Aseprite file the frames are the file's, and only the marks and Loop the component's (DESIGN 13.14): follow and kept.

local format = require("format")
local resolve = require("resolve")
local drawings = require("drawings")

local model = {}

---@class onlr.editor.Frame
---@field column integer
---@field row integer
---@field duration number
---@field mark string its name, empty for none

---@class onlr.editor.Animation an item of the component's animations, whole, as its frames are runs there
---@field name string
---@field loop boolean
---@field frames { columns: string, rows: string, duration: number }[]
---@field marks { frame: integer, name: string }[]? nil without any
---@field own { columns: string, rows: string, duration: number }[]? the component's frames, which wait while the image is an Aseprite file
---@field lost boolean? it is named as no tag of the Aseprite file

---@class onlr.editor.Sheet a component's values, each whole
---@field grid { frameWidth: number, frameHeight: number, left: number, top: number, spacing: number }
---@field animations onlr.editor.Animation[]
---@field first string
---@field drawing onlr.Drawing? what the image holds when it is an Aseprite file

-- A value with its declaration's defaults for the fields that it lacks, also inside.
local function whole(decl, value)
  if value == nil then
    value = decl.default
  end
  if decl.kind == "group" then
    local out = type(value) == "table" and format.copy(value) or {}
    for _, field in ipairs(decl.fields or {}) do
      out[field.name] = whole(field, out[field.name])
    end
    return out
  elseif decl.kind == "list" and decl.item then
    local out = {}
    for i, item in ipairs(type(value) == "table" and value or {}) do
      out[i] = whole(decl.item, item)
    end
    return out
  end
  return value
end

---Reads a component's values, with its type's defaults for those that it lacks.
---@param values table<string, any>?
---@param info table? what the preview answered of its type
---@return onlr.editor.Sheet
function model.read(values, info)
  local out = resolve.withDefaults(values, info)
  for _, decl in ipairs(info and info.properties or {}) do
    out[decl.name] = whole(decl, out[decl.name])
  end
  -- an animation without marks holds none, so an edit writes no empty list
  for _, animation in ipairs(type(out.animations) == "table" and out.animations or {}) do
    animation.marks = animation.marks and animation.marks[1] and animation.marks or nil
  end
  return out --[[@as onlr.editor.Sheet]]
end

-- An Aseprite file

---Puts an Aseprite file's frames into a component's values: its grid, and an animation for each tag, with the marks and the loop of the
---component's of that name. Those of no tag's name come after them, without frames.
---@param sheet onlr.editor.Sheet
---@param drawing onlr.Drawing
function model.follow(sheet, drawing)
  local own, list = {}, {}
  for _, animation in ipairs(sheet.animations) do
    own[animation.name] = animation
  end
  for i, tag in ipairs(drawing.tags) do
    local frames = {}
    for n, frame in ipairs(tag.frames) do
      local column, row = drawings.cell(drawing, frame)
      frames[n] = { column = column, row = row, duration = drawing.times[frame], mark = "" }
    end
    local kept = own[tag.name]
    list[i] = { name = tag.name, loop = not kept or kept.loop, frames = model.write(frames), marks = kept and kept.marks, own = kept and kept.frames }
  end
  for _, tag in ipairs(drawing.tags) do
    own[tag.name] = nil
  end
  for _, animation in ipairs(sheet.animations) do
    if own[animation.name] == animation then
      list[#list + 1] = { name = animation.name, loop = animation.loop, frames = {}, marks = animation.marks, own = animation.frames, lost = true }
    end
  end
  sheet.drawing, sheet.animations = drawing, list
  sheet.grid = { frameWidth = drawing.width, frameHeight = drawing.height, left = 0, top = 0, spacing = drawing.spacing }
end

---The animations as the component holds them: over an Aseprite file, only those that say more than their tag does.
---@param sheet onlr.editor.Sheet
---@return table[]
function model.kept(sheet)
  if not sheet.drawing then
    return sheet.animations
  end
  local list = {}
  for _, animation in ipairs(sheet.animations) do
    local own = animation.own and animation.own[1] and animation.own or nil
    if not animation.loop or animation.marks or own then
      list[#list + 1] = { name = animation.name, loop = animation.loop, frames = own, marks = animation.marks }
    end
  end
  return list
end

-- Frames

-- The numbers of a column's or a row's text, as onlr.animation reads it: "3", "1-4" or "4-1"; nil for another text.
local function interval(text)
  text = tostring(text):gsub("%s", "")
  local from, to = text:match("^(%d+)%-(%d+)$")
  from, to = tonumber(from or text:match("^%d+$")), tonumber(to or text:match("^%d+$"))
  if not (from and to) or from < 1 or to < 1 or math.abs(to - from) > 9999 then
    return nil
  end
  local list = {}
  for n = from, to, from <= to and 1 or -1 do
    list[#list + 1] = n
  end
  return list
end

---The frames of an animation, one after another: each run's rows, and each row's columns.
---@param animation onlr.editor.Animation
---@return onlr.editor.Frame[]
---@return string? wrong the columns and rows of a run that the game cannot read
function model.frames(animation)
  local frames, wrong = {}, nil
  for _, run in ipairs(animation.frames) do
    local columns, rows = interval(run.columns), interval(run.rows)
    if not columns or not rows then
      wrong = wrong or ("columns %q, rows %q"):format(tostring(run.columns), tostring(run.rows))
    else
      for _, row in ipairs(rows) do
        for _, column in ipairs(columns) do
          frames[#frames + 1] = { column = column, row = row, duration = run.duration, mark = "" }
        end
      end
    end
  end
  for _, mark in ipairs(animation.marks or {}) do
    if frames[mark.frame] then
      frames[mark.frame].mark = mark.name
    end
  end
  return frames, wrong
end

---The marks of frames, by their numbers; nil without any.
---@param frames onlr.editor.Frame[]
---@param before { frame: integer, name: string }[]? the marks as they were, of which those past the last frame stay, as an Aseprite file's tag may
---get longer again
---@return { frame: integer, name: string }[]?
function model.marksOf(frames, before)
  local marks = {}
  for i, frame in ipairs(frames) do
    marks[#marks + 1] = frame.mark ~= "" and { frame = i, name = frame.mark } or nil
  end
  for _, mark in ipairs(before or {}) do
    marks[#marks + 1] = mark.frame > #frames and mark or nil
  end
  return marks[1] and marks or nil
end

-- The last frame that goes on from one in even steps of a column, or of a row, for the same time.
local function reach(frames, from, along, across)
  local first, step, last = frames[from], nil, from
  for i = from + 1, #frames do
    local frame, before = frames[i], frames[i - 1]
    local by = frame[along] - before[along]
    if frame[across] ~= first[across] or frame.duration ~= first.duration or math.abs(by) ~= 1 or step and by ~= step then
      break
    end
    step, last = by, i
  end
  return last
end

---Frames as runs, as few as go on in one direction.
---@param frames onlr.editor.Frame[]
---@return { columns: string, rows: string, duration: number }[]
function model.write(frames)
  local runs, i = {}, 1
  while frames[i] do
    local first = frames[i]
    local across, down = reach(frames, i, "column", "row"), reach(frames, i, "row", "column")
    local last = math.max(across, down)
    local function text(name, long)
      return long and last > i and ("%d-%d"):format(first[name], frames[last][name]) or tostring(first[name])
    end
    runs[#runs + 1] = { columns = text("column", across >= down), rows = text("row", down > across), duration = first.duration }
    i = last + 1
  end
  return runs
end

---The seconds that frames take together.
---@param frames onlr.editor.Frame[]
---@return number
function model.time(frames)
  local time = 0
  for _, frame in ipairs(frames) do
    time = time + frame.duration
  end
  return time
end

---Puts frames after one of a list, or before all with 0.
---@param frames onlr.editor.Frame[]
---@param after integer
---@param new onlr.editor.Frame[]
---@return table<integer, true> chosen the new ones' places
function model.insert(frames, after, new)
  local chosen = {}
  for i, frame in ipairs(new) do
    table.insert(frames, after + i, format.copy(frame))
    chosen[after + i] = true
  end
  return chosen
end

---Takes the chosen frames away.
---@param frames onlr.editor.Frame[]
---@param chosen table<integer, true>
function model.remove(frames, chosen)
  for i = #frames, 1, -1 do
    if chosen[i] then
      table.remove(frames, i)
    end
  end
end

---Moves the chosen frames, in their order, to a place between two others.
---@param frames onlr.editor.Frame[]
---@param chosen table<integer, true>
---@param gap integer after which frame of the list as it is; 0 for its start
---@return table<integer, true> chosen where they are now
function model.move(frames, chosen, gap)
  local moved, before = {}, 0
  for i, frame in ipairs(frames) do
    if chosen[i] then
      moved[#moved + 1] = frame
      before = before + (i <= gap and 1 or 0)
    end
  end
  model.remove(frames, chosen)
  return model.insert(frames, gap - before, moved)
end

---Turns the order of the chosen frames round, in their places.
---@param frames onlr.editor.Frame[]
---@param chosen table<integer, true>
function model.reverse(frames, chosen)
  local places = {}
  for i in ipairs(frames) do
    places[#places + 1] = chosen[i] and i or nil
  end
  for i = 1, math.floor(#places / 2) do
    local a, b = places[i], places[#places + 1 - i]
    frames[a], frames[b] = frames[b], frames[a]
  end
end

-- The grid

---How many whole frames the grid cuts out of an image.
---@param grid table
---@param width number the image's
---@param height number
---@return integer columns
---@return integer rows
function model.cells(grid, width, height)
  local w, h, spacing = math.max(1, grid.frameWidth), math.max(1, grid.frameHeight), math.max(0, grid.spacing)
  return math.max(0, math.floor((width - grid.left + spacing) / (w + spacing))), math.max(0, math.floor((height - grid.top + spacing) / (h + spacing)))
end

---A frame's place in the image, as onlr.animation cuts it.
---@param grid table
---@param column integer
---@param row integer
---@return number x
---@return number y
---@return number width
---@return number height
function model.cell(grid, column, row)
  return grid.left + (column - 1) * (grid.frameWidth + grid.spacing), grid.top + (row - 1) * (grid.frameHeight + grid.spacing),
    grid.frameWidth, grid.frameHeight
end

---The column and row at a point of the image, or nil beside the frames.
---@param grid table
---@param columns integer
---@param rows integer
---@param x number
---@param y number
---@return integer? column
---@return integer? row
function model.cellAt(grid, columns, rows, x, y)
  local column = math.floor((x - grid.left) / math.max(1, grid.frameWidth + grid.spacing)) + 1
  local row = math.floor((y - grid.top) / math.max(1, grid.frameHeight + grid.spacing)) + 1
  if column >= 1 and column <= columns and row >= 1 and row <= rows then
    return column, row
  end
end

-- Animations

-- A name that no animation has, from one: walk, walk2, walk3.
local function freeName(sheet, name)
  local taken = {}
  for _, animation in ipairs(sheet.animations) do
    taken[animation.name] = true
  end
  local base, n = name, 2
  while taken[name] do
    name, n = base .. n, n + 1
  end
  return name
end

---Adds an animation, or a copy of one, after another; without a place, at the end.
---@param sheet onlr.editor.Sheet
---@param name string
---@param from integer? the animation to copy, after which the copy stands
---@return integer index
function model.add(sheet, name, from)
  local source = from and sheet.animations[from]
  local new = source and format.copy(source) or { loop = true, frames = {} }
  new.name = freeName(sheet, name)
  local at = source and from + 1 or #sheet.animations + 1
  table.insert(sheet.animations, at, new)
  return at
end

---Names an animation, also where it plays first.
---@param sheet onlr.editor.Sheet
---@param index integer
---@param name string
function model.rename(sheet, index, name)
  local animation = sheet.animations[index]
  if sheet.first == animation.name then
    sheet.first = name
  end
  animation.name = name
end

---Takes an animation away; when it plays first by its name, the list's first does then.
---@param sheet onlr.editor.Sheet
---@param index integer
function model.drop(sheet, index)
  if sheet.first == sheet.animations[index].name then
    sheet.first = ""
  end
  table.remove(sheet.animations, index)
end

---Which animation the game plays first: the one that first names, or the list's first.
---@param sheet onlr.editor.Sheet
---@return integer? index
function model.first(sheet)
  for i, animation in ipairs(sheet.animations) do
    if sheet.first ~= "" and animation.name == sheet.first then
      return i
    end
  end
  return sheet.first == "" and sheet.animations[1] and 1 or nil
end

---The names of the marks that a component's animations have, in the order of the alphabet.
---@param sheet onlr.editor.Sheet
---@return string[]
function model.marks(sheet)
  local names, seen = {}, {}
  for _, animation in ipairs(sheet.animations) do
    for _, mark in ipairs(animation.marks or {}) do
      if mark.name ~= "" and not seen[mark.name] then
        seen[mark.name] = true
        names[#names + 1] = mark.name
      end
    end
  end
  table.sort(names)
  return names
end

return model
