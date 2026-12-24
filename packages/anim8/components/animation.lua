-- The component type anim8.animation: plays the frames of a sprite sheet on the node's onlr.sprite.
-- The sprite draws the image; the animation only chooses its part, the sprite's quad, each frame. So the sprite's
-- colour and origin, and the node's place, scale and turn, hold for every frame: a scale of -1 on x flips it.
local onlr = require("onlr")
local anim8 = require("anim8")

---Plays the frames of a sprite sheet on the node's onlr.sprite.
---@class anim8.animation : onlr.Component
---@field current string? the name of the animation that plays, or waiting at end frame
---@field private built table<string, anim8.Animation> anim8's animations, by their names
---@field private made table? a record of the properties of animations in this component
---@field private madeImage love.Image? a record of the onlr.sprite's image when the animations were made
---@field private _editor boolean? is in the node view or not
local Animation = {}

Animation.description = "Plays the frames of a sprite sheet on the node's onlr.sprite."

Animation.needs = { "onlr.sprite" }

---Grid used to cut the sprite's image into frames.
Animation.grid = onlr.property.group({
  frameWidth = onlr.property.integer(32, { min = 1, description = "Width of one frame in pixels" }),
  frameHeight = onlr.property.integer(32, { min = 1, description = "Height of one frame in pixels" }),
  left = onlr.property.integer(0, { min = 0, description = "Space between the image's left edge and the first frame" }),
  top = onlr.property.integer(0, { min = 0, description = "Space between the image's top edge and the first frame" }),
  border = onlr.property.integer(0, { min = 0, description = "Space between frames, horizontally and vertically" }),
}, { description = "Grid used to cut the sprite's image into frames." })

---Animations playing through the grid's frames one after another.
Animation.animations = onlr.property.list(onlr.property.group({
  name = onlr.property.string("idle", { required = true, description = "Animation name used when playing it" }),
  loop = onlr.property.bool(true,
    {
      description =
      "Animation goes back to start when it reaches the end. Without, animation stops on its last frame and functionally ends"
    }),
  frames = onlr.property.list(onlr.property.group({
      columns = onlr.property.string("", { required = true, description = "Single column or range (such as 3, 1-4, or 4-1)" }),
      rows = onlr.property.string("", { required = true, description = "Single row or range (such as 1, 1-3, or 3-1)" }),
      duration = onlr.property.number(0.1, { min = 0.001, description = "Seconds each frame is shown" }),
    }),
    {
      description = "Sequence of the grid's frames"
    }),
}), { description = "Animations playing through the grid's frames one after another." })
Animation.first = onlr.property.string("",
  { description = "Animation to play first; leave empty to play the first one in the list" })

-- A column or a row as anim8 takes it: a number, or a range such as "1-4".
local function interval(text)
  local trimmed = text:gsub("%s", "")
  return tonumber(trimmed) or trimmed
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

-- The image and the properties that the animations are made from.
local MADE_FROM = { "grid", "animations" }

