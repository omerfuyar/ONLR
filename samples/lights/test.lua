-- Checks the shadows package (DESIGN 11.14): the library sets no global; a lamp lights the ground near it and not far
-- from it; a wall casts a shadow behind it; a lamp follows its node, takes its colour and grows with its scale; a wall turned off casts
-- none; a camera above the world moves and zooms the light with the world; and a caster's transmission and layer, the
-- light's layer against manifest.matrices.shadows, the world's quality, and a light's cookie reach Shädows.
local check = require("check")
local onlr = require("onlr")

check.fixedTime(1 / 60)

-- A pixel of the window, as LÖVE shows it at the end of the frame, from 0 to 255.
local function rgb(x, y)
  local shot
  love.graphics.captureScreenshot(function(data)
    shot = data
  end)
  check.frames(2)
  local r, g, b = assert(shot, "no screenshot"):getPixel(x, y)
  return math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5)
end

local function bright(x, y, what)
  local r, g, b = rgb(x, y)
  check.ok(r > 128 and g > 128 and b > 128, ("%s: %d %d %d is not bright"):format(what, r, g, b))
end

local function dark(x, y, what)
  local r, g, b = rgb(x, y)
  check.ok(r < 30 and g < 30 and b < 30, ("%s: %d %d %d is not dark"):format(what, r, g, b))
end

