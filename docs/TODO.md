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
- **Loading ahead, ideas for later (DESIGN 7.5):** spreading node creation of a large root across frames, and preloading dynamic file lists not named in node files.

## Runner and link

- **The offscreen driver elsewhere:** checked on Linux with NVIDIA (system LÖVE 11.5 and AppImage) and headless Mesa software rendering (needs EGL); not checked on Intel or AMD GPUs.
- **The game in a panel (for later, DESIGN 12.1):** running Play inside an editor panel via `love.graphics.captureScreenshot`, frame pacing without a window, and forwarding keys, text, pointer modes, gamepads and desktop size.
- **Reloading while playing (for later):** live-reloading changed scripts or images without restarting (open: preserving component state).
- **Previews of node files (for later, DESIGN 12.3):** rendering small thumbnails of node files for Files and Viewer.
- **A debugger:** not planned; errors report file, line and stack (DESIGN 12.2).
- **Node view culling and macOS shared memory (left, DESIGN 12.4):**
  - Unchosen emitters' particles that extend past their emission area do not show when the area leaves the view.
  - `runner/memory.lua` shared memory is checked on Linux and Windows only; macOS needs verification (falls back to the link otherwise).

## Editor

- **Animation workspace:** dedicated workspace for inspecting sprite sheets and building animation state/transition graphs (plan interactively with the owner before designing).
- **Inspector curves and gradients (open limits, DESIGN 6.2, 11.6):** broken tangents (two independent handles per curve point); marking the eight LÖVE sample stops on `ui.gradient` (needs grid support in OpenECS-std).
- **Look, feel and platform reports (open):**
  - External drag-in from another app shows no ghost (the OS provides files only at drop); folder icons in Files tree (set aside).
  - Unconfirmed Windows/Wayland reports to re-check with the owner: Shader workspace Preview staying empty until resized on Windows; opening an ira-script from Files not selecting its holder node on Windows; long dropdown clipping on Wayland.
- **The Shape tool's limits (DESIGN 13.3):** resizing multiple selected nodes as one box; circles resizing `radius` and texts resizing `width` instead of scaling.
- **Dragging components in Inspector:** reordering cards by drag-and-drop (needs drag/drop support on `ui.section` in OpenECS-std).
- **Graphs, left for later (DESIGN 6.8, 13.9):**
  - Private graph variables hidden from Inspector; a restarting `delay`.
  - `component.forget(name)` so changing an ira-script rebuilds one type instead of restarting the preview (~0.1 s).
  - The Script workspace's node view dropdown bar covers the top of the view (needs title-bar dropdown support in OpenECS).
  - Engine/compiler limits listed in DESIGN 6.8 (60-character Lua path truncation, untyped Message/Send arguments, touch `id`, runtime `nil` Get Component, static property kind on Get/Set, duplicated multi-flow blocks, unsupported `group`/`list`/`component`/`values` properties).
  - Investigate flaky turn-snap check in `samples/editor/editortest_nodeview.lua` (`"the turn snaps to 40 degrees"`) if it recurs.
- **Candidate editor ideas (from Unity, undecided):**
  - Node view: toggleable markers for non-drawing nodes; camera preview inset.
  - Inspector: color-picker eyedropper; summary list of an instance's overrides.
  - Files: favorite folders; Find references to this file.
  - Running game: keeping runtime edits made during Play; Shape tool handles in running view (DESIGN 12.6).
  - Search: text inside files.
  - Dedicated panels: sprite-sheet quad cutter; animation timeline.
- **Hot parts of the editor in C (undecided):** measured on 2026-12-26 with a node file of 5050 nodes in Release: a step of a drag takes 9 ms, a click 5 ms, an undo and the end of a drag 60 ms, of which a third is the preview's bounds of every node, which come as text after the whole file went to it (12.3), and a fifth the file's reading (candidates: `format.write` and tree building vs OpenECS-std `ui` in C; keep single source of truth with the Lua engine).
- **Workspaces for later (DESIGN 13.1):** Animation, UI (framed to screen sizes), Sound, and an optional Running game workspace.
- **Video in the asset viewer:** Ogg Theora decoding in OpenECS-std `video` (LÖVE plays Ogg Theora; `video` currently reads MPEG-1 only).
- **Project-specific script template (for later, DESIGN 13.4).**
- **Git merge driver for node files (for later, DESIGN 4.2):** ID/field-aware merge via `.gitattributes`.

