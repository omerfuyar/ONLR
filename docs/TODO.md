# ONLR TODO

What is not decided yet, and work that is waiting. When an item is settled, write the decision into [DESIGN.md](DESIGN.md), and into [GUIDE.md](GUIDE.md) when a user sees it, and remove it from here.

## Next

**Direction decided on 2026-12-15:**
- **Platforms:** Linux, Windows and Android stay active; macOS and iOS wait until a Mac is at hand; Web waits for the future.
- **Versions:** do not plan around backward compatibility or a 1.0 milestone — replace a weaker design whenever a better one is found.

Chosen by the owner on 2026-12-31, to be built in this order, each planned with the owner first:
1. **Animation workspace** (under [Editor](#editor)).
2. **Support for agents and headless services** (under [Tasks](#tasks)).
3. **UI workspace** (under [Editor](#editor)): the node view framed to the screens' sizes, for menus and HUDs.

After them: open package limits, editor polish and later platforms (sections below).

## Engine

- **Additional packages (ideas):** `peachy` for Aseprite sprite-sheet files; `ripple` for tag-based sound groups; a particle editor panel (similar to Hot Particles).
- **Shaders (open limits, DESIGN 6.7, 6.8, 10):**
  - `time` precision on phones whose pixel shaders lack high precision (wrapping period vs jump).
  - A `bool` pin kind in ira-shaders (currently `number` 1 or 0).
  - Shaded filled `onlr.shape` batching: rectangles as a white image's quads if mesh draw calls ever hurt.
  - Gradients and noise: per-stop blend, linear-light blending, gradients declared and read in ira-scripts, and 3D or auto-animated noise.
- **Marks of a text, for later (DESIGN 10.1):** marks that change font, size, bold/italic, or embed inline images (`[font]`, `[scale]`, `[image]`).
- **Loading ahead, ideas for later (DESIGN 7.5):** preloading dynamic file lists not named in node files.

## Runner and link

- **The offscreen driver elsewhere:** checked on Linux with NVIDIA (system LÖVE 11.5 and AppImage) and headless Mesa software rendering (needs EGL); not checked on Intel or AMD GPUs.
- **The game in a panel (for later, DESIGN 12.1):** running Play inside an editor panel via `love.graphics.captureScreenshot`, frame pacing without a window, and forwarding keys, text, pointer modes, gamepads and desktop size.
- **More that a running game takes (for later, DESIGN 12.7):** the languages, and the files that a script reads with `onlr.readData`; code, images, sounds, fonts, shaders, tilesets and node files go in already.
- **Previews of node files (for later, DESIGN 12.3):** rendering small thumbnails of node files for Files and Viewer.
- **A debugger:** not planned; errors report file, line and stack (DESIGN 12.2).
- **macOS shared memory (left, DESIGN 12.4):** `runner/memory.lua` shared memory is checked on Linux and Windows only; macOS needs verification (falls back to the link otherwise).

## Editor

- **Animation workspace (planned with the owner on 2026-12-31, DESIGN 11.5):** a sixth workspace, Animation, for the chosen node's `anim8.animation`.
  - The sprite sheet with the grid's frames over it: a click or a drag over frames adds them to the chosen animation.
  - Under it, the animation's frames as a strip whose widths are their times: a drag of a frame's right edge makes it longer, and the seconds can be typed.
  - A frame can have a named mark, such as `hit`, which goes with the frame when it moves: when the game shows the frame, the node is told `animationMark(name, mark)`.
  - The switch Follow states, off by default: when the node's state machine enters a state that an animation is named as, that animation plays. A state without one changes nothing. The owner chose this over a field for the animation in each state's box.
- **What a state does (DESIGN 11.17, 13.13):** a state is a name, and scripts and ira-scripts do what it means by `stateChanged`. On 2026-12-31 the owner thought of a file type for state machines, with blocks inside each state as the graphs have, and asked which way is better. The recommendation, not yet the owner's choice, is to keep the machine a component's values: node files share it already, and with a file its logic would have two places. Blocks inside a state can still be added to the diagram later, when games show that `stateChanged` is not enough.
- **The diagram's arrows, for later (DESIGN 13.13):** an arrow that bends around a box in its way; and an arrow that is taken after a time, which a script or `tick.timers` does now.
- **Inspector curves and gradients (open limits, DESIGN 6.2, 11.6):** broken tangents (two independent handles per curve point); marking the eight LÖVE sample stops on `ui.gradient` (needs grid support in OpenECS-std).
- **Look, feel and platform reports (open):**
  - External drag-in from another app shows no ghost (the OS provides files only at drop); folder icons in Files tree (set aside).
  - Unconfirmed Windows/Wayland reports to re-check with the owner: Shader workspace Preview staying empty until resized on Windows; opening an ira-script from Files not selecting its holder node on Windows; long dropdown clipping on Wayland (not seen on sway on 2026-12-30, where a list of 41 opens above when there is more room, and scrolls).
- **Graphs, left for later (DESIGN 6.8, 13.9):**
  - Private graph variables hidden from Inspector; a restarting `delay`.
  - `component.forget(name)` so changing an ira-script rebuilds one type instead of restarting the preview (~0.1 s).
  - The Script workspace's node view dropdown bar covers the top of the view (needs title-bar dropdown support in OpenECS).
  - Engine/compiler limits listed in DESIGN 6.8 (60-character Lua path truncation, untyped Message/Send arguments, touch `id`, runtime `nil` Get Component, static property kind on Get/Set, duplicated multi-flow blocks, unsupported `group`/`list`/`component`/`values` properties).
  - Investigate flaky turn-snap check in `samples/editor/editortest_nodeview.lua` (`"the turn snaps to 40 degrees"`) if it recurs.
- **Candidate editor ideas (from Unity, undecided):**
  - Files: favorite folders.
  - Dedicated panels: sprite-sheet quad cutter; animation timeline.
- **Hot parts of the editor in C (undecided):** measured on 2026-12-26 with a node file of 5050 nodes in Release: a step of a drag takes 9 ms, a click 5 ms, an undo and the end of a drag 60 ms, of which a third is the preview's bounds of every node, which come as text after the whole file went to it (12.3), and a fifth the file's reading (candidates: `format.write` and tree building vs OpenECS-std `ui` in C; keep single source of truth with the Lua engine).
- **Workspaces for later (DESIGN 13.1):** Animation, UI (framed to screen sizes), Sound, and an optional Running game workspace.
- **Video in the asset viewer:** Ogg Theora decoding in OpenECS-std `video` (LÖVE plays Ogg Theora; `video` currently reads MPEG-1 only).

## Export

- **Windows 32-bit and ARM:** not planned unless asked for.
- **macOS (for later):** bundling into `love.app` and updating `Info.plist`; signing waits for a Mac.
- **iOS (waits for a Mac):** download `love-11.5-ios-source.zip` and `love-11.5-apple-libraries.zip` under Needs, unify `android.packageId` into shared `appId` (decided 2026-12-04); open whether ONLR stops at an Xcode project or runs `xcodebuild` on macOS.
- **Web:** not planned until LÖVE has an official maintained web target.

## Libraries

- **Open package limits (DESIGN 11.4–11.18):**
  - `baton`: Inspector listening for a key/button press to bind.
  - `shadows`: heights, rooms, stars, height maps.

## LÖVE

- **LÖVE 12.0:** not released yet (new default font, removed 11 deprecations, SDL3); decide supported versions once released.

## OpenECS and OpenECS-std

- **Open points of the generic audit of 2026-12-02:** each waits for a tool that needs it, and is planned with the owner first.
  - A list of the open panels, as `ecs.layout.findByType` gives one of them; how large a newly opened panel is, and a least size that a panel type names.
  - Loaders that read a file's bytes, as `image.decode` does, for audio, gltf and video; and a language of another plugin's for `syntax`, whose grammars are compiled in.
  - A kind of file that is only at the top of the project: `levels/nodes/a.lua`, which a game does not read, shows as a node file in Files (`fs.registerKind`).
  - ui's own texts in another language than English, such as "Nothing matches"; and console's settings `show` and `sort`, whose values are their labels.
  - A folder that the user chooses for OpenECS's files.

## Tasks

- **Support for agents (planned with the owner on 2026-12-19):**
  - **Remaining editor services (`plugins/onlr/services.lua`):** play/stop and reading errors/console; screenshots of a node file or running game; running tree, reading/setting runtime values (12.6); adding packages (13.2); export (14).
  - **Decisions before setting `outside = true` for OpenECS `--call` (tried 2026-12-26):**
    - **Saving:** save automatically after each edit call, take a `save` argument, or rely on `onlr.save` (which only helps long-lived `mcp` sessions, not single `--call` runs).
    - **Failures:** return `{ ok = false, error }` (exit 0) or return `nil, err` (OpenECS DESIGN 1.4, exit 1), and whether `onlr.check` exits 1 when it finds errors.
  - **Agent instructions:** ship `agents/ONLR.md` and skills in ONLR's install folder for OpenECS-std's `mcp` plugin, plus a `GUIDE.md` section on CLI/agent usage.
- **Package managers (after 1.0.0 of ONLR and OpenECS):**
  - Secondary channels (owner-maintained): AUR `onlr-bin`, winget portable manifest, Scoop bucket, Flathub (AppStream `metainfo.xml` + sandbox permissions), Snap, Chocolatey.
  - Primary distro repositories (Arch, Debian/Ubuntu, Fedora): system LÖVE default via `onlr.love`, standalone OpenECS package, static `.desktop`/icon/`metainfo.xml`, source tarball with submodules, non-prerelease version.
- **Checks' speed notes:** `gallery` software shadows (~17 s CI), `animation` cold start (~6 s CI).
- **LÖVE version migration prompt:** offer to migrate a project naming another LÖVE version (DESIGN 15.1).
- **Rulesets:** owner imports `.github/rulesets/` in repository settings.

## Review

Recommendations from reviews of what was merged since 2026-12-27, `af8af70` to `ea7a557`, updated 2026-12-31. P1 is a bug, or a design flaw that grows with each feature; P2 is worth doing before the first release; P3 when the code is touched. Each was checked at the lines it names. An item marked **Design** is a choice for the owner, who makes it when the item is built: it names the ways.

**Engine and packages**

- **P1 · `Grid:_animate` uses a stale `tileset` reference after `_flush()` swaps the tileset.** `packages/onlr/components/grid.lua:308-326` Captures `local tileset = self._batchOf` before calling `self:_flush()`. Swapping `grid.tileset` and dirtying a cell in the same frame rebuilds `self._batch`/`self._moving` with the new tileset, then animates it with the old tileset (corrupting quads or crashing `SpriteBatch:set`). Re-read `tileset = self._batchOf` after `_flush()` and bail when `self._batchOf ~= self.tileset`. Size: S.
- **P1 · `Grid:_fresh()` drops `tileChanged` events when called before `Grid:update()`, and `Grid:getVersion()` returns stale revisions.** `packages/onlr/components/grid.lua:331-355, 951, 975-977` `draw()`, `get()`, `getTiles()`, and `set()` call `_fresh()` with `changed = nil`, consuming `grid.cells` diffs without recording them so `bump.body`/`physics.collider` miss `tileChanged`; and `getVersion()` never calls `_fresh()`, leaving `astar.mover` blind to same-frame `grid.cells` edits. Accumulate diffs in a persistent pending list inside `_fresh()`, drain in `update()`, and call `self:_fresh()` in `getVersion()`. Size: S.
- **P1 · `onlr.save.restore` runs lifecycle callbacks out of order for recreated `newNode` trees and replaced `tree.top` dynamic nodes.** `packages/onlr/library/save.lua:586-690`, `packages/onlr/library/tree.lua:91-92` Saved spawns under a recreated `newNode` enter immediately before their parent `newNode` and before Pass 2 resolves refs; Pass 3 calls `life.enter` per `newNode` instead of across the subtree; and doomed `tree.top` dynamic nodes run `disable()`/`destroy()` after their replacements enter, clobbering global state such as `smiti18n.language`. Call `life.takeOut` right after destroying old `tree.top` dynamic nodes, keep recreated `newNode` subtrees detached until Pass 2 finishes, and enter them together in one `life.enter`. Size: M.
- **P1 · `onlr.save` loses `nil` overrides for `file`/`nodeFile` and creates hole-ridden arrays in `list`s of refs or runtime assets.** `packages/onlr/library/save.lua:153-175, 258-264` Clearing a base `file`/`nodeFile` property to `nil` omits it from `state.values` and reverts on restore; a runtime asset inside a `newNode`'s `list(image)` writes `nil` holes that crash `checks.isList` on restore; missing refs in `list(node)` leave gaps that truncate trailing refs on the next snapshot. Encode `nil` `file`/`nodeFile` as `""` and compact `list` encode/decode outputs. Size: S.
- **P1 · `onlr.layers` commits partial module state before validating `manifest.collisions` and `manifest.shadows`.** `packages/onlr/library/layers.lua:93-144` Assigns `names, indexByName, bitByIndex` before calling `loadMatrix`; if validation fails and is caught, later `onlr.layers.*` calls treat the broken manifest as valid. Validate into locals and commit atomically at the end. Size: S.
- **P1 · `shadows` components violate DESIGN 11.2 by writing undocumented/protected Shädows fields and monkey-patching `ParticleLight.DrawLight`.** `packages/shadows/components/light.lua:89-92`, `particles.lua:57-91`, `normal.lua:98-105`, `world.lua:77` Components stamp `_onlrHeight` onto library objects, mutate `@field protected AppearanceChanged`, read `lit.Lights`/`light.ShadowMask` directly, and replace `light.DrawLight` per instance. Add marked `ONLR:` hooks in `packages/shadows/library/Light.lua` and `ParticleLight.lua`, document in `library/ONLR.md`, keep height in a world weak table (or `ONLR:` helper), and call public getters. Size: S.
- **P1 · Design · `flux.tweens`: empty or duplicate declarative tween names preview live in Node view but silently skip or drop entries at runtime.** `packages/flux/components/tweens.lua:53, 181-201, 290-378` `start()` skips unnamed entries and `findEntry()` returns only the first duplicate. Ways: (A, recommended) reject empty and duplicate tween names with an explicit error matching `anim8.animation`/`audio.mixer`, and match in `updateEditor`; or (B) allow duplicate names to play a multi-property group under one `play(name)` call (complicates single `flux.Tween` return / `:oncomplete`). Size: S.
- **P1 · `flux.tweens`: declarative `alpha` tweens bypass flux property takeover and allocate color tables every frame.** `packages/flux/components/tweens.lua:113-118, 169-177` Each `play()` allocates a fresh `proxy = { a = sa }`, so starting `"fadeOut"` while `"fadeIn"` runs never cancels the first tween (and `setVisualAlpha` allocates `{ r, g, b, a }` per visual per frame; also related to the `tweens:stop(node)` item below). Reuse one `self._alphaProxy` per component, clone visual `color` tables once on start and mutate `[4]` in place, and prune `self._named` in `stop()`. Size: S.
- **P2 · Design · `onlr.layers` silently ignores conflicting `symmetric` flags on cached custom matrices, leaks custom matrix keys into `love.conf(t)`, and strips caller file/line.** `packages/onlr/library/layers.lua:152-174, 243`, `packages/onlr/init.lua:38-42` Ways: (A, recommended) remove per-call `symmetric` and add `onlr.layers.define(matrix, { symmetric = true })` (or error on mismatch), use error level 2/3, and only copy existing LÖVE keys in `init.lua`; or (B) keep only `collisions`/`shadows` built-in and document custom matrices as directed. Size: S.
- **P2 · Design · `loadAhead:cancel()` does not evict cancelled assets from `data.lua`'s cache (or `:release()` cloned `Source`s).** `packages/onlr/library/ahead.lua:282-284`, `packages/onlr/library/build.lua:419-430` Staying in the same root after cancelling keeps VRAM/RAM pinned indefinitely, contradicting DESIGN 7.5. Ways: (A, recommended) track keys newly loaded by the job and `data.drop()` them in `cancel()`, plus `:release()` cloned `Source`s in `discardNodes`; or (B) update DESIGN 7.5 to say cancelled assets wait until the next `loadRoot`. Size: S.
- **P2 · Build error-path leaks in `build.lua` and `instances.lua`.** `packages/onlr/library/build.lua:536-543, 623-631`, `packages/onlr/library/instances.lua:85-100` `build.step` leaves `life.building` set when `coroutine.resume` errors; and lenient/preview broken instances leave unattached nodes in `ctx.todo`, leaking `life.records` and `data.hold` counts. Clear `life.building = nil` after resume and truncate/skip unattached `ctx.todo` nodes on failed `walkFile`. Size: S.
- **P2 · `onlr.parallax` ignores `onlr.camera.view` on its own node despite `where = "above"`, and skips a parent `onlr.parallax` sharing a node with `camera.view`.** `packages/onlr/components/parallax.lua:13, 24-42` Check `self.node` for `camera.view` first, and multiply an ancestor's `parallax` factor before breaking on its `camera.view`. Size: S.
- **P2 · Design · `onlr.camera.view` reaches into `onlr.library.life` (`life.mode`) and mutates `posX`/`posY` in `_point()`, and `camera/limits.lua:30` divides by unclamped `camera.zoom`.** `packages/onlr/components/camera/view.lua:5-6, 45-60`, `packages/onlr/components/camera/limits.lua:30` Ways: (A, recommended) expose a small public preview check and non-mutating `camera:getPoint()`, and clamp `math.max(camera.zoom, 0.01)` in `limits.lua:30`; or (B) document `camera/view` as an internal exception in DESIGN 10 while still fixing `limits.lua:30`. Size: S.
- **P2 · `shadows.normal` ignores `sprite.color[4]` (ghost normal relief on faded sprites) and allocates tables on every light draw and sprite move.** `packages/shadows/components/normal.lua:127-168, 214, 244-254` Scale/skip normal draw by `sprite.color[4]` and reuse scratch vec2/vec3 and bounds tables. Size: S.
- **P2 · `suit.layout` runs unconditional per-frame `arrange()` with per-frame allocations, scales `O(2^d)` on nested auto-sized stretch layouts, and clobbers `flux.tweens` preview in `drawEditor`.** `packages/suit/components/layout.lua:131-316` Reuse scratch tables, skip redundant child passes already arranged by a parent in the same frame, and avoid unconditionally overwriting child positions in `drawEditor`. Size: M.
- **P2 · `physics.joint`: gear joint `drawMarks` skips `joint2` when `joint1` is nil, and gear `_sync` stalls when `held1`'s body is paused or both targets are disabled.** `packages/physics/components/joint.lua:340-347, 398-406` Draw `joint1`/`joint2` without `ipairs({ ... })` and register active gear joints with `physics.world` so `_sync` runs independently of `held1`/`held2` stepping. Size: S.
- **P2 · `astar.mover` runs a full recursive tree walk (`onlr.tree.findComponent`) every frame per moving unit when `finder` is unset.** `packages/astar/components/mover.lua:27-33, 89-91` Reuse `self.activeFinder` while its node is alive, active, and enabled. Size: S.
- **P2 · `smiti18n.language` polls inside exported `.love` archives, poisons `lastSnapshot` on failed `load()`, and skips validation when `language` is nil.** `packages/smiti18n/components/language.lua:133-139, 157, 174, 218, 229` Also exclude `.love` archives (`love.filesystem.getSource():match("%.love$")`), update `lastSnapshot` only after `loadFiles()` succeeds, and validate `language`/`fallback` without `ipairs({ ... })`. Size: S.
- **P2 · `bump.body:_putGrid` gives no rotated-grid warning, and `physics.collider` calls `resetMassData()` `N` times (`O(N²)`) on density change.** `packages/bump/components/body.lua:102-143`, `packages/physics/components/collider.lua:161, 195-204` Warn once via `onlr.warn` on rotated grids in `_putGrid` (matching `_box`), and hoist `resetMassData()` out of the fixture loop in `_apply`. Size: S.
- **P2 · `suit` rich-text widgets bypass `suit.theme` overrides, hardcode unscaled `setLineWidth(5)` in `checkbox.lua:48`, allocate `{}` per `label.lua:39` draw, and omit `:rich()` from ira-scripts Calls.** `packages/suit/components/button.lua:18, 38-44`, `checkbox.lua:19, 41-55`, `label.lua:17, 37-41`, `packages/suit/widget.lua:245-256` Scale checkbox stroke by `1 / scale`, remove `{}` allocation, route rich-text drawing cleanly through theme hooks, and add `---`/`---@return` method definitions for `:rich()`. Size: S.
- **P3 · Minor engine validation gaps.** `packages/onlr/components/grid.lua:788-790, 946-950`, `packages/onlr/library/property.lua:708` `Grid:setProperty` accepts `NaN`/`±Inf`, `Grid:set` adds instead of OR-ing flip letters (`"hh"` becomes `"v"`, `"dd"` crashes), and `property.convert` misses `{ path = "" }` in `list(sound)`. Size: S.
- **P3 · `flux.tweens` uses an undocumented private `_resetEditor` hook and allocates a `Transform` every frame (and hides marks at scale 0) in `drawMarks`.** `packages/flux/components/tweens.lua:407-413`, `plugins/onlr/runner/preview.lua:279`, `packages/onlr/library/component.lua:77-78` Reserve `resetEditor` in `component.lua` and DESIGN 6.5, cache the `Transform` on `self`, and draw marks using the parent transform when scale is 0. Size: S.
- **P3 · Unbumped package `version` in 6 changed packages (`suit`, `particles`, `binser`, `statemachine`, `audio`, `tick`).** DESIGN 11.2 requires `manifest.lua`'s `version` to grow whenever ONLR changes a package. Size: S.
- **P3 · A tween's preview waits for its delay at each turn of a pingpong; the game waits only once.** `packages/flux/components/tweens.lua:208` `previewPeriod` and `:534`. Size: S.
- **P3 · `tweens:stop(node)` does not stop a named tween of the alpha.** `packages/flux/components/tweens.lua:172`: its target is a table of its own, not the node. Size: S.
- **P3 · A pulley's ratio of 0 is an error when the game runs, where the inspector kept it above 0 before.** `packages/physics/components/joint.lua:83`: `ratio` lost its `min` of 0.01 when gears, which take a negative one, came to share it. Give the gear a property of its own, or say so in the inspector. Size: S.
- **P3 · A joint made while a kinematic body moves is held beside its anchor.** `packages/physics/components/joint.lua:196` `_make` gives Box2D the nodes' places in the world, while the body is still a step behind its node, so the anchor is off by one step's way for good. `collider.lua`'s `inBody` had the same fault: take the anchor in the body's node, as it does now, and give it to Box2D where the body is. Size: S.

**Editor**

- **P1 · Unsaved edits are silently destroyed when moving a file out of its editor-managed folder if save is declined or fails.** `plugins/onlr/projectassets.lua:227-233, 263-275` Line 231 calls `saveAll({ file })` and ignores its return value, moving the old disk file, dropping `p.files[path]`, and deleting `.onlr/recovery/`. Collect all leaving dirty files into one `saveAll(leaving)` call and abort the move if it returns `false`. Size: S.
- **P1 · Paired angle properties (`physics.joint` Limits, `particles.emitter` Rotation & Spin) display and save raw radians instead of degrees.** `plugins/onlr/inspectorfile.lua:561-606`, `inspectorrows.lua:1106-1138`, `inspectorrunning.lua:209-217`, `changes.lua:191-196` Matched numeric pairs skip `settleAngles`/`inDegrees`, showing `-0.785`/`0.785` and storing typed `45` as `45` radians. Settle angles and wrap `angle == true` pair members with `inDegrees` in all three inspectors and format with `math.deg(...) .. "°"` in `changes.lua`. Size: S.
- **P1 · Instance Revert and Apply to base ignore per-field, per-item, and added-component/node Inspector locks.** `plugins/onlr/changes.lua:370-376`, `plugins/onlr/inspectorrows.lua:1241` `lockedRow` checks only top-level keys (`rows.isLocked`), missing descendant locks inside groups/lists and returning `nil` for added components/nodes. Use `rows.hasLockedAtOrInside` in `lockedRow` and disable group/list heading `mark` buttons when any inner lock is set. Size: S.
- **P1 · Inspector file drag-and-drop skips extension/kind checks on `image`, `sound`, `font`, `shader`, and `tileset` rows (and breaks on shader `Image` uniforms).** `plugins/onlr/inspector.lua:162-181`, `inspectorrows.lua:711-739, 1028-1035` Typed asset kinds leave `options.extensions == nil`, so `local fits = not row.extensions` accepts any file; `inspector.lua:173` uses prefix slicing instead of `fs.isInside`; `shaderValues` never wires `dropProps` or clears `self.rowDrop`. Resolve extensions/kinds from `fields.PATTERNS[kind]` + `shader`/`tileset` rules, use `fs.isInside`, and wire `drop` + `lockInside` in `shaderValues`. Size: S.
- **P1 · `Search everything` text search ignores property names and graph function names (breaking documented `layer ghost`).** `plugins/onlr/searchtext.lua:78-84, 104, 122, 220-248` Hardcodes `place = path:lower() .. "\ntext"` and searches only `item.label`, ignoring `item.detail`. Match group 3 against `item.label .. "\n" .. item.detail` for `texts.items` files and add a `layer ghost` regression test. Size: S.
- **P1 · Tile drags (`self.tileDrag`) and pending presses get stuck when released over the 32 px picker header.** `plugins/onlr/nodeview.lua:660-675` Intercepts pointer events when `self.picker and not self.drag`, forgetting `not self.tileDrag and not self.press` (swallowing `pointerUp` and leaving tile tools stuck active); `self.pickerPress` also stays set on outside release / `pointerLeave`. Guard with `not self.drag and not self.tileDrag and not self.press` and clear `pickerPress` on outside release and `pointerLeave`. Size: S.
- **P1 · Pressing `Escape` after clicking **Pick frames** in the tileset Inspector fails to exit frame picking (or drops the active tile tool).** `plugins/onlr/palette.lua:234-251`, `plugins/onlr/nodeview.lua:1094-1102` `onlr.cancelTilePick` is scoped to `onlr.palette`, while focus stays in `onlr.inspector` where `Escape` runs `onlr.cancelPick`. Handle `tile.pickingAnimation()` inside `onlr.cancelPick` and remove the redundant palette-only binding. Size: S.
- **P2 · Running-game Inspector `neededBy` reads the wrong table shape (`comp.values == nil`) and drops ancestors, mis-gating component `Enabled` switches.** `plugins/onlr/inspectorrunning.lua:191`, `plugins/onlr/projectedits.lua:547-612` Fall back to `comp` when `comp.values == nil` in `needApplies`, and support running-tree ancestor lookup for `where = "above"`. Size: S.
- **P2 · `Convert to script` and `Copy as Lua script` strip subfolders from nested ira-scripts (`ira-scripts/enemies/bat.lua` → `components/bat.lua`).** `plugins/onlr/graphsidebar.lua:999-1037` Derive the relative path from `^ira%-scripts/(.+)%.lua$`, create parent folders, and validate conflicts against the full type path. Size: S.
- **P2 · `projectlayers.ofFile` counts phantom layer uses on partial instance group overrides, blocking valid layer deletion.** `plugins/onlr/projectlayers.lua:171-185, 234-241` Pass `useDefaults = own` to `eachLayer` so omitted (`nil`) fields inside partial instance group overrides are skipped. Size: S.
- **P2 · `followPanel` skips `scanTypes()` across synchronous multi-step History jumps, and `diskChanged`/`stepMade` leave orphaned `.onlr/recovery/` files.** `plugins/onlr/projectfiles.lua:763-770, 1071-1112, 1170-1190` Call `scanTypes()` in `followPanel` when script/package paths change, and remove `.onlr/recovery/<path>` when dropping `p.files[path]` in `diskChanged` and `stepMade`. Size: S.
- **P2 · Multi-file drops in Hierarchy/Inspector (`addScripts`, images, node files) and multi-grid Brush/Erase strokes emit N separate undo/file edits instead of one atomic record.** `plugins/onlr/hierarchy.lua:338-363`, `project.lua:592-608`, `tile.lua:872-896` Batch multi-file drops in one `cache.edit`, and add an optional `merge` parameter to `projectedits.setNodes` for `tile.paintMany`. Size: M.
- **P2 · Multi-select Inspector checks `neededBy` and `Add component` exclusions only on `nodes[1]`.** `plugins/onlr/inspectorfile.lua:412, 702-703, 774-789` Union `neededBy` across all selected nodes and offer a component if any selected node lacks it. Size: S.
- **P2 · `inDegrees` outward rounding makes bounded angle min/max edits fail `services.setProperty`, and `inspectorfile.lua` silently drops errors.** `plugins/onlr/inspectorrows.lua:240-258`, `inspectorfile.lua:213, 380` Clamp `math.rad(degrees)` to the original radian `[min, max]` in `inDegrees`, and log `res.error` when `setField`/`setProperty` returns `ok = false`. Size: S.
- **P2 · `viewicons.markers` never invalidates or redraws views on `onlr.types`, leaving stale `editorIcon` markers.** `plugins/onlr/nodeviewicons.lua:63-72`, `plugins/onlr/nodeview.lua:780-891` Subscribe to `onlr.types` in `nodeview.lua` to clear `view.markers` and redraw open views. Size: S.
- **P2 · `shapetool.lua` multi-select scaling stretches circle `origin` by `(fx, fy)` while scaling `radius` uniformly by `min(fx, fy)`.** `plugins/onlr/shapetool.lua:250-258` Scale circle `origin` by the same uniform `math.min(fx, fy)` factor when `decls.radius` is active so Tiled-imported circles stay anchored. Size: S.

**Export**

- **P2 · Export cancellation / project close leaks `<name>.love.tmp.part` and leaves Android Gradle builds and `checkShaders` 10 s timers running.** `plugins/onlr/export.lua:92-103, 156, 539, 587, 620-640`, `export_worker.lua:338` Add `tempLove .. ".part"` to `temps` in `exportLinux`/`exportWindows`, stop active `checkShaders` timers and call `android.cancel()` in `cancelExport`/`onlr.closed`, and guard async export callbacks against project close. Size: S.
- **P3 · A click on the `.desktop` file of a `.tar.gz` export starts nothing.** `plugins/onlr/export_worker.lua:663` `desktopEntry`: its `Exec` is the program's name alone, which a desktop looks up in `PATH`. In the archive it needs a way to its own folder, or the file only helps those who install it, which a README line should then say. Size: S.

**Packages and tiles in the editor**

- **P2 · Remotely updating a user package that also exists in the user packages folder marks it `changed` and offers **Update** to downgrade it.** `plugins/onlr/projectpackages.lua:450-452`, `plugins/onlr/packagepanel.lua:74-88` Require matching versions for `entry.changed` (`not entry.older and not older(upstream.version, entry.theirs.version)`), or surface a `"newer than local"` state that neither triggers a local overwrite nor shadows newer remote updates. Size: S.
- **P2 · Design · Resizing a tileset's `tileWidth`/`tileHeight` leaves per-tile collision `shapes` unscaled, breaking presets and collision geometry.** `plugins/onlr/tile.lua:356-383, 485-558` Ways: (A, recommended) scale shape coordinates proportionally by `(newW / oldW, newH / oldH)`; (B) keep raw pixel coordinates and warn in Console; or (C) clear shapes and warn. Size: S.
- **P3 · The Packages panel keeps room for the details though no package is chosen,** so the list is cut while there is room below it. `plugins/onlr/packagepanel.lua`, `chosenScroll`, 230 high always. Size: S.
- **P3 · The sample `tilemap` shows ONLR's own warning.** Its node Ground has `bump.body` beside `physics.body` and `physics.collider`, which conflict, so the inspector says so in red of a project that users learn from. Two nodes, one for each package. Size: S.
- **P3 · A service opens an empty node view for a file that is no node file.** `onlr.openFile` of a tileset shows the view with that name and no word. Open what the file is, as a double click in Files does. Size: S.
- **P3 · Hovers, tooltips, and messages show words that are not for users.** Doc comments at `packages/onlr/components/grid.lua:538`, `:550`, `:567`, `:615`, `:662` and `packages/flux/components/tweens.lua:508`, plus eight Console messages in `plugins/onlr/tileimport.lua:757, 824, 835, 902, 985, 1080, 1119, 1133`, end with "(DESIGN ...)"; `plugins/onlr/tools.lua:68` says "Edit shape, bounds, or curve points" (Shape tool doesn't edit curve points); `plugins/onlr/tilepanels.lua:359` names "Built-in packages" and `grid:getTileProperties`; and "declarative", "Monotonic revision counter", "Tangent-space", "Cross-axis", "Type-2" stand in doc comments, tooltips or the guide's package table. Say what each does in plain English. Size: S.
- **P3 · Design · A tile's box stands twice in the inspector.** Collision's "Full box" and the property `collidable` are one value: a click on one changes the other. Either Collision alone holds it, and `collidable` is no longer offered as a property but read from old files, which is simpler to understand; or both stay, and the property's row says that Collision sets it. Size: S.
- **P3 · Design · A tile's frames move with ↑ and ↓, and no other list of the inspector can be put in another order.** Either every list gets a way to do it, by a drag of its item's name as a component's heading drags, and the tile's frames the same one; or the frames keep their arrows, as only they need an order. Size: M or none.

**Runner and link**

- **P3 · A change of any image or of the manifest builds every open view again.** `plugins/onlr/runner/preview.lua`, `handlers.file` and `handlers.reload`. A top node of 3000 nodes made no difference that could be measured, so do it only when a project shows it. Size: S.

**Documents**

- **P3 · Doc/code drift in `docs/DESIGN.md`, `docs/design/`, and `docs/GUIDE.md`.** `docs/design/06-editor.md:36, 40` omits `squashfs.lua`, `shapetool.lua`, and `nodeviewicons.lua` (`docs/DESIGN.md:34` omits `export_worker.lua` and `squashfs.lua`); `docs/design/05-runner.md:47-82` omits `shaderClock` and `check`/`checkAnswer`; `docs/design/05-runner.md:20` has an untracked Windows taskbar `(TODO)`; `docs/design/06-editor.md:363` claims every tile change redraws every view (only matching views reload); and `docs/GUIDE.md:188-201` introduces a tileset snippet as showing animations though it has no `animation` field. Size: S.