check.run(function()
  local tree = onlr.tree
  check.equal(rawget(_G, "shadows"), nil, "the library sets no global")
  check.frames(2)

  -- The lamp at 30, 30 reaches 120 pixels, and fades on the way; the wall at 45 to 50 across, 25 to 35 down, is in
  -- its way to the right.
  bright(34, 30, "the ground next to the lamp is lit")
  dark(150, 115, "beyond its reach it is dark")
  dark(58, 30, "behind the wall it is in shadow")
  bright(30, 58, "beside the wall, as far, it is lit")

  -- A wall turned off casts no shadow.
  local wall = assert(tree.find("Wall"))
  wall:setActive(false)
  check.frames(1)
  bright(58, 30, "without the wall, behind it is lit")
  wall:setActive(true)
  check.frames(1)
  dark(58, 30, "and in shadow again")

  -- The wall's shadow is its onlr.shape: a shape made longer casts a longer shadow, and one of another kind casts its own.
  local shape = wall.components.onlr.shape
  local caster = wall.components.shadows.caster
  local box = caster:get()
  shape.height = 40
  check.frames(1)
  dark(58, 60, "a longer wall casts a longer shadow")
  shape.kind, shape.radius = "circle", 4
  check.frames(1)
  check.ok(caster:get() ~= nil and caster:get() ~= box, "a circle casts its own shadow")
  shape.kind, shape.height = "rectangle", 10
  check.frames(1)
  dark(58, 30, "and the wall casts its shadow again")

  -- A light with no world on its node or above it is an error that names it, as a body of physics or bump without its world is:
  -- the game adds none (DESIGN 6.6, 11.14).
  local loose = tree.newNode("Loose")
  check.equal(tree.root.components.shadows.world, nil, "the root has no world of its own")
  check.fails(function() loose:addComponent("shadows.light") end,
    "shadows.light on Loose finds no shadows.world on its node or above it: add one to a node above it, such as the root node", "a light without a world")
  check.equal(tree.root.components.shadows.world, nil, "and the root still has none")
  loose:destroy()
  check.frames(1)

  -- The lamp follows its node, and takes its colour.
  local lamp = assert(tree.find("Lamp"))
  local light = lamp.components.shadows.light
  lamp.posX, lamp.posY = 130, 90
  check.frames(1)
  bright(130, 92, "the light follows its node")
  dark(30, 30, "and is gone from where it was")
  light.color = { 1, 0, 0, 1 }
  check.frames(1)
  local r, g, b = rgb(130, 92)
  check.ok(r > 128 and g < 30 and b < 30, ("a red lamp lights red: %d %d %d"):format(r, g, b))
  light.color = { 1, 1, 1, 1 }
  -- its node's scale sizes it, as its mark in the node view shows: a stretched node lights as far as its longer side
  local radius, size = light.radius, light.sizeRadius
  lamp.sclX, lamp.sclY = 2, 2
  check.frames(1)
  check.equal({ light:get():GetRadius(), light:get().SizeRadius }, { radius * 2, size * 2 }, "a node scaled by 2 lights twice as far")
  lamp.sclX, lamp.sclY = 1, 3
  check.frames(1)
  check.equal(light:get():GetRadius(), radius * 3, "a stretched node lights as far as its longer side")
  lamp.sclX, lamp.sclY = 1, 1
  lamp.posX, lamp.posY = 30, 30

  -- Its arc is in radians, as every angle is: a quarter turn lights ahead of its node's way, 37 degrees to the side of it,
  -- and not beside the lamp.
  light.arc = math.pi / 2
  check.frames(1)
  bright(50, 45, "a beam of a quarter turn lights ahead")
  dark(30, 58, "and not beside the lamp")
  light.arc = 2 * math.pi
  check.frames(1)
  bright(30, 58, "a whole turn lights beside it again")

  -- A camera that shows the world 40 pixels to the right: the lamp at 30, 30 of the world is at -10, 30 of the window.
  local view = assert(tree.find("View")).components.onlr.camera.view
  view.posX = 120
  check.frames(1)
  bright(2, 30, "the light moves with the camera")
  dark(30, 30, "and leaves where it was")

  -- Twice as large, around the lamp, which is at the window's middle: what is 27 pixels below it is 55 below it in
  -- the window, and lit; and the wall's shadow is twice as far to the right.
  view.posX, view.posY, view.zoom = 30, 30, 2
  check.frames(1)
  bright(80, 115, "the light grows with the camera's zoom")
  dark(136, 60, "and so does the wall's shadow")

  -- A camera that turns turns the light with the world: around the lamp, a camera turned a quarter clockwise shows the
  -- world turned the other way, so the wall's shadow, to the lamp's right in the world, is above it in the window, and to
  -- its right is lit.
  view.posX, view.posY, view.zoom, view.rot = 30, 30, 1, math.pi / 2
  check.frames(1)
  dark(80, 30, "the shadow turns with the camera")
  bright(100, 60, "and leaves where it was")
  view.rot = 0

  -- A scissor of the window around the world, as onlr.screen sets without a canvas, does not cut the light, which
  -- Shädows draws into a canvas of its own, larger than the window, where LÖVE puts a scissor of the window at other
  -- rows: the lamp at 30, 30, drawn at the top of a picture of the window's size, is in rows that it would cut, and is lit.
  view.posX, view.posY, view.zoom = 80, 60, 1
  local world = assert(tree.find("Lit")).components.shadows.world
  local picture = love.graphics.newCanvas(160, 120)
  love.graphics.push("all")
  love.graphics.setCanvas(picture)
  love.graphics.clear(0, 0, 0, 0)
  love.graphics.setScissor(0, 0, 160, 120)
  love.graphics.translate(50, -25)
  world:drawTree(function()
    love.graphics.rectangle("fill", -500, -500, 1000, 1000)
  end)
  love.graphics.pop()
  local r = picture:newImageData():getPixel(80, 8)
  check.ok(r > 0.5, ("a scissor around the world does not cut its light: %.2f"):format(r))
  check.frames(1)

  -- The world darkens its own nodes only (DESIGN 11.3): a red mark drawn before it, where no light reaches, stays red, and
  -- what draws after it, its own ground turned off, shows through where the world draws nothing.
  view.posX, view.posY, view.zoom = 80, 60, 1
  assert(tree.find("Ground")):setActive(false)
  local mark = tree.newNode("Mark")
  mark:setParent(tree.root, 1)
  mark.posX, mark.posY = 130, 100
  mark:addComponent("onlr.shape", { width = 30, height = 20 })
  mark:addComponent("onlr.paint", { color = { 1, 0, 0, 1 } })
  check.frames(1)
  check.equal({ rgb(145, 110) }, { 255, 0, 0 }, "what drew before the world is not darkened")
  mark:destroy()
  assert(tree.find("Ground")):setActive(true)
  check.frames(1)

  -- A caster's transmission is the light that passes through it: a red glass casts a red shadow.
  caster.transmission = { 1, 0, 0, 1 }
  check.frames(1)
  local tr, tg, tb = rgb(58, 30)
  check.ok(tr > 100 and tg < 30 and tb < 30, ("a red glass casts a red shadow: %d %d %d"):format(tr, tg, tb))
  caster.transmission = { 0, 0, 0, 1 }
  check.frames(1)
  dark(58, 30, "a black one blocks all light again")

  -- Layers and directed manifest.matrices.shadows matrix (DESIGN 3.2, 11.14):
  -- torch ignores wall casters while default sees them; default ignores ghost casters while torch sees them.
  caster.layer = "wall"
  light.layer = "torch"
  check.frames(1)
  bright(58, 30, "torch light is not blocked by a wall caster")
  light.layer = "default"
  check.frames(1)
  dark(58, 30, "default light is blocked by a wall caster")
  caster.layer = "ghost"
  check.frames(1)
  bright(58, 30, "default light is not blocked by a ghost caster")
  light.layer = "torch"
  check.frames(1)
  dark(58, 30, "torch light is blocked by a ghost caster (directed shadows matrix)")
  -- Live matrix change via onlr.layers.set applies on the next frame.
  caster.layer = "wall"
  check.frames(1)
  bright(58, 30, "torch ignores wall again before live toggle")
  onlr.layers.set("shadows", "torch", "wall", true)
  check.frames(1)
  dark(58, 30, "onlr.layers.set enables torch/wall shadows live")
  onlr.layers.set("shadows", "torch", "wall", false)
  caster.layer = "default"
  light.layer = "default"
  check.frames(1)
  dark(58, 30, "restored default light and caster block again")
  -- Unknown layers fail clearly naming component and node.
  local badCaster = tree.newNode("BadCaster", assert(tree.find("Lit")))
  badCaster:addComponent("onlr.shape", { width = 10, height = 10 })
  check.fails(function()
    badCaster:addComponent("shadows.caster", { layer = "nope" })
  end, "shadows.caster on BadCaster: unknown layer \"nope\"", "unknown layer on shadows.caster fails clearly")
  badCaster:destroy()
  local badLight = tree.newNode("BadLight", assert(tree.find("Lit")))
  check.fails(function()
    badLight:addComponent("shadows.light", { layer = "nope" })
  end, "shadows.light on BadLight: unknown layer \"nope\"", "unknown layer on shadows.light fails clearly")
  badLight:destroy()
  check.frames(1)

  -- The world's quality: low still lights and shadows the same places, at a lower cost.
  world.quality = "low"
  check.frames(1)
  check.equal(world:get():GetSettings():GetQuality(), "low", "the world's quality reaches Shädows")
  bright(34, 30, "at low quality the lamp lights")
  dark(58, 30, "and the wall casts its shadow")
  world.quality = "high"

  -- A cookie: a picture, black at its left and white at its right, whose longest side spans the light's reach, 240 pixels,
  -- lights the lamp's right and not its left. Its place moves and turns it along the node's axes.
  local data = love.image.newImageData(2, 1)
  data:setPixel(0, 0, 0, 0, 0, 1)
  data:setPixel(1, 0, 1, 1, 1, 1)
  local cookie = love.graphics.newImage(data)
  cookie:setFilter("nearest", "nearest")
  light.cookie.image = cookie
  check.frames(1)
  dark(20, 58, "a cookie's black blocks the light")
  bright(40, 58, "and its white lets it through")
  light.cookie.offset.x = -40
  check.frames(1)
  bright(20, 58, "a cookie moved left along the node's x lights there")
  light.cookie.offset.x = 0
  light.cookie.angle = math.pi / 2
  light.cookie.offset.y = 20
  check.frames(1)
  dark(30, 45, "a cookie turned a quarter clockwise is black above, to its moved middle")
  bright(30, 58, "and white below it")
  light.cookie.image = nil
  light.cookie.angle, light.cookie.offset.y = 0, 0
  check.frames(1)
  bright(20, 58, "without its cookie the lamp lights all around")

  -- In the node view, which runs nothing, the world lights its nodes as the game does at its start: it finds its lamp and its wall
  -- there, which enable in no frame (DESIGN 6.5), and the runner's treeview.lua draws it (12.3)
  local life = require("onlr.library.life")
  local build = require("onlr.library.build")
  local function part(name)
    return assert(loadfile(love.filesystem.getSource() .. "/../../plugins/onlr/runner/" .. name .. ".lua"))(part)
  end
  local treeview = part("treeview")
  life.mode = "preview"
  local unrun = build.file("nodes/start.lua", true)
  local view = { x = 0, y = 0, zoom = 1, width = 160, height = 120, overlays = { marks = false } }
  local function viewed(x, y)
    local pixels = assert(treeview.draw(view, unrun, nil, function()
      return false
    end))
    local r, g, b = pixels:getPixel(x, y)
    pixels:release()
    return math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5)
  end
  local r1, g1, b1 = viewed(34, 30)
  check.ok(r1 > 128 and g1 > 128 and b1 > 128, ("the node view lights the ground next to the lamp: %d %d %d"):format(r1, g1, b1))
  local r2, g2, b2 = viewed(150, 115)
  check.ok(r2 < 30 and g2 < 30 and b2 < 30, ("and darkens it beyond its reach: %d %d %d"):format(r2, g2, b2))
  local r3, g3, b3 = viewed(58, 30)
  check.ok(r3 < 30 and g3 < 30 and b3 < 30, ("and the wall casts its shadow there: %d %d %d"):format(r3, g3, b3))
  life.mode = "game"

  -- A caster of the top node, which outlives the roots, finds no root's world either: it needs one on the top node (DESIGN 11.14).
  local early = tree.newNode("Early", tree.top)
  check.fails(function() early:addComponent("shadows.caster") end, "shadows.caster on Early finds no shadows.world", "a caster on the top node without a world")
  early:destroy()
  check.frames(1)

  -- Normal maps on sprites (DESIGN 11.14): shadows.normal shades an onlr.sprite per light, respecting height, strength,
  -- flipY, transparent alpha, sprite quad/origin, node rotation/flip, layers, and node-view preview.
  local litNode = assert(tree.find("Lit"))
  -- 24x24 diffuse white square (transparent 2px border) + matching 24x24 normal map with 4 distinct bevel quadrants:
  -- left half faces left (-X), right half faces right (+X); we'll also test top/bottom (+Y/-Y) on a second sprite.
  local diffData = love.image.newImageData(24, 24)
  local normData = love.image.newImageData(24, 24)
  for py = 0, 23 do
    for px = 0, 23 do
      local inside = px >= 2 and px <= 21 and py >= 2 and py <= 21
      if not inside then
        diffData:setPixel(px, py, 1, 1, 1, 0)
        normData:setPixel(px, py, 0.5, 0.5, 1, 0)
      else
        diffData:setPixel(px, py, 1, 1, 1, 1)
        if py < 12 then
          -- Top half: left faces (-0.95, 0, 0.31), right faces (+0.95, 0, 0.31)
          local nx = px < 12 and -0.95 or 0.95
          normData:setPixel(px, py, nx * 0.5 + 0.5, 0.5, 0.31 * 0.5 + 0.5, 1)
        else
          -- Bottom half: left faces UP (0, +0.95, 0.31), right faces DOWN (0, -0.95, 0.31) in OpenGL +Y up
          local ny = px < 12 and 0.95 or -0.95
          normData:setPixel(px, py, 0.5, ny * 0.5 + 0.5, 0.31 * 0.5 + 0.5, 1)
        end
      end
    end
  end
  local diffImg = love.graphics.newImage(diffData)
  local normImg = love.graphics.newImage(normData)
  diffImg:setFilter("nearest", "nearest")
  normImg:setFilter("nearest", "nearest")

  -- Move wall out of the way and position lamp to the RIGHT of the sprite (sprite at 40..64, 50..74; lamp at 95, 62).
  wall:setActive(false)
  lamp.posX, lamp.posY = 95, 62
  light.radius, light.height = 240, 15
  local plaque = tree.newNode("Plaque", litNode)
  plaque.posX, plaque.posY = 40, 50
  local sprite = plaque:addComponent("onlr.sprite", { image = diffImg })
  local normal = plaque:addComponent("shadows.normal", { image = normImg, strength = 1 })
  check.frames(2)

  -- Right-facing top quadrant (58, 55) faces the lamp at (95, 62) -> bright; left-facing (46, 55) faces away -> dark.
  local rightR = (rgb(58, 55))
  local leftR = (rgb(46, 55))
  check.ok(rightR > leftR + 80, ("normal map lights face toward lamp and darkens away: right=%d left=%d"):format(rightR, leftR))
  -- Transparent border pixel (40, 50) leaves background ground fully lit (normal map alpha = 0 does not darken background).
  bright(40, 50, "transparent normal map pixels leave background untouched")

  -- Move lamp ABOVE the plaque (52, 20): OpenGL +Y up quadrant (46, 68) faces lamp -> bright; -Y down (58, 68) faces away -> dark.
  lamp.posX, lamp.posY = 52, 20
  check.frames(2)
  local upR = (rgb(46, 68))
  local downR = (rgb(58, 68))
  check.ok(upR > downR + 80, ("lamp above lights +Y normal and darkens -Y: up=%d down=%d"):format(upR, downR))

  -- Move lamp BELOW the plaque (52, 105): shading flips cleanly! (-Y down is bright, +Y up is dark — catches upstream -abs bug).
  lamp.posX, lamp.posY = 52, 105
  check.frames(2)
  local upBelow = (rgb(46, 68))
  local downBelow = (rgb(58, 68))
  check.ok(downBelow > upBelow + 80, ("lamp below flips shading cleanly: down=%d up=%d"):format(downBelow, upBelow))

  -- flipY inverts green channel (DirectX convention): with lamp still below, up quadrant becomes brighter than down quadrant.
  normal.flipY = true
  check.frames(2)
  local upFlip = (rgb(46, 68))
  local downFlip = (rgb(58, 68))
  check.ok(upFlip > downFlip + 80, ("flipY inverts Y normal shading: up=%d down=%d"):format(upFlip, downFlip))
  normal.flipY = false

  -- light.height: higher lamp softens contrast (raises dark face because L.z grows).
  lamp.posX, lamp.posY = 74, 62
  light.height = 10
  check.frames(2)
  local lowLeft = (rgb(46, 55))
  light.height = 200
  check.frames(2)
  local highLeft = (rgb(46, 55))
  check.ok(highLeft > lowLeft + 25, ("higher light.height raises illumination on oblique faces: low=%d high=%d"):format(lowLeft, highLeft))
  lamp.posX, lamp.posY = 95, 62
  light.height = 15

  -- strength = 0 turns relief flat (left pixel equals ground illumination right beside it).
  normal.strength = 0
  check.frames(2)
  local flatL, flatBg = (rgb(46, 55)), (rgb(46, 48))
  check.ok(math.abs(flatL - flatBg) < 15 and flatL > 140, ("strength 0 flattens normal shading: sprite=%d ground=%d"):format(flatL, flatBg))
  normal.strength = 1

  -- Transparent sprite (color[4] = 0) skips normal shading so no ghost relief shows on the background.
  sprite.color = { 1, 1, 1, 0 }
  check.frames(2)
  local ghostL, ghostBg = (rgb(46, 55)), (rgb(46, 48))
  check.ok(math.abs(ghostL - ghostBg) < 15 and ghostL > 140,
    ("sprite alpha 0 leaves no ghost normal relief: sprite=%d ground=%d"):format(ghostL, ghostBg))
  sprite.color = { 1, 1, 1, 1 }
  check.frames(2)

  -- Horizontal flip (sclX = -1, centered origin) swaps left/right normals in world space!
  sprite.origin.x, sprite.origin.y = 12, 12
  plaque.posX, plaque.posY = 52, 62
  plaque.sclX = -1
  check.frames(2)
  -- With sclX = -1, local +X (original right-facing pixels) is now on the left (x=46) and its normal points LEFT (away from lamp at 95),
  -- while local -X (original left-facing pixels) is now on the right (x=58) and its normal points RIGHT (toward lamp at 95)!
  local flipRight = (rgb(58, 55))
  local flipLeft = (rgb(46, 55))
  check.ok(flipRight > flipLeft + 80, ("flipped sprite transforms normals into world space: right=%d left=%d"):format(flipRight, flipLeft))
  plaque.sclX = 1

  -- Rotation by 90 degrees clockwise: original left-facing normal (-X) rotates to point UP (-Y), and original right-facing (+X) points DOWN (+Y).
  plaque.rot = math.pi / 2
  lamp.posX, lamp.posY = 52, 20 -- lamp above
  check.frames(2)
  -- Local (-6, -6) rotated 90 deg CW lands at (+6, -6) -> world (58, 56), normal rotated from left to UP (facing lamp)!
  -- Local (+6, -6) rotated 90 deg CW lands at (+6, +6) -> world (58, 68), normal rotated from right to DOWN (away from lamp)!
  local rotUp = (rgb(58, 56))
  local rotDown = (rgb(58, 68))
  check.ok(rotUp > rotDown + 80, ("rotated sprite rotates tangent normals cleanly: up=%d down=%d"):format(rotUp, rotDown))
  plaque.rot = 0

  -- Layer filtering: plaque on layer "ghost" is ignored by default light (manifest.matrices.shadows.default.ghost = false), so it stays flatly lit.
  lamp.posX, lamp.posY = 95, 62
  normal.layer = "ghost"
  check.frames(2)
  local ghostLeft = (rgb(46, 55))
  check.ok(ghostLeft > 120, ("normal map on ignored shadow layer is not shaded by default light: %d"):format(ghostLeft))
  light.layer = "torch" -- torch sees ghost
  check.frames(2)
  local torchLeft = (rgb(46, 55))
  check.ok(torchLeft < ghostLeft - 60, ("torch light shades ghost normal map: %d"):format(torchLeft))
  normal.layer, light.layer = "default", "default"

  -- Unknown layer on shadows.normal fails clearly.
  check.fails(function()
    local badN = tree.newNode("BadNormal", litNode)
    badN:addComponent("onlr.sprite", { image = diffImg })
    badN:addComponent("shadows.normal", { image = normImg, layer = "nope" })
  end, "shadows.normal on BadNormal: unknown layer \"nope\"", "unknown layer on shadows.normal fails clearly")

  -- Disabling shadows.normal removes its shading cleanly.
  normal:setEnabled(false)
  check.frames(2)
  bright(46, 55, "disabling shadows.normal restores flat lighting")

  -- Shädows library objects carry no undocumented ONLR fields (DESIGN 11.2).
  check.equal(rawget(light:get(), "_onlrHeight"), nil, "shadows.light writes no undocumented field on Shädows Light")

  plaque:destroy()
  wall:setActive(true)
  lamp.posX, lamp.posY = 30, 30
  light.radius, light.height = 120, 40
  check.frames(1)
end)