## Export

- **Linux AppImage and icon:** packaging a single-file AppImage (`appimagetool`) and a `.desktop` entry with the game's icon.
- **Windows 32-bit and ARM:** not planned unless asked for.
- **macOS (for later):** bundling into `love.app` and updating `Info.plist`; signing waits for a Mac.
- **iOS (waits for a Mac):** download `love-11.5-ios-source.zip` and `love-11.5-apple-libraries.zip` under Needs, unify `android.packageId` into shared `appId` (decided 2026-12-04); open whether ONLR stops at an Xcode project or runs `xcodebuild` on macOS.
- **Web:** not planned until LÖVE has an official maintained web target.

## Libraries

- **SUIT widgets and rich-text marks (DESIGN 10.1, 11.13):** drawing SUIT labels and buttons with `onlr.richtext` (plan with the owner).
- **Open package limits (DESIGN 11.4–11.18):**
  - `binser`: saving curves, gradients, references and `newNode` nodes; save list with timestamps; threaded writes.
  - `smiti18n`: showing translated text in Node view and Inspector; offering translation IDs; live-reloading language files.
  - `statemachine`: `stateChanged` for the initial state; state diagram in Node view.
  - `astar`: repathing when a cell changes underneath; Jump Point Search and clearance for large units.
  - `onlr.grid` / Tiles: per-tile collision shapes and slopes from Tiled; merging neighboring collider boxes; partial batch rebuilds; parallax; grid-level properties; editing tile animations in Inspector; stamp preview on rotated grids; painting multiple grids at once.
  - `baton`: Inspector listening for a key/button press to bind.
  - `flux`: previewing tweens in Node view.
  - `particles`: image `offset` property (currently set via `get()`).
  - `physics`: Box2D gear joint; collision groups matching `shadows`.
  - `shadows`: heights, rooms, stars, normal/height maps, particle lights with `particles.emitter`.
  - `suit`: row/column layout components for child widgets.
  - Packages panel: finding dynamic `require` usage; checking user packages for updates.

## LÖVE

- **LÖVE 12.0:** not released yet (new default font, removed 11 deprecations, SDL3); decide supported versions once released.

## OpenECS and OpenECS-std

- **Open items from the 2026-12-02 generic audit (still to plan):**
  - Duplicates/API: single per-element props list in `ui`; table as list; dropdown choices parity with selector (labels, tooltips, keys); C gaps in `ui` (`UI_GRAPH`, single selection); naming consistency across `std`; `draw`/`gpu` parity; loaders' `decode(bytes)`; `files.setFolder` and `console.setFolder`; layout actions taking a panel and open-panel list; dual meanings of `ecs.layout.close` and `ecs.session.save`; theme-aware badge colors; console choice settings storing labels.
  - Generic registries & settings: Tools and workspaces menus as fixed title-bar parts; theme colors restricted to `ecs.color*`; `ui` fixed English; `syntax` built-in grammars; `console` VS Code default; root-only folder matching in `fs.registerKind` (so nested `levels/nodes/a.lua` is not tagged as a node file); new-panel share, panel minimum sizes, tree/table styles; plugin search paths and build helper; shuild `-o`; letting the user choose where OpenECS's data folder lives.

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
- **OpenECS follow-ups:** consider `ui.graph` for running-game frame times.
- **Checks' speed notes:** `gallery` software shadows (~17 s CI), `animation` cold start (~6 s CI).
- **LÖVE version migration prompt:** offer to migrate a project naming another LÖVE version (DESIGN 15.1).
- **The Android export's test on Windows:** it runs on Linux only (DESIGN 16), as its stand-ins for the JDK and the Android SDK are scripts of a POSIX shell. On Windows they would be small programs, such as LÖVE with a script, or a `.cmd`.
- **Pick lists open at one click:** ask the owner whether single-click pick lists (launcher, panel list, plugin list, Add component, Search) should stay one-click or follow the double-click/Return rule.
- **Rulesets:** owner imports `.github/rulesets/` in repository settings.

