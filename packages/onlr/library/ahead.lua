-- Loading the files and detached nodes of a node file while the game runs, for onlr.tree.loadAhead (DESIGN 7.5). A thread decodes
-- the images and the sounds (decoder.lua), and each frame the main thread makes what is ready and then builds the detached nodes,
-- for a short time, so the game goes on smoothly. What is loaded is held until the node file is the root, is spawned, or its load is cancelled.

local data = require("onlr.library.data")

local ahead = {}

-- The seconds of a frame that the main thread spends on what is ready; one file or batch at least, however long it takes.
local BUDGET = 0.003
-- What a file counts for in the progress beside its bytes, so a level of small files moves on too.
local EACH = 2000
-- What each node of the file counts for in the progress beside the files' weights.
local NODE_WEIGHT = 500

---@class onlr.AheadFile
---@field kind "image"|"font"|"sound"|"shader"|"tileset"
---@field path string?
---@field option any
---@field weight number its part of the progress

---@class onlr.AheadJob
---@field path string the node file
---@field keys string[] what it holds
---@field heldKeys table<string, true> keys held by this job
---@field fresh table<string, true> keys newly loaded by this job, dropped on cancel if nothing else holds them
---@field files onlr.AheadFile[]
---@field decoding integer how many files the thread has yet to give
---@field main onlr.AheadFile[] the files that only the main thread loads, after the decoded ones, since a tileset needs its image
---@field nextMain integer
---@field work love.Channel?
---@field results love.Channel?
---@field nodeCount integer expected number of nodes in the file
---@field nodesTotal number total progress weight for building nodes
---@field filesDone number progress weight completed for files
---@field nodesDone number progress weight completed for nodes
---@field total number
---@field done number
---@field builder onlr.BuildJob? incremental node builder once files are loaded
---@field built onlr.Node? detached prebuilt root waiting for loadRoot or spawn
---@field buildDone boolean? whether incremental node building finished (or failed cleanly)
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

local function hold(job, kind, path, option, decoded, drawing)
  local expectedKey = data.key(kind, path, option)
  local existed = data.isLoaded(expectedKey)
  local ok, value, key = pcall(data.load, kind, path, option, decoded, drawing)
  if ok then
    data.hold(key)
    job.keys[#job.keys + 1] = key
    job.heldKeys[key] = true
    if not existed then
      job.fresh[key] = true
    end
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
  local job = {
    path = path, keys = {}, heldKeys = {}, fresh = {}, files = {}, decoding = 0, main = {}, nextMain = 1,
    nodeCount = 1, nodesTotal = NODE_WEIGHT, filesDone = 0, nodesDone = 0, total = 0, done = 0,
  }
  -- the node files are read now, so one that is not there is an error of the call
  local rootKey = data.key("node", path)
  local rootExisted = data.isLoaded(rootKey)
  data.load("node", path)
  if not rootExisted then
    job.fresh[rootKey] = true
  end
  local build = require("onlr.library.build")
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
  build.files(path, visit)
  job.nodeCount = math.max(1, build.count(path))
  job.nodesTotal = job.nodeCount * NODE_WEIGHT
  job.total = job.total + job.nodesTotal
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
  return job.ended or (job.decoding == 0 and job.nextMain > #job.main and job.buildDone == true)
end

---How much of a load is done, from 0 to 1, by the files' weights and the nodes built.
---@param job onlr.AheadJob
---@return number
function ahead.progress(job)
  if ahead.ready(job) then
    return 1
  end
  return job.total > 0 and job.done / job.total or 0
end

-- Computes node-build progress fraction in [0, 1] across walk (0..0.2), make (0.2..0.6), and assign (0.6..1.0).
---@param job onlr.AheadJob
---@param builder onlr.BuildJob
local function nodeFraction(job, builder)
  if builder.phase == "done" then
    return 1
  end
  if builder.phase == "walk" then
    return math.min(1, builder.walked / job.nodeCount) * 0.2
  end
  local count = #builder.ctx.todo
  local part = count > 0 and math.min(1, (builder.index - 1) / count) or 1
  if builder.phase == "make" then
    return 0.2 + part * 0.4
  end
  return 0.6 + part * 0.4
end

-- Makes the next file of a job that can be made now, or steps its detached node build; gives whether work ran.
local function step(job, deadline)
  local file, decoded, drawing
  if job.decoding > 0 then
    local result = job.results:pop()
    if not result then
      return false
    end
    job.decoding = job.decoding - 1
    file, decoded, drawing = job.files[result.index], result.decoded, result.drawing
  elseif job.nextMain <= #job.main then
    file = job.main[job.nextMain]
    job.nextMain = job.nextMain + 1
  else
    if job.buildDone then
      return false
    end
    local build = require("onlr.library.build")
    if not job.builder then
      job.builder = build.start(job.path)
    end
    local builder = job.builder
    local done = build.step(builder, deadline)
    job.nodesDone = math.max(job.nodesDone, nodeFraction(job, builder) * job.nodesTotal)
    job.done = job.filesDone + job.nodesDone
    if done then
      job.buildDone = true
      job.nodesDone = job.nodesTotal
      job.done = job.total
      if not builder.failed then
        job.built = builder.root
      end
      job.builder = nil
      return false
    end
    return true
  end
  hold(job, file.kind, file.path, file.option, decoded, drawing)
  if decoded then
    -- its pixels or samples are LÖVE's own copy now, and can be large
    decoded:release()
  end
  job.filesDone = job.filesDone + file.weight
  job.done = job.filesDone + job.nodesDone
  return true
end

---Makes what is ready, a short time in each frame. The tree calls it when a frame ends.
function ahead.update()
  drainStopped()
  if #jobs == 0 then
    return
  end
  local deadline = love.timer.getTime() + BUDGET
  for _, job in ipairs(jobs) do
    while step(job, deadline) do
      if love.timer.getTime() >= deadline then
        return
      end
    end
  end
end

---Ends a load: it lets go of its files and any unused prebuilt nodes, and the thread takes no more.
---@param job onlr.AheadJob
function ahead.stop(job)
  if job.ended then
    return
  end
  job.ended = true
  if job.builder then
    require("onlr.library.build").discard(job.builder, data)
    job.builder = nil
  end
  if job.built then
    require("onlr.library.build").discardNode(job.built, data)
    job.built = nil
  end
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
  if job.cancelled then
    for key in pairs(job.fresh) do
      if not data.drop(key) then
        -- Transfer ownership if another active loadAhead job still holds this freshly loaded key.
        for _, other in ipairs(jobs) do
          if other ~= job and other.heldKeys[key] then
            other.fresh[key] = true
            break
          end
        end
      end
    end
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

---Returns the prebuilt detached root for path if loadAhead built (or started building) it, ending the load.
---Returns nil when no load exists, files are still loading, or building failed (caller falls back to build.file).
---@param path string
---@return onlr.Node?
function ahead.take(path)
  for _, job in ipairs(jobs) do
    if job.path == path then
      local root = job.built
      local builder = job.builder
      if not root and builder then
        local build = require("onlr.library.build")
        job.builder = nil
        build.finish(builder)
        if not builder.failed then
          root = builder.root
        end
      end
      if root then
        job.built = nil
        ahead.stop(job)
        return root
      end
      return nil
    end
  end
  return nil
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
