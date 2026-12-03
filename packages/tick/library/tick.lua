--
-- tick
--
-- Copyright (c) 2015 rxi
--
-- This library is free software; you can redistribute it and/or modify it
-- under the terms of the MIT license. See LICENSE for details.
--

local tick = { _version = "0.1.1" }
tick.__index = tick


local iscallable = function(x)
  if type(x) == "function" then return true end
  local mt = getmetatable(x)
  return mt and mt.__call ~= nil
end

local noop = function()
end


local event = {}
event.__index = event

function event.new(parent, fn, delay, recur, err)
  err = err or 0
  -- Create and return event
  return setmetatable({
    parent  = parent,
    delay   = delay,
    timer   = delay + err,
    fn      = fn,
    recur   = recur,
  }, event)
end


function event:after(fn, delay)
  -- Error check
  if self.recur then
    error("cannot chain a recurring event")
  end
  -- Chain event
  local oldfn = self.fn
  local e = event.new(self.parent, fn, delay, false)
  self.fn = function()
    oldfn()
    e.timer = e.timer + self.parent.err
    self.parent:add(e)
  end
  return e
end


function event:stop()
  tick.remove(self.parent, self)
end



function tick.group()
  return setmetatable({ err = 0 }, tick)
end


function tick:add(e)
  self[e] = true
  table.insert(self, e)
  return e
end


function tick:remove(e)
  -- ONLR: while update walks the events, one that stops is only marked, and the walk takes it out after it: taking it out
  -- now, by moving the last event into its place, would call an event twice or skip one
  if self._walking then
    local ev = type(e) == "number" and self[e] or e
    if ev and self[ev] and not ev._stopped then
      ev._stopped = true
      self[ev] = nil
      return ev
    end
    return nil
  end
  if type(e) == "number" then
    -- Remove and return event
    local idx = e
    e = self[idx]
    self[e] = nil
    self[idx] = self[#self]
    table.remove(self)
    return e
  end
  self[e] = false
  for i, v in ipairs(self) do
    if v == e then
      return self:remove(i)
    end
  end
end


-- ONLR: added. Stops every event, as event:stop does each: safe in an event's own function.
function tick:stop()
  for i = #self, 1, -1 do
    local e = self[i]
    if e and not e._stopped then
      self:remove(e)
    end
  end
end


-- ONLR: added. The events that wait.
function tick:count()
  local n = 0
  for i = 1, #self do
    if not self[i]._stopped then n = n + 1 end
  end
  return n
end


function tick:update(dt)
  self._walking = true -- ONLR: an event that stops during the walk is taken out after it (tick:remove)
  for i = #self, 1, -1 do
    local e = self[i]
    e.timer = e.timer - dt
    while e.timer <= 0 and not e._stopped do -- ONLR: was while e.timer <= 0, which went on with a stopped event
      if e.recur then
        e.timer = e.timer + e.delay
      else
        self:remove(e) -- ONLR: was self:remove(i), which the walk now takes out after it
      end
      self.err = e.timer
      e.fn()
      if not e.recur then
        break
      end
    end
  end
  self.err = 0
  -- ONLR: the walk is over: the events that stopped during it are taken out, and the others keep their order
  self._walking = nil
  local n = 0
  for i = 1, #self do
    local e = self[i]
    if not e._stopped then
      n = n + 1
      self[n] = e
    end
  end
  for i = #self, n + 1, -1 do
    self[i] = nil
  end
end


function tick:event(fn, delay, recur)
  delay = tonumber(delay)
  -- Error check
  if not iscallable(fn) then
    error("expected `fn` to be callable")
  end
  if type(delay) ~= "number" then
    error("expected `delay` to be a number")
  end
  if delay < 0 then
    error("expected `delay` of zero or greater")
  end
  -- If, factoring in the timing error, the event should happen *now* the
  -- function is immediately called and the error is temporarily carried
  -- through. This assures nested events with delays shorter than the update()
  -- delta-time do not accumulate error; several nested events with very small
  -- delays may end up being called on the same frame. A dummy event is created
  -- and returned so :after() still functions correctly.
  local d = delay + self.err
  if d < 0 then
    local err = self.err
    self.err = d
    fn()
    self.err = err
    return self:add(event.new(self, noop, delay, recur, self.err))
  end
  -- Create, add and return a normal event
  return self:add(event.new(self, fn, delay, recur, self.err))
end


function tick:delay(fn, delay)
  return self:event(fn, delay, false)
end


function tick:recur(fn, delay)
  return self:event(fn, delay, true)
end


local group = tick.group()

local bound = {
  update  = function(...) return tick.update(group, ...) end,
  delay   = function(...) return tick.delay (group, ...) end,
  recur   = function(...) return tick.recur (group, ...) end,
  remove  = function(...) return tick.remove(group, ...) end,
}
setmetatable(bound, tick)

return bound
