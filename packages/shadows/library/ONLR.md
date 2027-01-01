# ONLR's copy of Shädows

These are the files of [Shädows](https://github.com/matiasah/shadows)'s `src/shadows/`, at commit `2567484`
(`25674842492553b0fe9e8acc66e05373cff89889`, of 2026-11-27, the manifest's `library.commit`), with its licence. They are
changed so that the library sets no global, as every library in ONLR must (DESIGN.md, section 11.2), and so that it loads from a package's folder. ONLR maintains them.

Each change is marked with a comment that starts with `ONLR:`. To take a newer version, copy its `src/shadows/` here
and make the same changes:

1. Each file that starts with `module("shadows.X", package.seeall)` gets this line in its place, which keeps what the
   file defines in a table of its own, as `module` did, without the global `shadows` that `module` makes:

   ``` lua
   setfenv(1, setmetatable({}, { __index = _G })) -- ONLR: was module("shadows.X", package.seeall), which set the global shadows
   ```

   With sed, from this folder:

   ``` sh
   grep -rl '^module("shadows' --include='*.lua' . | xargs sed -i -E 's/^module\("(shadows[^"]*)", package\.seeall\)$/setfenv(1, setmetatable({}, { __index = _G })) -- ONLR: was module("\1", package.seeall), which set the global shadows/'
   ```

2. `init.lua` finds its files under `packages/` too, where a package's folder is, after its own test of `src/`.
3. `init.lua` preloads `shadows.BodyTransform`, which upstream finds by its path from the game's folder.
4. `Shaders.lua`'s `AberrationShader` declares `extern float Aberration;` without upstream's `= 2.0`, which a phone's
   GLSL ES refuses, and sends 2.0 after it is made.
5. `Shaders.lua`'s `DropShadows` names its `extern vec2 textureSize` `shadowTextureSize`, and `Functions.lua` sends that
   name: GLSL 1.30 and later have a function `textureSize`, so a stricter compiler, such as Windows drivers', refuses
   the shader with "textureSize redeclared".
6. `LightWorld.lua` adds an empty `LightWorld:DrawNormals(Light)` callback (beside `DrawShadows` and `DrawSprites`),
   and `Light.lua` invokes it on `self.Canvas` right after compositing `ShadowCanvas`, so `shadows.normal` shades
   sprites with crisp surface detail unaffected by penumbra blur.
7. `Light.lua` adds `Light:InvalidateAppearance()`, which marks `AppearanceChanged = true` without rebuilding shadow
   geometry or penumbras, so ONLR components never write protected library fields directly.
8. `ParticleLight.lua` adds `ParticleLight:SetDrawTransform(fn)`, which lets `shadows.particles` position world-space
   and scaled local-space particle systems inside `DrawLight` without overriding library methods or reading internal fields.

Until `ccb3597`, `LightWorld.lua` got a `GetCanvas()` too, so the package could draw the light turned with a camera.
Since `2e08991`, upstream gives it: a world's `GetCamera()` is its `LightCamera`, whose `Canvas` is documented.

Then run the `lights` sample's test, which checks that the library sets no global, and that every shader is valid as
GLSL ES.
