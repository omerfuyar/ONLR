-- What require("onlr") gives. This file joins the engine's other files, sets where require looks,
-- and does nothing else.
-- main.lua and conf.lua load it as packages.onlr, which LÖVE finds in the project's folder as it is.
-- When it loads, it adds packages/ to the places where require looks, and answers to the name onlr too.
-- conf.lua loads it before LÖVE's modules for drawing and input are there,
-- so no file of the engine uses them while it loads.

local path = love.filesystem.getRequirePath()
if not path:find("packages/?.lua", 1, true) then
  love.filesystem.setRequirePath(path .. ";packages/?.lua;packages/?/init.lua")
end

---@class onlr
local onlr = {}
package.loaded["onlr"] = onlr

local data = require("onlr.library.data")
local window = require("onlr.library.window")

onlr.loop = require("onlr.library.loop")
onlr.tree = require("onlr.library.tree")
-- errors.explain(message) gives what the engine's error screen says, for a game's own love.errorhandler (DESIGN 8.1)
onlr.errors = require("onlr.library.errors")
onlr.property = require("onlr.library.property")
onlr.font = require("onlr.library.font")
-- richtext.parse(text) reads a text's marks, which onlr.text draws and onlr.typing types, for any text that a script draws too (DESIGN 10.1)
onlr.richtext = require("onlr.library.richtext")
-- curve.new(points) makes a curve, as a curve property gives one, whose at(x) a script reads; an ira-script's Curve block makes its own
-- so (DESIGN 6.2, 6.8)
onlr.curve = require("onlr.library.curve")
-- gradient.new(value) makes a gradient, as a gradient property gives one, whose at(t) a script reads (DESIGN 6.2)
onlr.gradient = require("onlr.library.gradient")
-- slice.draw(image, x, y, width, height, edge) draws a picture whose corners keep their size, as onlr.paint and suit.theme do (DESIGN 10)
onlr.slice = require("onlr.library.slice")
-- save.snapshot() gives what the onlr.saved components keep, as a plain table, and save.restore(snapshot) puts it back (DESIGN 7.3)
onlr.save = require("onlr.library.save")
-- layers reads manifest.lua's named layers and interaction matrices, such as collisions and shadows (DESIGN 3.2, 7.2)
onlr.layers = require("onlr.library.layers")

-- The fields of the manifest that are ONLR's own. Every other field is one of LÖVE's settings, under LÖVE's name, or a matrix of layers that a
-- script reads by its name (onlr.layers), which LÖVE does not know.
local OWN = {
  format = true, name = true, id = true, gameVersion = true, loveVersion = true, startNode = true, topNode = true,
  window = true, defaultFilter = true, fixedRate = true, exclude = true, orientation = true, android = true,
  packages = true, layers = true, collisions = true, shadows = true,
}

-- The folder of the runner's files, when the editor started the game (DESIGN 12.1).
local function runnerFolder()
  for _, a in ipairs(arg or {}) do
    local folder = type(a) == "string" and a:match("^%-%-onlr%-runner=(.+)$")
    if folder then
      return folder
    end
  end
end

-- Loads the runner's files, once, with Lua's own loadfile, which reads any path.
local runner
local function loadRunner()
  local folder = runnerFolder()
  if folder and not runner then
    local chunk = assert(loadfile(folder .. "/init.lua"))
    runner = chunk(folder)
  end
  return runner
end

---Sets LÖVE's settings from the project's manifest. Called from conf.lua (DESIGN 3.1).
---@param t table what love.conf gets
function onlr.conf(t)
  local manifest = data.manifest()
  t.identity = manifest.id
  t.version = manifest.loveVersion
  t.window.title = manifest.name
  for key, value in pairs(manifest.window or {}) do
    t.window[key] = value
  end
  for key, value in pairs(manifest) do
    if not OWN[key] and t[key] ~= nil then
      if type(value) == "table" and type(t[key]) == "table" then
        for k, v in pairs(value) do
          t[key][k] = v
        end
      else
        t[key] = value
      end
    end
  end
  local p = loadRunner()
  if p and p.conf then
    p.conf(t)
  end
end

-- The size of the game's screen, which a component that scales the game sets, such as onlr.screen, or nil for the window's (DESIGN 10),
-- and that component.
local screenWidth, screenHeight
---@type { node: onlr.Node?, getSafeArea: (fun(self: table): number, number, number, number)? }?
local screenOf

---Sets the size of the game's screen, in the game's own pixels: a component that draws the game at its own size and scales it to the
---window calls it, as onlr.screen does, and nil, nil when it stops, so the window's size holds again (DESIGN 10).
---@param width number?
---@param height number?
---@param component? table the component itself: its node and those under it draw at that size, and the others at the window's; its
---getSafeArea(), when it has one, gives the part of the game's screen that a phone leaves free
function onlr.setScreenSize(width, height, component)
  screenWidth, screenHeight, screenOf = width, height, component
end

-- Not called by scripts: the component that set the size of the game's screen, which the editor's runner asks where the window shows the
-- game (DESIGN 12.3).
---@return table?
function onlr._getScreen()
  return screenOf
