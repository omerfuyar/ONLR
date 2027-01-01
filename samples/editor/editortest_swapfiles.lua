-- The editor's test of files that change while the game plays and that are no scripts (DESIGN 12.7, 16): images, sounds, shaders, tilesets,
-- node files, languages and onlr.readData tables. Runs beside editortest.lua on a copy of the sample of its own.

local help = dofile("editorhelp.lua")
local check, waitUntil, write = help.check, help.waitUntil, help.write

-- A picture of one colour as a TGA file, which LÖVE reads and which needs no compression to be written.
local function picture(width, height, r, g, b)
  return string.char(0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, width, 0, height, 0, 32, 0x28) .. string.char(b, g, r, 255):rep(width * height)
end

-- A silent sound of so many seconds as a WAV file.
local function sound(seconds)
  local count = math.floor(8000 * seconds)
  local function number(n, bytes)
    local out = ""
    for _ = 1, bytes do
      out = out .. string.char(n % 256)
      n = math.floor(n / 256)
    end
    return out
  end
  return "RIFF" .. number(36 + count, 4) .. "WAVEfmt " .. number(16, 4) .. number(1, 2) .. number(1, 2) .. number(8000, 4) .. number(8000, 4)
    .. number(1, 2) .. number(8, 2) .. "data" .. number(count, 4) .. string.char(128):rep(count)
end

local function shader(red)
  return ("vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {\n  return vec4(%s, 0.0, 0.0, 1.0);\n}\n"):format(red)
end

local function tileset(width)
  return ("---@type onlr.TilesetFile\nreturn {\n  format = 1,\n  image = \"images/tiles.tga\",\n  tileWidth = %d,\n  tileHeight = 4,\n}\n"):format(width)
end

local function dot(name)
  return ("---@type onlr.NodeFile\nreturn {\n  format = 1,\n  id = \"d0td0t\",\n  name = %q,\n}\n"):format(name)
end

local function lang(title)
  return ("return {\n  en = {\n    menu = { title = %q },\n  },\n}\n"):format(title)
end

