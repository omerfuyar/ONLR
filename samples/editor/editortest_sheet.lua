-- The editor's test of a sprite's part, picked on its sheet (DESIGN 13.14, 16): a click takes a picture or a cell of a grid, a drag a box or one of
-- the part's edges, for every chosen node with the same image; and a picture that is dragged out of the sheet becomes a node.

local help = dofile("editorhelp.lua")
local check, panelOf, waitUntil = help.check, help.panelOf, help.waitUntil

local FILE, IMAGE = "nodes/things.lua", "images/things.tga"
local ANIMATION = 6 -- the workspace's number
local WIDTH, HEIGHT = 48, 32

-- The sheet: a ring with a dot inside it, a block, two pixels that touch at a corner, and a gate that a dot stands in, with its head above it.
local seen = {}
local function put(x1, y1, x2, y2, shown)
  for y = y1, y2 do
    for x = x1, x2 do
      seen[y * WIDTH + x] = shown ~= false or nil
    end
  end
end
put(2, 2, 9, 9)
put(3, 3, 8, 8, false)
put(5, 5, 5, 5)
put(20, 4, 27, 11)
put(36, 4, 36, 4)
put(37, 5, 37, 5)
put(4, 20, 5, 29)
put(12, 20, 13, 29)
put(4, 28, 13, 29)
put(8, 17, 8, 24)
local pixels = {}
for y = 0, HEIGHT - 1 do
  for x = 0, WIDTH - 1 do
    pixels[#pixels + 1] = seen[y * WIDTH + x] and "\40\120\240\255" or "\0\0\0\0"
  end
end
-- a TGA of 32 bits without packing, from its top left
help.write(IMAGE, string.char(0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, WIDTH, 0, HEIGHT, 0, 32, 0x28) .. table.concat(pixels))

local function thing(id, name, x, image)
  return ([[{ id = "%s", name = "%s", posX = %d, posY = 40, components = { onlr = { sprite = { image = "%s" } } } },]]):format(id, name, x, image)
end
help.write(FILE, ([[
return {
  format = 1,
  id = "th1n00",
  name = "Things",
  children = { %s %s %s { id = "pl41n0", name = "Plain" } },
}
]]):format(thing("th1ng1", "One", 40, IMAGE), thing("th1ng2", "Two", 80, IMAGE), thing("c01n00", "Coin", 120, "images/coin.png")))

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    test.call("onlr.openFile", FILE)
    test.call("ecs.workspace.switch" .. ANIMATION)
    test.wait(0.1)
    local sheetId, viewId, treeId = panelOf(test, "onlr.sheet", ANIMATION), panelOf(test, "onlr.view", ANIMATION), panelOf(test, "onlr.hierarchy", ANIMATION)
    local function sheet()
      return test.panel(sheetId).test
    end
    local function file()
      return assert(loadstring(test.call("onlr.text", FILE)))()
    end
    local function sprite(i)
      return file().children[i].components.onlr.sprite
    end
    -- a sprite's part as "x,y width,height", and the whole image as "whole"
    local function part(i)
      local quad = sprite(i).quad
      return quad and quad.width and ("%d,%d %d,%d"):format(quad.x or 0, quad.y or 0, quad.width, quad.height) or "whole"
    end
    -- a pixel's middle in the window
    local function at(x, y)
      local box, image = test.rect(sheetId), sheet().image
      local zoom = image.width / WIDTH
      return box.x + image.x + (x + 0.5) * zoom, box.y + image.y + (y + 0.5) * zoom
    end
    local function click(x, y, button, mods)
      -- presses at the same place soon after each other count as a double click
      test.wait(0.7)
      local wx, wy = at(x, y)
      test.click(wx, wy, button, mods)
      test.wait()
    end
    local function drag(x1, y1, x2, y2, shift)
      local ax, ay = at(x1, y1)
      local bx, by = at(x2, y2)
      test.press(ax, ay, 1, shift and "Shift" or nil)
      test.move((ax + bx) / 2, (ay + by) / 2)
      test.move(bx, by)
      test.release(bx, by)
      test.wait()
    end
    local function on(id)
      local box, r = test.rect(sheetId), sheet().rects[id]
      check(r, "Sheet shows " .. id)
      return box.x + r.x + r.width / 2, box.y + r.y + r.height / 2
    end
    local function typed(id, text)
      test.click(on(id))
      test.key("Ctrl+A")
      test.text(text)
      test.key("Return")
      test.wait()
    end

    -- a node without a sprite gets one from the panel
    test.call("onlr.choose", FILE, { "pl41n0" }, false, false)
    test.wait(0.1)
    check(sheet().image == nil, "no sheet shows for a node without a sprite")

    -- the pictures: pixels that touch, also at a corner, with what stands in their rectangle
    test.call("onlr.choose", FILE, { "th1ng1" }, false, false)
    check(waitUntil(test, function() return sheet().image ~= nil end, 10), "the sheet shows")
    test.match(#sheet().pictures, 4, "the pictures: the ring with its dot, the block, the two pixels, and the gate with what stands in it")
    test.match(part(1), "whole", "at first the sprite shows all")
    click(3, 4)
    test.match(part(1), "2,2 8,8", "a click in the ring's empty middle takes the ring")
    click(36, 4)
    test.match(part(1), "36,4 2,2", "two pixels that touch at a corner are one picture")
    click(5, 22)
    test.match(part(1), "4,17 10,13", "the gate comes with what stands in it")
    test.key("Ctrl+Z")
    test.match(part(1), "36,4 2,2", "each is one step of Undo")
    click(44, 28)
    test.match(part(1), "36,4 2,2", "a click on an empty place changes nothing")

    -- a box, from an empty place, and over a picture with Shift; Escape ends it
    drag(16, 1, 23, 7)
    test.match(part(1), "16,1 8,7", "a drag from an empty place takes its box")
    drag(21, 5, 24, 10, true)
    test.match(part(1), "21,5 4,6", "with Shift a box starts on a picture too")
    local ax, ay = at(16, 1)
    local bx, by = at(30, 20)
    test.press(ax, ay)
    test.move(bx, by)
    test.key("Escape")
    test.release(bx, by)
    test.wait()
    test.match(part(1), "21,5 4,6", "Escape ends a drag, which changes nothing")
    -- the edges: the right one, then the bottom right corner
    local function edge(x, y, toX, toY)
      local zoom = sheet().image.width / WIDTH
      local sx, sy = at(x, y)
      local tx, ty = at(toX, toY)
      test.press(sx - zoom / 2, sy - zoom / 2)
      test.move((sx + tx) / 2, (sy + ty) / 2)
      test.move(tx - zoom / 2, ty - zoom / 2)
      test.release(tx - zoom / 2, ty - zoom / 2)
      test.wait()
    end
    edge(25, 8, 28, 9)
    test.match(part(1), "21,5 7,6", "a drag of an edge moves it alone")
    edge(28, 11, 26, 14)
    test.match(part(1), "21,5 5,9", "a drag of a corner moves both")

    -- every chosen node whose sprite shows the image gets the part, and another image's keeps its own
    test.call("onlr.choose", FILE, { "c01n00", "th1ng2", "th1ng1" }, false, false)
    test.wait(0.1)
    click(22, 6)
    test.match({ part(1), part(2), part(3) }, { "20,4 8,8", "20,4 8,8", "whole" }, "the chosen nodes of the same image")

    -- the room around a picture, and the origin in the middle
    test.call("onlr.choose", FILE, { "th1ng1" }, false, false)
    test.wait(0.1)
    typed("space", "3")
    test.click(on("middle"))
    test.wait()
    click(3, 4)
    test.match({ part(1), sprite(1).origin }, { "0,0 13,13", { x = 6, y = 6 } }, "3 pixels around it, up to the image's edge, and its middle on a whole pixel")
    test.match(sprite(2).origin, nil, "a node that is not chosen keeps its origin")

    -- a grid: cells in place of pictures, as large as the part at first
    click(22, 6)
    test.click(on("grid"))
    test.wait()
    typed("width", "8")
    typed("height", "8")
    click(17, 1)
    test.match(part(1), "16,0 8,8", "a click takes a cell")
    drag(17, 1, 30, 12, true)
    test.match(part(1), "16,0 16,16", "a drag with Shift takes the cells that it goes over")
    typed("gap", "2")
    click(22, 12)
    test.match(part(1), "20,10 8,8", "cells with a gap between them")
    test.click(on("grid"))
    test.wait()

    -- the whole image, by the right click's menu
    click(30, 20, 3)
    test.choose("Show whole image")
    test.wait()
    test.match(part(1), "whole", "the whole image again")

    -- a picture that is dragged out is a node with its part: on the view at the pointer, and in the hierarchy among the nodes
    typed("space", "0")
    test.click(on("middle"))
    test.wait()
    local function out(x, y, toX, toY)
      test.wait(0.7)
      local sx, sy = at(x, y)
      test.press(sx, sy)
      test.move(sx + 12, sy)
      test.move(toX, toY)
      test.wait(0.1)
      test.release(toX, toY)
      test.wait(0.1)
    end
    local view = test.rect(viewId)
    out(3, 2, view.x + view.width / 2, view.y + view.height / 2)
    local made = file().children[5]
    check(made, "the view takes a dragged picture")
    test.match({ part(5), sprite(5).image, made.name, made.posX ~= nil }, { "2,2 8,8", IMAGE, "Things", true }, "the node of the picture")
    test.match(part(1), "whole", "the node that was chosen keeps its part")
    test.match(test.panel(treeId).test.chosen, { made.id }, "the new node is chosen, and the sheet goes on with it")
    local tree = test.rect(treeId)
    local row = test.panel(treeId).test.marks["th1ng1:hidden"]
    check(waitUntil(test, function() return sheet().image ~= nil end, 5), "the sheet shows the new node's part")
    out(22, 6, tree.x + 60, tree.y + row.y + row.height / 2)
    local inside = file().children[1].children
    check(inside and inside[1].components.onlr.sprite.quad.x == 20, "the node hierarchy takes one too, into the node that it lands on")

    help.noFault(test)
  end,
}
