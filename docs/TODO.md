# ONLR TODO

What is not decided yet, and work that is waiting. When an item is settled, write the decision into [DESIGN.md](DESIGN.md), and into [GUIDE.md](GUIDE.md) when a user sees it, and remove it from here.

## Next

**Direction decided on 2026-12-15:**
- **Platforms:** Linux, Windows and Android stay active; macOS and iOS wait until a Mac is at hand; Web waits for the future.
- **Versions:** do not plan around backward compatibility or a 1.0 milestone — replace a weaker design whenever a better one is found.

Pending areas, planned with the owner before building:
1. **Animation workspace** (under [Editor](#editor)).
2. **Support for agents and headless services** (under [Tasks](#tasks)).
3. **Remaining [Review](#review) items** (P2 before P3).
4. **Open package limits, editor polish and later platforms** (sections below).

## Engine

- **Additional packages (ideas):** `peachy` for Aseprite sprite-sheet files; `ripple` for tag-based sound groups; a particle editor panel (similar to Hot Particles).
- **Shaders (open limits, DESIGN 6.7, 6.8, 10):**
  - `time` precision on phones whose pixel shaders lack high precision (wrapping period vs jump).
  - A `bool` pin kind in ira-shaders (currently `number` 1 or 0).
  - Shaded filled `onlr.shape` batching: rectangles as a white image's quads if mesh draw calls ever hurt.
  - Gradients and noise: per-stop blend, linear-light blending, gradients declared and read in ira-scripts, and 3D or auto-animated noise.
- **Marks of a text, for later (DESIGN 10.1):** marks that change font, size, bold/italic, or embed inline images (`[font]`, `[scale]`, `[image]`).
- **Tags, what is left (DESIGN 5, 13.4):** a `tag` property kind using the Tags row's menu, and the same menu on graph inputs taking a tag.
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
  - Changing the pointer shape while dragging a number field in Inspector (waits on OpenECS pointer shapes).
  - Cards' color in light themes: a raised-surface theme color in OpenECS core (owner's choice).
  - Holding a list's scrollbar thumb and leaving the panel scrolls past the end and blanks console/hierarchy (OpenECS-std `ui.range` clamp, left for later).
  - External drag-in from another app shows no ghost (the OS provides files only at drop); folder icons in Files tree (set aside).
  - Unconfirmed Windows/Wayland reports to re-check with the owner: Shader workspace Preview staying empty until resized on Windows; opening an ira-script from Files not selecting its holder node on Windows; long dropdown clipping on Wayland.
  - Shift-lock across drags is not covered by automated tests (test pointer moves hold no modifier keys).
- **The Shape tool's limits (DESIGN 13.3):** resizing multiple selected nodes as one box; Shift aspect lock; circles resizing `radius` and texts resizing `width` instead of scaling.
- **Dragging components in Inspector:** reordering cards by drag-and-drop (needs drag/drop support on `ui.section` in OpenECS-std).
- **Graphs, left for later (DESIGN 6.8, 13.9):**
  - Private graph variables hidden from Inspector; a restarting `delay`.
  - `component.forget(name)` so changing an ira-script rebuilds one type instead of restarting the preview (~0.1 s).
  - The Script workspace's node view dropdown bar covers the top of the view (needs title-bar dropdown support in OpenECS).
  - Engine/compiler limits listed in DESIGN 6.8 (60-character Lua path truncation, untyped Message/Send arguments, touch `id`, runtime `nil` Get Component, static property kind on Get/Set, duplicated multi-flow blocks, unsupported `group`/`list`/`component`/`values` properties).
  - Investigate flaky turn-snap check in `samples/editor/editortest.lua` (`"the turn snaps to 40 degrees"`) if it recurs.
- **Candidate editor ideas (from Unity, undecided):**
  - Node view: toggleable markers for non-drawing nodes; camera preview inset.
  - Inspector: color-picker eyedropper; summary list of an instance's overrides.
  - Files: favorite folders; Find references to this file.
  - Running game: keeping runtime edits made during Play; Shape tool handles in running view (DESIGN 12.6).
  - Search: matching `X.y = function(` declarations and text inside files.
  - Dedicated panels: sprite-sheet quad cutter; animation timeline.
- **Hot parts of the editor in C (undecided):** measure first (candidates: `format.write` and tree building vs OpenECS-std `ui` in C; keep single source of truth with the Lua engine).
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
- **Highdpi:** verify `window.highdpi` on Windows and Linux at display scales above 100%.

## LÖVE

- **LÖVE 12.0:** not released yet (new default font, removed 11 deprecations, SDL3); decide supported versions once released.

## OpenECS and OpenECS-std

- **Open items from the 2026-12-02 generic audit (still to plan):**
  - Duplicates/API: single per-element props list in `ui`; table as list; dropdown choices parity with selector (labels, tooltips, keys); C gaps in `ui` (`UI_GRAPH`, single selection); naming consistency across `std`; `draw`/`gpu` parity; loaders' `decode(bytes)`; `files.setFolder` and `console.setFolder`; layout actions taking a panel and open-panel list; dual meanings of `ecs.layout.close` and `ecs.session.save`; theme-aware badge colors; console choice settings storing labels; saved states holding test data.
  - Generic registries & settings: Tools and workspaces menus as fixed title-bar parts; theme colors restricted to `ecs.color*`; `ui` fixed English; `syntax` built-in grammars; `console` VS Code default; root-only folder matching in `fs.registerKind` (so nested `levels/nodes/a.lua` is not tagged as a node file); new-panel share, panel minimum sizes, tree/table styles, setting min/max/step; path settings opening the file browser; plugin search paths and build helper; shuild `-o`; letting the user choose where OpenECS's data folder lives.
- **Export dimmed while something is missing (to ask the owner):** dim the Export button (`disabled`, OpenECS-std DESIGN 5) with missing needs in its tooltip, instead of allowing clicks and reporting then.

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
- **More console links (to choose with the owner):** link export's `Wrote` (open file), missing export folder (open Export panel), unsaved project notice (save), copied/unsaved files (reveal in Files), duplicate node IDs and missing-component references (select node).
- **OpenECS follow-ups:** profile a large node file with `ecs.profile` Functions tab; ensure game errors/prints use project-relative paths (`components/player.lua:12:`) for Console double-click; give ONLR functions user-friendly names in Keys; consider `ui.graph` for running-game frame times.
- **Checks' speed notes:** `gallery` software shadows (~17 s CI), `animation` cold start (~6 s CI), OpenECS CI build caching, Wayland serial runs.
- **LÖVE version migration prompt:** offer to migrate a project naming another LÖVE version (DESIGN 15.1).
- **Editor tests on Windows:** remove POSIX dependencies (`sh -c`, `tar`, `chmod`, `XDG_DATA_HOME`) from editor tests so they run on Windows CI too.
- **Popup GPU warning:** OpenECS logs `"The GPU cannot present to a window"` on transparent popup windows.
- **Pick lists open at one click:** ask the owner whether single-click pick lists (launcher, panel list, plugin list, Add component, Search) should stay one-click or follow the double-click/Return rule.
- **Rulesets:** owner imports `.github/rulesets/` in repository settings.
- **OpenECS:** `std/plugins/image/Image.c:375` (`ImageGiveThumbnail` -> `ImageMake` -> `DrawNewImage`) leaks SDL surfaces when run during `ECSITasks_Stop` on shutdown (seen in ONLR's graph and shader editor tests under AddressSanitizer).

## Review

Remaining recommendations from the reviews of 2026-11-24, 2026-12-15 and 2026-12-23. One marked Design is the owner's choice: ask before writing code.

**Engine**

- **P2 · Design · Typing names things its own way.** `onlr.typing.playOnStart` (`typing.lua:21`) is `autoPlay` in `audio.source` and `particles.emitter`, and its message `finished` (`typing.lua:55`) says nothing of who finished, beside `animationEnd`, `soundEnd` and `particlesEnd` (11.3). Rename them `autoPlay` and `typingEnd`, or keep `finished` and rename nothing but the property. `autoPlay` also starts off for a sound and on for particles: a sound that is off by default is the exception to keep, or both start on. Size: S.

**Editor**

- **P3 · Design · Set Property shows two numbers, and says of neither which it is.** Under the property's name is its default (DESIGN 13.9), as on Get Property, and above it the value that the block sets, so a Set of a new property shows 0 twice (`graph.lua`, the block's `t.property`). To fix: show the default on Get only, or name it Default as the properties' list does. Size: S.
- **P3 · Five files are over 1200 lines:** `graph.lua` 3454, `nodeview.lua` 2735, `inspector.lua` 2330, `projectedits.lua` 1530, `runners.lua` 1239. Take a part out when it is next changed: a graph's sidebar and its functions, the node view's tools, the inspector's lists. Size: L.

**Samples and build**

- **P2 · `samples/editor/editortest.lua` is still the longest test, about 80 seconds.** Its parts that need nothing of the rest run beside it since 2026-12-15, and `components` and `play` since 2026-12-23 (DESIGN 16); what it holds is a chain of sections, each working on what the one before left, the node view, the inspector, the hierarchy, the files and the history. Splitting it more needs each section to set up its own project state. Size: L.

**Documents**

- **P2 · One word for one thing.** The texts that users see (`strings.lua`) mix colour and color, "eg.", "e.g." and "such as", chosen and selected, turn and rotate ("Turn step", but Rotate's tooltip), "Hide in Node view" and "Hide in the view" (`hierarchy.lua:66`, `340`), "Copy as Lua script" and "Convert to script" (`plugins/onlr/graph.lua:2644`, `2649`), and `onlr › grid` for `onlr.grid` (`tilepanels.lua:56`). "Export for .love file" (`export.lua:1050`) reads badly. The owner chooses the words; recommended are color, as LÖVE spells it, such as, selected and rotate; then a list of the refused words in `check.sh` keeps them out. Size: S.
