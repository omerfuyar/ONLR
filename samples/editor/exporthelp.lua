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
---@param known table<string, table> what ONLR_RUNTIMES's file returns, where a url is the name of a file of the server's
---@return fun() stop ends the server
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
  return function()
    help.write(folder .. "stop", "")
    help.waitUntil(test, function()
      return test.call("process.exited", program)
    end, 5)
  end
end

return exporthelp