-- it says what it has of each file when that changes
local WATCHER = [[
local onlr = require("onlr")

local Watcher = {}

Watcher.picture = onlr.property.image()
Watcher.tones = onlr.property.list(onlr.property.sound())
Watcher.look = onlr.property.group({ glow = onlr.property.shader() })
Watcher.tiles = onlr.property.tileset()

-- the colour that a drawing gives a pixel
local function pixel(draw)
  local canvas = love.graphics.newCanvas(1, 1)
  love.graphics.push("all")
  love.graphics.reset()
  love.graphics.setCanvas(canvas)
  draw()
  love.graphics.pop()
  local r, g, b = canvas:newImageData():getPixel(0, 0)
  canvas:release()
  return ("%d %d %d"):format(r * 255 + 0.5, g * 255 + 0.5, b * 255 + 0.5)
end

function Watcher:load()
  self.first = self.picture
  self.tones[1]:setLooping(true)
  self.tones[1]:setVolume(0.5)
  self.tones[1]:play()
  self.stats = onlr.readData("data/stats.lua")
  self.bat = self.stats.enemies.bat
  self.stats.difficulty = 2
  self.bat.hp = 99
end

function Watcher:languageChanged(code)
  print(("lang %s: %s"):format(code, self.node.components.onlr.text.text))
end

function Watcher:update()
  self.wait = (self.wait or 0) - 1
  if self.wait > 0 then
    return
  end
  self.wait = 10
  local tone = self.tones[1]
  local spawned = onlr.tree.spawn("nodes/dot.lua", 0, 0, self.node)
  local said = ("picture %dx%d of %s, %s; tone of %.1f s, %s at %.1f; glow %s; %d tiles; node %s; stats diff=%s hp=%s dmg=%s armor=%s slime=%s same=%s; title=%s"):format(
    self.picture:getWidth(), self.picture:getHeight(),
    pixel(function() love.graphics.draw(self.picture) end), self.first == self.picture and "the same" or "another", tone:getDuration(),
    tone:isPlaying() and "playing" or "still", tone:getVolume(), pixel(function()
      love.graphics.setShader(self.look.glow)
      love.graphics.rectangle("fill", 0, 0, 1, 1)
    end), self.tiles.count, spawned.name,
    tostring(self.stats.difficulty), tostring(self.bat.hp), tostring(self.bat.damage),
    tostring(self.bat.armor), tostring(self.stats.enemies.slime), tostring(self.stats.enemies.bat == self.bat),
    tostring(self.node.components.onlr.text.text))
  spawned:destroy()
  if said ~= self.said then
    self.said = said
    print(said)
  end
end

return Watcher
]]

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    local function said(text)
      check(waitUntil(test, function()
        return help.said(test, text)[1]
      end, 10), "the console says: " .. text .. "\n" .. table.concat(help.said(test, ""), "\n"))
    end

    for _, folder in ipairs({ "images", "sounds", "shared", "tilesets", "languages", "data" }) do
      help.makeFolder(test, folder)
    end
    write("images/dot.tga", picture(4, 4, 255, 0, 0))
    write("images/tiles.tga", picture(16, 4, 255, 255, 255))
    write("sounds/tone.wav", sound(2))
    write("shared/glow.glsl", shader("1.0"))
    write("tilesets/small.lua", tileset(4))
    write("nodes/dot.lua", dot("Dot"))
    write("languages/en.lua", lang("Hello"))
    write("data/stats.lua", "return { difficulty = 1, enemies = { bat = { hp = 10, damage = 3 }, slime = { hp = 5 } } }\n")
    write("components/watcher.lua", WATCHER)
    help.ready(test)
    check(test.call("onlr.addPackage", "smiti18n"), "smiti18n is added")
    local start = help.read("nodes/start.lua")
    write("nodes/start.lua", (start:gsub("    marker = {},\n", function(line)
      return line
        .. '    onlr = {\n      text = {\n        text = "menu.title",\n      },\n    },\n'
        .. '    smiti18n = {\n      language = {\n        fallback = "en",\n        language = "en",\n      },\n    },\n'
        .. '    watcher = {\n      look = {\n        glow = "shared/glow.glsl",\n      },\n      picture = "images/dot.tga",\n      tiles = "tilesets/small.lua",\n      tones = {\n        "sounds/tone.wav",\n      },\n    },\n'
    end, 1)))
    help.waitTypes(test, { "watcher", "smiti18n.language" })
    check(help.waitText(test, "smiti18n", 10, "nodes/start.lua"), "start node reloaded with smiti18n and watcher")
    test.key("F5")
    said("picture 4x4 of 255 0 0, the same; tone of 2.0 s, playing at 0.5; glow 255 0 0; 4 tiles; node Dot; stats diff=2 hp=99 dmg=3 armor=nil")
    said("title=Hello")

    -- an image of the same size takes the new pixels, so what a script holds of it shows them too
    write("images/dot.tga", picture(4, 4, 0, 255, 0))
    said("picture 4x4 of 0 255 0, the same;")
    said("images/dot.tga is in the game now.")
    -- one of another size is another image, which the property holds
    write("images/dot.tga", picture(8, 6, 0, 0, 255))
    said("picture 8x6 of 0 0 255, another;")
    -- a sound in a list goes on with what the script set of it
    write("sounds/tone.wav", sound(3))
    said("tone of 3.0 s, playing at 0.5;")
    -- a shader in a group, and one with a mistake, which changes nothing
    write("shared/glow.glsl", shader("0.0"))
    said("glow 0 0 0;")
    write("shared/glow.glsl", "vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {\n  return wrong;\n}\n")
    said("The game goes on with the file that it had.")
    write("shared/glow.glsl", shader("0.2"))
    said("glow 51 0 0;")
    -- a tileset's file, and its image, of which another size has other tiles
    write("tilesets/small.lua", tileset(8))
    said("; 2 tiles;")
    write("images/tiles.tga", picture(32, 8, 255, 255, 255))
    said("; 8 tiles;")
    -- a node file: what is made of it from now on is as it is saved, and the console says nothing of it
    write("nodes/dot.lua", dot("Speck"))
    said("node Speck")
    check(not help.said(test, "nodes/dot.lua")[1], "no line for a node file:\n" .. table.concat(help.said(test, ""), "\n"))
    write("nodes/dot.lua", "return {")
    said("nodes/dot.lua")
    test.wait(0.5)
    check(not test.call("onlr.running").halted, "one with a mistake stops nothing:\n" .. table.concat(help.said(test, ""), "\n"))

    -- a file read with onlr.readData updates in place, keeps runtime edits and sub-table identity, and skips broken saves
    write("data/stats.lua", "return { difficulty = 1, enemies = { bat = { hp = 10, damage = 5, armor = 2 } } }\n")
    said("stats diff=2 hp=99 dmg=5 armor=2 slime=nil same=true;")
    said("data/stats.lua is in the game now.")
    write("data/stats.lua", "return { difficulty = 1, enemies = { bat = { hp = 20, damage = 5, armor = 2 } } }\n")
    said("stats diff=2 hp=20 dmg=5 armor=2 slime=nil same=true;")
    write("data/stats.lua", "return {")
    said("data/stats.lua")
    test.wait(0.5)
    check(not test.call("onlr.running").halted, "a broken readData file stops nothing:\n" .. table.concat(help.said(test, ""), "\n"))
    write("data/stats.lua", "return { difficulty = 1, enemies = { bat = { hp = 20, damage = 7, armor = 2 } } }\n")
    said("stats diff=2 hp=20 dmg=7 armor=2 slime=nil same=true;")

    -- a language file swaps immediately (even for a same-size edit and while paused), and keeps old texts on error
    write("languages/en.lua", lang("World"))
    said("lang en: World")
    said("title=World")
    said("languages/en.lua is in the game now.")
    test.call("onlr.pause")
    check(waitUntil(test, function()
      return test.call("onlr.running").paused == true
    end, 5), "the game paused")
    write("languages/en.lua", lang("Still"))
    said("lang en: Still")
    check(test.call("onlr.running").paused == true, "language swapped while still paused")
    test.call("onlr.pause")
    said("title=Still")
    write("languages/en.lua", "return { en = {")
    said("languages/en.lua")
    test.wait(0.5)
    check(not test.call("onlr.running").halted, "a broken language file stops nothing:\n" .. table.concat(help.said(test, ""), "\n"))
    write("languages/en.lua", lang("Again"))
    said("lang en: Again")
    said("title=Again")

    help.noFault(test)
  end,
}
