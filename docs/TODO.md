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
  - **Design:** a length in pixels inside a shader, such as pixelate's squares, a blur's reach or a graph's Screen block, counts the screen's real pixels, so it covers less of the picture on a phone than on the computer, half of it at a density of 2 (DESIGN 11.11). Ways: the engine gives a shader the density as it gives `time`, and ONLR's effects and the Screen block use it, as an author's own GLSL must too; or the picture that a pass draws into has one pixel for each of the game's, the same everywhere with nothing to write, but less sharp on a phone.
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
  - External drag-in from another app shows no ghost (the OS provides files only at drop); folder icons in Files tree (set aside).
  - Unconfirmed Windows/Wayland reports to re-check with the owner: Shader workspace Preview staying empty until resized on Windows; opening an ira-script from Files not selecting its holder node on Windows; long dropdown clipping on Wayland.
- **The Shape tool's limits (DESIGN 13.3):** resizing multiple selected nodes as one box; Shift aspect lock; circles resizing `radius` and texts resizing `width` instead of scaling.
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
  - Search: matching `X.y = function(` declarations and text inside files.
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
- **OpenECS follow-ups:** consider `ui.graph` for running-game frame times.
- **Checks' speed notes:** `gallery` software shadows (~17 s CI), `animation` cold start (~6 s CI), OpenECS CI build caching.
- **LÖVE version migration prompt:** offer to migrate a project naming another LÖVE version (DESIGN 15.1).
- **The Android export's test on Windows:** it runs on Linux only (DESIGN 16), as its stand-ins for the JDK and the Android SDK are scripts of a POSIX shell. On Windows they would be small programs, such as LÖVE with a script, or a `.cmd`.
- **Pick lists open at one click:** ask the owner whether single-click pick lists (launcher, panel list, plugin list, Add component, Search) should stay one-click or follow the double-click/Return rule.
- **Rulesets:** owner imports `.github/rulesets/` in repository settings.

## Review

Recommendations from a review of what was merged since 2026-12-23, `853b381` to `17015d6`, and of the editor as a user meets it, updated 2026-12-26. P1 is a bug, or a design flaw that grows with each feature; P2 is worth doing before the first release; P3 when the code is touched. Each was checked at the lines it names. An item marked **Design** is a choice for the owner, who makes it when the item is built: it names the ways.

**Editor**

