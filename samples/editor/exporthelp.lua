-- What the export's tests share (DESIGN 14, 15.2, 16): the archives that they read and make, with OpenECS-std's compress, so they need no
-- program that a system may lack, and the server of their own that LÖVE's runtimes are downloaded from.
local help = dofile("editorhelp.lua")
local exporthelp = {}

---Waits until the export that a call started has ended, or the making of a key, and gives what the Export panel tells then, such as
---its status (DESIGN 14.4). The panel must be open. An export may wait for a virus scanner on Windows, and a computer that runs the other
---tests beside this one is slow, so the limit is long.
---@param what string? what the test calls the export, in the error
function exporthelp.finish(test, what)
  local state
  help.check(help.waitUntil(test, function()
    state = test.panel(help.panelOf(test, "onlr.export")).test
    return not state.busy
  end, 90), (what or "the export") .. " ends")
  return state
end

---A zip archive's files as text, each a line of three spaces, its size, three spaces and its name; or an executable's that a .love file is
---joined to. An archive that cannot be read gives why.
---@return string
function exporthelp.listZip(test, path)
  local entries, reason = test.call("compress.zip.list", help.full(test, path))
  if not entries then
    return tostring(reason)
  end
  local lines = {}
  for i, entry in ipairs(entries) do
    lines[i] = ("   %d   %s\n"):format(entry.size, entry.name)
  end
  return table.concat(lines)
end

---A .tar.gz archive's files, each with its name, what it holds, and whether it is executable.
---@return { name: string, data: string, executable: boolean? }[]
function exporthelp.readTar(test, path)
  local body = assert(test.call("compress.gzip.unpack", help.read(path)))
  return (assert(test.call("compress.tar.unpack", body)))
end

---Writes a .tar.gz archive of files.
---@param files { name: string, data: string, executable: boolean? }[]
function exporthelp.writeTar(test, path, files)
  help.write(path, (assert(test.call("compress.gzip.pack", assert(test.call("compress.tar.pack", files)), 0))))
end

