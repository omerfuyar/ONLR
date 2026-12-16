-- The editor's paths (DESIGN 13.1): a path written in one way, with / between its folders on every system, so two ways to write one file
-- give one path. A whole path is the core's ecs.path.full; a relative one starts at the folder that the editor was started in, as a path
-- on the command line or in a dialog does, not at the executable's folder, where fs and ecs.path.full start it.

local ecs = require("ecs")
local fs = require("fs")

local paths = {}

---Whether a path starts at a root: / on Linux, or a drive's letter on Windows, such as C:/.
---@param path string with / between its folders
---@return boolean
local function rooted(path)
  return path:match("^/") ~= nil or path:match("^%a:/") ~= nil
end

---A path with / between its folders, also where it has Windows's \, and without the . and .. that it passes through; a whole path is
---ecs.path.full's, without a / at its end, and a relative one stays relative, keeping the .. at its start that it cannot pass.
---@param path string
---@return string
function paths.normal(path)
  path = tostring(path):gsub("\\", "/")
  if rooted(path) then
    local full = ecs.path.full(path)
    return #full > 1 and not full:match("^%a:/$") and (full:gsub("/$", "")) or full
  end
  local parts = {}
  for part in path:gmatch("[^/]+") do
    if part == ".." and #parts > 0 and parts[#parts] ~= ".." then
      parts[#parts] = nil
    elseif part ~= "." then
      parts[#parts + 1] = part
    end
  end
  return table.concat(parts, "/")
end

---A path made whole: a relative one from the folder that the editor was started in, fs.currentFolder; it ends with / only when it
---ended with a separator, as ecs.path.full keeps it.
---@param path string
---@return string
function paths.whole(path)
  path = tostring(path):gsub("\\", "/")
  if not rooted(path) then
    path = (fs.currentFolder() or "") .. path
  end
  return ecs.path.full(path)
end

return paths
