-- Checks the gallery: every room loads and runs a second without an error, the bar names it, and each room does what
-- it shows, as far as a test sees it without eyes. The gallery is a demonstration of ONLR (DESIGN 16), so this test
-- keeps it working; each package's own sample tests the package.
local check = require("check")
local onlr = require("onlr")

check.fixedTime(1 / 60)

-- A press of the mouse at a place of the game: the window is 960 by 540, and the game 640 by 360, scaled by 1.5.
local function press(x, y)
  love.event.push("mousepressed", x * 1.5, y * 1.5, 1, false, 1)
  check.frames(2)
end

check.run(function()
  local tree = onlr.tree
  local gallery = assert(tree.findComponent("gallery"))
  local title = assert(tree.find("Title")).components.suit.label
  check.frames(2)
  check.ok(#gallery.rooms >= 19, "the gallery finds its rooms: " .. #gallery.rooms)
  check.ok(title.text:find("^1 of %d+   Nodes and drawing"), "the bar names the first room: " .. title.text)

  -- Each room in turn, by the bar's button: it loads, runs, and its root has a room component with a title.
  for i = 1, #gallery.rooms do
    if i > 1 then
      assert(tree.find("After")):send("clicked")
      check.frames(2)
    end
    local root = tree.root
    check.ok(root.components.room ~= nil, gallery.rooms[i] .. " has a room component")
    check.ok(title.text:find(root.components.room.title, 1, true), "the bar names " .. gallery.rooms[i])
    check.frames(60)
    check.ok(gallery.ahead:isReady(), "the room after " .. gallery.rooms[i] .. " is loaded ahead")

    if root.name == "Instances" then
      local before = #root:getChildren()
      press(320, 300)
      check.equal(#root:getChildren(), before + 1, "a click spawns a coin")
    elseif root.name == "Collision" then
      check.ok(tree.find("Player").posX > 60, "the player stands where it was put")
      local coin, player = assert(tree.find("Coin")), assert(tree.findByTag("player"))
      coin:send("contact", assert(tree.find("Wall")), 0, 0)
      check.ok(not coin:isDestroyed(), "a coin stays when a node without the tag player touches it")
      coin:send("contact", player, 0, 0)
      check.ok(coin:isDestroyed(), "and goes when the player does")
    elseif root.name == "Physics" then
      local crate = assert(tree.find("Crate"))
      check.ok(crate.posY > 80, "a crate falls")
      check.ok(assert(tree.find("Cart")).posX > 110, "the cart's wheels drive it: " .. tree.find("Cart").posX)
      check.equal(assert(tree.find("Ghost gate")).components.physics.collider.layer, "ghost", "ghost gate is on the ghost collision layer")
      local lift, rider = assert(tree.find("Lift")), assert(tree.find("Rider"))
      check.ok(lift.posY < 299, "a tween lifts the kinematic lift: " .. lift.posY)
      check.ok(math.abs(rider.posY + 18 - lift.posY) < 3, ("which carries its box: %.1f on %.1f"):format(rider.posY, lift.posY))
      local before = #root:getChildren()
      press(400, 100)
      check.equal(#root:getChildren(), before + 1, "a click drops another")
      -- the right button drags the crate up by the hand's mouse joint
      local cx, cy = crate:toWorld(10, 10)
      love.event.push("mousepressed", cx * 1.5, cy * 1.5, 2, false, 1)
      check.frames(2)
      check.ok(tree.find("Hand"):isActive(), "the right button on a crate grabs it")
      love.event.push("mousemoved", cx * 1.5, (cy - 80) * 1.5, 0, -120, false)
      check.frames(60)
      check.ok(crate.posY < cy - 40, "the hand's mouse joint drags it up: " .. crate.posY)
      love.event.push("mousereleased", cx * 1.5, (cy - 80) * 1.5, 2, false, 1)
      check.frames(2)
      check.equal(tree.find("Hand"):isActive(), false, "and lets it go")
    elseif root.name == "Tile map" then
      local ball = assert(tree.find("Ball"))
      check.frames(120)
      local y = ball.posY
      check.frames(30)
      check.ok(y > 60 and y < 330 and math.abs(ball.posY - y) < 1, "the ball rests on the ground's grid: " .. y .. ", " .. ball.posY)
      local objects = assert(tree.find("Objects"))
      check.equal(objects:getParent(), root, "the objects are beside the ground, not under its scale")
      local top ---@type onlr.Node?
      for _, child in ipairs(root:getChildren()) do
        top = child.name == "Top" and child or top
      end
      local grid = assert(top).components.onlr.grid
      check.equal(#grid.cells, grid.rows, "the top's cells are its rows")
      check.equal({ tree.find("Goal"):toWorld(0, 0) }, { 352, 186 }, "the goal stands on the ground, in pixels")
      check.ok(tree.find("Goal") ~= nil and tree.find("Cloth") ~= nil, "the Goal is an instance of the flag")
      check.equal(tree.find("Goal").components.onlr.paint.color, { 1, 0.8, 0.2, 1 }, "whose change colours the pole")
      check.equal(#tree.findAll("Coin"), 2, "and the coins are instances too")
      local roller = assert(tree.find("Roller"))
      check.ok(roller.posX > 500, "the roller rolls down the slope tile: " .. roller.posX)
    elseif root.name == "Animation" then
      press(200, 200)
      check.frames(2)
      check.equal(tree.find("Ball").components.onlr.animation.current, "jump", "a click plays jump")
      local slow = tree.find("Slow ball").components.onlr.animation
      slow:play("jump")
      slow:setFrame(3)
      slow:update(0.5)
      check.ok(slow:isPlaying(), "the slow ball's jump holds its last frame, a run of its own")
      local mark = assert(assert(tree.find("Mark")).components.onlr.text)
      check.equal(mark.text, "up", "the jump's first frame has a mark")
      check.frames(16)
      check.equal(mark.text, "land", "and its last another")
    elseif root.name == "Particles" then
      check.ok(tree.find("Fountain").components.particles.emitter:getCount() > 0, "the fountain sprays")
      check.equal((tree.find("Rain").components.particles.emitter:get():getEmissionArea()), "uniform", "rain falls from a rectangle")
      check.equal(#tree.find("Rolling balls").components.particles.emitter:get():getQuads(), 4, "particles go through a sheet's frames")
      press(400, 150)
      check.ok(tree.find("Burst") ~= nil, "a click makes a burst")
      check.frames(80)
      check.equal(tree.find("Burst"), nil, "which ends itself")
    elseif root.name == "Tweens" then
      check.ok(tree.find("Linear").posX > 80, "a box slides")
      check.ok(tree.find("Declarative").posX > 240, "a declarative flux.tweens node slides on autoplay")
    elseif root.name == "Sound" then
      check.ok(tree.find("Music").components.onlr.audio.source:isPlaying(), "the music plays")
      tree.find("Play the boss song"):send("clicked")
      check.ok(tree.find("Boss song").components.onlr.audio.source:isPlaying() and not tree.find("Music").components.onlr.audio.source:isPlaying(),
        "one song stops the other")
      tree.find("Play the calm song"):send("clicked")
      check.ok(tree.find("Music").components.onlr.audio.source:isPlaying(), "and back")
      tree.find("Steps"):send("clicked")
      tree.find("Music on"):send("changed", false)
      check.equal(tree.find("Music").components.onlr.audio.source:isPlaying(), false, "the checkbox pauses it")
      tree.find("Music volume"):send("changed", 0.25)
      check.equal(tree.findComponent("onlr.audio.mixer"):getVolume("music"), 0.25, "the slider sets the music's volume in the mixer")
      tree.find("Music volume"):send("changed", 1)
      local hum = assert(tree.find("Hum"))
      tree.find("Pause the hum"):send("changed", true)
      local heldAt = hum.posX
      check.frames(5)
      check.ok(hum.posX == heldAt and not hum.components.onlr.audio.source:isPlaying(), "Pause the hum holds its slide and its sound")
      tree.find("Pause the hum"):send("changed", false)
      check.ok(hum.components.onlr.audio.source:isPlaying(), "and they go on")
    elseif root.name == "Interface" then
      local heading = assert(tree.find("Heading"))
      local sizeNode = assert(tree.find("Size"))
      local actions = assert(tree.find("Actions"))
      local resetNode = assert(tree.find("Reset"))
      check.equal(heading.components.suit.label:rich().plain, "Controls live", "suit.label strips rich-text marks")
      check.ok(sizeNode.posY > heading.posY and actions.posY > sizeNode.posY, "suit.layout stacks the menu column")
      check.ok(resetNode.posX > assert(tree.find("Button")).posX, "nested suit.layout places action buttons in a row")
      tree.find("Size"):send("changed", 50)
      check.equal(tree.find("Shown").components.onlr.shape.radius, 50, "the slider sizes the circle")
      tree.find("Field"):send("submitted", "Hi")
      check.equal(tree.find("Said").components.onlr.text.text, "Hi", "the field's text is shown")
      local say = tree.find("Button").components.suit.button
      check.equal(say.drawn[2].color.normal.image, actions.components.suit.theme.normal.image, "the button takes the picture of the theme above it")
      -- the keys use the menu: its first widget that takes them is chosen, and Down goes to the next (DESIGN 11.13)
      local focus = assert(tree.find("Menu")).components.suit.focus
      check.equal(focus:getFocused(), sizeNode, "the slider is chosen first")
      love.event.push("keypressed", "down", "down", false)
      love.event.push("keyreleased", "down", "down")
      check.frames(3)
      check.equal(focus:getFocused(), tree.find("Visible"), "and Down goes to the checkbox")
      -- a color out of sight: the row scrolls to it, in a menu that is as large as what it holds (DESIGN 11.13)
      local menu, colors = assert(tree.find("Menu")), assert(tree.find("Colors")).components.suit.layout
      local pink = assert(tree.find("Pink"))
      check.ok(menu.components.onlr.shape.height > 200 and select(2, colors:getScroll()) > 0, "the menu fits its rows, and the colors do not")
      focus:setFocused(pink)
      check.frames(60)
      check.equal({ colors:getScroll() }, { 7 * 62 - 6 - 200, 7 * 62 - 6 - 200 }, "the row goes to its end")
      pink:send("clicked")
      check.equal(tree.find("Shown").components.onlr.paint.color[1], 0.9, "the circle is pink")
      -- the score and the hint stay at their sides of the screen, which is 640 by 360
      local font = love.graphics.getFont()
      check.equal({ tree.find("Score"):toWorld(0, 0) }, { 640 - 12 - font:getWidth("Score 120"), 64 }, "the anchored score")
      check.equal({ tree.find("Hint"):toWorld(0, 0) }, { 120, 360 - 12 - font:getHeight() }, "the anchored hint")
      resetNode:send("clicked")
      check.equal(tree.find("Shown").components.onlr.shape.radius, 30, "Reset restores the circle")
      check.equal(tree.find("Said").components.onlr.text.text, "Type in the menu", "and its text")
    elseif root.name == "Text" then
      -- the box's first line typed to its [wait], which Space moves past, and the hint shows while it waits
      local line = assert(tree.find("Line"))
      local typing, hint = line.components.onlr.typing, assert(tree.find("Hint"))
      for _ = 1, 300 do
        if typing:isWaiting() then
          break
        end
        check.frames(1)
      end
      check.ok(typing:isWaiting() and hint:isActive(), "the dialogue waits for Space, with its hint")
      love.event.push("keypressed", "space", "space", false)
      check.frames(2)
      check.ok(not typing:isWaiting() and not hint:isActive(), "Space types on")
      love.event.push("keypressed", "space", "space", false)
      love.event.push("keypressed", "space", "space", false)
      check.frames(2)
      check.ok(line.components.onlr.text.text:find("^Marks"), "Space at the end goes to the next line")
      check.equal(assert(tree.find("Own marks")).components.onlr.text:rich().plain, "a ghost of your own   and a wilder one",
        "ghost is a mark, registered by components/text_effects.lua")
    elseif root.name == "Save" then
      -- S saves, the player walks onto a coin and takes it, and L puts the place and the coins back, with the coin
      love.event.push("keypressed", "r", "r", false)
      check.frames(2)
      love.event.push("keypressed", "s", "s", false)
      check.frames(2)
      local player = assert(tree.find("Player"))
      local x = player.posX
      player.components.bump.body:move(assert(tree.find("Coin")):toWorld(0, 0))
      check.frames(2)
      check.equal(tree.find("Coin"), nil, "the player takes a coin")
      check.equal(player.components.keeper.coins, 1, "and counts it")
      love.event.push("keypressed", "l", "l", false)
      check.frames(2)
      player = assert(tree.find("Player"))
      check.equal(player.posX, x, "L puts the player back where it was saved")
      check.equal(player.components.keeper.coins, 0, "with its coins")
      check.ok(tree.find("Coin") ~= nil, "and the coin, not yet taken then")
      love.event.push("keypressed", "r", "r", false)
      check.frames(2)
    elseif root.name == "Language" then
      -- the texts hold ids, in English at first; a click on Deutsch makes every text German, and English back
      local greeting = assert(assert(tree.find("Greeting")).components.onlr.text)
      check.equal(greeting.text, "Hello, [wave]traveller[/wave]!", "the greeting is the English of its id")
      assert(tree.find("Deutsch")):send("clicked")
      check.frames(2)
      check.equal(greeting.text, "Hallo, [wave]Reisender[/wave]!", "Deutsch makes it German")
      check.ok(tree.find("Count").components.onlr.text.text:find("^Du hast 3"), "and the script's own text, with its value")
      check.equal(tree.find("Suit").components.suit.label.text, "Ein Knopf von SUIT", "and SUIT's label")
      assert(tree.find("English")):send("clicked")
      check.frames(2)
      check.equal(greeting.text, "Hello, [wave]traveller[/wave]!", "English makes it English again")
    elseif root.name == "States" then
      -- the player walks near the guard, which sees it and chases; a hit makes it hurt, from any state
      local guard, player = assert(tree.find("Guard")), assert(tree.find("Player"))
      local machine = guard.components.onlr.states
      check.equal(machine:getState(), "idle", "the guard starts idle")
      player.posX, player.posY = guard.posX - 60, guard.posY
      check.frames(2)
      check.equal(machine:getState(), "chase", "it sees the player near and chases")
      check.equal(assert(tree.find("State")).components.onlr.text.text, "chase", "its label follows stateChanged")
      check.equal(guard.components.onlr.animation.current, "chase", "and its animation follows the state by its name")
      guard:send("mousepressed", 0, 0, 1)
      check.frames(1)
      check.equal(machine:getState(), "hurt", "a hit makes it hurt")
    elseif root.name == "Paths" then
      -- a click walks the ball round the swamp, which costs more, to the far side; a right click puts a wall, and takes it
      local level, walker = assert(tree.find("Level")), assert(tree.find("Walker"))
      local finder = level.components.astar.finder
      local ground = assert(assert(tree.find("Ground")).components.onlr.grid)
      local screen = assert(tree.findComponent("onlr.screen"))
      local tx, ty = finder:toWorld(18, 4)
      local cx, cy = screen:toReal(tx, ty)
      walker:send("mousepressed", cx, cy, 1)
      local path = assert(walker.components.astar.mover:getPath(), "a click walks the walker")
      local swamp = false
      for i = 1, #path, 2 do
        local column, row = finder:toTile(path[i], path[i + 1])
        swamp = swamp or ground:getTileProperties(column, row).cost == 4
      end
      check.ok(not swamp, "round the swamp, which costs more than going round")
      check.frames(240)
      local wx, wy = walker:toWorld(0, 0)
      check.ok(math.abs(wx - tx) < 1e-6 and math.abs(wy - ty) < 1e-6, "and it gets there")
      local rx, ry = screen:toReal(finder:toWorld(2, 1))
      local walls = assert(tree.find("Walls"))
      walls:send("mousepressed", rx, ry, 2)
      check.equal(finder:isOpen(2, 1), false, "a right click puts a wall")
      walls:send("mousepressed", rx, ry, 2)
      check.equal(finder:isOpen(2, 1), true, "and takes it")
      local big = assert(tree.find("Big walker"))
      local btx, bty = finder:toWorld(18, 4, 2, 2)
      local bcx, bcy = screen:toReal(btx, bty)
      big:send("mousepressed", bcx, bcy, 1)
      check.ok(big.components.astar.mover:getPath() ~= nil, "the 2x2 unit finds a wide path")
    elseif root.name == "Together" then
      -- the button takes the pointer where it shows, through the top node's screen, a camera, shadows.world and onlr.shader
      -- SUIT reads the mouse itself, so the test gives it one, as the interface sample's does, at a place of the game
      local getPosition, isDown = love.mouse.getPosition, love.mouse.isDown
      local mouse = { x = 0, y = 0, down = false }
      love.mouse.getPosition = function()
        return mouse.x * 1.5, mouse.y * 1.5
      end
      love.mouse.isDown = function()
        return mouse.down
      end
      local function click(x, y)
        mouse.x, mouse.y = x, y
        check.frames(2)
        mouse.down = true
        check.frames(2)
        mouse.down = false
        check.frames(2)
      end
      click(160, 295)
      check.equal(tree.find("Press").components.tally.clicks, 1, "a button under every group takes the click where it shows")
      click(160, 250)
      check.equal(tree.find("Press").components.tally.clicks, 1, "and not beside it")
      love.mouse.getPosition, love.mouse.isDown = getPosition, isDown
      -- onlr.shader grays its node in the world of light: its box is grey
      local shot
      love.graphics.captureScreenshot(function(data)
        shot = data
      end)
      check.frames(2)
      local r, g, b = assert(shot):getPixel(240 * 1.5, 200 * 1.5)
      check.ok(math.abs(r - g) < 0.01 and math.abs(g - b) < 0.01, ("the green box is grey under onlr.shader: %.2f %.2f %.2f"):format(r, g, b))
      -- the sky, drawn before the world of light, keeps its colour: a group changes only its own nodes
      r, g, b = shot:getPixel(30 * 1.5, 330 * 1.5)
      check.ok(math.abs(r - 0.2) < 0.01 and math.abs(g - 0.4) < 0.01 and math.abs(b - 0.9) < 0.01,
        ("the sky is not darkened by the world of light after it: %.2f %.2f %.2f"):format(r, g, b))
    elseif root.name == "Lights" then
      local stone = assert(tree.find("Stone"))
      local sparks = assert(tree.find("Sparks"))
      local pLight = assert(sparks.components.shadows.particles)
      check.ok(stone.components.shadows.normal.image ~= nil, "Stone has a shadows.normal map")
      check.ok(pLight:get() ~= nil, "Sparks creates a Shädows ParticleLight")
      check.equal(rawget(pLight:get(), "_onlrHeight"), nil, "shadows.particles writes no undocumented field on ParticleLight")
      check.equal(rawget(pLight:get(), "DrawLight"), nil, "shadows.particles does not monkey-patch ParticleLight.DrawLight")
      check.ok(sparks.components.particles.emitter:getCount() > 0, "Sparks emits glowing particles")
      -- Verify Sparks (world space) illuminates the dark left area around (140, 155), well above ambient (0.08).
      local shot
      love.graphics.captureScreenshot(function(data)
        shot = data
      end)
      check.frames(2)
      local maxBright = 0
      for sx = 115, 165, 5 do
        for sy = 125, 180, 5 do
          local r, g = assert(shot):getPixel(sx * 1.5, sy * 1.5)
          if r + g > maxBright then
            maxBright = r + g
          end
        end
      end
      check.ok(maxBright > 0.45, ("shadows.particles illuminates the dark area in world space: %.2f"):format(maxBright))
      -- Verify local-space particles illuminate too.
      sparks.components.particles.emitter.space = "local"
      sparks.components.particles.emitter:emit(12)
      check.frames(4)
      local localShot
      love.graphics.captureScreenshot(function(data)
        localShot = data
      end)
      check.frames(2)
      local maxLocal = 0
      for sx = 115, 165, 5 do
        for sy = 125, 180, 5 do
          local r, g = assert(localShot):getPixel(sx * 1.5, sy * 1.5)
          if r + g > maxLocal then
            maxLocal = r + g
          end
        end
      end
      check.ok(maxLocal > 0.45, ("shadows.particles illuminates in local space too: %.2f"):format(maxLocal))
      -- Turning off shadows.particles dims that corner back near ambient.
      pLight:setEnabled(false)
      sparks.components.particles.emitter:setEnabled(false)
      check.frames(2)
      local darkShot
      love.graphics.captureScreenshot(function(data)
        darkShot = data
      end)
      check.frames(2)
      local dr, dg = assert(darkShot):getPixel(140 * 1.5, 155 * 1.5)
      check.ok(dr + dg < 0.35, ("disabling shadows.particles removes particle illumination: %.2f"):format(dr + dg))
      sparks.components.particles.emitter:setEnabled(true)
      pLight:setEnabled(true)
    elseif root.name == "Shaders" then
      check.ok(tree.find("Flash").components.onlr.shader.passes[1].shader ~= nil, "a node draws through its shader")
      check.equal(tree.find("Wave").components.onlr.shader.covers, "picture", "and a group as one picture")
    elseif root.name == "Ira-shaders" then
      local pass = assert(tree.find("Hero")).components.onlr.shader.passes[1]
      check.ok(pass.shader ~= nil, "a node draws through an ira-shader")
      press(100, 100)
      check.equal(pass.values.amount, 0, "a click sets the ira-shader's value")
      press(100, 100)
      check.equal(pass.values.amount, 0.8, "and sets it back")
      -- the patterns (DESIGN 6.8): each square draws through its ira-shader; the board's first square is its dark colour, the next
      -- its light one, and the ripple reads the image that its value names
      for _, name in ipairs({ "Ripple", "Clouds", "Stones", "Board", "Static" }) do
        check.ok(assert(tree.find(name)).components.onlr.shader.passes[1].shader ~= nil, name .. " draws through its ira-shader")
      end
      local shot
      love.graphics.captureScreenshot(function(data)
        shot = data
      end)
      check.frames(2)
      local function near(x, y, want, what)
        local r, g, b = assert(shot):getPixel(x * 1.5, y * 1.5)
        check.ok(math.abs(r - want[1]) < 0.02 and math.abs(g - want[2]) < 0.02 and math.abs(b - want[3]) < 0.02,
          ("%s: %.2f %.2f %.2f"):format(what, r, g, b))
      end
      near(315, 230, { 0.2, 0.25, 0.35 }, "Checkers' first square is its dark colour")
      near(343, 230, { 0.85, 0.85, 0.75 }, "and the next its light one")
      -- the banded sky's curve holds in steps: its top quarter is the Gradient's first colour all down, at its middle, where its
      -- own Curve darkens nothing
      near(220, 255, { 0.05, 0.05, 0.2 }, "a curve property in steps holds the sky's top band")
      near(220, 268, { 0.05, 0.05, 0.2 }, "all down the band")
    elseif root.name == "Ira-scripts" then
      local spinner = assert(tree.find("Spinner"))
      local component = spinner.components.spinner
      check.ok(spinner.rot > 0, "an ira-script turns its node: " .. spinner.rot)
      check.ok(math.abs(tree.find("Third").rot - spinner.rot * 3) < 1e-6, "and each child by its index")
      press(100, 100)
      check.equal(component.speed, -0.8, "a click turns it the other way")
      check.equal(component.flips, 1, "and counts")
      check.frames(1)
      check.ok(tree.find("Count").components.onlr.text.text:find("1 so far", 1, true), "which a plain script shows")
      -- Lamp: an Every grows and shrinks it each half second; a Delay echoes the click a second later
      local lamp = assert(tree.find("Lamp"))
      local sizes = {}
      for _ = 1, 40 do
        sizes[lamp.sclX] = true
        check.frames(1)
      end
      check.ok(sizes[1] and sizes[1.4], "an Every grows and shrinks the lamp each half second")
      check.equal(lamp.components.lamp.echoes, 0, "a Delay waits its second after the click")
      check.frames(25)
      check.equal(lamp.components.lamp.echoes, 1, "then goes on")
      check.ok(tree.find("Count").components.onlr.text.text:find("Lamp of room 18 echoed 1, in room 18, and rolled ", 1, true),
        "which the plain script shows, under the title that Replace made and the room that Match found")
      -- Mover: baton's move pair, through Get Component, a call of input:get, Combine and a vector times a number; D held
      local mover = assert(tree.find("Mover"))
      local isDown, startX, startY = love.keyboard.isDown, mover.posX, mover.posY
      love.keyboard.isDown = function(...)
        for _, key in ipairs({ ... }) do
          if key == "d" then
            return true
          end
        end
        return false
      end
      check.frames(10)
      love.keyboard.isDown = isDown
      check.ok(mover.posX > startX + 10 and mover.posY == startY, ("D walks the mover right: %.1f from %.1f"):format(mover.posX, startX))
      local spot = lamp.components.lamp.spot
      local hopper = assert(tree.find("Hopper"))
      local places = hopper.components.hopper.places
      local at = places[hopper.components.hopper.at]
      check.ok(#places == 5 and hopper.posX == at.x and hopper.posY == at.y, "Get Item gives the hopper the place of its list where it is")
      -- a choice says which way it goes, and a sound is a source that the lamp's click plays (DESIGN 6.8)
      local before = hopper.components.hopper.at
      for _ = 1, 60 do
        check.frames(1)
        if hopper.components.hopper.at ~= before then
          break
        end
      end
      check.equal(hopper.components.hopper.at, (before - 2) % 5 + 1, "a choice of an ira-script's takes the hopper back")
      check.ok(lamp.components.lamp.click:typeOf("Source"), "a sound of an ira-script's is a LÖVE source")
      check.ok(spot >= 1 and spot <= 6 and spot == math.floor(spot), "a call of love.math.random(min, max), a form of it, rolled a die: " .. tostring(spot))
    elseif root.name == "Effects" then
      local passes = root.components.onlr.shader.passes
      local crt = passes[2].shader
      tree.find("CRT"):send("changed", false)
      check.equal(passes[2].shader, nil, "a checkbox turns a pass off")
      tree.find("CRT"):send("changed", true)
      check.equal(passes[2].shader, crt, "and on again")
    end
  end

  -- After the last room, the next is the first again; Page Up goes back.
  assert(tree.find("After")):send("clicked")
  check.frames(2)
  check.equal(tree.root.name, "Nodes", "the rooms go round")
  love.event.push("keypressed", "pageup", "pageup", false)
  check.frames(3)
  check.equal(gallery:place(), #gallery.rooms, "Page Up goes to the last room")
  -- a room that a save, or the editor's Play this node, loads has its own number too
  tree.loadRoot(gallery.rooms[5])
  check.frames(2)
  check.ok(title.text:find("^5 of %d+   "), "the bar has the number of a room that another script loaded: " .. title.text)

  -- Every engine and package component type and declared property has a description (DESIGN 6.2).
  local component = require("onlr.library.component")
  local function checkDecl(who, decl)
    if not decl then
      return
    end
    local desc = decl.options and decl.options.description
    check.ok(type(desc) == "string" and desc ~= "", who .. " has a description")
    if decl.kind == "group" then
      for field, fieldDecl in pairs(decl.fields or {}) do
        checkDecl(who .. "." .. field, fieldDecl)
      end
    elseif decl.kind == "list" and decl.item and decl.item.kind == "group" then
      for field, fieldDecl in pairs(decl.item.fields or {}) do
        checkDecl(who .. "[]." .. field, fieldDecl)
      end
    end
  end
  local function checkDir(pkg, dir, prefix)
    for _, name in ipairs(love.filesystem.getDirectoryItems(dir)) do
      local path = dir .. "/" .. name
      local info = love.filesystem.getInfo(path)
      if info and info.type == "directory" then
        checkDir(pkg, path, prefix .. name .. ".")
      elseif name:match("%.lua$") then
        local typeName = pkg .. "." .. prefix .. name:sub(1, -5)
        local loaded = component.type(typeName)
        check.ok(type(loaded.description) == "string" and loaded.description ~= "", typeName .. " has a description")
        for _, prop in ipairs(loaded.properties or {}) do
          checkDecl(typeName .. "." .. prop.name, prop.decl)
        end
      end
    end
  end
  for _, pkg in ipairs(love.filesystem.getDirectoryItems("packages")) do
    local compDir = "packages/" .. pkg .. "/components"
    local info = love.filesystem.getInfo(compDir)
    if info and info.type == "directory" then
      checkDir(pkg, compDir, "")
    end
  end
end)
