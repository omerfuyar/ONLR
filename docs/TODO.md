# ONLR TODO

What is not decided yet, and work that is waiting. When an item is settled, write the decision into [DESIGN.md](DESIGN.md), and into [GUIDE.md](GUIDE.md) when a user sees it, and remove it from here.

## Next

**Direction decided on 2026-12-15:**
- **Platforms:** Linux, Windows and Android stay active; macOS and iOS wait until a Mac is at hand; Web waits for the future.
- **Versions:** do not plan around backward compatibility or a 1.0 milestone — replace a weaker design whenever a better one is found.

What the owner chose on 2026-12-31 is built. What comes next is the owner's choice: open package limits, editor polish and later platforms (sections below).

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
- **The game in a panel, where it was not tried (DESIGN 12.10):** on a real Windows screen, with a real gamepad, and with a keyboard of another layout.
- **More that a running game takes (for later, DESIGN 12.7):** the languages, and the files that a script reads with `onlr.readData`; code, images, sounds, fonts, shaders, tilesets and node files go in already.
- **The game that an agent plays (for later, DESIGN 12.8):** gamepads; and an Android build for a store, whose key needs the user's password (DESIGN 13.15).
- **Previews of node files (for later, DESIGN 12.3):** rendering small thumbnails of node files for Files and Viewer.
- **A debugger:** not planned; errors report file, line and stack (DESIGN 12.2).
- **macOS shared memory (left, DESIGN 12.4):** `runner/memory.lua` shared memory is checked on Linux and Windows only; macOS needs verification (falls back to the link otherwise).

## Editor

- **Blocks inside a state, for later (DESIGN 11.17, 13.13):** a state is a name, and scripts and ira-scripts do what it means by `stateChanged`. Blocks inside each state, as the graphs have, can be added to the diagram when games show that `stateChanged` is not enough; the machine stays a component's values.
- **The diagram's arrows, for later (DESIGN 13.13):** an arrow that bends around a box in its way; and an arrow that is taken after a time, which a script or `tick.timers` does now.
- **Inspector curves and gradients (open limits, DESIGN 6.2, 11.6):** broken tangents (two independent handles per curve point); marking the eight LÖVE sample stops on `ui.gradient` (needs grid support in OpenECS-std).
- **Look, feel and platform reports (open):**
  - External drag-in from another app shows no ghost (the OS provides files only at drop); folder icons in Files tree (set aside).
  - Unconfirmed Windows/Wayland reports to re-check with the owner: Shader workspace Preview staying empty until resized on Windows; whether the hidden window of the preview shows a button in the task bar at each start on Windows (DESIGN 12.1); opening an ira-script from Files not selecting its holder node on Windows; long dropdown clipping on Wayland (not seen on sway on 2026-12-30, where a list of 41 opens above when there is more room, and scrolls).
- **Graphs, left for later (DESIGN 6.8, 13.9):**
  - Private graph variables hidden from Inspector; a restarting `delay`.
  - `component.forget(name)` so changing an ira-script rebuilds one type instead of restarting the preview (~0.1 s).
  - The Script workspace's node view dropdown bar covers the top of the view (needs title-bar dropdown support in OpenECS).
  - Engine/compiler limits listed in DESIGN 6.8 (60-character Lua path truncation, untyped Message/Send arguments, touch `id`, runtime `nil` Get Component, static property kind on Get/Set, duplicated multi-flow blocks, unsupported `group`/`list`/`component`/`values` properties).
  - Investigate flaky turn-snap check in `samples/editor/editortest_nodeview.lua` (`"the turn snaps to 40 degrees"`) if it recurs.
- **Candidate editor ideas (from Unity, undecided):**
  - Files: favorite folders.
- **Hot parts of the editor in C (undecided):** measured on 2026-12-26 with a node file of 5050 nodes in Release: a step of a drag takes 9 ms, a click 5 ms, an undo and the end of a drag 60 ms, of which a third is the preview's bounds of every node, which come as text after the whole file went to it (12.3), and a fifth the file's reading (candidates: `format.write` and tree building vs OpenECS-std `ui` in C; keep single source of truth with the Lua engine).
- **Workspace for later (DESIGN 13.1):** an optional Running game workspace.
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

