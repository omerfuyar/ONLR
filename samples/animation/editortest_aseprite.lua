-- The editor's test of an Aseprite file (DESIGN 6.9, 13.14): a drop makes a node that plays its tags, the Animation workspace shows its frames,
-- which it does not change, and marks them; and a file that is saved again changes the workspace, the node view and the running game.

local draw = dofile("drawing.lua")

local KNIGHT = "images/knight.aseprite"

local function write(path, text)
  local file = assert(io.open(path, "wb"))
  file:write(text)
  file:close()
end

-- A drawing of some frames, each of one color, 8 pixels square, as another program saves it
local function save(frames, tags)
  local list = {}
  for i, frame in ipairs(frames) do
    list[i] = { ms = frame[2], cels = { { width = 8, height = 8, pixels = frame[1]:rep(64) } } }
  end
  write(KNIGHT, draw({ width = 8, height = 8, frames = list, tags = tags }))
end

local RED, GREEN, BLUE = "\255\0\0\255", "\0\255\0\255", "\0\0\255\255"

save({ { RED, 100 }, { GREEN, 300 }, { BLUE, 100 } }, { { name = "stand", from = 1, to = 1 }, { name = "walk", from = 2, to = 3 } })
-- without its comments, so the editor saves it without asking
do
  local file = assert(io.open("nodes/start.lua", "rb"))
  local text = file:read("*a")
  file:close()
  write("nodes/start.lua", (("\n" .. text):gsub("\n%-%-[^\n]*", ""):sub(2)))
end
write("components/watch.lua", [[
---@class watch : onlr.Component
local Watch = {}

-- says each new part of the sheet that the sprite shows
function Watch:update()
  local onlr = self.node.components.onlr
  local x, y, width, height = onlr.sprite:getPart()
  local now = ("%s shows %d,%d %dx%d"):format(onlr.animation.current, x, y, width, height)
  if now ~= self.last then
    self.last = now
    print(now)
  end
end

return Watch
]])

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    local function node()
      local file = assert(load(test.call("onlr.text", "nodes/start.lua"), "start", "t", {}))()
      for _, child in ipairs(file.children) do
        if child.name == "Knight" then
          return child
        end
      end
    end
    local function said(text)
      for _, entry in ipairs(test.call("console.entries")) do
        if entry.text:find(text, 1, true) then
          return true
        end
      end
      return false
    end

    test.waitUntil(function()
      return test.call("onlr.previewReady")
    end, 60, "the preview is ready")
    test.call("onlr.openFile", "nodes/start.lua")
    test.waitUntil(function()
      return test.call("onlr.typeInfo", "onlr.animation") ~= nil and test.call("onlr.typeInfo", "watch") ~= nil
    end, 30, "the preview tells the types")

    -- a drop makes a node with a sprite of the file and its animations
    local view
    for _, panel in ipairs(test.panels()) do
      view = panel.type == "onlr.view" and panel.workspace == 1 and panel.id or view
    end
    local r = test.rect(view)
    local here = assert(test.call("fs.currentFolder"))
    test.dropFiles(r.x + r.width / 2, r.y + r.height / 2, { here .. KNIGHT })
    test.waitUntil(function()
      return node() ~= nil
    end, 5, "the drop makes a node")
    test.match(node().components.onlr, { animation = {}, sprite = { image = KNIGHT } }, "with a sprite and its animations")

    test.call("onlr.choose", "nodes/start.lua", { node().id }, false, false)
    test.call("ecs.workspace.switch6")
    test.wait(0.3)
    local ids = {}
    for _, panel in ipairs(test.panels()) do
      if panel.workspace == 6 then
        ids[panel.type] = panel.id
      end
    end
    local function frames()
      return test.panel(ids["onlr.frames"]).test
    end
    local function on(id)
      local rect, at = test.rect(ids["onlr.frames"]), frames().rects[id]
      assert(at, "Frames shows " .. id)
      return rect.x + at.x + at.width / 2, rect.y + at.y + at.height / 2
    end
    local function onStrip(i)
      local rect, place = test.rect(ids["onlr.frames"]), frames().frames[i]
      return rect.x + place.x + place.width * 0.5, rect.y + place.y
    end
    test.waitUntil(function()
      return frames().rects.animation2 ~= nil
    end, 10, "the workspace shows the file's tags")
    test.click(on("animation2"))
    test.wait()
    local places = frames().frames
    test.match(#places, 2, "walk has two frames")
    assert(math.abs(places[1].width / places[2].width - 3) < 0.05, "each as wide as its time in the file")

    -- marks and Loop are the node's, and the frames are not changed here
    test.click(onStrip(2))
    test.click(on("mark"))
    test.text("step")
    test.key("Return")
    test.wait()
    test.click(on("loop"))
    test.wait()
    local held = { { name = "walk", loop = false, marks = { { frame = 2, name = "step" } } } }
    test.match(node().components.onlr.animation.animations, held, "only what the node adds is written")
    test.wait(0.7)
    test.click(onStrip(2))
    test.key("Delete")
    test.key("Ctrl+D")
    test.key("F2")
    test.wait()
    test.match({ node().components.onlr.animation.animations, #frames().frames }, { held, 2 }, "the frames stay as they are")
    assert(said("Change them in Aseprite"), "and the console says where they change")

    test.click(on("loop"))
    test.wait()
    held = node().components.onlr.animation.animations
    test.match({ #held, held[1].loop, held[1].marks }, { 1, true, { { frame = 2, name = "step" } } }, "Loop on again")

    -- the running game plays the file, and follows it when it is saved again, with more frames and a tag that is gone
    test.call("onlr.addScripts", "nodes/start.lua", { node().id }, { assert(test.call("fs.currentFolder")) .. "components/watch.lua" })
    test.waitUntil(function()
      return node().components.watch ~= nil
    end, 10, "the node watches its sprite")
    test.call("onlr.setValues", "nodes/start.lua", { node().id }, "onlr.animation", { first = "walk" }, "Play First", "")
    test.call("onlr.play")
    test.waitUntil(function()
      return said("walk shows 9,0 8x8") and said("walk shows 18,0 8x8")
    end, 30, "the game plays walk")
    save({ { GREEN, 100 }, { RED, 100 }, { RED, 100 }, { BLUE, 200 } }, { { name = "walk", from = 1, to = 4 } })
    test.waitUntil(function()
      return #frames().frames == 4
    end, 10, "the workspace shows the new frames")
    test.waitUntil(function()
      return said("walk shows 27,0 8x8")
    end, 10, "the running game plays them")
    test.match(node().components.onlr.animation.animations, held, "the mark and Loop stay")
    test.call("onlr.stop")

    test.wait(0.5)
    test.match(test.errors(), {}, "no plugin failed")
    for _, entry in ipairs(test.call("console.entries")) do
      assert(entry.level ~= "error", "the console says something is wrong: " .. entry.text)
    end
  end,
}
