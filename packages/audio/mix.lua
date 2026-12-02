-- What the audio package's components share: the audio.mixer that runs, whose kinds' volumes the sources take (DESIGN 11.12).
---@class audio.mix
---@field mixer audio.mixer? the mixer that runs, or nil: a game without one plays each sound at its own volume
local mix = {}

return mix
