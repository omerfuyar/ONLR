# ONLR TODO

What is not decided yet, and work that is waiting. When an item is settled, write the decision into [DESIGN.md](DESIGN.md), and into [GUIDE.md](GUIDE.md) when a user sees it, and remove it from here.

## Next

**Direction decided on 2026-12-15:**
- **Platforms:** Linux, Windows and Android stay active; macOS and iOS wait until a Mac is at hand; Web waits for the future.
- **Versions:** do not plan around backward compatibility or a 1.0 milestone — replace a weaker design whenever a better one is found.

Pending areas, planned with the owner before building:
1. **Animation workspace** (under [Editor](#editor)).
2. **Support for agents and headless services** (under [Tasks](#tasks)).
3. **Open package limits, editor polish and later platforms** (sections below).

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
- **Reloading while playing (for later):** live-reloading changed scripts or images without restarting (open: preserving component state).
- **Previews of node files (for later, DESIGN 12.3):** rendering small thumbnails of node files for Files and Viewer.
- **A debugger:** not planned; errors report file, line and stack (DESIGN 12.2).
- **macOS shared memory (left, DESIGN 12.4):** `runner/memory.lua` shared memory is checked on Linux and Windows only; macOS needs verification (falls back to the link otherwise).

## Editor

- **Animation workspace:** dedicated workspace for inspecting sprite sheets and building animation state/transition graphs (plan interactively with the owner before designing).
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
- **Project-specific script template (for later, DESIGN 13.4).**
- **Git merge driver for node files (for later, DESIGN 4.2):** ID/field-aware merge via `.gitattributes`.

## Export

- **Windows 32-bit and ARM:** not planned unless asked for.
- **macOS (for later):** bundling into `love.app` and updating `Info.plist`; signing waits for a Mac.
- **iOS (waits for a Mac):** download `love-11.5-ios-source.zip` and `love-11.5-apple-libraries.zip` under Needs, unify `android.packageId` into shared `appId` (decided 2026-12-04); open whether ONLR stops at an Xcode project or runs `xcodebuild` on macOS.
- **Web:** not planned until LÖVE has an official maintained web target.

## Libraries

- **Open package limits (DESIGN 11.4–11.18):**
  - `smiti18n`: showing translated text in Inspector; offering translation IDs.
  - `statemachine`: state diagram panel / dedicated workspace paired with animation states (like Unity's Animator; owner idea 2026-12-27).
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
- **Editor: enable Android export test on Windows in `shuild.c`:** `samples/editor/editortest_android.lua` now uses cross-platform pure-Lua LÖVE stand-ins (`lovec.exe` fused on Windows, `LOVE` wrapper on POSIX) and `compress`/`fs` (no POSIX shell); remove the `SHUM_HOST_WINDOWS && strcmp(part, "android") == 0` skip in `shuild.c` (around line 726) and update the Windows comment in `.github/workflows/checks.yml` (around line 276) and `docs/design/07-export-and-tests.md` line 120.
- **Rulesets:** owner imports `.github/rulesets/` in repository settings.

## Review

Recommendations from reviews of what was merged since 2026-12-27, `af8af70` to `0ccf3ff`, updated 2026-12-31. P1 is a bug, or a design flaw that grows with each feature; P2 is worth doing before the first release; P3 when the code is touched. Each was checked at the lines it names. An item marked **Design** is a choice for the owner, who makes it when the item is built: it names the ways.

**Engine and packages**

- **P1 · Each changed tile builds all of its grid's boxes again.** `packages/bump/components/body.lua:189`, `packages/physics/components/collider.lua:289`, both in `tileChanged`, which `Grid:set` and `Grid:update` send once for each cell. Measured offscreen on a checkerboard of 100 × 100 cells: one cell takes physics 47.6 ms and bump 10 ms, and 20 cells in one frame take physics 3.8 s and bump 200 ms; on 40 × 40, 4.1 ms and 170 ms, and 5 ms and 31 ms. So a game that digs or builds stutters, the more so the larger its map. `tileChanged` should only note the cells, and the boxes be made once before they are next used: bump's before a `move` or a question to the world, physics' before the step, so a wall still stops a body in the same frame. Then only the boxes that the cells touch, not the grid's all. The comment at `collider.lua:122` and DESIGN 11.7 say what it does now. Size: M.
- **P2 · A save keeps a translated text's words, not its id.** `packages/onlr/library/save.lua`, `encodeValue`, `componentsOf` and `stateOf`. Proved: a text whose id is "start" is saved as "Start", and stays so after the player chooses German and loads. Save the id while the words shown are the engine's own, as `onlr.library.translate` knows them, and give it back through it. Size: S.
- **P3 · A tween's preview waits for its delay at each turn of a pingpong; the game waits only once.** `packages/flux/components/tweens.lua:208` `previewPeriod` and `:534`. Size: S.
- **P3 · `tweens:stop(node)` does not stop a named tween of the alpha.** `packages/flux/components/tweens.lua:172`: its target is a table of its own, not the node. Size: S.
- **P3 · A pulley's ratio of 0 is an error when the game runs, where the inspector kept it above 0 before.** `packages/physics/components/joint.lua:83`: `ratio` lost its `min` of 0.01 when gears, which take a negative one, came to share it. Give the gear a property of its own, or say so in the inspector. Size: S.

**Export**

- **P3 · A click on the `.desktop` file of a `.tar.gz` export starts nothing.** `plugins/onlr/export_worker.lua:663` `desktopEntry`: its `Exec` is the program's name alone, which a desktop looks up in `PATH`. In the archive it needs a way to its own folder, or the file only helps those who install it, which a README line should then say. Size: S.

**Packages and tiles in the editor**

- **P1 · A package's update from a GitHub release is refused when its manifest names a checksum.** `plugins/onlr/projectpackages.lua:756`: `useRel and nil or fromManifest.sha256` always gives the manifest's, as `nil or y` is `y`, so the release's archive is checked against another archive's sum; `inside`, one line below, has the same fault. An `if` in place of both. Size: S.
- **P2 · A GitHub package offers one version and downloads another.** `plugins/onlr/projectpackages.lua:751`: when the manifest at the branch's head is newer than the last release and names no `archive`, its version is offered with the older release's archive, so after the update the same one is offered again. What is offered is the release's, so its tag is the version. Size: S.
- **P2 · A package's code may come over plain `http://`.** `plugins/onlr/projectpackages.lua:642` `isHttpUrl`: anyone between the user and the server can change the archive, and the `sha256`, which comes the same way. Take `https://` alone, and say why another is refused; the guide and DESIGN 11.2 name both. Size: S.
- **P3 · The Packages panel keeps room for the details though no package is chosen,** so the list is cut while there is room below it. `plugins/onlr/packagepanel.lua`, `chosenScroll`, 230 high always. Size: S.
- **P3 · The sample `tilemap` shows ONLR's own warning.** Its node Ground has `bump.body` beside `physics.body` and `physics.collider`, which conflict, so the inspector says so in red of a project that users learn from. Two nodes, one for each package. Size: S.
- **P3 · A service opens an empty node view for a file that is no node file.** `onlr.openFile` of a tileset shows the view with that name and no word. Open what the file is, as a double click in Files does. Size: S.
- **P3 · Hovers and tooltips show words that are not for users.** The doc comments at `packages/onlr/components/grid.lua:538`, `:550`, `:567`, `:615`, `:662` and `packages/flux/components/tweens.lua:508` end with "(DESIGN 11.7)" or "(DESIGN 11.8)"; and "declarative", "Monotonic revision counter", "Tangent-space", "Cross-axis", "Type-2" stand in doc comments, tooltips or the guide's package table. Say what each does, as the other texts do. Size: S.
- **P3 · Design · A tile's box stands twice in the inspector.** Collision's "Full box" and the property `collidable` are one value: a click on one changes the other. Either Collision alone holds it, and `collidable` is no longer offered as a property but read from old files, which is simpler to understand; or both stay, and the property's row says that Collision sets it. Size: S.
- **P3 · Design · A tile's frames move with ↑ and ↓, and no other list of the inspector can be put in another order.** Either every list gets a way to do it, by a drag of its item's name as a component's heading drags, and the tile's frames the same one; or the frames keep their arrows, as only they need an order. Size: M or none.

**Runner and link**

- **P3 · A change of any image or of the manifest builds every open view again.** `plugins/onlr/runner/preview.lua`, `handlers.file` and `handlers.reload`. A top node of 3000 nodes made no difference that could be measured, so do it only when a project shows it. Size: S.
