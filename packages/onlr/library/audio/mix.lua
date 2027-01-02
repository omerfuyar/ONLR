-- What the sound components share: the onlr.audio.mixer that runs, whose kinds' volumes the sources take, and the sources that play, of
-- which a kind may have one at a time (DESIGN 10.2).
---@class onlr.audio.mix
---@field mixer onlr.audio.mixer? the mixer that runs, or nil: a game without one plays each sound at its own volume
---@field playing table<onlr.audio.source, boolean> the sources with a sound that plays, fades out or is held
local mix = { playing = {} }

-- The sounds' own numbers by chance, so a game that seeds LÖVE's gets the same ones with sound as without.
mix.random = love.math.newRandomGenerator(os.time())

---The volume of a kind of sound in the mixer that runs: 1 for a sound of no kind, and in a game without a mixer.
---@param kind string
---@param who string who asks, for the error of a kind that the mixer lacks
---@return number
function mix.volumeOf(kind, who)
  local mixer = mix.mixer
  return kind ~= "" and mixer and mixer:_volumeOf(kind, who) or 1
end

---A source starts to play: in a kind that plays one at a time, the others stop, each with its own fade, and so does what it played itself
---when it plays a new copy.
---@param source onlr.audio.source
---@param new boolean?
function mix.begin(source, new)
  mix.playing[source] = true
  local mixer = mix.mixer
  if source.kind == "" or not mixer or not mixer:_isSingle(source.kind, source:_where()) then
    return
  end
  local others = {}
  for other in pairs(mix.playing) do
    if other.kind == source.kind and (new or other ~= source) then
      others[#others + 1] = other
    end
  end
  for _, other in ipairs(others) do
    other:stop()
  end
  mix.playing[source] = true
end

return mix
