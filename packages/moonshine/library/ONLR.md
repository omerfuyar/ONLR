# ONLR's ports of moonshine

vrld's [moonshine](https://github.com/vrld/moonshine), at the commit that the package's manifest names, builds its effects as
shaders from Lua, and draws them in a chain of its own. ONLR's `onlr.shader` shades a group in passes (DESIGN.md, sections 10
and 11.11), so the package holds moonshine's shaders as GLSL files instead, in `effects/`, one for each pass, which a pass of
`onlr.shader` names. `LICENSE.txt` is moonshine's licence, MIT; a few of its effects are in the public domain.

What changed from moonshine's code:

1. Each effect is one GLSL file of the shader that moonshine built, with its parameters as externs whose notes give the
   inspector their ranges and defaults (DESIGN.md, section 6.7). The parameters that moonshine's setters turned into other
   values are the values themselves: a blur's `direction` in the game's pixels, which are the screen's divided by the
   engine's `dpiscale` (DESIGN.md, section 6.7), and a colour from 0 to 1.
2. The blurs, whose loops moonshine unrolled from Lua for each `sigma` or `radius`, loop up to a fixed number and pass over
   the steps beyond it, as GLSL ES needs: `blur.glsl` up to a `sigma` of 10, `boxblur.glsl` up to a `radius` of 20. God
   rays loop up to 100 `samples`.
3. A blur of two directions is two passes of one file; the manifest's effects give both at once. Glow is four passes:
   `glow-bright.glsl`, two of `blur.glsl`, and `nodes.glsl` with the blend `add`, which adds back the picture of the nodes
   that `onlr.shader` gives a pass as `nodes`. So a glow adds onto its nodes as they drew, not onto what the passes before
   it made, as moonshine's did.
4. Film grain and sketch read noise from a function of the pixel in place of moonshine's random texture; film grain moves
   with the engine's `time`.
5. `fastgaussianblur` is left out: `blur.glsl` does what it did. The palette names of `dmg` are not kept: its four colours
   are values, the first Game Boy's by default.
6. `onlr.shader` gives the effects the picture's colours not multiplied by their alpha (DESIGN.md, section 10), so an effect
   changes the colour alone and keeps the pixel's alpha. Those that mix several pixels count each by its alpha.

To take a newer version, compare moonshine's effects with these files and change them the same way, then run the
`effects` sample's test.
