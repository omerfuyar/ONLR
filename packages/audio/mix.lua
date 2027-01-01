-- What the audio package's components share: the audio.mixer that runs, whose kinds' volumes the sources take, and the sources that play, of
-- which a kind may have one at a time (DESIGN 11.12).
---@class audio.mix
---@field mixer audio.mixer? the mixer that runs, or nil: a game without one plays each sound at its own volume
---@field playing table<audio.source, boolean> the sources with a sound that plays, fades out or is held
local mix = { playing = {} }

-- The package's own numbers by chance, so a game that seeds LÖVE's gets the same ones with sound as without.
mix.random = love.math.newRandomGenerator(os.time())

---A source starts to play: in a kind that plays one at a time, the others stop, each with its own fade, and so does what it played itself
---when it plays a new copy.
---@param source audio.source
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
