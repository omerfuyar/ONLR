# ONLR TODO

What is not decided yet, and work that is waiting. When an item is settled, write the decision into [OVERVIEW.md](OVERVIEW.md) or [DESIGN.md](DESIGN.md), where it belongs, and remove it from here.

## Next

What the owner wants worked on, in this order, as the owner set it on 2026-12-01.

1. **The owner's requests of 2026-12-01, after the Panel menu.** Each is planned with the owner before it is built:
   - "lock only works…": the owner's message was cut off; to ask what they meant.
2. **OpenECS and OpenECS-std made generic: the audit of 2026-12-02.** The owner's rule: no limits that make no sense, no logic for one tool or plugin, no two features doing nearly the same job. The decisions and the order are under [OpenECS and OpenECS-std](#openecs-and-openecs-std): the duplicates first, then the logic for one use, then the timings. The first round, fs's full set and the files panel's delete into the trash, is built (OpenECS-std DESIGN 10, 29). Each round is planned with the owner before it is built, as the rest of Next.
3. **The editor's polish: the owner's ideas of 2026-12-01.** Under [Editor](#editor), in four groups, in this order: the node view's tools, the inspector's fields, the look and feel, then setup and tooling. Each is planned with the owner before it is built. Earlier wishes, from Unity's list, are built: the eye and the lock (DESIGN 13.3), Pick for a reference (13.4), the list of the history (13.6), and the game stopping at its error (12.6).
4. **Shaders, and the graph panel for scripts and shaders.** Milestone 5 on. Decided with the owner on 2026-11-25 (DESIGN 6.7, 6.8, 10 and 13.9); the milestones are under [Tasks](#tasks), "Shaders and graphs".
5. **The packages.** The first set is built, each with a sample that tests it (see [Libraries](#libraries)). Next: the open limits that each lists, and the second round.
6. **Export and Windows.** Linux and the `.love` file first, then Windows, then Android and iOS, which the owner wants; macOS is noted for later (see [Export](#export)). The Windows experiment waits for the owner to run it (see [Tasks](#tasks)).
7. **The review, and the leak of a long game, last.** The owner's choice: only when something hurts. The items are under [Review](#review), P1 first, and the leak under [Tasks](#tasks).

## Engine

- **Components for sound, animation and particles.** Ideas. Libraries come first (OVERVIEW 9): anim8 animates a sprite through its `quad` (DESIGN 11.5), and peachy, for Aseprite's files, could too; ripple for sounds and their volumes; and LÖVE's own particle systems, now `particles.emitter` (DESIGN 11.6), whose settings Hot Particles edits, as a panel of the editor could. A sound property streams by its value, `{ path, stream = true }` (DESIGN 6.2), and a node under the top node plays music for the whole game (DESIGN 5).
- **Shaders: what is left open.** Shaders are designed (DESIGN 6.7, and `onlr.shader` in 10). Open:
  - Setting the shader back after each component's draw (DESIGN 6.3). The owner chose it, and wants it decided again later: what it costs on a large tree, measured, and whether a component should keep its shader for the next one on purpose, such as a script that shades the nodes drawn after it.
  - `time` on phones whose pixel shaders lack high precision (DESIGN 6.7): sending it as a part of a period, such as an hour, keeps its digits, but a shader that moves with it jumps once in that period.
  - `drawTreeEditor` for `moonshine.chain` and `shadows.world` (DESIGN 11.11, 11.14), so their effects show in the node view as `onlr.shader`'s do.
  - A half-transparent edge darkens a little in a picture (DESIGN 10): LÖVE's blending multiplies the picture's colours by their alpha again. Drawing it premultiplied keeps the edge, but then a shader that colours transparent pixels, as a tint does, fills the screen; a shader would have to know the picture's form.
- **Tags.** A component type serves as a tag (DESIGN 7). An idea for later: tags or groups of their own. `onlr.tree.findAll` and `findAllComponents` stay so that a function that finds by tag can join them.
- **Loading.** A root's files are loaded when the root loads, and those that the next root does not name are let go (DESIGN 6.2). An idea for later: reading a big root's images and sounds in a thread, while a picture of progress shows, as love-loader and lily do.

## Runner and link

- **The preview on Windows.** SDL's offscreen driver gets OpenGL only through EGL, and LÖVE's runtime for Windows holds no `libEGL.dll`. The owner's experiment showed it, with LÖVE 11.5 and an NVIDIA card: with the offscreen driver LÖVE stops with "Could not initialize OpenGL / GLES library", and shows a message box that waits for a click; with SDL's normal driver it gets OpenGL 3.3. So the preview does not start on Windows as DESIGN 12.1 starts it on Linux.

  The second experiment checked a normal window that the engine hides at once, with SDL's `SDL_HideWindow` through LuaJIT's FFI: LÖVE reports it hidden, it draws into a canvas, and reads the canvas back right. DESIGN 12.1 takes this way. But a black window shows for a moment, between LÖVE opening it and the engine hiding it, and the preview starts again at every change of a script (DESIGN 12.5). The next experiment opens the window outside the screen, borderless and one pixel wide, then hides it (see [Tasks](#tasks)). If it still shows:
  - ANGLE's `libEGL.dll` and `libGLESv2.dll` beside LÖVE's files in ONLR's archive. LÖVE itself stays unchanged. The preview then draws with OpenGL ES over Direct3D, not with the OpenGL of the exported game, so a shader may look different in the node view. The offscreen driver also asks EGL for its list of devices, which ANGLE may not give.
- **The offscreen driver elsewhere.** It is checked on Linux with an NVIDIA card, with the system's LÖVE 11.5 and with LÖVE's own AppImage, and on a computer with no display and no graphics card, where Mesa draws in software. It needs the system's EGL library. Not checked: Intel and AMD cards.

- **The game in a panel.** Play shows the game in LÖVE's own window, and only what a mode draws into differs between the modes (DESIGN 12.1). Showing the game in a panel is an idea for later. What it needs:
  - Frames from the game. `love.graphics.captureScreenshot` reads the window's picture, also when there is no window, so the game draws as always. Drawing into a canvas of the engine's instead would break a game that sets canvases of its own.
  - A pace. Without a window LÖVE does not wait for the screen, and runs hundreds of frames a second.
  - The panel's keys, text and pointer, sent to the game, and the engine answering for `love.keyboard.isDown`, `love.mouse.getPosition` and the like. Also the pointer's modes, gamepads, the desktop's size, and the keys that the editor takes before a panel gets them.
- **Reloading while playing.** For later. A changed script or image takes effect in the running game without a restart. Open: what happens to the values a component keeps.
- **Previews of node files.** For later. A small picture of a node file, such as in the files panel, would be a view that the preview draws (DESIGN 12.3). No panel shows one: the files panel and the asset viewer know nothing of ONLR. The preview draws when asked and updates nothing, so a preview of an animation or of particles would stand still.
- **A debugger.** Stopping at a line and reading variables. Not planned; an error's file, line and stack are shown (DESIGN 12.2).

## Editor

- **The owner's ideas of 2026-12-01.** Second in [Next](#next), in these groups and this order; each is planned with the owner before it is built. What lies in OpenECS or OpenECS-std is in OpenECS's TODO.
  - **The node view's tools:**
    - Moves along one axis by a key while dragging, as Blender's X and Y.
    - Better pivot settings: what the owner misses in Own place, Own middle and Selection (DESIGN 13.3) is to be asked.
    - Toggles in the node view for what the preview plays, as Blender's overlays: the grid, shaders, animations, particles, and the gizmos. The owner chose on 2026-12-01 that showing the grid goes here, apart from snapping, which stays on the Transform bar (DESIGN 13.3).
  - **The inspector's fields:**
    - Fewer digits after the point in number fields, and maybe fields of one width, aligned to the right, in place of fields that grow.
    - A lock beside each property, which keeps its field from changes.
    - Unity's object picker for a reference: a list of what the property can take, besides Pick in the node view or the node hierarchy (DESIGN 13.4), which may be what the owner looked for.
    - Add component: the types' short names under their package's heading (`view` under `onlr.camera`), and the list reached without scrolling the inspector to its end.
    - What a component needs, shown, and a component that another of the node's components needs, kept from removal.
    - Descriptions and tooltips for components and their properties, from their types.
    - Escape that cancels a drag of a number or a slider, putting the value back. The owner chose on 2026-12-01 that the preview follows such a drag and that the release keeps it, with no cancel for now (DESIGN 13.4); a cancel needs OpenECS-std's `ui.number` and `ui.slider` to give it.
    - A colour typed as hex (OpenECS-std's ui).
    - A curve editor, for animations, particles and others (with OpenECS-std's ui).
  - **The look and feel:**
    - Dragging a file over the node view shows what it makes, a sprite or an instance, before the drop; and no OpenECS highlight over the panel while a file or a node is dragged onto the node view or within the node hierarchy (that part is OpenECS's).
    - The bars' grips: a bar of 40 is all within OpenECS's grip zone of its top edge (OpenECS DESIGN 6.4), so the pointer anywhere over the Action bar shows the grip, Action, over its Save button, and a press there drags the panel. Seen on 2026-12-01. Set aside by the owner on 2026-12-01; the options, for OpenECS's core:
      - **The panel chooses where its grip goes**, the owner's idea and the favourite: the top edge as today, top left, top right, or none, where only the panel's menu moves it. Open: whether a corner grip shows all the time as a small handle (⠿), or only near that corner; and who chooses, the panel from C and Lua (`ECSPanel_SetGrip`, `panel:setGrip("topRight")`), the preset, or both. A bar keeps that corner free of controls.
      - **The grip only over the panel's empty part:** a panel tells the core whether the pointer is over something of its own (`ECSPanel_SetPointerBusy`, `panel:setPointerBusy`), and OpenECS-std's ui sets it for every panel of ui from the element under the pointer. Nothing is chosen by hand, but a narrow, full bar leaves little room to grab.
      - **Locked groups for the bars:** no change to OpenECS, but the bars cannot be dragged.
      - **A smaller grip zone for a short panel:** the controls near a panel's top edge are still covered.
    - Pictures of folders in the files panel's tree, open or closed with the folder, as the grid's are (OpenECS-std's files). Set aside by the owner on 2026-12-02, when the grid got its pictures (DESIGN 13.7).
    - In OpenECS and OpenECS-std: the slider's and the grab's cursors, a pink theme, a clearer colour for a panel's tab, and closing a panel by snapping it to an edge.
  - **Setup and tooling:**
    - The file dialogs open at the project's folder (OpenECS's dialog takes a starting folder; the dialogs that pass none are to be found).
    - LÖVE found on Windows where winget installs it, for onlr.love's default.
    - In OpenECS: path settings that open the file browser, an uninstall that clears a tool's files, plugin search paths and a helper that builds a plugin, and shuild's `-o`.
  - In the graph panel, an input that no wire feeds shows a field of its value, as Blender's: DESIGN 13.9 plans it already, with the graphs.

- **Done: the running game in the node view.** The owner's report of 2026-11-27: clicking a node in the node view while the game played changed the node file, not the game. Chosen with the owner: at Play the node view, the node hierarchy and the inspector show the running game, as Unity's Scene view does; a click chooses a running node and a drag moves it in the game alone (DESIGN 12.6). Open: its limits there, such as the Shape tool's handles in a view of the running game.

- **The owner's reports of 2026-11-25.** To fix first:
  - **A long dropdown: to check on Wayland.** Add component's dropdown asked for every type's row, taller than the room below or above it, and only a popup drawn inside the window was kept inside it; as a popup window on Wayland it stuck out, and the compositor moved and shrank it, squeezing its rows. OpenECS keeps every popup inside its window now, and std's dropdown scrolls a list longer than its room (OpenECS DESIGN 4.6, OpenECS-std DESIGN 5). Add component is a list in the inspector now (DESIGN 13.4), so the owner checks it with another long dropdown on their desktop.
- **Add component as a popup.** It is a search and a list in the inspector, below its button (DESIGN 13.4), since ui's dropdown and menu hold no field. Unity's opens beside the button and closes when the user clicks elsewhere. It needs OpenECS-std's ui to show a search field at the top of a dropdown's popup, which its typing already searches with, or a popup of ui's own elements, such as `ui.search` and `ui.list`. Then Escape would close it wherever the keys are.
- **The cards' colour.** A component's card is in the theme's `hover` colour (DESIGN 13.4): a shade lighter than the panel in a dark theme, as the owner chose, but darker in a light one, where no colour of the theme is a shade lighter that the buttons and fields still stand out on. A colour of the theme for raised parts, such as cards, would be OpenECS's core's, a matter of taste for every tool: the owner decides.

- **From Unity.** What its editor has that ONLR's lacks, as candidates. None is decided.
  - The node view: marks for nodes that draw nothing, with a toggle; a picture of what each camera sees.
  - The inspector: a pipette for the colour picker; a list of an instance's changes, to keep or drop them all.
  - The files panel: favourite folders; Find what names this file.
  - Playing: values that were changed in the running game, with a way to keep them. The tint and the window's sizes are built (DESIGN 12.1).
  - The editor: a window for keys is OpenECS-std's key list now (below). The search (DESIGN 13.8) could find functions written as `X.y = function(`, and text inside files.
  - Tools of their own, each a panel: a cutter of sprite sheets into quads, a timeline for animations, a palette for tile maps.
- **The Shape tool's limits on a node's bounds** (DESIGN 13.3): sizing many chosen nodes as one rectangle; Shift to keep a node's proportions; a circle that keeps round, by its `radius`, and a text that gets a `width` to wrap at, in place of a scale.
- **Dragging components in the inspector.** Move Up and Move Down order them (DESIGN 13.4). Dragging a component's heading needs OpenECS-std's `ui.section` to start a drag and to tell where a drop lands among the sections, as its tree does.
- **moonshine's order.** `moonshine.chain` applies its effects in its `order` list (DESIGN 11.11). The node's `componentOrder` (DESIGN 5) could replace it, so the user orders the effects as the inspector shows them; `order` stays while a script changes the order at run time.
- **Graphs: what is left for later.** The graph panel, ira-scripts and ira-shaders are designed (DESIGN 6.8, 13.9). For later, after the milestones under [Tasks](#tasks):
  - Ira-scripts: blocks for LÖVE's own functions, made from LÖVE's definitions that ONLR ships (DESIGN 4.3), so each function of LÖVE is a block with typed pins; blocks for the engine's functions, such as `spawn`, `destroy`, `find` and `loadRoot` (DESIGN 7.2); blocks that call another component's functions; values of a graph's own that the inspector does not show, as Unreal's private variables; and a `delay` that starts over.
  - Ira-shaders: noise, gradients and checkers; Sample Image, which reads another image or the drawn one at a moved place, for ripples and heat haze; and a preview on each block, as Unity's Shader Graph has, which costs a shader and a frame for each block.
  - Graphs in packages, beside their scripts, so a package can ship a component as a graph.
- **The hot parts of the editor in C.** An idea of the owner's, as OpenECS-std's TODO has for its hot plugins: the plugin `onlr` is Lua, and the code that runs on every frame or on every change of a large file could move to C, while the panels that a user opens now and then stay in Lua. Not decided.
  - Candidates, by what was measured on 5000 nodes: the node view's drawing and dragging (a drag 70 ms), writing a node file (`format.write`, 17 ms), building a file's tree (19 ms), and reading the game's frames from the link (`link.lua`, DESIGN 12.2).
  - Stays in Lua: export, the runtimes, the project's settings, search, and the bars of tools. The history is OpenECS-std's (DESIGN 13.6).
  - Measure first, with the measure skill: a frame's time may lie in OpenECS-std's ui, which OpenECS's TODO already moves to C, and not in ONLR's own code; LuaJIT compiles the rest.
  - Open: the editor reads node files with the engine's own Lua code, `instances.lua` and `data.lua` (DESIGN 13.1), so the game and the editor cannot disagree; a C copy would bring that risk back. A C plugin must be built for each platform, by shuild and by ONLR's release (DESIGN 15.3, 17), and the editor no longer runs from its source alone. A C part also needs OpenECS's C interface for everything that it calls, which OpenECS keeps in step with Lua.
- **Panels and workspaces for later.** The owner's idea of 2026-12-02: a workspace of its own for each kind of editing, beside the Edit workspace (DESIGN 13.1), such as a tile editor, a shader editor and the graph panel for visual scripting (DESIGN 13.9), each with the panels it needs. Not planned yet. A tile editor would edit the maps that `sti.map` draws (DESIGN 11.7), which Tiled makes today.
- **Video in the asset viewer.** For later. LÖVE plays Ogg Theora video, and OpenECS-std's video reads MPEG-1 only, so the asset viewer shows no video (DESIGN 13.1).
- **A project's own script template.** A new script starts from ONLR's template (DESIGN 13.4). An idea for later: a project that keeps a template of its own.
- **A merge driver for node files.** For later. A conflict in a node file is git's conflict of text, which the user resolves by hand (DESIGN 4.2). A merge driver that ONLR ships would merge by ids and fields, so that only one field changed on both sides conflicts. Git calls it for node files through `.gitattributes`, and takes its command from its own settings, not from the repository, so the editor would set it in each clone that it opens. Checked on a real merge of coin run's `nodes/level.lua`, as the editor writes it, with one branch's change on each side:
  - Merge cleanly: a node moved and another node's colour; a script's two values a line apart; a component added and another value of the node; a child added and another node moved; two instances changed.
  - Conflict: a node's `posX` and `posY`; a node's `name` and `posX`; two children added at the end of one node's list.

## Export

- **An AppImage as a Linux build.** One file is easier to hand out than an archive. Making it needs `appimagetool`, which runs on Linux only.
- **The Windows executable's icon and details.** For later: a build keeps LÖVE's (DESIGN 14.2). Changing them means editing the executable's resources, with a small writer of our own.
- **Windows on 32 bits and on ARM.** LÖVE 11.5 has a 32-bit runtime. Not planned unless asked for.
- **macOS, for later.** LÖVE ships `love.app` in a zip; a build puts the `.love` file inside it and changes its `Info.plist`. Open: signing, which needs a Mac, and what an unsigned build shows its user. The editor itself runs on macOS when OpenECS does.
- **Android, which the owner wants.** LÖVE's Android project builds a package with the game inside. It needs a JDK, the Android SDK and Gradle on the user's computer. Open: whether the editor drives them or only prepares the folder; signing; touch input, screen sizes and the phone's turning in the engine, and the play sizes of a phone (DESIGN 12.1) as a start. Shaders are decided: the editor checks each as GLSL ES, and a phone's export refuses one that fails (DESIGN 6.7); an ira-script has touch events (DESIGN 6.8).
- **iOS, which the owner wants.** LÖVE's Xcode project builds it. It needs Xcode on a Mac and a developer account, so ONLR prepares the project and the user builds it on a Mac. The same open questions as Android's.
- **The web.** love.js supports LÖVE 11 without LuaJIT, and is not maintained by LÖVE's team. Not planned until LÖVE has a web target of its own.

## Libraries

- **The first set of packages, chosen on 2026-11-17 and built on 2026-11-18.** Each is a package in `packages/`, with components that compose as OVERVIEW 9 says:

  | Job                  | Package wraps        | Its components                                                                                   |
  | -------------------- | -------------------- | ------------------------------------------------------------------------------------------------ |
  | Collision of boxes   | bump (built)         | `bump.world` on the root, `bump.body` on a node (DESIGN 11.3).                                   |
  | Physics              | `love.physics` (built) | A world, bodies, shapes and joints (DESIGN 11.4). No library. What a script changes after the start, a moving fixture's node and Box2D's other joints and loops are built. A mouse joint drags a body towards its node, which a script moves. Open: the limits that DESIGN 11.4 lists, such as the gear joint. |
  | Particles            | LÖVE's particle systems (built) | `particles.emitter` on a node, its settings as properties (DESIGN 11.6). No library. A script's change of a property reaches the system by itself. Open: the limits that DESIGN 11.6 lists. |
  | Animation            | anim8 (built)        | `anim8.animation` beside `onlr.sprite`, which sets the sprite's `quad` each frame (DESIGN 11.5). Runs of frames, each with its duration, and making the animations again when a script changes them, are built. What DESIGN 11.5 still lists stays as it is. |
  | Tile maps from Tiled | STI (built)          | `sti.map` on a node, which draws its layers where the node draws (DESIGN 11.7). `sti.bump` and `sti.physics` make the tiles that Tiled marks `collidable` collide, and `sti.objects` makes objects that name a node file into its instances. An object's rectangle and its properties of Tiled are given to its instance. A script that changes `map` loads the other map, with its tiles and objects. Open: the limits that DESIGN 11.7 lists, such as boxes that do not follow a moving map; parallax; and an object's values given before its instance's `load`, which needs the engine: an `onlr.tree.spawn` that takes the changes of an instance (DESIGN 9), so the package lays them over the node file as a node file's instance does, references too. |
  | Tweens and timers    | flux and tick (built) | `flux.tweens` and `tick.timers` on a node, each a group of the library's own that ends with its node (DESIGN 11.8). tick, by flux's author, was chosen over a timer of ONLR's own and over hump's timer, which would bring hump's tweens beside flux. Open: the limits that DESIGN 11.8 lists. |
  | Input actions        | baton (built)        | `baton.input` on a node: its controls and pairs as properties, its joystick by number (DESIGN 11.9). A script's change of them binds them again by itself. Open: the limits that DESIGN 11.9 lists; the inspector listening for a key to bind. |
  | Scaling to the window | push (built)        | `push.screen`, a group on the top node that draws the game at a fixed size and scales it to the window (DESIGN 11.10). Open: the limits that DESIGN 11.10 lists; a camera under the screen could take the screen's size itself, without its `width` and `height`. |
  | Screen effects       | moonshine (built)    | `moonshine.chain`, a group, with an effect type of its own for each of moonshine's effects beside it, in `moonshine.effect`, applied in the chain's `order` (DESIGN 11.11). Its effects measure with the size of what the chain draws into, such as `push.screen`'s canvas. Open: the limits that DESIGN 11.11 lists, such as a chain that covers what drew before it. |
  | Sound                | `love.audio` (built) | `audio.source`, a sound decoded whole or streamed, at a node, with a place in the world if mono; `audio.listener`, LÖVE's listener at its node or its camera's point (DESIGN 11.12). No library. `audio.mixer`, on the top node, holds every sound's volume and those of the kinds of sound, which a source names. Open: the limits that DESIGN 11.12 lists, such as a node that `setPaused` pauses playing on, which needs the engine to tell its components. |
  | Interface inside the game | SUIT (built)    | A component for each of SUIT's widgets, `suit.button`, `suit.label`, `suit.checkbox`, `suit.slider`, `suit.input` and `suit.imagebutton`, placed on nodes, which tell their nodes of a click or a change (DESIGN 11.13). `suit.theme` colours the widgets under its node, and of overlapping widgets the one drawn on top takes the pointer. Open: the limits that DESIGN 11.13 lists, such as a layout of rows and columns that a node could give its children. |
  | Light and shadows    | Shädows (built)      | `shadows.world`, a group that draws the light over its node and all under it; `shadows.light` at a node, and `shadows.caster`, whose node's `onlr.shape` casts shadows (DESIGN 11.14). Shipped as ONLR's own copy, which sets no global (`packages/shadows/library/ONLR.md`). Open: the limits that DESIGN 11.14 lists, such as a camera that turns, heights, rooms and stars, and Shädows' normal and height maps. |

- **The packages' open limits, weighed with the owner on 2026-12-02.** The owner's rule: the most used work first, most of the gain for little of the effort. Each package's limits go in a pull request of their own, planned with the owner, in this order:
  1. anim8 (built).
  2. sti: an object's size and Tiled's custom properties given to its instance (DESIGN 11.7) (built).
  3. audio: volumes by kind of sound, such as music and effects (DESIGN 11.12) (built). The owner chose a mixer on the top node, one kind for each sound, and the master volume in the mixer, not on the listener.
  4. particles: a script's change applies by itself, without `apply()` (DESIGN 11.6) (built). The owner's rule, from anim8: a package's component takes a script's change of a property as `push.screen` and `anim8.animation` do, comparing each frame without garbage, and never asks the script to call a function to apply it. Other packages' properties that are read once only follow the same rule: `baton.input`'s `apply()` is gone too (DESIGN 11.9), and a script that changes `sti.map`'s `map` loads the other map (DESIGN 11.7). `audio.source`'s `positional` is built.
  Then the rest that DESIGN 11.4 to 11.14 list. Of those, some need the engine or the editor, and are not the packages' to build: a node that `setPaused` pauses telling its components, so its sounds pause (11.12); the inspector listening for a key to bind (11.9); the node view showing tweens (11.8).
- **What every package does, decided with the owner on 2026-12-02** (DESIGN 11.2, 11.3). The packages come from different authors, and must work together as one. What breaks the rules now, in the order to fix it, one package's pull request at a time:
  1. The gallery's room Together (built): a sky drawn first, then a camera that holds a `shadows.world`, which holds a `moonshine.chain` with a red box and suit's button, and an `onlr.shader` with a green box, all under the top node's `push.screen`. `shuild.c` gives each sample its packages, so the room is in the gallery, which has them all, and the gallery's test checks it. It checks what keeps the rules today: the button takes the click where it shows, through every group, and the shader greys its box. Each fix below adds the check of its rule. What the room showed:
     - The sky, drawn before the world of light, was darkened by it (3, below, built, and checked).
     - moonshine's desaturate turns the red box a third transparent, so the sky shows through it: its shader multiplies the pixel's alpha with its grey, as moonshine's effects expect a scene on an opaque background. moonshine clears its canvas to LÖVE's background colour, which a `push.screen` sets to its `borderColor`; the sky was not covered there, though DESIGN 11.11 says that a chain covers what drew before it. Which background it clears to, and so whether a chain covers, is to be measured with and without a screen (2, below).
     - A camera of `width` and `height` 0 under a `push.screen` without a canvas measured the window, not the game, and drew all under it moved by half the difference. The room gives its camera the game's size. The engine's, for the other session (below).
  2. moonshine: the chain replaces LÖVE's `getWidth`, `getHeight`, `getDimensions` and `newCanvas` while its effects run, so that they measure what they draw into. In place of that, ONLR's copy of moonshine, whose effects measure the canvas that moonshine gives them (DESIGN 11.2). Also: it covers what drew before its node; it draws nothing in the node view; its `order` list stands beside the node's `componentOrder`.
  3. shadows: it darkens only its own nodes, and turns with a camera (built). A light's `radius` does not grow with its node's scale; the light shows only in the game, not in the node view.
  4. suit: the text field no longer replaces LÖVE's `setScissor`, and `widget.lua` no longer reads SUIT's `draw_queue` (built): ONLR's copy of SUIT turns the field's scissor, and ONLR's SUITs draw at once through `registerDraw`, which SUIT documents.
  5. flux and tick: their components no longer write the libraries' own fields (built). ONLR's copies of flux and tick take out what stops during a walk after it, and give a group `stop` and `count`; to offer upstream.
  6. physics: a kinematic body follows its node by its speed, so a tween or an animation moves a platform that carries what stands on it (built).
  7. bump: a body on a turned or scaled node collides as the straight box around its shape, scaled, and prints once, naming the node, when it is turned (built). A package warns with `print`, which the console shows as the game's; a function of the engine's that the console shows as a warning would be better, for the other session (below).
  8. particles: particles from a sprite sheet, cut by a grid named as `anim8.animation`'s is (built). Open: the image's `offset`, which a script sets on `get()`; LÖVE turns a particle around its frame's middle, so a sheet needs none.
- **What the engine must give the packages, for the other session** (DESIGN 11.3). The packages follow once it exists:
  - A pause that components are told of: `setPaused` (6.4) calls a function of each component of the node, so sounds pause, particles hold, and bodies stop and keep their speed. Today pausing calls no function of a component.
  - `onlr.shader` takes moonshine's effects, as the owner chose on 2026-12-02: one way to shade a group, and `moonshine.chain` goes. moonshine's effects become shader files with their parameters as values. The blurs and `glow` need two features of a pass first: reading the picture of the nodes as they were, beside the picture before it, and a blend mode, as glow adds its blur to the scene.
  - A warning that a package gives the game, such as `bump.body`'s on a turned node, which the console shows as a warning, apart from what the game prints. Today a package prints it.
  - The engine's own groups keep the rules too, as the room Together checks: a camera of `width` and `height` 0 under a `push.screen` without a canvas measures the window, where it should measure what it draws into, the game's size (DESIGN 10, 11.10). The room gives its camera the game's size until then.
- **The second round, weighed on 2026-11-18.** Sound was built first, as `audio`, then SUIT, then Shädows (all above). Of each:
  - **In-game interface: SUIT, built on 2026-11-18** (above). Slab was left out: about 18,000 lines, made for a tool's windows and docking rather than a game's menus, and it sets globals.
  - **Light and shadows: Shädows, built on 2026-11-18** (above). The owner chose to ship ONLR's own copy, changed so that it sets no global, rather than to relax the rule or to write lights of ONLR's own. Measured, it set one global, `shadows`, through Lua's `module`; the names such as `Object` and `Light` were the modules' own. `packages/shadows/library/ONLR.md` says how to change a newer version the same way.
- **The camera's helpers, built on 2026-11-18.** `onlr.camera.view` stays the one view: gamera and hump's camera do what it does, and STALKER-X, which does more, has no licence file and needs hump. What they do better came as components of the engine beside the camera, which a game combines: `onlr.camera.follow`, `onlr.camera.limits` and `onlr.camera.shake` (DESIGN 10). They are the engine's, since nearly every game with a camera follows something (OVERVIEW 9). They are in a folder with the camera, which is `onlr.camera.view`, since a type cannot also be a folder of types; physics's shapes and joints, and moonshine's effects, are in folders too. Open: the limits that DESIGN 10 lists. A game may still use any camera library in its scripts.
- **How a library was chosen.** A library works in a project as it is, and a package is made for it only when it is chosen (OVERVIEW 9). A library fits ONLR when:
  - it is Lua that LuaJIT runs in LÖVE 11.5, with no compiled module, so an export runs on every platform without a build;
  - it does not take `love.run` and does not replace LÖVE's callbacks. Adding to `love.handlers` is fine (DESIGN 8.1);
  - it returns a module and sets no global;
  - its licence lets a game ship it: MIT, zlib or ISC;
  - it is maintained, or small and finished.

  The rules on `love.run` and on globals change if most useful libraries break them.

  The candidates, by job:

  | Job                         | Candidates                                     | What matters for ONLR                                                                                   |
  | --------------------------- | ---------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
  | Collision of boxes          | bump.lua; slick; HC                            | bump's boxes do not turn. slick and HC take polygons that turn. slick's licence is MPL-2.0, which asks that changes to its own files stay open. |
  | Physics                     | `love.physics`; breezefield                    | `love.physics` is part of LÖVE and needs components only. breezefield makes it shorter to use.         |
  | Tile maps from Tiled        | STI; cartographer                              | STI draws a map through a canvas of its own, so a package draws its layers itself, to follow the camera.   |
  | Animation of a sprite sheet | anim8; peachy                                  | anim8 gives a LÖVE quad for each frame, whose rectangle a script copies into `onlr.sprite`'s `quad`. peachy reads Aseprite's files.           |
  | Camera                      | gamera; hump's camera                          | Both turn a point of the window into the world's. hump's other parts take LÖVE's callbacks; its camera does not. |
  | Scaling to the window       | push; shove; maid64                            | Each draws a group on the top node (DESIGN 5). maid64 is for pixel art only.                           |
  | Tweens and timers           | flux; tween.lua; hump's timer; tick            | Each is called from a component's `update`.                                                            |
  | Input                       | baton                                          | Turns keys, buttons and sticks into a game's own actions.                                              |
  | Sound                       | ripple                                         | Groups sounds by tags, with a volume for each.                                                         |
  | Interface inside the game   | SUIT; Slab                                     | SUIT and Slab draw in the window's space, from `love.draw` or a component. love-nuklear and cimgui-love are left out: they are compiled modules. |
  | Light and shadows           | shadows; light_world                           | Each draws a group, such as the world under a camera (DESIGN 5).                                     |
  | Screen effects              | moonshine                                      | Draws a group (DESIGN 5).                                                                              |
  | Saved games and data        | bitser; binser; json.lua                       | bitser uses LuaJIT's FFI, which LÖVE has.                                                              |
  | Loading in a thread         | love-loader; lily                              | For the [Engine](#engine)'s loading.                                                                   |
  | Debugging                   | lovebird; lurker                               | lurker swaps changed files in a running game, which may clash with the engine's loaded types (see [Runner and link](#runner-and-link), reloading while playing). |

  Whichever library gives bodies, its world is a component of what a root has one of, and contacts reach scripts with `node:send`, as DESIGN 11.3 shows.

  Licences, checked on 2026-11-17: bump, anim8, peachy, gamera, push, shove, flux, tick, baton, ripple, Slab, shadows, binser, json.lua, love-loader, lovebird, lurker and breezefield are MIT; STI, hump, HC, moonshine and SUIT are MIT too, though GitHub does not read their files; bitser is ISC; tween.lua is BSD-2-Clause; slick is MPL-2.0. light_world's repository is gone.

  Libraries of entities and of classes, such as tiny-ecs, Concord, middleclass and classic, overlap ONLR's own nodes and components. A user may still use them in scripts, and no package is made for them.
- **A bump package's details.** DESIGN 11.3 shows its outline as a sample, and `samples/coinrun` holds one that works: its body has `solid`, and other bodies pass through one that is not solid.

- **Highdpi.** A window that the system scales, at a display scale above 100%, is stretched by the system and blurred, unless the manifest's `window` has `highdpi`. Not checked on the owner's computers: Windows and Linux at the owner's display scale.

## LÖVE

- **LÖVE 12.0.** It is not released. It changes the default font, removes functions that 11 deprecated, and builds on SDL3. When it is released: which versions a project may name, and whether the engine serves both.

## OpenECS and OpenECS-std

An audit of the core, ui and the other standard plugins, on 2026-12-02, found logic for one use, limits that make no sense, and features that repeat each other. The owner decided on 2026-12-02, in this order:

1. **The duplicates.**
   - **One popup and menu base, the core's menus too.** Done on 2026-12-02: the core draws every menu and tooltip of the tool (OpenECS DESIGN 4.7), and a plugin opens a menu of entries with `panel:openMenu`, as the core's panel, title and workspace menus are; `ui.menu` is gone. An entry that cannot be used now is dimmed, with why in its tooltip, and long menus scroll and have headings. ui's dropdown and colour picker are views of `ui.popup`, whose elements show tooltips and drag. Left for later: icons in menus' rows, and menus over a popup that is a window of its own (OpenECS TODO).
   - **ui's callbacks by meaning.** Done on 2026-12-02: each name means one thing on every element (OpenECS-std DESIGN 5). `onChange(value)` runs when a control that holds a value gets another, a section's `open` among them; `onSelect` gets the item that a press chooses, only on a list, a table and a tree; `onClick` gets a click on anything pressed, a list's items among them; `onSubmit` gets the value when an edit ends; and `onOpen` stays for the item that a double click or Return goes to. A tree's and a table's acts on one part keep their own names: `onToggle(id, open)`, `onMark` and `onSort`. Every C macro returns whether it wrote another value, and `UI_CHANGED` and `UI_SUBMITTED` read the last element's. ONLR's editor uses the new names: a dropdown that shows the chosen value does nothing when it is chosen again.
   - Still to plan, from the audit: "open the panel, or focus the open one" copied in seven std plugins (`ecs.layout.openOrFocus`); one per-element list of props in ui in place of four; `enabled = false` on every element; the table as a list; dropdown choices as selector's (labels, tooltips, keys); C gaps in ui (no `UI_GRAPH`, single selection); names across std (free, close, size, surface first, status and error, reveal and open); draw and gpu's differences; loaders' `decode(bytes)`; `files.setFolder` and `console.setFolder`; layout actions that take a panel and a list of open panels; the two meanings of `ecs.layout.close` and `ecs.session.save`; badge colours that do not follow the theme; console's choice settings that keep labels; saved states that hold test data.
2. **Logic for one use.**
   - **Menus and title buttons are registered, not settings.** The core gets an API to add entries to named menus and title buttons, from Lua and C, each with optional state functions: `enabled(panel)`, `label(panel)` and `checked(panel)`; the core's own functions use the same path, so the core no longer special-cases its function names (restart, reopen, Maximize or Restore, Lock or Unlock). The settings `ecs.titleMenus` and `ecs.titleButtons` go, and the preset holds no menus: a tool's own plugin registers them, as ONLR's `onlr` would its File, Edit, Game and Panel menus and its search box.
   - **Plugins bind keys for the whole tool**: `ECSKey_Bind` with no scope binds the plugin's own function everywhere, below the preset and the user's settings. history binds Ctrl+Z itself, and the core's settings stop naming std's plugins.
   - **ui's icons are registered**: `ui.registerIcon(name, draw)`, from Lua and C, an icon being a function that draws in a square. ui keeps a small generic set; the tool registers the rest, as ONLR its player's, its tools' and its files' icons.
   - **Loaders say what they read**: image, audio, gltf, video, syntax and markdown each give their formats, and fs keeps a registry of kinds that a tool extends, as ONLR with node files and shaders; files and viewer ask it, and keep no tables.
   - Still to plan: the panel menu as fixed C code; Tools and the workspaces' menu as fixed parts of the title bar; theme colours only for `ecs.color*`; ui's Ctrl+F wired to the first search; ui's fixed English; keys' sections by function names; syntax's built-in grammars and its ui spans; the OS openers in files and console (`process.openPath`, `reveal`); console's VS Code default.
3. **Timings and looks**: one core setting each, read by the core and every standard plugin, so tooltips and drags behave alike: `ecs.tooltipDelay`, `ecs.tooltipTime`, and the existing `ecs.dragThreshold` and `ui.wheelStep` (ui's number drag of 3 and files' 8 go; the dropdown's 3 rows went on 2026-12-02, when it became a list). Still to plan: the share of a newly opened panel, panel types' minimum sizes, tree and table styles, settings' min, max and step.

Kept as they are, by the owner's choice:
- **At most 10 workspaces**, with `ecs.workspace.switch1..10` and `ecs.layout.moveToWorkspace1..10`: not changed.
- **The limits of round 1, for a time they are needed**: the core's menu depth 4, log queue 512, profile of 240 passes and 50 functions, 3 plugin folders and fixed buffers of names in the definitions; ui's `UI_PANEL_TYPES` 16 (which needs a data pointer on a panel type), `UI_DEPTH` 32 and its style text caps; console's 2000 entries; viewer's 2000 lines, 1 MiB and zoom 16; markdown's depth 64; sqlite's and net's buffers; image's JPG quality 90; history's and web's global limits.

## Tasks

- **A leak and a preview that stops, while a game plays long.** The owner's report of 2026-12-01: the gallery's room 6 (physics), left playing, took memory until the computer could not be used, and the preview stopped answering after a while, again soon after each restart. Set aside by the owner. Measured on 2026-12-01, two minutes, in OpenECS's Release: alone, the room's process grows about 3.5 MB a minute, with the physics world's bodies and contacts steady; from the editor, offscreen and under a headless Sway with real windows, the editor, the game and the preview stay within a few MB, and the preview answers. So it was not seen here: next, the owner's own measure in their window, longer, with the node view showing the running game (DESIGN 12.6, new in the same days), whose frames are the most that crosses the link. The repeated warning of `console.show` that the owner saw is OpenECS's, fixed there.

- **More console links.** Only the messages that name a setting, and the preview that stopped twice, carry a link (DESIGN 12.1). Others could, for the owner to choose: an export's Wrote, to show the file; Choose the folder that exports are written to first, to show the Export panel; The project is not saved, to save; a file that is not saved or was copied into the project, to show it in the files panel; a node whose id was there twice, and a reference to a node that lacks a component, to choose that node.
- **Adding packages in the editor.** DESIGN 11.2 says that the editor copies a package into a project when the user adds it, offers a newer version, and deletes it when the user removes it. Only Scale to the window copies one, `push` (DESIGN 11.10); the user's guide, [GUIDE.md](GUIDE.md) 7, tells the user to copy a package's folder by hand. Open: where the list of packages shows, such as a panel of its own or a section of the project settings.
- **The preview's hidden window on Windows is not tested.** `plugins/onlr/runner/preview.lua` hides LÖVE's window with `SDL_HideWindow` through LuaJIT's FFI, as DESIGN 12.1 says. It was written on Linux, where the offscreen driver is used, and never run on Windows.
- **The Windows experiment.** It tells whether the preview's window can open on Windows without showing for a moment (see [Runner and link](#runner-and-link)). The owner runs it in the command prompt:
  1. Keep `C:\t\main.lua` as it is, and make `C:\t\conf.lua` with these lines. They open LÖVE's window outside the screen, without a border, one pixel wide:

     ``` lua
     function love.conf(t)
       t.window.x = -10000
       t.window.y = -10000
       t.window.width = 1
       t.window.height = 1
       t.window.borderless = true
     end
     ```

  2. In LÖVE's folder, run `lovec.exe C:\t`.
  3. Report everything that it prints, any error, and whether anything showed: a window, a flash, or a button in the task bar, even for a moment.
- **What OpenECS's dev of 2026-11-24 gives the editor.** OpenECS #276 to #320 and OpenECS-std up to f29a872 changed much that the editor stands on: Lua is LuaJIT 2.1 in place of Lua 5.5, C functions are called through LuaJIT's FFI, handles and structs are cdata, the title bar has menus, plugins add their own entries to a menu Tools and their own keys after the prefix, std's `keys` lists those keys, and the theme has new colours, JetBrains Mono at 13 and denser controls. The editor works on it; what it should use of it, each with its OpenECS section:
  - To use what it gives, most useful first:
    - **The link's bytes.** Each frame of the preview joins the chunks it read, cuts each block out with `sub`, and gives `gpu.texture` another copy (`runners.lua:528-553`, `link.lua:61-85`, `nodeview.lua:785`). A `string.buffer` reads the blocks in place, and a buffer may be a `string.buffer` or cdata (OpenECS DESIGN 10.7). Measure first. Size: M.
    - **The tests' checks.** `test.errors()` at the test's end checks that no plugin reported an error; `test.titleBar()` checks the title bar's menus once they are ONLR's (OpenECS DESIGN 17.5). Size: S.
    - **The profiler's functions.** `ecs.profile` now names the Lua functions that take the most time, in the profiler's Functions tab (OpenECS DESIGN 3.5): a check of the editor on a large node file needs no code. Size: S.
  - Still open from OpenECS's updates of 2026-11-15 to 18: the console's double click goes to a file and line, so the game's errors and `print`s name the project's file from the project's folder, `components/player.lua:12:` (DESIGN 12.2), to check with a stack's lines; the key list shows ONLR's functions by their names, so each name says what it does to a user; `ui.graph` could show the running game's frame times, sent through the link, for later.
- **What OpenECS-std needs.** The editor needs these of the standard plugins, which do not have them yet. ONLR's work makes them there, as CLAUDE.md says, when that is better than working around them:
  - fs: a file's permissions. Until it tells them, the Linux build marks as programs LÖVE's launcher, the files of `bin/` and the libraries.
  - video: Ogg Theora, which LÖVE plays, for later (see [Editor](#editor)).
  - ui: what the graph panel needs, milestone 5 of "Shaders and graphs" below.
  - ui: a field and a number field that tell when they lose the keys, so the inspector takes a typed value without Return. The files panel's grid still times a second click on a tile itself, as its tiles are no list of ui's (OpenECS-std DESIGN 29).
  - The tool's menu: entries that a plugin gives while it runs, for the projects opened last (DESIGN 13.2).
  - The core: a panel hears where dragged data is over it, so the node hierarchy shows a line where a dragged node will land. While data is dragged, the core gives no panel the pointer's moves (OpenECS DESIGN 7.9).
  - The test's `dropFiles` gives a node view a place 26 units above the pointer's, the height of a tab row then. Checked in `samples/editor/editortest.lua`, which drops an image at y 150 and gets 124. A tab row is 24 units now: check it again once the test runs on OpenECS's dev.
- **Shaders and graphs.** The milestones of DESIGN 6.7, 6.8, 10's `onlr.shader` and 13.9, in order: each builds on the ones before it, apart from 3 to 5, which are OpenECS-std's and can run beside 1 and 2. Each ends with its tests, its gallery room when a game shows it, GUIDE's steps checked in the editor, and screenshots, as CLAUDE.md says. Size: S is one small pull request, M one large or a few, L several.
  1. **Done: shaders in the engine.** `onlr.property.shader` of GLSL files; `onlr.shader` with `draws` and `picture`, its `values` read from the `extern`s, and `time`; the engine setting the shader back after each `draw` (DESIGN 6.3); a shader's errors with its file and line. A sample, `samples/shaders`, whose test checks both ways, the values a script sets, and the shader set back; a room of the gallery. Size: M.
  2. **Done: shaders in the editor, with passes and notes.** The preview's answer of a shader's values and its check as GLSL ES (DESIGN 12.5); the inspector's rows of `values`; `drawTreeEditor` (DESIGN 6.5) and `time` while chosen; the console's warning of a shader that a phone cannot run; GLSL files opening in the code editor. An editor test that sets a value and checks the node file. Added with the owner on 2026-11-27: `onlr.shader`'s list of passes, which stack, and the notes at the ends of a GLSL file's lines (DESIGN 6.7, 10). Size: M.
  3. **Done: OpenECS-std: gpu draws what ui needs.** Outlines, rounded rectangles and their outlines, circles, clipping, of shapes and pipelines alike, and styled text, as draw has them and with its arguments, from C and Lua, tested in OpenECS-examples' `s8_gpu`. ui's icons are its own painter's, drawn through draw's shapes, so milestone 4 draws them with gpu's. Size: M.
  4. **Done: OpenECS-std: ui on a GPU surface.** ui draws with gpu on a GPU surface, every show whole, and with draw on pixels; popups stay on pixels, as SDL's GPU cannot present to their transparent windows. Chosen with the owner on 2026-11-27: a user setting, `ui.gpu`, on by default, puts every panel of `ui.panelType` and `Ui_PanelType` on the GPU where gpu can draw, else on pixels, at the next start (OpenECS-std DESIGN 5). So ONLR's panels draw on the GPU. Tested in OpenECS-examples' `c3_ui` and `s22_viewer`, both ways. The owner measured a hover in `c3_ui` in a real window, in Release: 1.9 ms a draw on the GPU against 3 ms on pixels, the longest 2.1 ms against 4.5 ms. Offscreen the GPU looks slower, as the core copies each GPU panel back. Since 2026-11-27 `gpu.text` keeps the layout of each text it drew, up to 1024 of them, which took a hover in `c3_ui` from 3.1 ms to 2.7 ms offscreen. Size: M.
  5. **OpenECS-std: ui's element of blocks and wires.** Blocks at places, holding ui's elements; pins and wires between them; moving the view, zooming, choosing with a click, Shift and a rectangle, dragging blocks, and drawing a wire from a pin. Its name is std's to choose: not `canvas`, LÖVE's word in ONLR's documents, nor `graph`, which ui has, so perhaps `ui.board`. From C and Lua, with a test in OpenECS-examples, and measured on a board of 200 blocks. Size: L.
  6. **Graphs: the file, the panel and the engine's builder.** The format (DESIGN 6.8); `library/graph.lua`, which builds code and names the block of a line; the preview's answers of the types of blocks; `plugins/onlr/graph.lua` (DESIGN 13.9) with the list of blocks, wires, the properties' list, the history, saving, and the files panel's New Ira-Script and New Ira-Shader. Tested with a few blocks of maths, before either kind is whole. Size: L.
  7. **The ira-shader.** Its blocks, `input`, `property`, `math` and `output`; building GLSL ES 1.00; the preview in the panel (`shaderView`, DESIGN 12.2); Copy as GLSL. A sample's test that builds a graph and compares its pixels with a GLSL file's, and a room of the gallery. Size: M.
  8. **The ira-script.** Graphs as component types in `ira-scripts/` (DESIGN 6.1); its blocks but `delay` and `every`; building Lua; errors that name the block, and the console's link to it; Copy as Lua Script. A sample's test of a graph and a script on one node, and a room of the gallery. Size: L.
  9. **Delays and timers.** `flow.delay` and `event.every`, which wait across frames, and wait while paused or off (DESIGN 6.8). Tests of a delay started twice, and of one whose node is paused. Size: M.
- **New Project has no test.** A test of OpenECS runs only functions that take nothing (`test.call`) and cannot answer the system's file dialogs, so `samples/editor` cannot make a new project and read its manifest (DESIGN 13.2). A `test.call` that passes arguments, or a test's answer to a file dialog, in OpenECS, would let it.
- **The gallery has no test of the editor.** `samples/gallery` is tested in LÖVE only. An editor test can click and read the files the editor writes, but cannot read the nodes that the preview draws, so it cannot check that each room opens and shows in a node view. A function of the test that returns the preview's nodes, or a screenshot compared with a saved one, would let it.
- **A check of `samples/editor` fails at times.** "double clicks add points, and one on a line between two" (`editortest.lua`, the Shape tool) failed once in four local runs on 2026-11-25. Its fourth double click lands on the line between two points, likely before the preview's bounds of the new points came back. Wait for them with the test's `waitUntil` (DESIGN 16), not for a fixed time; nothing that the test reads shows them yet.
- **The checks' speed, where it stopped on 2026-11-27.** The owner set it aside for the editor's work. The checks list each test's time (DESIGN 16); their test step took 132 seconds, the tests 121 of them. What is left, each measured but not changed:
  - The editor's test, 78 seconds: its fixed waits after clicks, the next item.
  - The gallery, 17 seconds in the checks and 3 here: its room of lights draws soft shadows in software, 90 ms a frame (DESIGN 11, `shadows`' limits). The owner keeps the room as it is.
  - `animation`, 6 seconds in the checks and 0.3 here, is the first test that runs, and likely pays for LÖVE's first start on the runner; not looked into.
  - The OpenECS job takes about 3.4 minutes when OpenECS changed, with ccache's files of the last build, 7.7 without them, and 12 seconds when its archive is kept.
  - The Wayland tests of OpenECS run one at a time (OpenECS's TODO).
- **The editor's test still waits fixed times after clicks.** Its checks wait for what they check (DESIGN 16), but about 130 waits of 0.2 and 0.3 seconds after clicks and keys remain, some 30 of its 76 seconds. Some keep two clicks from being a double click, and some likely wait for the preview; which are needed was not tried. Measured on 2026-11-27 with a copy of the test that times each of its calls.
- **A component whose `load` fails stays in the tree.** It keeps getting `update` and the other functions, as found on 2026-11-27 when a check in `samples/coinrun` made a `bump.body` fail as the top node loads; that test now destroys its node at its end. Open: whether the engine should leave such a component out, as the editor's node view marks it (DESIGN 6.4).
- **The editor on Windows is not tested.** The paths, the rename over a file when a data file is saved, and starting the runners were written on Linux.
- **What the editor does not do yet.** Offering to move a project that names another version of LÖVE (DESIGN 15.1) is not written.
- **The tests on Windows.** `shuild.c` runs them on Linux only: they need SDL's offscreen driver, and set variables as a POSIX shell does.
- **A warning when a popup opens.** On the owner's computer, a dropdown logs "[ecs] The GPU cannot present to a window (The GPU API doesn't support transparent windows)". It is OpenECS's, not ONLR's: its popups ask for a transparent window.
- **The next release.** It waits for OpenECS's next release, which holds the standard plugins' `files.reveal` and what OpenECS's `dev` of 2026-11-24 gave the editor (DESIGN 17). Then `.github/workflows/release.yml` and `README.md` name it.
- **Pick lists open at one click.** Every tree and list follows one rule since 2026-12-01 (OpenECS-std DESIGN 5): a click chooses, a double click or Return goes to it. Lists of choices that do one thing keep opening at one click: the launcher, the panel list, the plugin list, Add component and the search. To ask the owner whether they should follow the rule too.
- **ONLR's icon is a placeholder.** `plugins/onlr/icon.png`, three linked nodes on a dark square, made on 2026-12-01 so the launcher shows ONLR with an icon (DESIGN 15.3). The owner may replace it.
- **The archive on Windows is not tested.** `ONLR.cmd`, the LÖVE in `love/` that the runners find, and `--install`'s shortcut were made on Linux. `ONLR.cmd` shows a console for a moment; a small program in its place, or OpenECS starting a preset beside its executable, would not.
- **The Linux runtime has no address.** DESIGN 15.2 downloads it from ONLR, which hosts the contents of LÖVE's AppImage as a `.tar.gz`. Nothing hosts it yet, so `plugins/onlr/runtimes.lua` has no address and no hash for it. Until then a Linux build uses the LÖVE that runs the preview and the game, when it is an unpacked AppImage, or the folder that `onlr.linuxRuntime` names. The AppImage's own SHA-256 hash is `65a673406431eff7167a15a032bf7a2e4ba50108e091eb7b176465831f9b5e00`.
- **Export on Windows is not tested.** The user's data folder there, `%APPDATA%`, and a Linux build made on Windows, which cannot find LÖVE's AppImage.
- **OpenECS's TODO.md** still lists this editor's open questions. Replace them there with a link to this repository.
- **Rulesets.** `.github/rulesets/` holds the rules of `dev` and `main`. The owner imports them in the repository's settings.

## Review

Recommendations from the review of 2026-11-24, by area, the most important first. P1 is a bug, or a design flaw that gets harder to fix with each feature; P2 is worth doing before ONLR's first release; P3 when the code is touched. Each was checked at the lines it names. Times are of OpenECS's Release build and LÖVE 11.5, run offscreen. Measured and fine: `samples/speed`'s 5000 sprites draw in one batched draw call, 2.81 ms a frame, with 0.79 ms of update.

**Runner and link**

- **P3 · The preview makes much at each draw.** `preview.lua:49-68` `ordered()` makes a table for each node and sorts with a closure at each draw, twice when bounds are due (`:124`, `:178`); each node's parents are walked for the hidden ones (`:181-185`); a frame's header is joined to its whole block of pixels, another 8 MB copy for each frame (`:220`). Keep the order until the nodes change, and send the header and the block apart. Not measured. Size: S.
- **P3 · A drag still waits on the preview's bounds and an undo makes the tree again.** After the edit of 2026-11-25 (DESIGN 13.1, 12.2), a drag of one node of `samples/speed`'s 5000 takes about 70 ms (Release, middle of three; 178 ms before). Most of the rest is the preview's `bounds` of all 5000 nodes, read as Lua text by `load` (`link.lua`'s `unpack`), and the wait for the rest of a frame (`runners.lua`'s `read`); an undo reads its text back and makes the file's tree again. Send only the bounds that changed, and keep the tree that an undo of an edit in place gives. Size: M.

**Editor**


**Export**

- **P3 · Export holds the whole project in memory, on the editor's thread.** `export.lua:107`, `:189-216` The editor stops while it writes. OpenECS's workers now take buffers (OpenECS DESIGN 3.3), so an export can run beside the editor. Size: M.
