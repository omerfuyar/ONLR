-- The component type onlr.animation: plays the frames of a sprite sheet on the node's onlr.sprite (DESIGN 10.3).
-- The sprite draws the image; the animation only chooses its part, the sprite's quad, each frame. So the sprite's
-- colour and origin, and the node's place, scale and turn, hold for every frame: a scale of -1 on x flips it.
-- An Aseprite file brings its frames, their times and its tags as the animations (DESIGN 6.9); the component adds their marks and loop.
local onlr = require("onlr")
local data = require("onlr.library.data")
local aseprite = require("onlr.library.aseprite")

---An animation as it plays: the frames that its runs cut out of the image.
---@class onlr.animation.Reel
---@field name string
---@field loop boolean
---@field frames { x: number, y: number, mark: string? }[]
---@field ends number[] the time at which each frame ends, in seconds from the animation's start

---Plays the frames of a sprite sheet on the node's onlr.sprite.
---@class onlr.animation : onlr.Component
---@field grid { frameWidth: integer, frameHeight: integer, left: integer, top: integer, spacing: integer }
---@field animations { name: string, loop: boolean, frames: { columns: string, rows: string, duration: number }[], marks: { frame: integer, name: string }[] }[]
---@field first string
---@field followStates boolean
---@field current string? the name of the animation that plays, or stopped at its end
---@field private reels table<string, onlr.animation.Reel> the animations, by their names
---@field private frame integer the frame of the current one that shows, from 1
---@field private time number the seconds since its start, or since it last came round
---@field private playing boolean
---@field private told integer? the frame whose mark was told last, nil when the animation starts
---@field private made table? a copy of the properties that the reels were made of
---@field private madeImage love.Image? and the sprite's image then
---@field private cut { frameWidth: integer, frameHeight: integer, left: integer, top: integer, spacing: integer } the grid that cut the reels
---@field private editor boolean? it is in the node view
local Animation = {}

Animation.description = "Plays the frames of a sprite sheet on the node's onlr.sprite."

Animation.needs = { "onlr.sprite" }

---Grid used to cut the sprite's image into frames.
Animation.grid = onlr.property.group({
  frameWidth = onlr.property.integer(32, { min = 1, description = "Width of one frame in pixels" }),
  frameHeight = onlr.property.integer(32, { min = 1, description = "Height of one frame in pixels" }),
  left = onlr.property.integer(0, { min = 0, description = "Space between the image's left edge and the first frame" }),
  top = onlr.property.integer(0, { min = 0, description = "Space between the image's top edge and the first frame" }),
  spacing = onlr.property.integer(0, { min = 0, description = "Space between two frames, horizontally and vertically" }),
}, { description = "Grid used to cut the sprite's image into frames; an Aseprite file brings its own." })

---Animations playing through the grid's frames one after another.
Animation.animations = onlr.property.list(onlr.property.group({
  name = onlr.property.string("idle", { required = true, description = "Animation name used when playing it" }),
  loop = onlr.property.bool(true, {
    description = "Start again at the end; turn off to stop at the last frame",
  }),
  frames = onlr.property.list(onlr.property.group({
    columns = onlr.property.string("", { required = true, description = "Single column or range (such as 3, 1-4, or 4-1)" }),
    rows = onlr.property.string("", { required = true, description = "Single row or range (such as 1, 1-3, or 3-1)" }),
    duration = onlr.property.number(0.1, { min = 0.001, description = "Seconds each frame is shown" }),
  }), { description = "Sequence of the grid's frames; an animation named as a tag of an Aseprite file has the tag's frames instead" }),
  marks = onlr.property.list(onlr.property.group({
    frame = onlr.property.integer(1, { min = 1, description = "Number of the frame in this animation, counted from 1" }),
    name = onlr.property.string("", { required = true, description = "Name sent to the node when the frame shows, such as hit" }),
  }), { description = "Names sent to the node when a frame shows" }),
}), { description = "Animations playing through the grid's frames one after another. Each tag of an Aseprite file is one without being listed." })
Animation.first = onlr.property.string("",
  { description = "Animation to play first; leave empty to play the first one in the list" })
---Plays the animation named as each state that the node's state machine enters.
Animation.followStates = onlr.property.bool(false,
  { description = "Play the animation named as each state that the node's state machine enters" })