-- Cuts the sprite's image into the grid, and makes each animation
function Animation:_make()
  local sprite = self.node.components.onlr.sprite --[[@as onlr.sprite]] -- always there: the type needs it
  local image = sprite.image
  if not image then
    error("anim8.animation: the sprite has no image to cut into frames", 0)
  end
  local w, h = image:getDimensions()
  local g = self.grid
  local grid = anim8.newGrid(g.frameWidth, g.frameHeight, w, h, g.left, g.top, g.border)
  local built = {}
  for _, a in ipairs(self.animations) do
    local name = a.name
    if built[name] then
      error(("anim8.animation: two animations are named %s"):format(name), 0)
    end
    if #a.frames == 0 then
      error(("anim8.animation %s: it has no frames"):format(name), 0)
    end
    local frames, durations = {}, {}
    for j, run in ipairs(a.frames) do
      if run.columns:gsub("%s", "") == "" or run.rows:gsub("%s", "") == "" then
        error(("anim8.animation %s: set columns and rows for frame %d"):format(name, j), 0)
      end
      local ok, got = pcall(grid.getFrames, grid, interval(run.columns), interval(run.rows))
      if not ok then
        error(("anim8.animation %s: %s"):format(name, tostring(got)), 0)
      end
      for _, frame in ipairs(got) do
        frames[#frames + 1] = frame
        durations[#frames] = run.duration
      end
    end
    local onLoop
    if not a.loop then
      onLoop = function(animation)
        animation:pauseAtEnd()
        -- the node view tells no node: it runs no script (DESIGN 6.5)
        if not self._editor then
          self.node:send("animationEnd", name)
        end
      end
    end
    built[name] = anim8.newAnimation(frames, durations, onLoop)
  end
  local old = self.built
  self.built = built
  -- kept once made, so a script's change that fails is tried again
  self.madeImage = image
  self.made = self.made or {}
  for _, name in ipairs(MADE_FROM) do
    self.made[name] = copy(self[name])
  end
  -- the one that played goes on at its frame, as it was; without it, the first plays from its start
  local was = old and old[self.current]
  local now = self.built[self.current]
  if was and now then
    now:gotoFrame(math.min(was.position, #now.frames))
    now.status = was.status
    self:_show()
    return
  end
  local first = self.first ~= "" and self.first or (self.animations[1] and self.animations[1].name)
  self.current = nil
  if first then
    self:play(first)
  end
end

-- Remakes the animations again when a script changed the sprite's image or a property since they were made.
function Animation:_fresh()
  local made = self.made
  if not made then
    return
  end
  if (self.node.components.onlr.sprite --[[@as onlr.sprite]]).image ~= self.madeImage then
    return self:_make()
  end
  for _, name in ipairs(MADE_FROM) do
    if not same(self[name], made[name]) then
      return self:_make()
    end
  end
end

function Animation:load()
  self.built, self.made, self.current = nil, nil, nil
  self:_make()
end

-- In the node view (DESIGN 6.5): the sprite shows the first frame of the animation that plays first, as the game starts with it,
-- and not the whole sheet. Without an image there is nothing to cut yet, and nothing is wrong.
function Animation:loadEditor()
  self._editor = true
  if (self.node.components.onlr.sprite --[[@as onlr.sprite]]).image then
    self:load()
  else
    self.built, self.made, self.current = {}, nil, nil
  end
end

-- In the node view, while its node is chosen (DESIGN 6.5): the animation plays, and one that does not loop starts again at its end.
function Animation:updateEditor(dt)
  local animation = self.built and self.built[self.current]
  if animation then
    if animation.status == "paused" then
      animation:gotoFrame(1)
      animation:resume()
    end
    self:update(dt)
  end
end

-- Copies the frame that anim8 shows into the sprite's quad.
function Animation:_show()
  local animation = self.built[self.current]
  local x, y, w, h = animation.frames[animation.position]:getViewport()
  local quad = (self.node.components.onlr.sprite --[[@as onlr.sprite]]).quad
  quad.x, quad.y, quad.width, quad.height = x, y, w, h
end

--- Plays an animation from its first frame.
---@param name string The name of the animation to play
---@param restart? boolean Whether to restart it if it is already playing
function Animation:play(name, restart)
  self:_fresh()
  local animation = self.built[name]
  if not animation then
    error(("anim8.animation: there is no animation %s"):format(tostring(name)), 2)
  end
  if name == self.current and not restart and animation.status == "playing" then
    return
  end
  self.current = name
  animation:gotoFrame(1)
  animation:resume()
  self:_show()
end

--- Stops the animation at its current frame.
function Animation:pause()
  self:_fresh()
  local animation = self.built[self.current]
  if animation then
    animation:pause()
  end
end

--- Goes on from the frame where pause stopped it.
function Animation:resume()
  self:_fresh()
  local animation = self.built[self.current]
  if animation then
    animation:resume()
  end
end

--- Whether there is an animation currently playing.
---@return boolean false if it is paused or stopped at its end
function Animation:isPlaying()
  self:_fresh()
  local animation = self.built[self.current]
  return animation ~= nil and animation.status == "playing"
end

--- Get an anim8 animation in the component.
---@param name? string The name of the animation to get, leave it empty to get the current one
---@return anim8.Animation? The animation, or nil if it doesn't exist
function Animation:get(name)
  self:_fresh()
  return self.built[name or self.current]
end

function Animation:update(dt)
  self:_fresh()
  local animation = self.built[self.current]
  if animation then
    animation:update(dt)
    self:_show()
  end
end

return Animation