---Independently reads an uncompressed SquashFS 4.0 image embedded at `offset` inside `bytes` (e.g. a Type-2 AppImage),
---returning entries keyed by relative path with `{ kind, executable, data, target }` (DESIGN 14.2, 16).
---@param bytes string
---@param offset integer byte offset where the SquashFS superblock begins
---@return table<string, { kind: "dir"|"file"|"symlink", executable: boolean?, data: string?, target: string? }>
function exporthelp.readSquashfs(bytes, offset)
  local function r16(at)
    local a, b = bytes:byte(at + 1, at + 2)
    return a + b * 256
  end
  local function rs16(at)
    local v = r16(at)
    return v >= 32768 and v - 65536 or v
  end
  local function r32(at)
    local a, b, c, d = bytes:byte(at + 1, at + 4)
    return a + b * 256 + c * 65536 + d * 16777216
  end
  local function r64(at)
    return r32(at) + r32(at + 4) * 4294967296
  end

  assert(bytes:sub(offset + 1, offset + 4) == "hsqs", "missing SquashFS magic")
  assert(r16(offset + 28) == 4 and r16(offset + 30) == 0, "expected SquashFS 4.0")
  local blockSize = r32(offset + 12)
  local rootLo, rootHi = r32(offset + 32), r32(offset + 36)
  local rootBlock = math.floor(rootLo / 65536) + rootHi * 65536
  local rootOffset = rootLo % 65536
  local inodeStart = offset + r64(offset + 64)
  local dirStart = offset + r64(offset + 72)

  -- Reads `len` uncompressed bytes across 8 KiB metadata blocks starting at (tableStart + blockOff, inBlockOff).
  local function readMeta(tableStart, blockOff, inBlockOff, len)
    local parts, need = {}, len
    local curBlock, curOff = blockOff, inBlockOff
    while need > 0 do
      local hdr = r16(tableStart + curBlock)
      assert(hdr >= 0x8000, "expected uncompressed metadata block")
      local blkLen = hdr - 0x8000
      local avail = blkLen - curOff
      local take = math.min(need, avail)
      local dataStart = tableStart + curBlock + 2 + curOff
      parts[#parts + 1] = bytes:sub(dataStart + 1, dataStart + take)
      need = need - take
      curOff = curOff + take
      if curOff == blkLen then
        curBlock = curBlock + 2 + blkLen
        curOff = 0
      end
    end
    return table.concat(parts), curBlock, curOff
  end

  local function b16(s, i)
    local a, b = s:byte(i, i + 1)
    return a + b * 256
  end
  local function bs16(s, i)
    local v = b16(s, i)
    return v >= 32768 and v - 65536 or v
  end
  local function b32(s, i)
    local a, b, c, d = s:byte(i, i + 3)
    return a + b * 256 + c * 65536 + d * 16777216
  end

  local out = {}
  local function readDir(prefix, blkOff, inOff)
    local hdr, nb, no = readMeta(inodeStart, blkOff, inOff, 16)
    local kind = b16(hdr, 1)
    local mode = b16(hdr, 3)
    local exec = math.floor(mode / 64) % 2 == 1
    if kind == 1 or kind == 8 then
      local dirBlk, dirSize, dirOff
      if kind == 1 then
        local body = readMeta(inodeStart, nb, no, 16)
        dirBlk, dirSize, dirOff = b32(body, 1), b16(body, 9), b16(body, 11)
      else
        local body = readMeta(inodeStart, nb, no, 24)
        dirSize, dirBlk, dirOff = b32(body, 5), b32(body, 9), b16(body, 19)
      end
      if prefix ~= "" then
        out[prefix] = { kind = "dir", executable = exec }
      end
      local raw = readMeta(dirStart, dirBlk, dirOff, dirSize - 3)
      local pos = 1
      while pos <= #raw do
        local count = b32(raw, pos) + 1
        local childBlock = b32(raw, pos + 4)
        pos = pos + 12
        for _ = 1, count do
          local childOff = b16(raw, pos)
          local _ = bs16(raw, pos + 2)
          local nameLen = b16(raw, pos + 6) + 1
          local name = raw:sub(pos + 8, pos + 7 + nameLen)
          pos = pos + 8 + nameLen
          readDir(prefix == "" and name or (prefix .. "/" .. name), childBlock, childOff)
        end
      end
    elseif kind == 2 or kind == 9 then
      local blocksStart, fileSize
      if kind == 2 then
        local body
        body, nb, no = readMeta(inodeStart, nb, no, 16)
        blocksStart, fileSize = b32(body, 1), b32(body, 13)
      else
        local body
        body, nb, no = readMeta(inodeStart, nb, no, 40)
        blocksStart = b32(body, 1) + b32(body, 5) * 4294967296
        fileSize = b32(body, 9) + b32(body, 13) * 4294967296
      end
      local numBlocks = fileSize == 0 and 0 or math.ceil(fileSize / blockSize)
      local sizesRaw = numBlocks > 0 and readMeta(inodeStart, nb, no, numBlocks * 4) or ""
      local chunks, at = {}, offset + blocksStart
      for i = 1, numBlocks do
        local rawSz = b32(sizesRaw, (i - 1) * 4 + 1)
        assert(rawSz >= 0x01000000, "expected uncompressed data block")
        local len = rawSz - 0x01000000
        chunks[i] = bytes:sub(at + 1, at + len)
        at = at + len
      end
      out[prefix] = { kind = "file", executable = exec, data = table.concat(chunks) }
    elseif kind == 3 then
      local body
      body, nb, no = readMeta(inodeStart, nb, no, 8)
      local tLen = b32(body, 5)
      local target = readMeta(inodeStart, nb, no, tLen)
      out[prefix] = { kind = "symlink", target = target }
    else
      error("unexpected SquashFS inode type: " .. tostring(kind), 0)
    end
  end

  readDir("", rootBlock, rootOffset)
  return out
end

local CONF = [[
function love.conf(t)
t.window = false
for name in pairs(t.modules) do
  t.modules[name] = false
end
end
]]

local MAIN = [==[
local socket = require("socket")
local log = assert(io.open("log.txt", "wb"))
log:setvbuf("no")
local started = socket.gettime()
local listener = assert(socket.bind("127.0.0.1", 0))
local port = assert(io.open("port.part", "wb"))
port:write((select(2, listener:getsockname())))
port:close()
os.rename("port.part", "port")
listener:settimeout(0.2)
local function stopped()
  local file = io.open("stop", "rb")
  if file then
    file:close()
  end
  return file ~= nil or socket.gettime() - started > 120
end
while not stopped() do
local client = listener:accept()
if client then
client:settimeout(5)
local line = client:receive("*l") or ""
repeat
  local header = client:receive("*l")
until not header or header == ""
log:write(line, "\n")
local path = line:match("^GET /([%w%-%._/]*) HTTP/1%.[01]$")
local found = path and not path:find("..", 1, true) and io.open(path, "rb")
local body = found and found:read("*a") or "not found\n"
if found then
  found:close()
end
local response = ("HTTP/1.1 %s\r\nContent-Type: application/octet-stream\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s"):format(
  found and "200 OK" or "404 Not Found", #body, body)
local sent, done, err = 0, nil, "timeout"
while not done and err == "timeout" do
  done, err, sent = client:send(response, sent + 1)
  sent = done or sent
end
client:close()
end
end
log:close()
listener:close()
os.exit(0)
]==]

---Makes the server's folder, with nothing of an earlier run in it.
---@return string folder the folder, beside the test's own
function exporthelp.serverFolder(test)
  local folder = "../" .. help.here(test):match("([^/]+)/$") .. "-server/"
  help.remove(test, folder)
  help.makeFolder(test, folder)
  return folder
end

---Starts the server, which gives the files of its folder, and names it to the editor in the file of ONLR_RUNTIMES, in place of LÖVE's
---releases (DESIGN 15.2). The server is a LÖVE program of no modules, which answers each GET with the file that it names, one at a time,
---with LÖVE's LuaSocket. It writes its port when it listens, and each request to log.txt, and ends when the file stop is there, or by itself.
---@param known table<string, table>? optional what ONLR_RUNTIMES's file returns, where a url is the name of a file of the server's
---@return fun() stop ends the server
---@return string port listening TCP port on 127.0.0.1
function exporthelp.serve(test, folder, known)
  help.write(folder .. "conf.lua", CONF)
  help.write(folder .. "main.lua", MAIN)
  local full = help.full(test, folder)
  local program = assert(test.call("process.start", { assert(os.getenv("LOVE"), "LOVE names LÖVE"), (full:gsub("/$", "")) }, full, {}))
  help.waitUntil(test, function()
    return help.read(folder .. "port") ~= ""
  end, 10)
  local port = help.read(folder .. "port")
  help.check(port ~= "", "the test's server starts")
  if known then
    -- the table is written as Lua, each url with the server's address and each file with its hash
    local function written(value)
      if type(value) ~= "table" then
        return type(value) == "string" and ("%q"):format(value) or tostring(value)
      end
      local parts = {}
      if value.url then
        value.sha256 = test.call("hash.of", "sha256", help.read(folder .. value.url))
        value.url = ("http://127.0.0.1:%s/%s"):format(port, value.url)
      end
      for key, item in pairs(value) do
        parts[#parts + 1] = ("[%s] = %s"):format(written(key), written(item))
      end
      return "{ " .. table.concat(parts, ", ") .. " }"
    end
    help.write(assert(os.getenv("ONLR_RUNTIMES"), "shuild names the file of the runtimes in ONLR_RUNTIMES"), "return " .. written(known) .. "\n")
  end
  return function()
    help.write(folder .. "stop", "")
    if not help.waitUntil(test, function()
      return test.call("process.exited", program)
    end, 5) then
      test.call("process.kill", program, true)
      help.waitUntil(test, function()
        return test.call("process.exited", program)
      end, 2)
    end
  end, port
end

return exporthelp