-- What the component is, for its errors.
---@param self onlr.animation
---@return string
local function where(self)
  return "onlr.animation on " .. self.node.name
end

-- A copy of a property's value, to tell later whether a script changed it.
local function copy(value)
  if type(value) ~= "table" then
    return value
  end
  local result = {}
  for k, v in pairs(value) do
    result[k] = copy(v)
  end
  return result
end

-- Whether a value is as its copy: it makes no garbage, as it runs each frame.
local function same(value, kept)
  if type(value) ~= "table" or type(kept) ~= "table" then
    return value == kept
  end
  for k, v in pairs(value) do
    if not same(v, kept[k]) then
      return false
    end
  end
  for k in pairs(kept) do
    if value[k] == nil then
      return false
    end
  end
  return true
end

-- The first and the last number of a column's or a row's text, such as "3", "1-4" or "4-1", and the step between them; nil for another text.
---@param text string
---@return integer? from
---@return integer to
---@return integer step
local function range(text)
  text = text:gsub("%s", "")
  local from, to = text:match("^(%d+)%-(%d+)$")
  local first = tonumber(from or text:match("^%d+$")) --[[@as integer?]]
  local last = (tonumber(to) or first) --[[@as integer]]
  return first, last, first and last < first and -1 or 1
end

-- Adds the frames of a run to a reel: row by row, each from its first column to its last.
---@param reel onlr.animation.Reel
---@param run { columns: string, rows: string, duration: number }
---@param grid { frameWidth: integer, frameHeight: integer, left: integer, top: integer, spacing: integer }
---@param columns integer how many the image has
---@param rows integer
---@return string? wrong why it cannot
local function addRun(reel, run, grid, columns, rows)
  if run.columns:match("^%s*$") or run.rows:match("^%s*$") then
    return "set its columns and rows"
  elseif not (run.duration > 0) then
    return "its duration must be above 0"
  end
  local left, right, along = range(run.columns)
  local top, bottom, down = range(run.rows)
  if not left or not top then
    return ("%q is no column or row: write one, such as 3, or a range, such as 1-4"):format(left and run.rows or run.columns)
  elseif math.min(left, right, top, bottom) < 1 or math.max(left, right) > columns or math.max(top, bottom) > rows then
    return ("the image has frames up to column %d and row %d, not columns %s, rows %s"):format(columns, rows, run.columns, run.rows)
  end
  for row = top, bottom, down do
    for column = left, right, along do
      local n = #reel.frames + 1
      reel.frames[n] = {
        x = grid.left + (column - 1) * (grid.frameWidth + grid.spacing), y = grid.top + (row - 1) * (grid.frameHeight + grid.spacing),
      }
      reel.ends[n] = (reel.ends[n - 1] or 0) + run.duration
    end
  end
end

-- Gives a reel's frames their marks. One past its end waits for the frame, as when a drawing got shorter.
---@param reel onlr.animation.Reel
---@param marks { frame: integer, name: string }[]?
local function addMarks(reel, marks)
  for _, mark in ipairs(marks or {}) do
    local frame = mark.name ~= "" and reel.frames[mark.frame]
    if frame then
      frame.mark = mark.name
    end
  end
end

-- The reels of an Aseprite file, one for each tag, which loops unless an animation of the tag's name does not.
---@param self onlr.animation
---@param drawing onlr.Drawing
---@param grid table
---@return table<string, onlr.animation.Reel> reels
---@return string first the first tag's
local function ofDrawing(self, drawing, grid)
  local kept, reels = {}, {}
  for _, animation in ipairs(self.animations) do
    kept[animation.name] = animation
  end
  for _, tag in ipairs(drawing.tags) do
    if reels[tag.name] then
      error(("%s: two tags of its image are named %s"):format(where(self), tag.name), 0)
    end
    local animation = kept[tag.name]
    local reel = { name = tag.name, loop = not animation or animation.loop, frames = {}, ends = {} }
    for i, frame in ipairs(tag.frames) do
      local column, row = aseprite.cell(drawing, frame)
      reel.frames[i] = { x = (column - 1) * (grid.frameWidth + grid.spacing), y = (row - 1) * (grid.frameHeight + grid.spacing) }
      reel.ends[i] = (reel.ends[i - 1] or 0) + drawing.times[frame]
    end
    addMarks(reel, animation and animation.marks)
    reels[tag.name] = reel
  end
  return reels, drawing.tags[1].name
