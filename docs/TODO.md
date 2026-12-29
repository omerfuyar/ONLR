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
  - Unchosen emitters' particles that fly past their node's shape do not show when the shape leaves the view.
  - `runner/memory.lua` shared memory is checked on Linux and Windows only; macOS needs verification (falls back to the link otherwise).

## Editor

- **Animation workspace:** dedicated workspace for inspecting sprite sheets and building animation state/transition graphs (plan interactively with the owner before designing).
- **Inspector curves and gradients (open limits, DESIGN 6.2, 11.6):** broken tangents (two independent handles per curve point); marking the eight LÖVE sample stops on `ui.gradient` (needs grid support in OpenECS-std).
- **Look, feel and platform reports (open):**
  - External drag-in from another app shows no ghost (the OS provides files only at drop); folder icons in Files tree (set aside).
  - Unconfirmed Windows/Wayland reports to re-check with the owner: Shader workspace Preview staying empty until resized on Windows; opening an ira-script from Files not selecting its holder node on Windows; long dropdown clipping on Wayland.
- **Graphs, left for later (DESIGN 6.8, 13.9):**
  - Private graph variables hidden from Inspector; a restarting `delay`.
  - `component.forget(name)` so changing an ira-script rebuilds one type instead of restarting the preview (~0.1 s).
  - The Script workspace's node view dropdown bar covers the top of the view (needs title-bar dropdown support in OpenECS).
  - Engine/compiler limits listed in DESIGN 6.8 (60-character Lua path truncation, untyped Message/Send arguments, touch `id`, runtime `nil` Get Component, static property kind on Get/Set, duplicated multi-flow blocks, unsupported `group`/`list`/`component`/`values` properties).
  - Investigate flaky turn-snap check in `samples/editor/editortest_nodeview.lua` (`"the turn snaps to 40 degrees"`) if it recurs.
- **Candidate editor ideas (from Unity, undecided):**
  - Node view: camera preview inset.
  - Inspector: color-picker eyedropper.
  - Files: favorite folders.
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

- **Open package limits (DESIGN 11.4–11.18):**
  - `binser`: threaded writes.
  - `smiti18n`: showing translated text in Inspector; offering translation IDs.
  - `statemachine`: state diagram panel / dedicated workspace paired with animation states (like Unity's Animator; owner idea 2026-12-27).
  - `astar`: Jump Point Search.
  - `onlr.grid` / Tiles: grid-level properties.
  - `baton`: Inspector listening for a key/button press to bind.
  - `flux`: previewing tweens in Node view.
  - `shadows`: heights, rooms, stars, normal/height maps, particle lights with `particles.emitter`.
  - Packages panel: finding dynamic `require` usage; checking user packages for updates.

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
- **OpenECS follow-ups:** consider `ui.graph` for running-game frame times.
- **Editor: layers and matrices UI (plan with the owner):** Project settings show and change `manifest.lua`'s `layers`, the symmetric `collisions` and the directed `shadows` matrices (`plugins/onlr/settings.lua`, `layerrows.lua`); a renamed layer changes its name in the node files too.
- **Editor: preview translator edge cases (`plugins/onlr/runner/preview.lua`):** clear `onlr.setTranslator(nil)` before `loadTop()` (matching `richtext.clear()`) so removing `smiti18n.language` from `topNode` clears translation without restarting the preview, and re-translate `translate = true` fields in `handlers.change` when edited incrementally in Inspector.
- **Editor: rotated/flipped tile stamp preview:** draw the Brush stamp preview tiles in `plugins/onlr/nodeviewdraw.lua` (`drawTiles`) when the grid node is rotated or flipped (currently only outlines show).
- **Editor: painting on multiple grids at once:** support painting across multiple selected `onlr.grid` nodes simultaneously in `plugins/onlr/nodeviewtools.lua` and `nodeviewdraw.lua`.
- **Checks' speed notes:** `gallery` software shadows (~17 s CI), `animation` cold start (~6 s CI).
- **LÖVE version migration prompt:** offer to migrate a project naming another LÖVE version (DESIGN 15.1).
- **The Android export's test on Windows:** it runs on Linux only (DESIGN 16), as its stand-ins for the JDK and the Android SDK are scripts of a POSIX shell. On Windows they would be small programs, such as LÖVE with a script, or a `.cmd`.
- **Rulesets:** owner imports `.github/rulesets/` in repository settings.

## Review

Recommendations from reviews of what was merged since 2026-12-23, `853b381` to `f76ac9e`, and of the editor as a user meets it, updated 2026-12-27. P1 is a bug, or a design flaw that grows with each feature; P2 is worth doing before the first release; P3 when the code is touched. Each was checked at the lines it names. An item marked **Design** is a choice for the owner, who makes it when the item is built: it names the ways.

**Engine**

- **P3 · The screen's name covers the game's top left corner in a view.** `packages/onlr/components/screen.lua`, `Screen:drawMarks`. It prints "Screen 640 × 360" inside the frame, over a title or a score that the running view shows there, and the view's own frame has the same name above it (DESIGN 13.3). Draw it only while the screen's node is chosen, or below the frame. Size: S.

**Editor**

- **P3 · The tile inspector shows the first tile's values where the chosen tiles differ.** `plugins/onlr/tilepanels.lua`, `propertyRows`. A notice says so, where a node's inspector shows such a field empty and such a box with a dash (DESIGN 13.4). Give the rows every tile's values, so they show as a node's do, and the notice can go. Size: S.
- **P2 · Import map… takes any Lua file for a map.** `plugins/onlr/tileimport.lua`, `import.read`. Its `.lua` branch asks only for a table, so a node file or a tileset that a person picks there by mistake makes an empty node file of its name, and the console says that the map was brought in, checked on 2026-12-28; the `.tmx` and `.tmj` branches say "not a map of Tiled's". Ask for `orientation` and `layers`, which each export of Tiled's holds, and say the same. Size: S.
- **P3 · An undo leaves what Import map… brought in.** `plugins/onlr/tileimport.lua`, `import.bringIn`. It writes its files itself, so Ctrl+Z takes back the change before it, where every other maker of a file is a change that an undo takes back with the file (DESIGN 13.6). Write the node file and the tilesets with the `make` of `cache.edit`, as one change, and leave the images that it copied, as a picked file's copy stays. Size: S.

**Runner and link**

- **P2 · Design · What a script draws is missing from the view of the running game.** `plugins/onlr/runner/treeview.lua`, `drawEntry`. It calls `drawEditor` alone there, as in a node file's view, where `load` has not run. So a health bar that a script draws in `draw` shows as an icon, checked on 2026-12-28. Ways: in the running game, a component without `drawEditor` draws by its `draw`, as its `load` has run, so the view shows what the game does (recommended); or as now, and the guide says to write `Bar.drawEditor = Bar.draw`. Size: S.
- **P3 · A change of any image or of the manifest builds every open view again.** `plugins/onlr/runner/preview.lua`, `handlers.file` and `handlers.reload`. A top node of 3000 nodes made no difference that could be measured, so do it only when a project shows it. Size: S.
