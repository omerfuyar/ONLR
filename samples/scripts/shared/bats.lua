-- A function of the project's that ira-scripts/spawner.lua calls, and which fails.
local bats = {}

---@param path string
function bats.spawn(path)
  error(path .. " holds no bat")
end

return bats
