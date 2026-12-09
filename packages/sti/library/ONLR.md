# ONLR's copy of STI

These are the files of karai17's [Simple Tiled Implementation](https://github.com/karai17/Simple-Tiled-Implementation),
at the version that the package's manifest names, with its licence. They are changed so that the library sets no global,
as every library in ONLR must (DESIGN.md, section 11.2, rule 4), so that a map makes no canvas that it does not draw
through, so that a map tells when a tile changes, so that a tile can be put where there was none, and so that a map given as a table finds its images. ONLR maintains them.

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

3. `Map:setLayerTile`, in `init.lua`, calls the map's `onTileChanged(layer, x, y)` after it changed a tile, when the
   map has one. `sti.map` sets it, and tells its node `tileChanged`, so `sti.bump` and `sti.physics` make that tile's
   collision again (DESIGN 11.7). STI had no way to tell that a tile changed:

   ``` lua
   -- ONLR: tells whoever loaded the map that a tile changed, so what collides with it follows
   if self.onTileChanged then
   	self.onTileChanged(layer, x, y)
   end
   ```

4. `Map:setLayerTile`, in `init.lua`, called `addNewLayerTile(layer, tile, x, y)` for a place that held no tile, which
   takes a chunk before the tile, so putting a tile where there was none failed, and so did gid 0 there, which puts none:

   ``` lua
   elseif tile then
   	self:addNewLayerTile(layer, nil, tile, x, y)
   ```

5. `new` and `STI.__call`, in `init.lua`, take a fifth argument, `folder`: a map given as its table names its tilesets'
   images from that folder, as a map given as a file does from its own. STI named them from the project's top. `sti.map`
   gives the table that `onlr.readData` reads, so the editor's preview draws a map as the Tile workspace holds it, saved
   or not (DESIGN 11.7):

   ``` lua
   dir = folder or ""
   ```

Then run the `tilemap` sample's test, which checks that loading such tiles sets no global.
