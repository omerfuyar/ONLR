# ONLR's copy of lua-state-machine

This is kyleconroy's [lua-state-machine](https://github.com/kyleconroy/lua-state-machine), `statemachine.lua`, at commit
96fc10e, the version that the package's manifest names, with its licence. It is changed in two places, as DESIGN.md, section
11.2, lets ONLR change a library rather than work around it. ONLR maintains it.

Each change is marked with a comment that starts with `ONLR:`. To take a newer version, copy its file here and make the same
changes:

1. `machine:can(e)` read `event and event.map[self.current] or event.map['*']`, which indexes `nil` for an event that the
   machine does not have, so `can` and `cannot` of an unknown event failed with Lua's error. The `or` is inside the
   parentheses: `event and (event.map[self.current] or event.map['*'])`, so such an event cannot be fired, and `can`
   returns false.
2. `machine:todot(filename)` wrote its file with Lua's `io.open`, which cannot write inside a `.love` and writes into the
   folder that LÖVE started in. Where `love.filesystem` is there, it gathers the lines and writes them with
   `love.filesystem.write`, into the game's save folder.

Then run the `statemachine` sample's test, which checks both.
