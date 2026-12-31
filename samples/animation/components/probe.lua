-- Keeps the names of the animations that its node is told ended, and the marks that it is told, for the test.
---@class probe : onlr.Component
---@field answer fun(name: string, mark: string)? what a mark calls
local Probe = {}

function Probe:load()
  self.ended, self.marks = {}, {}
end

function Probe:animationEnd(name)
  self.ended[#self.ended + 1] = name
end

function Probe:animationMark(name, mark)
  self.marks[#self.marks + 1] = name .. " " .. mark
  if self.answer then
    self.answer(name, mark)
  end
end

return Probe