end

-- The reels of a sheet, whose frames the component's grid cuts.
---@param self onlr.animation
---@param image love.Image
---@return table<string, onlr.animation.Reel> reels
---@return string? first the list's first
local function ofSheet(self, image)
  local grid = self.grid
  if grid.frameWidth < 1 or grid.frameHeight < 1 then
    error(where(self) .. ": a frame is at least 1 pixel wide and high", 0)
  end
  local width, height = image:getDimensions()
  local columns = math.floor((width - grid.left + grid.spacing) / (grid.frameWidth + grid.spacing))
  local rows = math.floor((height - grid.top + grid.spacing) / (grid.frameHeight + grid.spacing))
  local reels = {} ---@type table<string, onlr.animation.Reel>
  for _, animation in ipairs(self.animations) do
    local name = animation.name
    if reels[name] then
      error(("%s: two animations are named %s"):format(where(self), name), 0)
    end
    -- one without frames yet, as the editor makes a new one, stops no other; play refuses it
    local reel = { name = name, loop = animation.loop, frames = {}, ends = {} }
    for i, run in ipairs(animation.frames) do
      local wrong = addRun(reel, run, grid, columns, rows)
      if wrong then
        error(("%s, animation %s, frames %d: %s"):format(where(self), name, i, wrong), 0)
      end
    end
    addMarks(reel, animation.marks)
    reels[name] = reel
  end
  return reels, self.animations[1] and self.animations[1].name
end

-- The properties that the reels are made of.
local MADE_OF = { "grid", "animations" }