end

-- Whether a node draws at the size that a component set: that component's node, or one under it, and every node when it named none.
local function scaled(node)
  if not (screenWidth and screenHeight) then
    return false
  end
  local on = screenOf and screenOf.node
  if not on or not node then
    return true
  end
  local up = node ---@type onlr.Node?
  while up do
    if up == on then
      return true
    end
    up = up:getParent()
  end
  return false
end

---The size of the game's screen: the one that a component that scales the game set, else the window's. A camera without a width and
---a height of its own takes it (DESIGN 10).
---@param node? onlr.Node for the screen that this node draws on: the window's for one that is not under the component that scales the game
---@return number width, number height
function onlr.getScreenSize(node)
  if scaled(node) then
    return screenWidth --[[@as number]], screenHeight --[[@as number]]
  end
  return window.size()
end

---The part of the game's screen that no notch, no rounded corner and no bar of a phone hides, in the game's own pixels: the whole
---screen on a computer. A game draws under what a phone hides, and keeps there nothing that the player must see or touch; onlr.anchor
---keeps its node inside (DESIGN 10).
---@param node? onlr.Node as onlr.getScreenSize takes it
---@return number x, number y, number width, number height
function onlr.getSafeArea(node)
  if scaled(node) then
    if screenOf and screenOf.getSafeArea then
      return screenOf:getSafeArea()
    end
    return 0, 0, screenWidth --[[@as number]], screenHeight --[[@as number]]
  end
  return window.safe()
end

---Reads a file of the project that holds a Lua table and runs no code, such as a game's own table of levels, in the sandbox of a node
---file (DESIGN 4.1, 7.2): the table that it returns. In the editor's preview it reads the file as the editor holds it, saved or not
---(DESIGN 12.2). An error names the file.
---@param path string such as "maps/level.lua"
---@return table
function onlr.readData(path)
  return data.read(path, true)
end

---The file of the project that an image, a sound or a font was loaded from, such as "sounds/step.wav".
---@param asset any
---@return string? path nil for one that a script made itself, and for LÖVE's own font
function onlr.getFile(asset)
  local from = data.paths[asset]
  if type(from) == "table" then
    from = from.path
  end
  return from ~= "" and from or nil
end

-- The warnings said, by the component that said each, or by the game, so each is said once (DESIGN 7.2).
local warned = setmetatable({}, { __mode = "k" })
local GAME = {}

---Says a warning: something is wrong but the game goes on, such as a misuse that the package or the script works around. In the
---editor the console shows it as a warning, naming the component that said it and its node, which it chooses; an exported game prints
---it. Each component says each text once, so a warning of every frame is said one time (DESIGN 7.2, 12.2).
---@param text string
function onlr.warn(text)
  text = tostring(text)
  local current = onlr.errors.speaker()
  -- the runner names life.current, which may be another component's by now
  require("onlr.library.life").current = current
  local said = warned[current or GAME]
  if not said then
    said = {}
    warned[current or GAME] = said
  end
  if said[text] then
    return
  end
  said[text] = true
  local p = loadRunner()
  if p and p.warn and p.warn(text) then
    return
  end
  print(("Warning: %s%s"):format(current and ("%s on %s: "):format(current.type.name, current.node.name) or "", text))
end

local translate = require("onlr.library.translate")

---Sets the function that turns an id of a translated property into a text in the game's language, or nil for none, and sets every
---translated property of the game again, but those that a script has set since. A package of translation calls it, as
---smiti18n.language does when it starts and when its language changes (DESIGN 7.4).
---@param fn (fun(id: string, ...): string?)?
---@param ids (fun(): table<string, string>)? gives the ids that fn knows, each with its text, or an empty one where the language has
---none: the editor offers them for a translated property
---@param reload (fun(path: string): boolean?, string?)? called by the runner when a project file changes on disk (DESIGN 12.7);
---returns true if reloaded, false and an error if reloading failed, or nil if the file is not a translation file
function onlr.setTranslator(fn, ids, reload)
  return translate.set(fn, ids, reload)
end

---The text of an id in the game's language, from the translator that a package gave, or the id when there is none or it knows no
---such id: a script's own text, such as onlr.translate("hud.score", { score = 5 }) for a translator that fills in values.
---@param id string such as "menu.start"
---@param ... any what the translator takes beside the id
---@return string
function onlr.translate(id, ...)
  return translate.text(id, ...)
end

---Starts the engine. Called from main.lua. It sets love.run to the engine's loop, which calls
---the steps of onlr.loop; a game that sets its own love.run calls them itself.
function onlr.start()
  local manifest = data.manifest()
  if manifest.defaultFilter and love.graphics then
    love.graphics.setDefaultFilter(manifest.defaultFilter, manifest.defaultFilter)
  end
  love.run = onlr.loop.run
  -- the error screen names the node and an ira-script's block; the runner's handler, or one that the game set before, stays (DESIGN 8.1)
  if not love.errorhandler then
    love.errorhandler = onlr.errors.handler
  end
  local p = loadRunner()
  if p and p.start then
    p.start(onlr)
  end
end

return onlr
