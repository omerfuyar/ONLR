# ONLR's copy of binser

This is bakpakin's [binser](https://github.com/bakpakin/binser), `binser.lua`, at the version that the package's manifest
names, commit 30e5959, with its licence. It is changed so that its files work in a LÖVE game, as every library in ONLR must
(DESIGN.md, section 11.2). ONLR maintains it.

Each change is marked with a comment that starts with `ONLR:`. To take a newer version, copy its file here and make the same
changes:

1. `writeFile` and `appendFile`, through `serialize_to_file`, and `readFile` opened their path with Lua's `io.open`, which
   cannot write inside a `.love`, and reads a path from the folder that LÖVE was started from, not the game's. Where
   `love.filesystem` is there, they serialize to a string and give it to `love.filesystem.write` or `append`, in the game's
   save folder, and `readFile` reads with `love.filesystem.read`, which looks in the save folder, then in the game's own
   files. Elsewhere they use `io.open`, as before.

The package's `save.lua` uses `serialize` and `deserializeN` alone, with `love.filesystem`. Then run the `save` sample's
test, which writes and reads a save and checks `writeFile` and `readFile` in the save folder.