-- Cuts the sprite's image into the grid, and makes each animation's reel.
function Animation:_make()
  local image = (self.node.components.onlr.sprite --[[@as onlr.sprite]]).image
  if not image then
    error(where(self) .. ": the sprite has no image to cut into frames", 0)
  end
  local drawing = data.drawings[image]
  local grid = drawing and { frameWidth = drawing.width, frameHeight = drawing.height, left = 0, top = 0, spacing = drawing.spacing } or self.grid
  local reels, top
  if drawing then
    reels, top = ofDrawing(self, drawing, grid)
  else
    reels, top = ofSheet(self, image)
  end
  self.cut = grid
  self.reels = reels
  -- kept once made, so a script's change that fails is tried again
  self.madeImage, self.made = image, {}
  for _, name in ipairs(MADE_OF) do
    self.made[name] = copy(self[name])
  end
  -- the one that played goes on at its frame; without it, the first plays from its start
  local now = self.current and reels[self.current]
  if now and now.frames[1] then
    self.frame = math.min(self.frame, #now.frames)
    self.time = now.ends[self.frame - 1] or 0
    self:_show()
    return
  end
  local first = self.first ~= "" and self.first or top
  self.current = nil
  if first and not (self.editor and reels[first] and not reels[first].frames[1]) then
    self:play(first)
  end
end

-- Makes the reels again when a script changed the sprite's image or a property since they were made.
function Animation:_fresh()
  local made = self.made
  if not made then
    return
  end
  if (self.node.components.onlr.sprite --[[@as onlr.sprite]]).image ~= self.madeImage then
    return self:_make()
  end
  for _, name in ipairs(MADE_OF) do
    if not same(self[name], made[name]) then
      return self:_make()
    end
  end
end

-- The reel that plays, or that stopped; nil without one.
---@return onlr.animation.Reel?
function Animation:_reel()
  self:_fresh()
  return self.current and self.reels[self.current] or nil
end

function Animation:load()
  self.reels, self.made, self.current = {}, nil, nil
  self:_make()
end

-- In the node view (DESIGN 6.5): the sprite shows the first frame of the animation that plays first, as the game starts with it,
-- and not the whole sheet. Without an image there is nothing to cut yet, and nothing is wrong.
function Animation:loadEditor()
  self.editor = true
  if (self.node.components.onlr.sprite --[[@as onlr.sprite]]).image then
    self:load()
  else
    self.reels, self.made, self.current = {}, nil, nil
  end
end

-- In the node view, while its node is chosen (DESIGN 6.5): the animation plays, and one that does not loop starts again at its end.
function Animation:updateEditor(dt)
  if self.current then
    if not self.playing then
      self.frame, self.time, self.playing = 1, 0, true
    end
    self:update(dt)
  end
end

-- Gives the sprite's quad the place of the frame that shows.
function Animation:_show()
  local frame = self.reels[self.current].frames[self.frame]
  local quad = (self.node.components.onlr.sprite --[[@as onlr.sprite]]).quad
  quad.x, quad.y, quad.width, quad.height = frame.x, frame.y, self.cut.frameWidth, self.cut.frameHeight
end

---Plays an animation from its first frame. The one that plays already goes on.
---@param name string the animation's name
---@param restart? boolean start it again when it plays already
function Animation:play(name, restart)
  self:_fresh()
  local reel = self.reels[name]
  if not reel or not reel.frames[1] then
    error((reel and "%s: the animation %s has no frames" or "%s: there is no animation %s"):format(where(self), tostring(name)), 2)
  end
  if name == self.current and self.playing and not restart then
    return
  end
  self.current, self.frame, self.time, self.playing, self.told = name, 1, 0, true, nil
  self:_show()
end

---Stops the animation at its current frame.
function Animation:pause()
  self:_fresh()
  self.playing = false
end

---Goes on from the frame where pause stopped it. One that stopped at its end stays there.
function Animation:resume()
  local reel = self:_reel()
  self.playing = reel ~= nil and (reel.loop or self.time < reel.ends[#reel.frames])
end

---Whether an animation plays now: not when it is paused, or stopped at its end.
---@return boolean
function Animation:isPlaying()
  return self:_reel() ~= nil and self.playing
end

---The number of the frame that shows, from 1, or nil without an animation.
---@return integer?
function Animation:getFrame()
  return self:_reel() and self.frame or nil
end

---Goes to a frame of the animation, such as to keep the step of a walk when the player turns.
---@param frame integer from 1
function Animation:setFrame(frame)
  local reel = self:_reel()
  if not reel or not reel.frames[frame] then
    error(("%s: %s has no frame %s"):format(where(self), reel and "the animation " .. reel.name or "no animation plays, which", tostring(frame)), 2)
  end
  self.frame, self.time, self.told = frame, reel.ends[frame - 1] or 0, nil
  self:_show()
end

-- Tells the node the marks of the frames that an update came to, also of those that a long one went past, each once, and then the end of an
-- animation that does not loop. An animation that the node plays in answer has marks of its own, so the rest of this one's are not told.
---@param reel onlr.animation.Reel
---@param from integer the frame that showed before the update
---@param rounds integer how many times the update came to the animation's end
function Animation:_tell(reel, from, rounds)
  local count = #reel.frames
  local ended = rounds > 0 and not reel.loop
  local last = ended and count or rounds * count + self.frame
  -- from's own mark is told when the animation starts there, or a script went to it
  for i = self.told == from and from + 1 or from, math.min(last, from + count) do
    local at = (i - 1) % count + 1
    self.told = at
    if reel.frames[at].mark then
      self.node:send("animationMark", reel.name, reel.frames[at].mark)
      if self.current ~= reel.name or self.told ~= at then
        return
      end
    end
  end
  self.told = self.frame
  if ended then
    self.node:send("animationEnd", reel.name)
  end
end

function Animation:update(dt)
  local reel = self:_reel()
  if not reel or not self.playing then
    return
  end
  local from, count = self.frame, #reel.frames
  local whole = reel.ends[count]
  self.time = self.time + dt
  local rounds = math.floor(self.time / whole)
  if rounds > 0 and not reel.loop then
    self.frame, self.time, self.playing = count, whole, false
  else
    self.time = self.time - rounds * whole
    self.frame = rounds > 0 and 1 or from
    while self.frame < count and self.time >= reel.ends[self.frame] do
      self.frame = self.frame + 1
    end
  end
  self:_show()
  -- the node view tells no node: it runs no script (DESIGN 6.5)
  if not self.editor then
    self:_tell(reel, from, rounds)
  end
end

-- The node's state machine entered a state (DESIGN 10.4): the animation of its name plays, and a state without one changes nothing.
function Animation:stateChanged(_, _, to)
  if self.followStates then
    self:_fresh()
    if self.reels[to] and self.reels[to].frames[1] then
      self:play(to)
    end
  end
end

return Animation
