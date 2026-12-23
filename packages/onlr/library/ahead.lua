-- Loading the files of a node file while the game runs, for onlr.tree.loadAhead (DESIGN 7.5). A thread decodes the images and the
-- sounds (decoder.lua), and each frame the main thread makes what is ready, for a short time, so the game goes on smoothly.
-- What is loaded is held until the node file is the root, is spawned, or its load is cancelled.

local data = require("onlr.library.data")

local ahead = {}

-- The seconds of a frame that the main thread spends on what is ready; one file at least, however long it takes.
local BUDGET = 0.003
-- What a file counts for in the progress beside its bytes, so a level of small files moves on too.
local EACH = 2000

---@class onlr.AheadFile
---@field kind "image"|"font"|"sound"|"shader"|"tileset"
---@field path string?
---@field option any
---@field weight number its part of the progress

---@class onlr.AheadJob
---@field path string the node file
---@field keys string[] what it holds
---@field files onlr.AheadFile[]
---@field decoding integer how many files the thread has yet to give
---@field main onlr.AheadFile[] the files that only the main thread loads, after the decoded ones, since a tileset needs its image
---@field nextMain integer
---@field work love.Channel?
---@field results love.Channel?
---@field total number
---@field done number
---@field ended boolean? it was used or cancelled, and holds nothing
---@field cancelled boolean?

---@type onlr.AheadJob[]
local jobs = {}
-- Stopped jobs that still have an item in flight on the decoder thread, drained so decoded assets are released promptly.
---@type onlr.AheadJob[]
local draining = {}

local function drain(job)
  while job.decoding > 0 and job.results do
    local result = job.results:pop()
    if not result then
      break
    end
    job.decoding = job.decoding - 1
    if result.decoded then
      result.decoded:release()
    end
  end
  if job.decoding == 0 then
    job.work, job.results = nil, nil
  end
end

local function drainStopped()
  for i = #draining, 1, -1 do
    local job = draining[i]
    drain(job)
    if job.decoding == 0 then
      table.remove(draining, i)
    end
  end
end

local function hold(job, kind, path, option, decoded)
  local ok, value, key = pcall(data.load, kind, path, option, decoded)
  if ok then
    data.hold(key)
    job.keys[#job.keys + 1] = key
    return value
  end
  -- a file that does not load is an error where it is used, as without loading ahead
end

-- Whether the thread can decode a file: a sound that streams is only opened, and LÖVE reads a picture's scale from a name
-- such as tree@2x.png, which its decoded pixels do not hold.
local function decodes(kind, path, option)
  if not love.thread then
    return false
  end
  return kind == "image" and not path:match("@[%d%.]+x%.%w+$") or kind == "sound" and not option
end

---Starts to load a node file's files, or gives the load of it that runs.
---@param path string
---@return onlr.AheadJob
function ahead.start(path)
  drainStopped()
  for _, job in ipairs(jobs) do
    if job.path == path then
      return job
    end
  end
  ---@type onlr.AheadJob
  local job = { path = path, keys = {}, files = {}, decoding = 0, main = {}, nextMain = 1, total = 0, done = 0 }
  -- the node files are read now, so one that is not there is an error of the call
  data.load("node", path)
  local seen, toDecode = {}, {}
  local function visit(kind, file, option)
    if kind == "node" then
      return hold(job, "node", file)
    end
    local name = ("%s:%s:%s"):format(kind, tostring(file), tostring(option))
    if seen[name] or file ~= nil and not data.exists(file) then
      return
    end
    seen[name] = true
    if kind == "tileset" then
      local ok, set = pcall(data.read, file)
      if ok and type(set) == "table" and type(set.image) == "string" then
        visit("image", set.image)
      end
    end
    local info = file and love.filesystem.getInfo(file)
    ---@type onlr.AheadFile
    local entry = { kind = kind, path = file, option = option, weight = EACH + (info and info.size or 0) }
    job.total = job.total + entry.weight
    job.files[#job.files + 1] = entry
    if decodes(kind, file, option) and not data.isLoaded(data.key(kind, file, option)) then
      toDecode[#toDecode + 1] = { index = #job.files, kind = kind, path = file }
    else
      job.main[#job.main + 1] = entry
    end
  end
  require("onlr.library.build").files(path, visit)
  if #toDecode > 0 then
    job.work, job.results = love.thread.newChannel(), love.thread.newChannel()
    for _, item in ipairs(toDecode) do
      job.work:push(item)
    end
    job.decoding = #toDecode
    love.thread.newThread("packages/onlr/library/decoder.lua"):start(job.work, job.results)
  end
  jobs[#jobs + 1] = job
  return job
end

---@param job onlr.AheadJob
---@return boolean
function ahead.ready(job)
  if job.cancelled then
    return false
  end
  return job.ended or job.decoding == 0 and job.nextMain > #job.main
end

---How much of a load is done, from 0 to 1, by the files' bytes.
---@param job onlr.AheadJob
---@return number
function ahead.progress(job)
  if ahead.ready(job) then
    return 1
  end
  return job.total > 0 and job.done / job.total or 0
end

-- Makes the next file of a job that can be made now; gives whether there was one.
local function step(job)
  local file, decoded
  if job.decoding > 0 then
    local result = job.results:pop()
    if not result then
      return false
    end
    job.decoding = job.decoding - 1
    file, decoded = job.files[result.index], result.decoded
  else
    file = job.main[job.nextMain]
    if not file then
      return false
    end
    job.nextMain = job.nextMain + 1
  end
  hold(job, file.kind, file.path, file.option, decoded)
  if decoded then
    -- its pixels or samples are LÖVE's own copy now, and can be large
    decoded:release()
  end
  job.done = job.done + file.weight
  return true
end

---Makes what is ready, a short time in each frame. The tree calls it when a frame ends.
function ahead.update()
  drainStopped()
  if #jobs == 0 then
    return
  end
  local start = love.timer.getTime()
  for _, job in ipairs(jobs) do
    while step(job) do
      if love.timer.getTime() - start > BUDGET then
        return
      end
    end
  end
end

---Ends a load: it lets go of its files, which stay while something else holds them, and the thread takes no more.
---@param job onlr.AheadJob
function ahead.stop(job)
  if job.ended then
    return
  end
  job.ended = true
  if job.work then
    local skipped = 0
    job.work:performAtomic(function(ch)
      skipped = ch:getCount()
      ch:clear()
    end)
    job.decoding = math.max(0, job.decoding - skipped)
  end
  drain(job)
  if job.decoding > 0 then
    draining[#draining + 1] = job
  end
  for _, key in ipairs(job.keys) do
    data.release(key)
  end
  for i, one in ipairs(jobs) do
    if one == job then
      table.remove(jobs, i)
      break
    end
  end
  drainStopped()
end

---Ends a load that the game does not need after all.
---@param job onlr.AheadJob
function ahead.cancel(job)
  if not job.ended then
    job.cancelled = true
    ahead.stop(job)
  end
end

---Ends the load of a node file whose nodes are made, which hold its files now.
---@param path string
function ahead.used(path)
  for _, job in ipairs(jobs) do
    if job.path == path then
      ahead.stop(job)
      return
    end
  end
end

return ahead