- **P1 · `onlr.addNode` writes what no node file may hold.** `plugins/onlr/services.lua:437` It checks neither `children` nor `components`. Tried: a child without an id, the natural call for an agent, gives `ok = true`, and the file then fails to load with "a node has no id", so every later call on it and the preview fail too; an unknown component type, an unknown property and a number for a text are written the same way. Check components as `setProperty` does and fields as `setField` does, at every depth, and give each child an id. Size: M.
- **P1 · The Preview panel stays empty when an ira-shader opens in the graph panel that has the focus.** `plugins/onlr/graph.lua:502`, `:547` The panel follows `onlr.shaderGraph`, which is told only when another graph panel gets the focus. Tried: go to the Shader workspace, whose empty graph panel takes the focus, and double-click a file: the graph shows, and Preview says "Open an ira-shader in Graph to preview it here." until the graph is edited. Tell the event in `Graph:show` and when a graph panel closes too, and test it as a user does. Size: S.
- **P2 · The game's frame count is hidden in the Game bar.** `plugins/onlr/tools.lua:169` At 1920 by 1080, the size that the layout is made for, "Playing" fills the line, so the frames a second and the times of update and draw wrap onto a second line that shows only when the bar is scrolled, and the bar's buttons jump by 4 pixels at Play. Make both one text that takes the room left on the line, "Playing · 60 fps", and give the times in its tooltip, as the Action bar's count does (DESIGN 13.1). Size: S.
- **P2 · Buttons that can do nothing look as if they could.** `plugins/onlr/tools.lua:150`, `:237` Without a project, Play and the rest of the Game bar, Undo, Redo and Save do nothing and say nothing; with one, Undo and Redo look the same at the history's end, and Pause, Step and Stop while no game plays. Dim them, as the Tiles bar dims Flip X, with what they need in the tooltip. Size: S.
- **P2 · A vector's numbers have no names.** `plugins/onlr/inspectorrows.lua:537` A `vector` property, such as a shape's Origin, shows two bare fields, while Position and Scale name theirs X and Y, and GUIDE 4 says that it shows `X Y`. Name them so, `vector3`'s too, and a graph's fields. Size: S.
- **P2 · Design · In a light theme, the node view shows a game's white text on a light ground.** `plugins/onlr/nodeviewdraw.lua` The view draws the nodes on the theme's background, so in `loveLight` the gallery's texts and its suit controls cannot be read, though the game shows them on black. Ways: fill the screen's frame with the game's own background colour, LÖVE's black until the project says otherwise, with the theme's colour around it, so the frame shows what the player sees (recommended); or keep the node view dark in every theme; or a colour of the user's choice among the overlays. Size: M.
- **P2 · What a value of each kind may be is written twice.** `packages/onlr/library/property.lua:766`, `plugins/onlr/services.lua:101` The engine's `property.convert` and the services' `validateProperty`, about 250 lines, each hold the rules, with their own key tables and wording ("it takes a text", "expects a string"), so a new kind or option has to be added to both. Make one check of a declaration and a value that knows nothing of LÖVE, which the engine and the editor both load. `isList`, `isFiniteNumber` and the "did you mean" hint, which stand in four files of the engine, go with it. The inspector keeps a number within `min` and `max`, and the services do not: check it there too. Size: M.
- **P3 · Design · Every open node view turns to the running game.** `plugins/onlr/nodeview.lua:232` With three node files open, Play makes three tabs that are all called Running game and all show the same (DESIGN 12.6), and a file cannot be looked at beside the game. Ways: only the view that has the focus turns to the game, and the others keep their files (recommended); or all turn, and their tabs keep the files' names, with a mark. Size: M.
- **P3 · Panels without a project do not all say so.** `plugins/onlr/graph.lua`, `plugins/onlr/shaderpreview.lua:132`, `plugins/onlr/nodeviewdraw.lua:351` DESIGN 13.1 says that every panel then says "No project is open." with a Start button. The graph panels and Preview ask to open a file instead, and a node view says it without the button, over the label of the screen's frame, which runs through the text. Use `fields.noProject` in the first two, and leave the frame and its label out of a view without a file. Size: S.
- **P3 · A file that is gone opens a tab.** `plugins/onlr/nodeview.lua:391`, `plugins/onlr/graph.lua:827` A link of the console, or `onlr.openFile`, makes a node view or a graph panel of a file that is not there. Say so in the console, and open nothing. Size: S.
- **P3 · The old form of a manifest's `packages` is still read.** `plugins/onlr/projectpackages.lua:58` `normalizeManifestPackages` takes a list too, which no version of the editor writes any more. Remove it, as AGENTS.md keeps nothing for compatibility. Size: S.

**Engine**

- **P2 · An error about a property does not name its component.** `packages/onlr/library/build.lua` "a script, node B, property color: ..." when text, sprite, paint and grid each have a `color`. Say "node B, component onlr.paint, property color", as the error of an unknown property does. Size: S.

**Runner and link**

- **P3 · An error names its file twice.** `plugins/onlr/runner/preview.lua:141` The console shows "nodes/missing.lua: nodes/missing.lua: no such file", as only an error with a line loses its file's name. Take the name off both. Size: S.
- **P3 · A change of any image or of the manifest builds every open view again.** `plugins/onlr/runner/preview.lua`, `handlers.file` and `handlers.reload`. A top node of 3000 nodes made no difference that could be measured, so do it only when a project shows it. Size: S.

**Samples and build**

- **P2 · `strings.lua` misses the texts of the graph blocks.** `.github/scripts/strings.lua` It reads named fields and calls, and the blocks' descriptions stand in tables called `DOCS` (`packages/onlr/library/blocks/*.lua`), so the owner does not see them before a release. Read them too. Size: S.
- **P3 · The gallery's bar counts from room 1 when one room is played alone.** `samples/gallery/components/gallery.lua:61` Play this node on room 19 says "1 of 24". Find the root's file in the list at the start. Size: S.

**Documents and texts**

- **P3 · Texts that say one thing in several ways.** "colour" beside "color" (`library/blocks/input.lua`, `output.lua`, `pattern.lua`, `math.lua`, `library/graph.lua`, `library/property.lua`), where every property and every block is spelt `color`; the running game's note, "The running game. A change here is gone at Stop.", "Viewing running game (changes are discarded on Stop)." and "Inspecting running game (changes are discarded on Stop)."; "Open an ira-shader in Graph", where the panel is called Shader Graph; "eg." in `audio/components/mixer.lua`, `library/saved.lua` and `components/text.lua`; and descriptions that only repeat the name, such as "Minimum value" in `particles/components/emitter.lua`. Size: S.
