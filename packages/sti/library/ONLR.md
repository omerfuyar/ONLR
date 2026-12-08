# ONLR's copy of STI

These are the files of karai17's [Simple Tiled Implementation](https://github.com/karai17/Simple-Tiled-Implementation),
at the version that the package's manifest names, with its licence. They are changed so that the library sets no global,
as every library in ONLR must (DESIGN.md, section 11.2, rule 4), and so that a map makes no canvas that it does not draw
through. ONLR maintains them.

Each change is marked with a comment that starts with `ONLR:`. To take a newer version, copy its files here and make the
same changes:

1. `Map:setAtlasTiles`, in `init.lua`, which makes the tiles of an image collection, wrote each tile's terrain into the
   global `terrain`, which it never declared, so loading such a map set it, and a tile without terrain took the one
   before it. `terrain` is a local of each tile:

   ``` lua
   local terrain -- ONLR: was the global terrain, which every tile of an image collection set
   ```

   `Map:setTiles`, beside it, declares its own already.

2. `Map:resize`, in `init.lua`, keeps the size that it is given, `canvasWidth` and `canvasHeight`, and `Map:draw` makes
   the canvas of that size when it first draws, and after each resize. STI made a canvas of the window's size for each
   map when it loaded, and again at each resize, which only its own `draw` uses: `sti.map` draws each layer itself
   (DESIGN 11.7), so a game of many maps, as a phone's, kept a canvas of the window's size for each, for nothing.

Then run the `tilemap` sample's test, which checks that loading such tiles sets no global.
