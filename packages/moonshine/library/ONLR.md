# ONLR's copy of moonshine

These are the files of vrld's [moonshine](https://github.com/vrld/moonshine), at the commit that the package's manifest
names, with its licence. They are changed so that a chain changes only what it draws, as every group in ONLR does, and so
that its effects measure the chain's own size, not the window's (DESIGN.md, sections 11.2, 11.3 and 11.11). ONLR maintains
them.

Each change is marked with a comment that starts with `ONLR:`. To take a newer version, copy its files here and make the
same changes:

1. `chain.draw`, in `init.lua`, clears its first canvas to transparent, `love.graphics.clear(0, 0, 0, 0)`, before it draws
   the scene into it. moonshine cleared it to LÖVE's background colour, so the chain's picture covered all that drew before
   it, as the nodes before a `moonshine.chain`'s node. Its effects then draw the picture over what is below it, with its
   alpha. A chain that draws a whole scene, as moonshine's own examples do, looks the same.

2. `init.lua` gives moonshine `getWidth`, `getHeight`, `getDimensions` and `newCanvas`, which give the size of the chain
   whose effect is being made, set or drawn, and the window's outside a chain, as `love.graphics`' do. Each chain keeps its
   size, which `resize` now changes too, and measures it while it makes an effect (`chain.next`), while a setter of the
   effect runs, and while it draws, but not while the scene draws inside it. The effects that measured the window call
   these in place of `love.graphics`': `boxblur`, `chromasep`, `fastgaussianblur`, `filmgrain`, `gaussianblur`, `glow`
   and `scanlines`. So a chain that draws into a canvas of another size, as `push.screen`'s, measures that canvas, and
   `moonshine.chain` no longer replaces LÖVE's functions to make them do so.

Then run the `effects` sample's test, which checks that what drew before a chain is not covered, and that the effects
measure the canvas that the chain draws into while LÖVE's functions stay its own.