## Review

Recommendations from reviews of what was merged since 2026-12-23, `853b381` to `f76ac9e`, and of the editor as a user meets it, updated 2026-12-27. P1 is a bug, or a design flaw that grows with each feature; P2 is worth doing before the first release; P3 when the code is touched. Each was checked at the lines it names. An item marked **Design** is a choice for the owner, who makes it when the item is built: it names the ways.

**Engine**

- **P1 · `Node:addComponent` and `Node:removeComponent` ignore `need.where` and `need.when`.** `packages/onlr/library/node.lua:203, 269-297`, `packages/onlr/library/component.lua:702-729`. `addComponent` omits `values` (and `needApplies` reads `node._layers`, which is nil at runtime) so conditional `when` needs see defaults only; `removeComponent` enforces all `r.type.needs` without checking `where == "node"` or `when`, blocking removal of `tree`/`above` components such as `physics.world` or `shadows.world` from a shared node. Pass live values/fields to `needApplies` and restrict `removeComponent` to active `where == "node"` needs. Size: S.
- **P1 · `property.merge` silently ignores non-table `group` and `values` entries in node files.** `packages/onlr/library/property.lua:800-828`. When a node file or instance override writes a non-table value (such as a string or number) for a `group` or `values` property, `property.merge` skips it and silently falls back to defaults instead of calling `problem(ctx, name, ...)`. Report the wrong type as a problem for every non-table layer value. Size: S.

**Runner and link**

- **P1 · Chained `love.errorhandler` breaks and diverges from exported games, and `runner.partial` skips mute/strip.** `plugins/onlr/runner/init.lua:83-100, 126-176`, `plugins/onlr/runners.lua:845-875`. Reading `love.errorhandler` returns the runner wrapper instead of `own`, so a second chained handler drops the first; re-entry calls `love.errhand` without `errors.explain`; `runners.lua:870-871` emits `runner.partial` on game exit without mute/strip filtering, and preview exit drops `runner.partial`. Return `own or defaultHandler` on reads (applying `errors.explain` identically to exported games) and pass `runner.partial` through `readPrinted`'s filter. Size: S.
- **P3 · A change of any image or of the manifest builds every open view again.** `plugins/onlr/runner/preview.lua`, `handlers.file` and `handlers.reload`. A top node of 3000 nodes made no difference that could be measured, so do it only when a project shows it. Size: S.

**Editor**

