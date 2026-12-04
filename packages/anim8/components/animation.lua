-- The component type anim8.animation: plays the frames of a sprite sheet on the node's onlr.sprite.
-- The sprite draws the image; the animation only chooses its part, the sprite's quad, each frame. So the sprite's
-- colour and origin, and the node's place, scale and turn, hold for every frame: a scale of -1 on x flips it.
local onlr = require("onlr")
local anim8 = require("anim8")

---Plays the frames of a sprite sheet on the node's onlr.sprite.
---@class anim8.animation : onlr.Component
---@field current string? the name of the animation that plays, or that stopped at its end
---@field private built table<string, anim8.Animation> anim8's animations, by their names
---@field private made table? the properties that the animations were made from, to tell whether a script changed one
---@field private madeImage love.Image? the sprite's image that they were made from
---@field private _editor boolean? it is in the node view, which tells no node
local Animation = {}

Animation.needs = { "onlr.sprite" }

---The grid: how the sprite's image is cut into frames, as anim8.newGrid takes it.
Animation.frameWidth = onlr.property.integer(32, { min = 1, heading = "Grid" })
Animation.frameHeight = onlr.property.integer(32, { min = 1 })
Animation.left = onlr.property.integer(0, { min = 0, description = "Where the first frame starts, from the image's left" })
Animation.top = onlr.property.integer(0, { min = 0, description = "Where the first frame starts, from the image's top" })
Animation.border = onlr.property.integer(0, { min = 0, description = "The space between frames" })

---The animations: each plays its runs of the grid's frames one after another. A run takes the frames of its columns and rows,
---in rows, as anim8's grid does, each for its duration.
Animation.animations = onlr.property.list(onlr.property.group({
  name = onlr.property.string("idle"),
  loop = onlr.property.bool(true, { description = "It starts again at its end. Without, it stops on its last frame and its node is told animationEnd(name)" }),
  frames = onlr.property.list(onlr.property.group({
    columns = onlr.property.string("1-4", { description = "A column, or a range of them: 3, 1-4, or 4-1 backwards" }),
    rows = onlr.property.string("1", { description = "A row, or a range of them" }),
    duration = onlr.property.number(0.1, { min = 0.001, description = "The seconds that each of these frames shows" }),
  }), { description = "Runs of the grid's frames, played one after another: a run of its own holds a frame longer, or goes on in another row" }),
}), { heading = "Animations" })
Animation.first = onlr.property.string("", { description = "The animation that plays first: the first of the list when empty" })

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
local MADE_FROM = { "frameWidth", "frameHeight", "left", "top", "border", "animations" }

-- Cuts the sprite's image into the grid, and makes each animation, the one that played going on at its frame.
function Animation:_make()
  local sprite = self.node.components.onlr.sprite --[[@as onlr.sprite]] -- always there: the type needs it
  local image = sprite.image
  if not image then
    error("anim8.animation: the sprite has no image to cut into frames", 0)
  end
  local w, h = image:getDimensions()
  local grid = anim8.newGrid(self.frameWidth, self.frameHeight, w, h, self.left, self.top, self.border)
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
    for _, run in ipairs(a.frames) do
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

-- Makes the animations again when a script changed the sprite's image or a property since they were made (DESIGN 11.5).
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

-- Not called by the engine: scripts call it. Plays an animation from its first frame.
-- The one that plays already goes on, unless restart is true, so a script may call play each frame.
---@param name string
---@param restart? boolean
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

--- Stops the animation on its frame, and resume goes on from there.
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

-- Whether the current animation plays: false when it is paused, or stopped at its end.
---@return boolean
function Animation:isPlaying()
  self:_fresh()
  local animation = self.built[self.current]
  return animation ~= nil and animation.status == "playing"
end

-- anim8's animation, by its name, or the current one: for what the component does not do, such as its frame or its timer.
---@param name? string
---@return anim8.Animation?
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
