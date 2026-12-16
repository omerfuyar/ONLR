-- For the link's test (samples/link): in the preview, each loadEditor counts the components of this type that are still
-- alive, and reports the count as its error, which the preview's bounds carry (DESIGN 12.3). A view made again forgets its
-- old components, so the count stays 0 however often the file is sent. LuaJIT's compiled code may keep a value of the code that
-- it compiled, such as an old node, until it is flushed (DESIGN 12.3), which is not the preview's: so the count flushes it first.
---@class alive : onlr.Component
local Alive = {}

local alive = setmetatable({}, { __mode = "k" })

function Alive:loadEditor()
  jit.flush()
  collectgarbage("collect")
  collectgarbage("collect")
  local count = 0
  for _ in pairs(alive) do
    count = count + 1
  end
  alive[self] = true
  error(("%d alive"):format(count), 0)
end

return Alive
