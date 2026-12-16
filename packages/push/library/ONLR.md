# ONLR's copy of push

These are the files of Ulydev's [push](https://github.com/Ulydev/push), at the version that the package's manifest names,
with its licence. They are changed so that push leaves the window as the game's manifest made it, and so that its bars do
not colour the game (DESIGN.md, sections 11.2 and 11.10). ONLR maintains them.

Each change is marked with a comment that starts with `ONLR:`. To take a newer version, copy its `push.lua` here and make
the same changes:

1. The setting `keepwindow`, `false` in `defaults`, makes `setupScreen` leave the window's mode alone. push set it at each
   setup, from its own `fullscreen`, `resizable` and `highdpi`, and LÖVE may make the window anew when its mode is set.
   `push.screen` sets it, as the manifest owns the window (DESIGN 3.2).
2. `finish` draws the bars itself, with the new `push:drawBorders()`: rectangles of the border's colour around the game, in
   the window's pixels. push set LÖVE's background colour to the border's colour instead, at each frame, so the bars were
   the window's cleared pixels, and so was the game where nothing drew.

Then run the `screen` sample's test.
