-- The component type onlr.audio.mixer: the volumes of the game's kinds of sound, such as music and effects. A source names its
-- kind, and plays at its own volume times its kind's. A game has one mixer, on its top node, so the volumes outlive the
-- levels, and an options menu changes them in one place (DESIGN 10.2).
local onlr = require("onlr")
local mix = require("onlr.library.audio.mix")

---Master volume and named sound categories such as music and sfx.
---@class onlr.audio.mixer : onlr.Component
---@field master number
---@field kinds {name: string, volume: number, single: boolean}[]
---@field private applied number? the master volume last given to LÖVE
local Mixer = {}

Mixer.description = "Master volume and named sound categories (such as music or sfx)."
Mixer.editorIcon = "onlr.sound"

Mixer.master = onlr.property.number(1, { min = 0, max = 1, description = "Master volume for all sounds" })
Mixer.kinds = onlr.property.list(onlr.property.group({
  name = onlr.property.string("music", { description = "Category name, which sounds name as their Kind" }),
  volume = onlr.property.number(1, { min = 0, max = 1, description = "Volume multiplier for this category" }),
  single = onlr.property.bool(false, { description = "One at a time: a sound of this category that starts stops the one before, such as the next song" }),
}), { description = "Named sound categories and their volume multipliers" })

function Mixer:enable()
  local running = mix.mixer
  if running and running ~= self and not running.node:isDestroyed() and running:isEnabled() then
    error("onlr.audio.mixer: a game has one mixer, and " .. running.node.name .. " has it", 0)
  end
  local seen = {}
  for _, kind in ipairs(self.kinds) do
    if seen[kind.name] then
      error(("onlr.audio.mixer on %s: two kinds are named %s"):format(self.node.name, kind.name), 0)
    end
    seen[kind.name] = true
  end
  mix.mixer = self
  self.applied = self.master
  love.audio.setVolume(self.master)
end

-- Gives LÖVE the master volume that a script or a tween changed.
function Mixer:update()
  if mix.mixer == self and self.applied ~= self.master then
    self.applied = self.master
    love.audio.setVolume(self.master)
  end
end

function Mixer:disable()
  if mix.mixer == self then
    mix.mixer = nil
    love.audio.setVolume(1)
  end
end

-- The kind of that name, or an error that names who asked.
local function kindOf(self, name, who)
  for _, kind in ipairs(self.kinds) do
    if kind.name == name then
      return kind
    end
  end
  error(("%s: the onlr.audio.mixer on %s has no kind %s"):format(who, self.node.name, tostring(name)), 0)
end

-- Not called by the engine: scripts call these.

---The volume of a kind of sound, from 0 to 1.
---@param name string
---@return number
function Mixer:getVolume(name)
  return kindOf(self, name, "getVolume").volume
end

---Sets the volume of a kind of sound, from 0 to 1. Its sounds take it in the next frame.
---@param name string
---@param volume number
function Mixer:setVolume(name, volume)
  kindOf(self, name, "setVolume").volume = volume
end

-- For the sounds: the volume of a kind. Without the kind, an error that names who plays one.
---@param name string
---@param who string
---@return number
function Mixer:_volumeOf(name, who)
  return kindOf(self, name, who).volume
end

-- For onlr.audio.source: whether a kind plays one sound at a time.
---@param name string
---@param who string
---@return boolean
function Mixer:_isSingle(name, who)
  return kindOf(self, name, who).single == true
end

return Mixer