- **P1 · ONLR default themes `love` and `loveLight` fail OpenECS's 4.5:1 WCAG contrast rule.** `preset.lua:30-75`. `colorSelected == colorTabShown` fails 5 text/surface pairs in `love` (worst: `Accent` on `Selected` at 3.19:1) and 13 pairs in `loveLight` (worst: `Info` on `Selected` at 2.94:1, failing on 6 of 7 surfaces). Tune `Selected`/`Hover` (and `loveLight`'s `Info`/`Accent`/`Background`) to at least 4.5:1 and add a contrast check in `samples/editor/editortest.lua`. Size: S.
- **P1 · Windows backslash dialog paths break `shaderpreview.lua` and `graphsidebar.lua`, and `io.open` skips `fs.write`.** `plugins/onlr/shaderpreview.lua:117`, `plugins/onlr/graphsidebar.lua:925, 977, 982, 1020`. Normalize dialog paths with `paths.normal` / `fs.isInside` and write files via `fs.write` so UTF-8 Windows paths and atomic/retry writes work everywhere. Size: S.
- **P1 · Graph function scope bugs in `refreshCalls` and `renameProperty`.** `plugins/onlr/graphblocks.lua:114-180`, `plugins/onlr/graphsidebar.lua:150-187, 601-635`. Both walk only the active scope's `blocks`, breaking Go to Function, live pin docs, and `gone` marks inside functions or after saving inside a function; `renameProperty` misses blocks inside functions and also rewrites `property.get`/`property.set` blocks wired to other components. Walk `root.blocks` and every `root.functions[i].blocks`, and skip blocks with an incoming `component` wire in `renameProperty`. Size: S.
- **P2 · Design · Conflicting `process.programs` and `fs.kindOf` file-opening rules.** `plugins/onlr/panels.lua:108`, `plugins/onlr/shared.lua:77-91`, `plugins/onlr/fields.lua:152-171`. `onlr.script` (`components/*.lua`) binds `open = openCode`, bypassing `process.programs` while `main.lua` and `shared/*.lua` follow it; `fields.lua:placeOf` duplicates path regexes and mislabels `manifest.lua`. Ways: pass `open = nil` for `onlr.script` so every `.lua` file follows one rule (`process.programs`, else `console.editor`) and drive `placeOf` from `fs.kindOf` plus one shared helper (recommended); or make `console.editor` always own `.lua` and `.glsl`. Size: S.
- **P2 · Design · `onlr.check` duplicates missing `where = "node"` needs into `warnings` with `severity = "error"`.** `plugins/onlr/services.lua:203-232`. `build.file` already puts missing node needs in `errors`, and `collectIssues` pushes them again into `warnings`. Ways: skip `where == "node"` in `collectIssues` so `errors` holds all errors and `warnings` only warnings (recommended); or keep duplicates in both arrays. Size: S.
- **P2 · Hardcoded shortcut strings instead of OpenECS `{service}` key placeholders, and unbindable Hierarchy `F2`.** `plugins/onlr/tools.lua`, `tilepanels.lua`, `hierarchy.lua:75-76, 346-362, 451, 552`, `nodeviewinput.lua:206-229`, `graphmenus.lua:30-32, 205`, `inspectorrows.lua:627`, `graphsidebar.lua:560`, `nodeviewdraw.lua:338`. Replace hardcoded `keys` strings with `{service}` placeholders or `ecs.key.text(...)` so custom user keybindings show accurately, and bind Hierarchy rename as a service. Size: M.
- **P2 · Running-game Inspector pairs omit `labelled(...)`, and Hierarchy `F2` lacks a cross-file guard.** `plugins/onlr/inspector.lua:134-141`, `plugins/onlr/hierarchy.lua:552-557`. Wrap running-game paired numbers in `labelled(...)` and check `chosen.file == shared.file()` before starting inline rename. Size: S.
- **P2 · Export Windows `ERROR_ACCESS_DENIED` misreported as "open in another program", and Export tooltip appends `"Download it above first."` for JDK/Android SDK/NDK.** `plugins/onlr/export_worker.lua:46, 119-145` (check `GetFileAttributesW` as OpenECS-std `Fs.c` does so read-only, directory, or ACL failures report the real Windows error instead of stalling or misreporting), `plugins/onlr/export.lua:1072` (append the download hint only for needs that have a Download button). Size: S.
- **P3 · Settings limits/checks, multiline text, and minor editor polish.** `onlr.previewTimeout` (`plugins/onlr/runners.lua:170-181`) lacks `min = 0.5, step = 0.5`; path settings (`onlr.love`, `linuxRuntime`, `windowsRuntime`, `androidSdk`, `jdk`) lack `check` callbacks; `onlr.text.text` is single-line in Inspector (`plugins/onlr/inspectorrows.lua:486-498`) and could take a `multiline` option; `"Lock in the view"` should read `"Lock in Node view"` (`hierarchy.lua:362`, `nodeviewinput.lua:229`); `inspector.lua:171` mislabels package node files and graphs as `"Script"`; `inspectorrows.lua` `+` on nil-default list items such as `font` inserts `""`; `nodeviewdraw.lua:402` `math.max(120, w - 24)` overflows when `w < 144`; `dependencies/shuild` is behind `117d4df`. Size: M.

**Documents**

- **P3 · Contradictions in `docs/design/06-editor.md`.** `:62` says the console checks `PATH` itself (moved to `process`); `:74` says starting with no project opens Project settings for its recent list (contradicts Start panel at `:83`); `:128` says ONLR's icons are character grids, contradicted by SVG at `:129`; `:134` marks the grid overlay as TODO though it is in the table at `:115-117`; `:146` says a colour shows four numbers beside its swatch, contradicted by `:150`; `:205` cites a physics body's auto-added collider, which was removed. Size: S.
