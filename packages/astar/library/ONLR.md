# ONLR's copy of astar

This is xiejiangzhi's [astar](https://github.com/xiejiangzhi/astar), `astar.lua` and the `binaryheap.lua` that it ships, at
commit 0684717, the version that the package's manifest names. `LICENSE` is astar's; `LICENSE-binaryheap` is that of Thijs
Schreijer's [binaryheap.lua](https://github.com/Tieske/binaryheap.lua), which astar's `binaryheap.lua` is a copy of. It is
changed in two places, as DESIGN.md, section 11.2, lets ONLR change a library rather than work around it. ONLR maintains it.

Each change is marked with a comment that starts with `ONLR:`. To take a newer version, copy its files here and make the same
changes:

1. `astar.lua` required its heap as `require('binaryheap')`, a module at the top of Lua's path, which a package's `library/`
   is not. It requires it by its own module's name, `(...):gsub('astar$', 'binaryheap')`, so it is found beside it.
2. `astar.lua` kept its open nodes in a plain heap ordered by `f_score[a] < f_score[b]`, and pushed a node again when a
   cheaper way to it was found. The heap's order was read from a table that changed under it, and a node was held twice, so a
   path could cost more than the cheapest. It keeps them in binaryheap's unique heap, `minUnique`, by their f score: a new node
   is inserted, and an open one is moved with `update`.

Then run the `paths` sample's test, which checks both: its paths cost what a search of every cell finds.