- **Package managers (after 1.0.0 of ONLR and OpenECS):**
  - Secondary channels (owner-maintained): AUR `onlr-bin`, winget portable manifest, Scoop bucket, Flathub (AppStream `metainfo.xml` + sandbox permissions), Snap, Chocolatey.
  - Primary distro repositories (Arch, Debian/Ubuntu, Fedora): system LÖVE default via `onlr.love`, standalone OpenECS package, static `.desktop`/icon/`metainfo.xml`, source tarball with submodules, non-prerelease version.
- **Checks' speed notes:** `gallery` software shadows (~17 s CI), `animation` cold start (~6 s CI).
- **LÖVE version migration prompt:** offer to migrate a project naming another LÖVE version (DESIGN 15.1).
- **Rulesets:** owner imports `.github/rulesets/` in repository settings.

## Review

Recommendations from reviews of what was merged since 2026-12-27, `af8af70` to `ea7a557`, updated 2027-01-02. P1 is a bug, or a design flaw that grows with each feature; P2 is worth doing before the first release; P3 when the code is touched. Each was checked at the lines it names. An item marked **Design** is a choice for the owner, who makes it when the item is built: it names the ways.

**What the parts know of each other** (DESIGN 0.1, rule 7, and 11.2), as the owner found on 2027-01-02

- **P1 · The engine and the editor know three packages by what only their types have.** `packages/onlr/library/component.lua:244` The marks `editorStates`, `editorAnimations`, `editorSounds` and `editorMixer` ask for the very properties and functions of `statemachine.machine`, `anim8.animation`, `audio.source` and `audio.mixer`. The engine checks them, in an exported game too. About 5,000 lines of the editor serve one package each (`states.lua`, `animationpanels.lua`, `soundpanels.lua`, their models, `drawn.lua`, `runner/sounds.lua`), as do three of the preset's eight workspaces, which a project without the package shows too. **Design:** which of the three systems become the engine's own, as `onlr.shape` is, and how a package that is not brings a panel: drawn with LÖVE in the preview's process and shown by the editor, or none for now. Size: L.
- **P2 · The engine and the editor name two packages' tables of layers.** `packages/onlr/library/layers.lua:15` and `:145`, `packages/onlr/init.lua:45`, `plugins/onlr/projectlayers.lua:24`, `plugins/onlr/format.lua:18` `collisions`, of bump and physics, and `shadows`, of shadows, are fields that the engine knows by name, while anyone else's package calls `onlr.layers.register` for its own. Keep every table in one field of the manifest, such as `matrices = { collisions = { ... } }`, read by any name, and let these packages register theirs as others do. Size: M.
- **P2 · The tile tools name packages.** `plugins/onlr/tilepanels.lua:247` and `:537` Add property offers `cost` as "Movement cost multiplier for astar.finder" in a project without astar too, and the collision shape's tooltip names bump and physics. Let a package's manifest list the properties of a tile that it reads, as it lists its `matrices`, and say what the shape is for without a package's name. Size: S.
- **P2 · The sounds of a typed text pass the mixer by.** `packages/onlr/components/typing.lua:116` `onlr.typing` plays them with LÖVE itself, as the engine knows no package, so a game that turns its effects down with `audio.mixer` still hears each letter as loud as before. With sound in the engine, give `onlr.typing` a `kind`, as a sound has. Size: S.
- **P2 · Parts of the sound and animation panels are OpenECS-std's.** `plugins/onlr/soundpanels.lua:484` and `animationpanels.lua:561` draw the same ruler of seconds twice; `soundpanels.lua:958` draws the faders and takes their drags; `picture.lua` moves and zooms a picture. None of them knows ONLR (DESIGN 13.1). OpenECS's TODO.md, Review, lists the elements; use them here once they are there. Size: M.
- **P3 · The engine checks what only the editor reads.** `packages/onlr/library/component.lua:601` `editorIcon`, `editorHolds` and `editorSets` are checked as a type loads, in an exported game too. Let the engine keep the names that start with `editor` free, and the runner's files, which are the editor's, check what they say. Size: S.
- **P3 · A package has no icon of its own.** `packages/audio/components/source.lua:31` `editorIcon` names a picture of the editor's, such as `onlr.sound`, so a package knows the editor's names and can take only those. Let it name an SVG file of its package too, as a part's picture is (DESIGN 11.2). Size: S.

**Engine and packages**

