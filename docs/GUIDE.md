# ONLR Guide

This guide explains how to make a 2D game with ONLR and LÖVE 11.5.

**See also:**

- [DESIGN.md](https://github.com/omerfuyar/ONLR/blob/dev/docs/DESIGN.md) covers architecture and internal rules (referenced here as `DESIGN x.y`).
- Core rules are in `DESIGN 0`.
- Common terms are explained in the [Glossary](#glossary).
- LÖVE's own API is on the [LÖVE wiki](https://love2d.org/wiki/Main_Page).

---

## Contents

1. Starting
2. The editor
3. A first game
4. Scripts and graphs
5. Node files and instances
6. Camera, window scaling, shaders, and text
7. Packages
8. Playing and debugging
9. Export
10. Keys

- Glossary

---

## 1. Starting

### 1.1 What ONLR is

ONLR is an editor and an engine layer for 2D games that run on [LÖVE 11.5](https://love2d.org), built with [OpenECS](https://github.com/omerfuyar/OpenECS). Its engine is a Lua library that adds **nodes** and **components**, its editor lets you arrange node trees and export builds, and it ships existing Lua libraries for LÖVE as **packages**. LÖVE stays unchanged, and every project stays a plain LÖVE folder you can run directly with `love mygame`.

- A **node** is an object in your game (such as the player, a coin, or a score label). It has a name, position, rotation, scale, and optional child nodes that transform with it.
- A **component** gives a node behavior or visuals (such as `onlr.sprite` to draw an image or your own `player` script). Each node can hold multiple components, one per type.
- A **node file** stores a node tree (a level, menu, or reusable prefab like a coin). The game runs one **root** node file at a time (plus an optional **top node** that stays while the root changes) and can embed node files inside others as **instances** (section 5).
- A **script** is a component type you write in `components/`. It defines LÖVE-style callbacks (`update(dt)`, `draw()`, `keypressed(key)`, etc.), declares properties for the Inspector, and can call any LÖVE API (section 4). An **ira-script** is a component built with visual blocks, and an **ira-shader** is a shader built with blocks (4.5).

How the pieces fit together:

- **LÖVE** provides the window, graphics, audio, input, physics, filesystem, and main loop—ONLR adds no renderer or physics of its own.
- **Engine (`packages/onlr/`)** loads node files and components, drives component lifecycles, includes core components (sprites, text, shapes, cameras), and compiles graphs.
- **Packages** wrap LÖVE libraries (such as `bump` or `baton`) as components, or ship a library's shaders as files (`moonshine`) (section 7). You can also require them directly in scripts.
- **Editor** lets you build node files, edit properties, run and inspect the live game, and export builds (sections 2, 8, 9).
- **Your code** lives in Lua scripts edited in your external code editor; ONLR does not embed a text editor.

ONLR runs on Linux and Windows and targets LÖVE 11.5. You can export `.love` archives or standalone builds for Linux (x86_64), Windows, and Android (section 9).

### 1.2 Getting ONLR

Download the release archive for your OS from [Releases](https://github.com/omerfuyar/ONLR/releases), extract it anywhere, and run `ONLR` (`ONLR.cmd` on Windows). On first launch, the **Game bar** shows **Download LÖVE 11.5**—click it once to download LÖVE for previews and running games, or point `onlr.love` in **Settings** to an existing LÖVE 11.5 executable. The `GUIDE.md` next to the archive matches that release.

Run `ONLR --install` to add ONLR to your OS application menu (`ONLR --uninstall` removes it). Run `--install` again if you move ONLR's folder. You can also toggle launcher integration from **Window › Add to launcher** / **Remove from launcher**.

Run `ONLR gallery` to open the sample gallery project, where each node file demonstrates an ONLR feature (`Page Up` and `Page Down` switch rooms while playing).

To build and run ONLR from source, see [README.md](https://github.com/omerfuyar/ONLR/blob/dev/README.md).

By default, ONLR reopens your last project, panel layout, and open files. When no project is open, the **Start** panel lists recent projects. Run `ONLR --fresh` to start with a clean temporary config/session without touching your saved state. Each project stores its own panel layout in `.onlr/session.lua`, and upgrading ONLR resets to the new preset layout once while asking whether to keep old settings.

### 1.3 Creating a project

When no project is open, the **Start** panel is visible. You can also open it via **File › New project** or **Panel › onlr › Project › Start**.

Under **Open**, click **Open project…** and choose the project's folder, which holds its `manifest.lua`, or pick a recent project (**File › Open recent** also lists them). Each recent project shows its folder name above its full path.

1. Under **New project**, set **Name** and **Location**: type a folder, or click **…** to choose one. The line below shows the project's folder, which must be empty.
2. Set initial **Window** size (default `1280 × 720`, changeable later in **Project settings**). New projects default to `nearest` texture filtering for pixel art; switch **Default filter** to `linear` for smooth scaling.
3. Expand **Packages** (folded at first, showing how many are ticked) to pick what to include from **LÖVE's own** (`particles` and `physics`, checked by default), **First-party**, and **User's** (when present). You can add or remove packages anytime in **Packages** (section 7). New projects generate a `.gitignore` ignoring `.onlr/`, `out/`, and `packages/`, and record selected packages with their `version` and `source` in `manifest.lua` so fresh git clones offer to restore them.
4. Click **Create**.

Project layout (DESIGN 3.1):

``` text
mygame/
  main.lua          starts the engine (your startup code can go in love.load)
  conf.lua          applies manifest.lua settings to LÖVE
  manifest.lua      project configuration
  components/       component scripts
  shared/           shared Lua modules
  nodes/            node files (start.lua is the default start node)
  packages/         the onlr engine plus installed packages
```

Assets (`images/`, sounds, fonts) can go in any folder you organize. Avoid editing `packages/onlr/`, as the editor replaces it when updating the engine.

Switch workspaces from the top-right workspace menu or `Alt+W`, `1`–`8`: **Node** (node editing), **Script** (ira-scripts), **Shader** (ira-shaders), **Tile** (tile painting and palette), **States** (state machines, 4.6), **Animation** (sprite sheets, 4.7), **UI** (menus, 6.6), and **Sound** (6.7). Opening a file switches to its matching workspace.

### 1.4 Project settings

Open **Panel › onlr › Project › Project settings** to edit `manifest.lua` (DESIGN 3.2):

- **Game:** **Name** (window title and export name), **Id** (save directory name, such as `com.example.mygame`—set before releasing so player save paths don't change), and **Game version** (such as `0.1.0`, embedded in Windows/Android exports).
- **Nodes:** **Start node** (initial level loaded on launch) and **Top node** (persistent root kept above every level, e.g. for background music, HUD, or `onlr.screen`).
- **Window:** **Size** (`width × height` with aspect lock toggle), **Resizable**, **Fullscreen**, **Scale to the window** helper (section 6.2), and **Icon** (used for window, taskbar, and Windows/Android exports).
- **Phone:** **Faces** (`Landscape`, `Portrait`, or `Follow the phone`) and **Microphone** (`t.audio.mic`, requests audio recording permission on mobile).
- **Graphics:** **Default filter** (`nearest` or `linear`).
- **Logic:** **Fixed rate** (`fixedUpdate` steps per second, default `50`).
- **Layers**, **Collisions** and **Shadows:** Which things touch each other, and which cast a shadow in which light. They show once your project has the `physics`, `bump` or `shadows` package (section 7).
- **Editor:** Per-project editor settings stored in `.onlr/editor.lua` (not exported): **Snap**, **Line up**, **Grid**, **X multiplier**, **Y multiplier**, **Rotate step**, and **Scale step** (section 2.1).
- **AI agents:** **Set up for AI agents** makes the project ready for an agent such as Claude Code (section 2.4).

## 2. The editor

Panels can be dragged, docked, split, or tabbed together. Top menus (**File**, **Edit**, **Game**, **Panel**, **Window**) cover global actions. Reopen closed panels from **Panel** (grouped under **onlr** and **std** categories; `•` marks panels open in the current workspace). Typing inside any menu filters all submenus. Toolbars wrap when narrow or docked vertically and scroll if overflowed.

| Panel                            | Default area               | Purpose                                                                                                                                                                                                                                                                                                                                      |
| -------------------------------- | -------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Node hierarchy**               | Left                       | Tree of nodes in the open node file; select, rename, reorder, and reparent nodes.                                                                                                                                                                                                                                                            |
| **Transform**                    | Top toolbar (left)         | Active transform tool, pivot mode, and snap toggle/step (2.1).                                                                                                                                                                                                                                                                               |
| **Game bar**                     | Top toolbar (right)        | Play, Play this node, Pause, Step, Stop, the screen to try the game on, Turn/Touch/Window toggles, and live FPS/frame times.                                                                                                                                                                                                                 |
| **Game**                         | Tab beside the Node view   | The game, while it plays (8).                                                                                                                                                                                                                                                                                                                |
| **Node view**                    | Center                     | Visual canvas showing the active node file; select, move, rotate, scale, and paint tiles.                                                                                                                                                                                                                                                    |
| **Inspector**                    | Right                      | Node properties (`Active`, `Name`, `Tags`, `Position`, `Rotation`, `Scale` with link toggle) and components (`Size` rows on components/tilesets, foldable sections/groups/lists with `×` and `+`).                                                                                                                                           |
| **Project settings**, **Export** | **Panel › onlr › Project** | Project configuration (1.4) and platform exports (9).                                                                                                                                                                                                                                                                                        |
| **Viewer**                       | Bottom right               | Previews the image, audio, or text selected in **Files**. A GIF and an Aseprite file play. The wheel zooms an image, and a click on the wave of a sound plays it from there.                                                                                                                                                                                                                                                                                    |
| **Action**                       | Top right                  | Undo, Redo, Save, and unsaved change count.                                                                                                                                                                                                                                                                                                  |
| **Files**                        | Bottom                     | Folder tree and file grid. **New** makes a file in the folder of its kind, wherever you right-click: a script in `components/`, a node file in `nodes/`. Supports multi-select (marquee, `Ctrl+Click`, `Shift+Click`, `Ctrl+A`), drag/move, delete, Back/Forward history (`Alt+Left`/`Alt+Right` or mouse buttons), and external file drops. |
| **Console**                      | Tab beside Files           | Print output, runtime errors, and editor warnings. Clickable file links open in your code editor; setting links open **Settings**.                                                                                                                                                                                                           |
| **Git**                          | Tab beside Files/Console   | Git status, staging, commits, pull/push, history, branches, and conflicts (2.3).                                                                                                                                                                                                                                                             |
| **History**                      | Tab beside Inspector       | Full undo/redo history; click an entry to jump to that state.                                                                                                                                                                                                                                                                                |
| **Search**                       | Top right (`Ctrl+K`)       | Search nodes (by name or `#tag`), files, components, graph blocks, functions, and commands, then the words inside your scripts, nodes and graphs (**Panel › onlr › Node › Search** pins it as a panel).                                                                                                                                      |
| **Frame times**                  | "60 fps" in **Game bar**   | How long each of the running game's last frames took, in `update` and in `draw`, and the memory it uses (8).                                                                                                                                                                                                                                 |
| **States**                       | **States** workspace       | The chosen node's state machine as a diagram, which you build there (4.6).                                                                                                                                                                                                                                                                   |
| **Sheet**, **Frames**            | **Animation** workspace    | The chosen node's sprite sheet, where you pick the picture that it shows or the frames of its animations, and their times (4.7).                                                                                                                                                                                                             |
| **Screens**                      | **UI** workspace           | The node file on phones, a tablet and larger windows, in small live pictures (6.2).                                                                                                                                                                                                                                                          |
| **Parts**                        | **UI** workspace           | Ready buttons, labels, sliders, rows and panels for a menu: click one to add it, or drag it to a place (6.6).                                                                                                                                                                                                                                |
| **Sounds**, **Wave**, **Mixer**  | **Sound** workspace        | Every sound of your project by its kind, its wave with the part that plays, and a fader for each kind (6.7). |

Tooltips show bound shortcuts dimmed at the end.

Common workflows:

- **Shared selection:** Selecting a node in **Node hierarchy**, **Node view**, or **Inspector** updates all three. When the selected node is inside a closed one, **Node hierarchy** opens that while the node is selected, and scrolls to it.
- **Lists and trees:** In a list that you work on, such as **Files** or **Node hierarchy**, click to choose an item, and double-click or press `Enter` to open it. The arrow keys move the choice. The triangles only open and close folders and nodes: what you chose stays chosen. A list that you open to pick one thing, such as **Add component** or **Search**, works as a menu: one click does it.
- **Double clicks:** Double-clicking a node in **Node hierarchy** frames it; double-clicking a folder shows it in **Files**; double-clicking a `.lua`/`.glsl` opens your code editor. To open scripts, images or other files in a program of your own, such as `png` in `gimp`, add it in **Settings** › `process.programs`. Clicking a Console link jumps to that line or setting.
- **Inspector numbers:** Drag horizontally on number fields (or sliders) for live preview in Node view as a single undoable step (`Escape` cancels mid-drag). Or type a value and press `Enter`/`Tab` to commit (up to 3 decimals shown at rest, full precision when editing). During Play, the running game follows the drag.
- **Several nodes at once:** Choose several nodes, and **Inspector** shows what all of them have. A field is empty where their values differ, and a box shows a dash. What you type there goes to each of them, and a click on the dash turns the box on for all. Changing one part, such as the X of an offset, leaves each node its other parts. Of lists that differ, you see the items that every node has: items with a name match by it, others by their number.
- **Resetting modified values:** Modified values highlight their label in the accent color and show a reset icon at the end of the row.
- **Locking values:** Click the lock icon at the left of an Inspector row to prevent accidental Inspector edits (does not affect scripts or runtime).
- **File/node pickers:** Use the target button (`◎`) to pick from project assets or nodes in the file, or the open button beside it to inspect/edit that asset or jump to that node.
- **Tooltips:** Hover component headers and property names to read their descriptions (4.3).
- **Colors:** Click a color swatch to open the picker (supports RGBA sliders and hex strings like `#ff8800` or `f80`). Its eyedropper button takes the color under your next click, anywhere on the screen, such as from a picture in your browser; Escape cancels. On a Linux desktop without a color picker of its own, it works only inside the editor. When multi-selected nodes differ, the swatch appears blank until picked.
- **Undo/Redo:** `Ctrl+Z` / `Ctrl+Y` (or `Ctrl+Shift+Z`) works across edits, selections, and file operations in **Files** (up to 1000 steps by default; configurable via `history.limit` in **Settings**). A file that a change made, such as a new variant or script, goes with it; a script that you wrote in since stays. Deleted files go to your OS trash (or ONLR's fallback trash folder configurable under `fs` settings), and an undo brings a file back with the changes that you had not saved, in the view that showed it. The instances of a deleted node file stay in your nodes, red and without values, until you undo or delete them.
- **Saving & crash recovery:** `Ctrl+S` saves modified files (tab dots mark unsaved files; Play auto-saves first). A save writes a node file's values only, so it asks before it writes over comments or code that you wrote in one yourself. While unsaved changes exist, `.onlr/recovery/` snapshots them every 20 seconds so reopening after a crash offers **Restore** or **Discard**.
- **External edits:** Changes made in your external code editor or via `git` reload automatically (prompting if there are conflicting unsaved editor changes).
- **Component order:** Components run and draw from the top of the Inspector down. Drag a component's heading above or below another to change the order, or use **Move up** and **Move down** in its menu. A component that needs another, such as `onlr.paint` its `onlr.shape`, always runs after it, so it stays below.
- **Context menus:** Right-click nodes, empty Node view space, Inspector component headers (move, copy and paste values, remove), or files for contextual actions.
- **What uses a file:** Click a file in **Files**, and **Inspector** says how many places use it. **Show uses** lists them: nodes, graph blocks, tilesets and script lines; click one to go there. Right-clicking a file or a folder in **Files** has **Show uses** too. A path that a script builds from parts, such as `"images/" .. name`, is not found.
- **Renaming a file:** Rename or move files in **Files**, not outside ONLR: every node, graph and tileset that uses the file follows, and **Console** lists the lines of your scripts that still have the old name, with a link to each. A script, an ira-script and a package cannot share a name, and a component's name has letters, digits and `_` only, with no digit first; **Files** says so when you type another.
- **Opening a component's script:** Click the file icon at the right of a component's header to open its script in your code editor, or its ira-script in **Script**.
- **What the editor adds for you:** When ONLR adds something you did not pick yourself, such as a component that another needs or a package, **Console** says what it added.
- **Moving and zooming:** In Node view, a graph, **Palette**, **Sheet** and **Viewer**, the mouse wheel zooms around the pointer, the middle button moves the view, and `F` shows everything again, or the chosen nodes. Hold `Shift` while you turn the wheel to move sideways. Along a strip of time, in **Frames** and **Wave**, the wheel moves it, and `Ctrl` and the wheel zoom.
- **If the node view stops:** The console says why, and it starts again at the next change; after two stops in a row, when you save a script or choose **Game › Restart LÖVE link**. A script that never finishes needs fixing; on a slow computer, raise the setting `onlr.previewTimeout`. If `main.lua` or `conf.lua` is missing, click **Make it** under the message in **Console**.
- **Themes:** Change `ecs.theme` under **Panel › std › Tool › Settings** (`love` dark default, `loveLight`, `dark`, `light`, high-contrast themes, and more).

### 2.1 Node view tools

The **Transform** toolbar controls mouse actions in **Node view**:

| Tool       | Key | Behavior                                                                                                                        |
| ---------- | --- | ------------------------------------------------------------------------------------------------------------------------------- |
| **Move**   | `W` | Move selected nodes. Drag red/green axes or hold `Shift` to constrain movement to one axis.                                     |
| **Rotate** | `E` | Rotate selected nodes around the active pivot.                                                                                  |
| **Scale**  | `R` | Scale selected nodes; drag edge handles to scale one axis.                                                                      |
| **Shape**  | `T` | Drag the corners and edges of a node, or of a box around several nodes, to size them (`Shift` on a corner keeps proportions).   |

- **Shape:** Sizes a node's `onlr.shape`, a text or a camera's limits: **Width**, **Height** or **Radius**. What uses the shape follows it, such as a collider, a `suit` button or the **Area** of an emitter. A node without one of these, such as a sprite's, changes its scale. Double-click adds a point to a polygon or a line, and `Delete` removes the point you clicked. Your own components can use a shape too (4.3).
- **Changed your mind?** Press `Escape` while you still drag, and the nodes go back to where they were.
- **Pivot:** Choose **Own place** (node origin), **Own middle** (image/bounds center, default), or **Selection** (center of all selected nodes).
- **Snap:** Click the magnet icon (or hold `Ctrl` while dragging) to toggle snapping using the adjacent step field (`px` for Move/Shape, degrees for Rotate, multiplier for Scale). Non-square grids can set **Y multiplier** (e.g. `0.5`) under **Project settings › Editor**.
- **Lines:** While you move a node or drag its edge, it goes onto a line with the edges and the middle of the nodes near it and of the screen, and a thin blue line shows with what. Zoom in to place it more finely, or turn **Line up** off under **Project settings › Editor**.
- **Navigation:** Mouse wheel zooms, and `Shift` + wheel moves sideways; middle-drag (or `Alt`-drag) pans; `F` frames selected nodes (or double-click/`Enter` in **Node hierarchy**).
- **Selection, hide & lock:** Click to select, click again at the same place to select the node under it, `Shift+Click` to add, drag empty space for marquee box. `H` hides and `L` locks nodes in Node view (or toggle the eye/lock icons in **Node hierarchy**). Hidden/locked nodes still render in the running game.
- **Nodes with nothing to see:** A sound, a timer or an empty node, such as the place where enemies start, shows a small icon of what it is. Click it to select the node, and drag it to move the node; its name shows under the pointer. Where several lie at one place, click again to select the next.

The grey **Window** outline marks your game's viewport. The **Overlays** toolbar (top right) toggles per-view visibility:

| Overlay     | Shows                                                                                |
| ----------- | ------------------------------------------------------------------------------------ |
| **Grid**    | Snap grid lines (snapping stays active when hidden).                                 |
| **Window**  | Window frame with your game's background color (or `onlr.screen` frame on Top node). |
| **Axes**    | Transform gizmos and selected node outlines.                                         |
| **Pin**     | Icons of nodes with nothing to see, such as sounds, timers and empty nodes.          |
| **Target**  | Editor-only marks (camera frame and picture, light ranges, collision shapes).        |
| **Sparkle** | Node shaders (when off, nodes draw unshaded).                                        |
| **Motion**  | Live previews for animations, particles, and time-based shaders on selected nodes.   |

### 2.2 Tiles

Tilemaps are regular nodes with an `onlr.grid` component, sorted by **Z** alongside sprites and other nodes.

1. **Create a tileset:** In the **Tile** workspace (`Alt+W`, `4`), click **New tileset** on the **Tileset** bar, pick or import a PNG/image (`images/`), set tile dimensions, margin, and spacing, and save to `tilesets/` (e.g. `tilesets/forest.lua`). Later edits to tile size/margin/spacing remap painted grids and scale tile collision shapes automatically (`Ctrl+Z` undoes both). Tiles are indexed row-major starting from `1`. Select tiles in the **Palette** to set **Collision** presets and add custom **Properties** (`cost` for `astar` movement cost, or your own fields) in the **Inspector**. Animated tiles can be authored in the tileset Lua file:

   ``` lua
   return {
     format = 1,
     image = "images/forest.png",
     tileWidth = 16,
     tileHeight = 16,
     tiles = {
       { tile = 2, properties = { collidable = true } },
       { tile = 5, properties = { cost = 4 } },
       { tile = 8, animation = { { tile = 8, duration = 0.25 }, { tile = 9, duration = 0.25 } } },
     },
   }
   ```

2. **Create a grid layer:** Add a node in **Node hierarchy**, then add `onlr.grid` to it with **Add component** in the **Inspector**. Set **Tileset**, **Columns**, **Rows**, **Cells** (`0` is empty; `12h`, `12v`, `12d` denote horizontal, vertical, and diagonal flips), and any whole-grid **Properties** (`string`, `number`, or `bool`).
3. **Add tile collisions:** Attach `bump.body` (enable **Static** for static walls) or `physics.body` (`static` or `kinematic` for moving platforms) + `physics.collider` to the same node. Any cell whose tile has `collidable = true` or custom collision `shapes` becomes solid; neighbouring aligned boxes merge automatically so sliding bodies do not catch at tile seams. Select tiles in **Palette** and use the **Collision** preset dropdown in **Inspector** for full boxes, half-tiles, or 45° slopes (flips `h`/`v`/`d` mirror tile shapes too; `bump.body` uses exact boxes for half-tiles and warns once while falling back to bounding boxes for slopes/polygons).
4. **Access grids from scripts:** Use `grid:get(col, row)`, `grid:set(col, row, tile)`, `grid:toTile(worldX, worldY)`, `grid:getProperties()`, `grid:getProperty(name)`, `grid:setProperty(name, value)`, `grid:getTileProperties(col, row)`, and `grid:getShapes(col, row)` via `self.node.components.onlr.grid`.
5. **Import from Tiled:** **File › Import map…** imports `.tmx`, `.tmj`, and Tiled `.lua` maps (orthogonal, uncompressed layers), creating node layers (with `onlr.parallax` for parallax layers and `onlr.grid` **Properties** from tile-layer custom properties), object instances (`node` custom property), tilesets (including collision editor shapes), and copying images into `images/`. Any unsupported Tiled features are logged in **Console**.
6. **Paint tiles and edit animations:** In the **Tile** workspace (tiles are painted only there), select one or more grid nodes, pick tiles in **Palette** (`Shift+Click` range, `Ctrl+Click` multi-select), transform your stamp with `X` (flip X), `Y` (flip Y), `Z` (rotate 90°), and paint with `B` (**Brush**), `E` (**Erase**), `F` (**Fill**), `R` (**Rectangle**), or `I` (**Pick**, or right-drag with any tool). Press `W` or `Escape` to return to object tools. To animate a tile, select it in **Palette** and use the **Animation** section in **Inspector** (**+ Add frame**, **Pick frames** to click tiles in **Palette**, drag handles or right-click to reorder frames, adjust durations, or **Clear**), or multi-select frames in **Palette** and click **Animate on tile N**.

See the **Tile map** room in `samples/gallery` for a complete example.

### 2.3 Version control

The **Git** tab (requires `git` in PATH) manages commits, branches, remotes, and conflicts:

1. **Initialize:** Enter a remote URL (optional) and click **Make a repository**.
2. **Commit:** Review **M**/**A**/**D**/**?** entries in **Changes**, check files to stage, write a message, and click **Commit** (prompts to save unsaved files first; **Discard** reverts a file).
3. **Sync:** Use **Fetch**, **Pull**, and **Push** under **Remote** (uses your system `git` credentials/SSH agent).
4. **History & Branches:** Browse commits in **History**, create/switch branches under **Branches**.
5. **Conflicts:** When you and a teammate both changed a node file, a graph, or the project settings, ONLR puts the changes together for you: your moved door and their new coin are both in the level, and you click **Commit**. Only what you both changed in different ways is listed under **Conflicts**, such as `Door › Position X`, with both values: click the one to keep. **Keep mine** and **Take theirs** choose for the whole file at once. For other files, such as scripts, use **Keep mine**, **Take theirs**, or **Open** + **Mark resolved**, then **Commit**. **Abort** goes back to how everything was.

### 2.4 AI agents and scripts

An AI agent, such as Claude Code, can build your game with you. It adds nodes, sets properties, plays the game with keys and the mouse, looks at pictures of it, and exports it.

1. Open **Project settings**, and under **AI agents** click **Set up for AI agents**. This writes two files into your project: `.mcp.json`, from which the agent starts ONLR, and `AGENTS.md`, which tells it what your project's folders hold. What you write in `AGENTS.md` yourself stays, so add what an agent should know about your game.
2. Commit your project to git (2.3). `Ctrl+Z` does not undo what an agent changed, but git shows it and takes it back.
3. Start the agent in your project's folder, and allow the server `onlr` when it asks. Then tell it what you want, such as "Add a coin worth 5, play until the player has it, and show me a picture".

- **It works on your files, not in ONLR's window.** Leave the editor open, and you see each change as it comes. Save first: when you and the agent both changed a file, ONLR asks which to keep.
- **It plays without a window or sound,** faster than you would: a minute of the game is over in a few seconds.
- **Your comments stay.** ONLR writes a node file's values only, so it lets an agent change no node file that holds comments or code of yours.
- **On another computer,** such as a teammate's, the button says **Set up again**, as `.mcp.json` names the folder that ONLR is in.

A script of yours calls the same functions from a terminal, in your project's folder. `ONLR` is the program in ONLR's folder, `ONLR.cmd` on Windows:

``` sh
ONLR --services
ONLR --call onlr.check
ONLR --call onlr.listNodes start
ONLR --call onlr.setProperty start Player player speed 300
ONLR --call onlr.addNode start "" "{ name = 'Coin', posX = 200, instance = 'coin' }"
ONLR --call onlr.exportGame linux
```

`--services` lists every function and what it takes. A call that fails changes nothing, says why, and ends with the status 1. `onlr.check` succeeds also when it finds errors: it lists them, with `ok = false`.

## 3. A first game

Let's build a small game where a player moves with the arrow keys, collects coins, and updates a score counter.

### 3.1 The player

1. Open `nodes/start.lua` from **Files**.
2. Right-click empty space in **Node view** › **Add node here**, then press `F2` in **Node hierarchy** and rename it `Player`.
3. Click **Add component** at the bottom of the **Inspector** (typing `shape` filters across **My components**, **Engine**, and **Packages**; press `Enter` to add `onlr.shape`). Keep its **Kind** as `rectangle`, set **Size** to `24 × 24`, and **Origin** to `12 × 12`.
4. Add `onlr.paint` and pick a fill color.

`onlr.shape` defines geometry shared by rendering (`onlr.paint`), physics (`physics.collider`), and collision (`bump.body`) so dimensions stay in one place.

### 3.2 The player's script

1. Right-click `components/` in **Files** › **New › Script**, name it `player`, and open `components/player.lua` in your code editor:

``` lua
local onlr = require("onlr")

---@class player : onlr.Component
local Player = {}

Player.speed = onlr.property.number(200, { description = "Pixels per second" })

function Player:update(dt)
  local dx, dy = 0, 0
  if love.keyboard.isDown("left") then dx = dx - 1 end
  if love.keyboard.isDown("right") then dx = dx + 1 end
  if love.keyboard.isDown("up") then dy = dy - 1 end
  if love.keyboard.isDown("down") then dy = dy + 1 end
  self.node.posX = self.node.posX + dx * self.speed * dt
  self.node.posY = self.node.posY + dy * self.speed * dt
end

return Player
```

2. Save, select `Player`, click **Add component**, and add **My components › player**. You can now tweak **Speed** in the Inspector.
3. Press `F5` (**Play**) to move the square with arrow keys: the game plays in the **Game** tab. Press `Shift+F5` (**Stop**) to stop.

Inside component methods, `self` is the component instance and `self.node` is its node.

A quicker way to start a script: select the node, click **Add component**, type a name such as `player`, and choose **New Lua script “player”**. It makes `components/player.lua`, adds it to the node and opens it. **New ira-script** does the same for a graph in `ira-scripts/`.

To start new scripts from one of your own, put it in a `templates/` folder in your project, such as `templates/enemy.lua`. **New › Script** and **New Lua script** then list your templates by name, beside **Empty**. The new script gets its own name where the template had its own: `Enemy` becomes `Bat` in `components/bat.lua`. Text in quotes stays as it is, and exports leave the folder out.

You can also drag a script from **Files** onto a node in **Node hierarchy** or **Node view**, or onto the **Inspector**, to add it.

### 3.3 Coins and shared state

1. Create `components/coin.lua`:

``` lua
local onlr = require("onlr")
local score = require("shared.score")

---@class coin : onlr.Component
local Coin = {}

Coin.worth = onlr.property.integer(1, { min = 1 })
Coin.reach = onlr.property.number(24, { description = "Pickup distance in pixels" })

function Coin:start()
  self.player = onlr.tree.find("Player")
end

function Coin:update(dt)
  local player = self.player
  if player and not player:isDestroyed() then
    local x, y = self.node:toWorld(0, 0)
    local px, py = player:toWorld(0, 0)
    if (px - x) ^ 2 + (py - y) ^ 2 < self.reach ^ 2 then
      score.add(self.worth)
      self.node:destroy()
    end
  end
end

return Coin
```

2. Right-click `shared/` › **New › File** to create `shared/score.lua` (a plain Lua module shared across scripts):

``` lua
local score = { coins = 0 }

function score.add(worth)
  score.coins = score.coins + worth
end

return score
```

3. Right-click `nodes/` › **New › Node**, name it `coin`, and give its root node a yellow circle (`onlr.shape` radius `8` + `onlr.paint`) and the `coin` component.
4. Switch back to `nodes/start.lua` and drag `nodes/coin.lua` from **Files** into **Node view** multiple times. Each drop creates an **instance**, whose row in the Hierarchy names its file: `Coin (coin.lua)`. Set **Worth** to `5` on one coin to change just that one. Its name turns to the accent color in the Hierarchy, and the reset arrow beside **Worth** reverts it to the base's value.

### 3.4 The score HUD

1. Add a `Score` node to `start.lua` near the top-left corner with `onlr.text`.
2. Create `components/hud.lua` and attach it to `Score`:

``` lua
local score = require("shared.score")

---@class hud : onlr.Component
local Hud = {}

function Hud:update(dt)
  self.node.components.onlr.text.text = "Coins: " .. score.coins
end

return Hud
```

3. Press `F5` to play—collecting coins increments the HUD counter.

To keep the score at another side of the screen, whatever its size, add `onlr.anchor` to `Score` (6.6).

## 4. Scripts and graphs

### 4.1 Component types

Any Lua file in `components/` returning a table defines a component type (DESIGN 6.1). `components/player.lua` registers `player`; `components/enemies/bat.lua` registers `enemies.bat`. A subfolder with `init.lua` (`components/player/init.lua`) also registers `player` while keeping helper modules alongside it.

Use composition instead of inheritance: put shared logic in `shared/` modules or separate components on the same node.

### 4.2 Lifecycle callbacks

All component callbacks are optional (DESIGN 6.3):

| Callback                        | When called                                                                                               |
| ------------------------------- | --------------------------------------------------------------------------------------------------------- |
| `load()`                        | Once when the node enters the tree with serialized values already populated. Initialize local state here. |
| `start()`                       | Once before the first `update`, after all sibling nodes have loaded. Look up other nodes here.            |
| `update(dt)`                    | Every frame with frame delta `dt` in seconds.                                                             |
| `fixedUpdate(dt)`               | Fixed-timestep update at the rate set in **Project settings** (`fixedRate`).                              |
| `lateUpdate(dt)`                | Every frame after all `update` calls (useful for camera follow).                                          |
| `draw()`                        | Every frame with the node's local transform already pushed (draw at `0, 0`).                              |
| LÖVE callbacks                  | Any LÖVE callback (`keypressed`, `mousepressed`, `resize`, etc.).                                         |
| `enable()`, `disable()`         | When the component or its node is enabled/disabled.                                                       |
| `nodePaused()`, `nodeResumed()` | When `node:setPaused` pauses/resumes the node or an ancestor (e.g. pause audio).                          |
| `destroy()`                     | Once when the node is destroyed or its root node unloads.                                                 |

Top-level code outside callbacks also runs in the editor preview process, so keep module top level purely declarative.

### 4.3 Properties

Declare Inspector-editable properties with `onlr.property` and read them via `self.<name>` (DESIGN 6.2):

| Helper                   | Inspector control                                       | Value in script                          |
| ------------------------ | ------------------------------------------------------- | ---------------------------------------- |
| `bool`                   | Checkbox/toggle                                         | `boolean`                                |
| `integer`, `number`      | Number field (plus slider when `min` and `max` are set) | `number`                                 |
| `string`                 | Text field; dropdown with `pick = "tag"` or `"layer"`   | `string`                                 |
| `choice`                 | Dropdown of `choices`                                   | Selected `string`                        |
| `color`                  | Color swatch/picker                                     | `{ r, g, b, a }`                         |
| `image`, `sound`, `font` | Asset picker + preview                                  | Loaded LÖVE `Image`, `Source`, or `Font` |
| `file`, `nodeFile`       | File picker                                             | Project-relative path string             |
| `node`                   | Node picker                                             | Node reference                           |
| `component`              | Node picker filtered by component type                  | Target component reference               |
| `vector`                 | Inline `X Y` fields                                     | `{ x, y }`                               |
| `vector3`                | Inline `X Y Z` fields                                   | `{ x, y, z }`                            |
| `curve`                  | Interactive curve editor                                | Curve object (`:at(x)`)                  |
| `gradient`               | Interactive color gradient bar                          | Gradient object (`:at(t)`)               |
| `group`, `list`          | Foldable section / array                                | Lua table                                |

Notes on property options:

- **Assets (`image`, `sound`, `font`, `file`, `nodeFile`):** Drag from **Files**, pick from `◎`, or browse with `…` (files outside the project are copied in).
- **References (`node`, `component`):** Drag from **Node hierarchy**/**Node view**, or click **Pick** then click a node (`Escape` cancels).
- **Descriptions, sections, validation, visibility:** Set `Component.description = "..."` for the component heading tooltip, and pass `description = "..."` on properties (including fields inside groups and lists) for row tooltips. To put properties in a folding section, declare them inside an `onlr.property.group`, as `particles.emitter` does with `emission` and `motion`. Pass `required = true` on a text that must not stay empty: Inspector marks the field red until it is filled. Pass `multiline = true` on a text of several lines, such as a sign's: its field shows them all, and `Shift+Return` starts a new line. Property rows, group fields, and list items each have a lock at the left (`×` is disabled on a list item while it or any field inside it is locked; removing an earlier item shifts later locks down).
- **Needs:** `Jumper.needs = { "onlr.sprite" }` asks for a component on the same node, which Inspector's **Add component** adds with yours. `{ "shadows.world", where = "above" }` asks for one on the node or a node above it, and `{ "bump.world", where = "tree" }` for one anywhere in the level. Add `when = { kind = "circle" }` to need it only for some values.
- **Icon in Node view:** A node with nothing to see shows a page of code when its component is a script. `Spawner.editorIcon = "onlr.place"` gives it another picture. Some names: `onlr.place` (a pin), `onlr.empty` (a cross), `onlr.sound`, `onlr.timer`, `target`, `sparkle`, `motion`, `play`, `stop`, `eye`, `lock`, `folder`. Or draw your own: `"images/spawner.svg"`, a square SVG whose color is `currentColor`, so it can light up when you choose the node.

  ``` lua
  ---@class jumper : onlr.Component
  local Jumper = {}

  Jumper.description = "Jumps when the jump key is pressed."
  Jumper.height = onlr.property.number(96, { description = "Jump height in pixels." })
  ```

- **Curves:** Click to add points, drag to move, double-click or press `Delete` to remove, right-click for mode (**Smooth**, **Straight**, **Steps**) or handle style (**Auto slope**, **Flat**), and drag tangent handles to shape eases. Pass `columns` (default `4`) for grid subdivisions, and evaluate with `curve:at(x)` (`onlr.curve.new(points)` creates curves in scripts). Used directly by `particles.emitter`, `flux` tweens, and `audio.source` curve falloff.
- **Gradients:** Click the bar to add stops, drag along the bar to move, drag off or press `Delete` to remove, switch **Smooth** / **Steps**, evaluate with `gradient:at(t)`, or create one in code with `onlr.gradient.new(value)`.
- **Areas and paths:** To give a component an area or a path that you can drag in Node view, let it read an `onlr.shape`, which the **Shape** tool (`T`) sizes. An area is the shape of its own node. A path is another node, whose shape has **Kind** line: choose that node in the Inspector.

  ``` lua
  Zone.needs = { "onlr.shape" } -- adding Zone to a node adds its shape

  function Zone:holds(worldX, worldY) -- whether a place in the world is inside the zone
    local x, y = self.node:toLocal(worldX, worldY)
    local left, top, width, height = self.node.components.onlr.shape:bounds()
    return x >= left and y >= top and x <= left + width and y <= top + height
  end

  Guard.path = onlr.property.component("onlr.shape") -- the line to walk along

  function Guard:corner(i) -- where a corner of the path is in the world
    local point = self.path.points[i]
    return self.path.node:toWorld(point.x, point.y)
  end
  ```

- **Angles:** `angle = true` edits degrees in the Inspector while passing radians to scripts:

  ``` lua
  Turret.aim = onlr.property.number(math.pi / 2, { angle = true }) -- shown as 90 in Inspector
  ```

### 4.4 Nodes and components API

| Task                      | Code                                                                                   |
| ------------------------- | -------------------------------------------------------------------------------------- |
| Move node                 | `self.node.posX = self.node.posX + 10`                                                 |
| Rotate node               | `self.node.rot = self.node.rot + math.rad(90)` (radians in code, degrees in Inspector) |
| Access sibling component  | `self.node.components.onlr.sprite`, `self.node.components.player`                      |
| Find node by name         | `onlr.tree.find("Player")`                                                             |
| Find node(s) by tag       | `onlr.tree.findByTag("player")`, `onlr.tree.findAllByTag("enemy")`                     |
| Find component(s) by type | `onlr.tree.findComponent("player")`, `onlr.tree.findAllComponents("enemy")`            |
| Spawn node file instance  | `onlr.tree.spawn("nodes/coin.lua", x, y)`                                              |
| Destroy node              | `node:destroy()` (check `node:isDestroyed()` on cached references)                     |
| Switch the root node file | `onlr.tree.loadRoot("nodes/level2.lua")`                                               |
| Start the level again     | `onlr.tree.loadRoot(onlr.tree.rootFile)`                                               |
| Load a node file ahead    | `onlr.tree.loadAhead("nodes/level2.lua")` (below)                                      |
| Enable / disable          | `node:setActive(false)`, `component:setEnabled(false)`                                 |
| Tag a node                | `node:hasTag("enemy")`, `node:addTag("angry")`, `node:removeTag("angry")`              |
| Pause subtree             | `node:setPaused(true)`                                                                 |
| Broadcast message         | `node:send("hit", 10)` (calls `hit(10)` on components that define it)                  |
| Transform point to world  | `node:toWorld(0, 0)`                                                                   |
| Size of the game's screen | `onlr.getScreenSize()`, and `onlr.getSafeArea()` without a phone's notch and corners   |

**Tags** are words that mark a node, such as `enemy`. Add them in the Inspector's **Tags** row: `+` lists the tags your project uses, and **New tag** makes one named as you type. A click on a tag removes it. Filter by `#tag` in **Node hierarchy** or search by `#tag` in **Search** (`Ctrl+K`). An instance that changes its tags keeps its own list. To keep the tags that a script gave or took in a save, turn on **Tags** in the node's `onlr.saved`. Use tags to tell nodes apart in a script. A property with `pick = "tag"` lets you choose the tag in the Inspector, from the same list:

``` lua
Coin.takenBy = onlr.property.string("player", { pick = "tag" })

function Coin:contact(other)
  if other:hasTag(self.takenBy) then
    self.node:destroy()
  end
end
```

With **None** chosen, the property is an empty text, which no node has as a tag. For several tags, declare a list: `onlr.property.list(onlr.property.string("", { pick = "tag" }))`.

**Loading ahead.** `loadRoot` stops the game while the new level's images, sounds, and nodes are loaded and built, which you notice when a level is large. `loadAhead` loads the files and builds the nodes over several frames while the game goes on (without running `load`, `enable`, or `start` until you switch), so you can show a progress bar, or prepare the next room while the player is still in this one:

``` lua
function Door:start()
  self.next = onlr.tree.loadAhead("nodes/forest.lua")
end

function Door:update()
  self.bar.sclX = self.next:getProgress() -- from 0 to 1
  if self.next:isReady() then
    onlr.tree.loadRoot("nodes/forest.lua")
  end
end
```

If the player turns back, `self.next:cancel()` lets go of the files. When the script is on the top node, which stays, set `self.next = nil` once you switch.

As in LÖVE, `update(dt)` passes raw `dt` unclamped (`dt = math.min(dt, 0.1)` if needed). Full engine API is documented in `DESIGN 7.2`.

### 4.5 Graphs

Graphs let you author components (`ira-scripts`) and shaders (`ira-shaders`) visually using blocks and wires.

1. Right-click `ira-scripts/` or `ira-shaders/` in **Files** › **New › Ira-Script** or **Ira-Shader** (opens in **Script** / **Shader** workspace; `Alt+W`, `1` returns to **Node**).
2. Right-click the canvas (or press `Shift+A`) to add blocks; type to filter across submenus and press `Enter` to insert. **Math** is split into **Basic**, **Compare**, **Logic**, **Blend**, **Trig** and **Vector**.
3. Drag between pins to wire values (typed pins match colors; wildcard blocks like **Add** adapt to connected types). A toggle wired into a number counts as 1 or 0, and a number wired into a vector goes into both of its parts. Hover a pin to see its kind; on a call, it also says what the value is for.
4. Drop a wire on empty canvas space to insert a matching block or create/get a property automatically. Blocks that take the wire's own kind come first; those that take any value, such as **Print**, are below, under **Takes any value**.
5. Unwired inputs render inline fields.
6. Right-click any pin to disconnect its wires.
7. Manage exported **Properties** and **Needs** in the left sidebar (`Drag` a property to create a **Get**, `Alt+Drag` to create a **Set**).

Navigation matches **Node view**: click/box-select, middle-drag pan, wheel zoom, `Shift` + wheel to move sideways, `F` to frame, `Delete`/`Backspace`, `Ctrl+C`/`V`/`D`/`A`, `Ctrl+Z`, and `Ctrl+S`.

**Ira-scripts:**

- Start flows from **Event** blocks (`Frame › Update`, `Keyboard › Key Pressed`, etc.—one block per event type; use **Sequence** for multiple actions).
- White triangle pins route execution flow. Event values are scoped to that event's flow; store persistent values in properties.
- **Message** receives `node:send(...)` calls; **Send** invokes them.
- **Delay** waits game seconds along a flow without restarting if re-triggered while active; **Every** fires repeatedly on an interval. Both pause when the node or component is paused/disabled.
- **Expression** turns variables in math expressions (e.g. `speed * dt * 2`) into pins (with `sin`, `floor`, `pi`, etc.).
- **Text** blocks expose pattern matching (`Match`, `Find`, `For Each Match`, `Replace`).
- **Table** blocks read and change lists: **Get Item** by its index, from 1, **Table Length**, **For Each Item**, **Find Item**, **Make List**, and **Set**, **Add**, **Insert** and **Remove Item**. For a table with names, such as `{ speed = 3 }`, use **Get Field**, **Has Field** and **Set Field**. An item takes the kind of the input you wire it into; if the list holds something else there, or the index is past its end, the game stops with an error that names the block.
- To keep a list in a graph, add a property, set its **Kind** to `list` and **Of** to what its rows hold, then add the rows in the Inspector. The gallery's `ira-scripts/hopper.lua` moves a node along a list of places.
- A property can also be an `image`, a `sound`, a `node` or a `node file`, which you set on each node in the Inspector. Wire a sound's **Get Property** into **Source:play**, or a node file's into **spawn**.
- For a property with a few fixed values, such as `easy` and `hard`, set its **Kind** to `choice` and write the words under it: **+** adds one, **×** removes one. The Inspector shows them as a dropdown, and so do **Set Property** and an **Equal** wired to it.
- **Math** blocks are the same in ira-scripts and ira-shaders: **Split** and **Combine**, **Length**, **Distance**, **Dot**, **Normalize**, **Angle**, **Rotate**, **Mix**, **Step**, **Smoothstep**, **Sin**, **Cos**, **And**, **Or** and **Not**. Only **Random** is an ira-script's alone.
- To move with the arrows, WASD or a stick, add **baton.input** to the node (section 7) with a `move` pair of four controls, then wire **Get Component** (`baton.input`) › **input:get** (name `move`) › **Combine** › **Multiply** by your speed and `dt`, and add it to **Get Node Field** `pos` with **Add** › **Set Node Field** `pos`. The gallery's room Ira-scripts has it as `ira-scripts/mover.lua`.
- **Get Node Field** and **Set Node Field** read and write a node's `posX`, `posY`, `rot`, `sclX` and `sclY`, and `pos` and `scl` as vectors.
- To use one value in many places, add a block from **Value** (Number, Text, Toggle, Vector or Color), type the value in its field, and wire its output to every block that needs it.
- When a pin can't take the wire you drag, the reason shows by the pointer. The same goes for a node dragged in the Node hierarchy and anything dragged onto an Inspector row.
- A red block stops the graph from building; hover it to see why. An amber block is probably a mistake, such as an event with nothing after it or a block that no event runs; the game still runs.
- To group blocks, select them, right-click one and choose **Add Frame**, or right-click empty space for **New frame**. Drag a frame's title to move it with the blocks inside it, and its bottom-right corner to resize it. Right-click its title, type a name and choose **Rename to**; **Color** and **Delete** are there too. Frames don't change what the graph does.
- To reuse blocks, select them, right-click one, type a name and choose **Make Function**: they become one block, wired as before, which you can use as often as you like from the list's **Function** submenu. Double-click it to edit its blocks; the path above them, or **Escape**, takes you back. Inside, the left list sets the function's name, its inputs and outputs, and whether it runs in a flow. **Add function** in the left list makes an empty one. Each use runs its own copy, so a **Delay** inside counts for each use apart.
- For both ira-scripts and ira-shaders, the **Description** section above **Properties** sets the tooltip shown on the component's heading in the Inspector (or the top comment in **Copy as GLSL**). On any property card, click the info icon beside `×` to edit a **Description** shown in that property's Inspector tooltip (and emitted in the shader's `extern` comment). A number's **Range** is there too: with both sides set, the Inspector shows a slider; leave a side empty for no limit.
- A property's **Default** is what a new component starts with; each node's own value is set in the Inspector. A list, a file and a node have no default. If a property keeps its old name when you rename it, the console says why, such as a name that Lua, GLSL or an event already uses.
- Hover a block's title to see what it does. Right-click a call for **Go to Function**, or a block that names a component type, such as **Get Component**, for **Go to Type**, which opens that type's file.
- Under **Event**, each package lists the messages it sends, such as **physics › Contact** with `other`, `nx` and `ny`; the engine's are under **Engine**, such as **Tile Changed**. For any other message, use **Message** and type its name and arguments; an argument may name its kind, such as `other: node`.
- **Calls** exposes LÖVE functions, engine APIs, package methods (wire a **Get Component** as target), and your own `shared/` / `components/` functions documented with `---` (`---@pure` functions omit flow pins). Right-click a call › **Go to Function** jumps to its source or LÖVE wiki. To find what gives you a LÖVE object, type its class, such as `ImageData` or `Body`, into the list.
- **Copy as Lua script** exports generated code to `components/<name>_generated.lua` without replacing the graph; **Convert to script** replaces the graph with a Lua script (and moves the graph to trash). Avoid naming a Lua script and an ira-script identically.

**Ira-shaders:**

- **Shader** workspace includes a live **Preview** panel (checkerboard or project image, play/pause, reset, time scrubbing, and loop duration).
- Each shader block can show or fold a live thumbnail (folding defaults on for uniform values like `Time`).
- Wire **Input** blocks (`Image`, `UV`, `Color`, `Screen`, `Time`), **Pattern** blocks (`Noise`, `Value Noise`, `Cells`, `Checkers`, `Gradient`), and **Math** blocks (**Curve**, **Split**, **Combine**, **Expression**, etc.) into **Output**.
- **Calls** includes GLSL functions from `shared/*.glsl` preceded by `//` comments.
- **Copy as GLSL** exports standalone GLSL code.

### 4.6 State machines

A state machine keeps what a thing is doing now, such as a guard that is `idle`, then `chase`, then `hurt`. Each **state** is a name, and an **event**, such as `see`, takes the machine from one state to another. You draw it, and your scripts fire the events and do what each state means.

1. Choose the guard's node, open the **States** workspace (`Alt+W`, `5`) and click **Add a state machine**, which gives the node an `onlr.states`. The box with the triangle is the state that the machine starts in, `idle`.
2. **Make an event and its state:** drag from the edge of `idle` to an empty place, type `see` and press Enter, then type the new state's name, `chase`.
3. **Make an event back:** drag from the edge of `chase` to `idle`, and type `lose`.
4. **An event of any state:** right-click an empty place, choose **Any state**, and drag from its edge to make `hit`, with the state `hurt`. `hit` then works whatever the guard is doing.
5. Fire the events in a script, or with **Calls** blocks in an ira-script, and do what the states mean in `stateChanged`:

   ```lua
   function Guard:update()
     local machine = self.node.components.onlr.states
     if self:seesPlayer() then
       machine:fire("see") -- does nothing in a state that no "see" arrow leaves
     end
   end

   function Guard:stateChanged(event, from, to)
     self.node.components.onlr.animation:play(to)
   end
   ```

6. Press `F5`. The diagram lights the state that the guard is in, and the arrow that it took last. Click a bright arrow to fire its event, and see at once what the guard does when it is hurt.

- Double-click a state to rename it. Double-click an arrow, or right-click it, to rename its event, give the arrow another event, or delete it. **Start here**, in a state's menu, changes where the machine starts.
- Drag the boxes where you like them; ONLR remembers the ones that you moved. **Arrange**, in the menu of an empty place, places them all again.
- The **Inspector** shows the same machine as a list of events, and you can change it in either place. The button in the component's heading opens the diagram.
- For a state that ends by itself, such as `hurt` after half a second, start a `tick.timers` timer in `stateChanged` that fires the event.
- To show an animation for each state, name the animations as the states and turn on **Follow states** (4.7).
- To see one working, open the **State machines** room of `samples/gallery`.

### 4.7 Sprite sheets and animations

A sprite sheet is one image with many pictures: the things of a level, or the frames of a character's movements. If you draw in Aseprite, use its file as it is (**Use an Aseprite file**, below).

**Show one picture of a sheet:**

1. Choose a node with a sprite whose **Image** is the sheet, and open the **Animation** workspace (`Alt+W`, `6`), or click the button at the end of the sprite's **Quad**.
2. In **Sheet**, click a picture. The sprite shows only that one.
3. To add more of them to the level, drag pictures from **Sheet** onto the **Node view**. Each becomes a node of its own, and the chosen node keeps its picture.

- To take another part, drag from an empty place to draw a box. Hold `Shift` to start the box on a picture. Then drag the box's edges.
- Turn on **Grid** for a sheet whose pictures stand in cells of one size, or that has no empty pixels between them, and set the size of a cell.
- **Space** keeps a few empty pixels around a picture. **Origin in middle** also sets the sprite's origin, so it turns around its middle.
- Right-click the sheet and choose **Show whole image** to go back.

**Make animations:** the frames stand in a grid. You click the frames of each animation on the sheet, and set how long each one shows.

1. Choose the character's node, open the **Animation** workspace and click **Add animations** in **Frames**. This gives the node an `onlr.animation`, and a sprite if it has none. In the **Inspector**, set the sprite's **Image** to your sheet.
2. In the **Inspector**, open **Grid** and set **Frame width** and **Frame height**, such as 16 and 16, and **Spacing** if there are empty pixels between the frames. **Sheet** shows the frames that the grid cuts.
3. **Add frames:** click the frames on **Sheet** in the order that they show, or drag over several in a row. They go into the animation chosen at the left of **Frames**, after the frame chosen there.
4. **Set the times:** in **Frames**, a frame is as wide as the time it shows. Drag its right edge, or choose it and type the seconds in **Time**. Choose several with `Shift` or `Ctrl` to change them together, and drag them to put them elsewhere.
5. **Loop** says whether the animation starts again at its end. The picture at the right plays it.
6. Click **New animation** for the next one, and type its name, such as `punch`. The triangle marks the one that the game plays first; **Play first**, in the right-click menu, changes it.

A script plays an animation by its name. Calling `play` again with the same name lets it go on:

```lua
function Player:update()
  local animation = self.node.components.onlr.animation
  animation:play(love.keyboard.isDown("right") and "walk" or "idle")
end
```

**Do something at a frame:** choose the frame, such as the one where the fist is out, and type a name in **Mark**, such as `hit`. The mark is a small flag over the frames; drag it to put it on another frame. When the game shows that frame, the node's scripts are told, and `animationEnd` tells them when an animation that does not loop is over:

```lua
function Player:animationMark(name, mark)
  if mark == "hit" then
    self:hurtWhatIsNear()
  end
end

function Player:animationEnd(name)
  self.node.components.onlr.animation:play("idle")
end
```

**Use an Aseprite file:** save your drawing in the project, such as `images/hero.aseprite`, and drag it from **Files** onto the **Node view**. You get a node with the sprite and its animations: each tag in Aseprite is an animation of that name, and a drawing without tags is one animation, `all`. You export nothing.

- Draw on and save: the editor shows the change at once, and so does the running game.
- Frames, their times and tags are changed in Aseprite. **Open file** in **Frames** opens the drawing there.
- Marks, **Loop** and **Play first** are set in ONLR, as above, and stay when you save the drawing again. A mark stays on its frame's number.
- A script plays a tag by its name: `animation:play("walk")`.
- Click the file in **Files** to see it play in **Viewer**.
- On a node that you have already, drop the file on the sprite's **Image**. To show one frame without animations, leave out `onlr.animation`; the sprite shows the first frame, or the one that you click in **Sheet**.

**Follow a state machine:** turn on **Follow states** in the **Inspector**, on a node that has a state machine too (4.6). When the machine enters `chase`, the animation named `chase` plays. A state without an animation of its name changes nothing.

- Right-click frames to mark, copy, reverse or delete them. In an ira-script, **Animation Mark** and **Animation End** are under **Event**, in **Engine**.
- To turn a character round, set its node's **Scale** X to -1.
- To see it working, open the **Animation** room of `samples/gallery`.

## 5. Node files and instances

- **Save as node file** (right-click a node or drag it from **Node hierarchy** into a folder in **Files**) extracts a node subtree to its own file and leaves an instance in its place (`Ctrl+Z` undoes both).
- **New variant** (right-click empty space in **Node hierarchy**) creates a new node file inheriting from the currently open one.
- An **instance** follows its base node file: change the base, and every instance changes with it. An instance can change any value, drop an image, a sound or a node that its base names (**None** or **Clear**), turn a node or a component off (**Active** / **Enabled**), and add nodes and components. The nodes that it changes show their names in the accent color in **Node hierarchy**.
- **7 changes**, the button at the top of an instance's Inspector, lists all that the instance changes, node by node, with the base's value and its own: `1 → 5`. The up arrow at the end of a row applies the change to the base, and the reset arrow reverts it to the base's value. A node that the instance adds is a row too: the up arrow moves it into the base, and the reset arrow removes it. A click on a row goes to its node. The same two arrows stand beside each changed value in the Inspector.
- **Apply all to base**, at the end of that list and in the right-click menu of **Node hierarchy**, gives the base all the changes at once, with the nodes that the instance adds. The instance keeps its own **Active**, **Name**, **Position** and **Rotation** (the arrow in their rows applies them), and values that name a node which the base does not have. When other instances use the same base, the editor asks first and says how many. One `Ctrl+Z` takes it back in both files.
- **Revert**, beside it, takes all the changes away, so the instance is as its base again, with its own **Active**, **Name**, **Position** and **Rotation**. In the menu it is **Revert to base**. A value that you lock in the Inspector stays with both buttons.
- The node files of a package take no changes. Copy one into `nodes/` to make it your own.
- **Open base** jumps from an instance to its base.
- Set `preload = true` on a `nodeFile` property to load spawned prefabs upfront instead of on first `onlr.tree.spawn`.

## 6. Camera, window scaling, shaders, and text

### 6.1 Camera

1. Group world nodes under a `World` parent node in **Node hierarchy**.
2. Add `onlr.camera.view` to `World` (draws children centered around its view point). A blue frame in Node view shows what it sees. While `World` is selected, a small picture in the view's corner shows the whole screen as **Play** would start it, with your score and buttons on top.
3. Add `onlr.camera.follow` and assign `Player` to **Target**. Adding `follow` automatically adds `view` if missing; A component's header shows a **Needs** icon (a plug with an arrow going in) and a **Needed by** icon (an arrow going out); hover one to see the names, and click it to jump to that card. You cannot remove or turn off a component while another needs it (hover the dimmed control to see which). The header's switch turns a component on and off, also while the game runs. **Console** says what was added for you. If a script adds a new dependency later, the **Needs** icon turns red and the card shows what is missing, with an **Add** button. The game does not add them: a node file that lacks one stops with an error that names the node and what it lacks, until you add it. A script's `node:addComponent` still adds what the new component needs.

Keep HUD nodes outside `World` so they stay screen-fixed. Move cameras via `world.components.onlr.camera.view.posX` / `posY`. Use `onlr.camera.limits`, `onlr.camera.shake`, `onlr.parallax` (on any background tile grid, sprite, or node group under the camera to scroll at a fraction of camera movement), and `camera:toWorld(love.mouse.getPosition())` (DESIGN 10).

### 6.2 Scaling to the window

By default, a `640 × 360` game draws at native `1:1` pixels in the top-left corner of larger windows. Click **Scale to the window** in **Project settings › Window** to create `nodes/top.lua` if missing and give it a **Screen** (`onlr.screen`, part of the engine) of your window's size.

Enable **Resizable** or **Fullscreen** in **Project settings**, and configure `onlr.screen` options (**Mode**: `fixed`, `window`, `expand`, `keepWidth` or `keepHeight`; **Scaling**: `draw` or `canvas`; and **Pixel perfect** — DESIGN 11.10). A camera under the screen automatically inherits the screen size (`0 × 0`). Any HUD in `top.lua` with a positive **Z** (such as `100`) draws above levels.

**Other screens.** Choose the screen that you try the game on in the **Game bar**: your window's own size, such as `1280×720 game`, a larger one, a phone or a tablet. The frame in the **Node view** and **Play** both follow it. **Turn** puts the screen on its side, and **Touch** makes your mouse a finger.

- On a phone, the game and the **Node view** show what the phone hides: its notch, its round corners and the bar at the bottom. A thin line in the **Node view** shows the part that stays free. Use `onlr.anchor` to keep a score or a button in it (6.6).
- The **Screens** panel of the **UI** workspace shows the open node file on all these screens at once, and the pictures follow every change. Click one to work on it in the **Node view**.

### 6.3 Shaders

Attach `onlr.shader` to a node to apply one or more GLSL `.glsl` files or `ira-shaders` in sequence:

- **Covers:** `draws` applies Pass 1 to each child draw separately; `picture` renders the subtree to a canvas first and applies shaders to the composite image (all subsequent passes always shade the composite). A shader reads the same colours either way, so write it once for both.
- **Uniform hints:** Trailing comments on `extern` declarations configure Inspector widgets:

  | Comment hint    | Type             | Inspector behavior                            |
  | --------------- | ---------------- | --------------------------------------------- |
  | `0 to 1`        | `number` / `int` | Slider range                                  |
  | `0 or more`     | `number` / `int` | Least value (`10 or less` for the most)       |
  | `color`         | `vec3` / `vec4`  | Color picker (defaults to white)              |
  | `default 0.5`   | any except image | Default value (`default 1 0 0 1` for vectors) |
  | `: description` | any              | Tooltip text                                  |

  Combine with commas, e.g. `extern number amount; // 0 to 1, default 0.5: Blend amount`.

- **From scripts:** Update uniforms via `self.node.components.onlr.shader.passes[1].values.amount = 1`.
- **`extern number time`** animates automatically (`Motion` overlay toggles preview animation).
- **`extern number dpiscale`** is how many of the screen's pixels each of the game's is: 1 on most computers, 2 or 3 on a phone. LÖVE's `screen_coords` and `love_ScreenSize` count the screen's, so multiply a length by it, `width * dpiscale / love_ScreenSize.x`, and divide a place, `screen.y / dpiscale`, to look the same everywhere. ONLR's effects and a graph's **Screen** block do.
- **`extern Image nodes`** holds the picture of the nodes as they drew, before the passes changed it, so a later pass can add a blur back onto them, as a glow does. Whenever any pass reads `nodes`, `onlr.shader` draws the nodes into a picture automatically.
- **Many nodes, one shader:** put one `onlr.shader` on their parent, with **Covers** set to `draws`. LÖVE then draws them together, which is much faster than a script on each node that calls `love.graphics.setShader`.
- **Screen effects (`moonshine`):** pick `.glsl` files from `packages/moonshine/effects/` on `onlr.shader`'s passes (with **Covers** set to `picture`), or use the ready-made multi-pass node files in `packages/moonshine/nodes/` (`blur.lua`, `boxblur.lua`, `glow.lua`).
- **Blend:** each pass mixes its result with what is under it. `normal` shows the result as it is; `add`, `subtract`, `multiply`, `screen`, `lighten` and `darken` mix it with the picture before it, as LÖVE's blend modes do.
- Invalid shaders or shaders incompatible with mobile GLSL ES log warnings in **Console** and **Inspector**. See the **Shaders** and **Ira-shaders** rooms in `samples/gallery`.

### 6.4 Text and dialogue

`onlr.text`, `suit.label`, `suit.button`, and `suit.checkbox` support inline rich-text tags:

| Tag                                  | Effect                           |
| ------------------------------------ | -------------------------------- |
| `[color=#ff4040]...[/color]`         | Tints text color                 |
| `[shake]...[/shake]`                 | Jitters characters               |
| `[wave]...[/wave]`                   | Sine-wave vertical motion        |
| `[rainbow]...[/rainbow]`             | Cycles rainbow hue               |
| `[fade]...[/fade]`                   | Fades each glyph as revealed     |
| `[pause=0.5]`                        | Pauses typing for N seconds      |
| `[wait]`                             | Pauses typing until `:advance()` |
| `[speed=2]...[/speed]`               | Multiplies typing speed          |
| `[voice=sounds/king.wav]...[/voice]` | Switches typing sound            |

Combine attributes inside tags (e.g. `[wave amplitude=6 frequency=2]`, `[shake=3]`), nest tags, and escape literal brackets as `[[`. See `DESIGN 10.1` for all options.

**Your own effects:** register custom tags with `onlr.richtext.register(name, effect)` in a component's `load` and `loadEditor` callbacks (put it on your top node so it applies in every node file and in the node view, or on the text's node):

``` lua
local onlr = require("onlr")
---@class text_effects : onlr.Component
local Effects = {}

local function register()
  onlr.richtext.register("ghost", {
    values = { height = 5, speed = 1.5 }, -- what a tag can set, with defaults
    main = "height",                      -- what [ghost=8] sets
    -- Called for each letter, each frame.
    apply = function(letter, values, time)
      letter.y = letter.y + math.sin(time * values.speed + letter.index) * values.height
      letter.a = letter.a * 0.6
    end,
  })
end

function Effects:load()
  register()
end

function Effects:loadEditor()
  register()
end

return Effects
```

Write `[ghost]Boo![/ghost]` or `[ghost height=10]Boo![/ghost]` in any text. An effect can change a letter's place (`x`, `y`), color (`r`, `g`, `b`, `a`), turn (`rot`) and size (`sclX`, `sclY`), and read its `text`, `index` and `age`, the seconds since it was shown. Add to a value instead of setting it, so nested tags work together. Select the text in the node view to see its effects play.

**Dialogue (`onlr.typing`):** Pair `onlr.text` with `onlr.typing`, disable **Auto play**, call `:play(text)` / `:advance()` / `:skip()`, and handle `typed(letter)`, `waiting()`, and `typingEnd()` callbacks on the node (see `samples/gallery` **Text** room):

``` lua
---@class talk : onlr.Component
local Talk = {}

local LINES = {
  "Welcome, [color=#ffd040]traveller[/color]![pause=0.4] The road is long.[wait] Rest here.",
  "[shake]Who's there?[/shake]",
}

function Talk:start()
  self.line = 1
  self.node.components.onlr.typing:play(LINES[1])
end

function Talk:keypressed(key)
  local typing = self.node.components.onlr.typing
  if key ~= "space" then return end
  if typing:isFinished() and self.line < #LINES then
    self.line = self.line + 1
    typing:play(LINES[self.line])
  else
    typing:advance()
  end
end

function Talk:waiting()
  print("Press Space")
end

return Talk
```

### 6.5 Languages

Keep the texts that players read in `languages/`, one file for each language, and use their ids in the project:

1. Add **smiti18n** in **Packages** (section 7), and write `languages/en.lua`:

   ``` lua
   return {
     en = {
       menu = { start = "Start game", quit = "Quit" },
       hud = { stars = "%{count} stars" },
     },
   }
   ```

2. Add `smiti18n.language` to the top node (**Project settings › Top node**), and set its **Language** and **Fallback**, the language used where a text is missing.
3. In the Inspector, click the target beside an `onlr.text`'s **Text**, and pick an id such as `menu.start`. The list shows each id with its text, and typing searches both. The text that the game shows stands under the field, in yellow when no language has the id.

A text that is no id shows as it is, so you can translate a game later. In a script, declare a property with `translate = true`, `onlr.property.string("menu.start", { translate = true })`, or call `onlr.translate("hud.stars", { count = 5 })` for a text with values. Set the component's `language` to change the language while the game runs. See `samples/language`.

### 6.6 Menus and the interface

Menus, and what shows over your game such as a score, are nodes like all others. The **UI** workspace (`Alt+W`, `7`) is made for them: ready parts at the left, your screen in the middle, and how it looks on phones and larger windows below. Open your menu's node file there, or choose one in the list above the view.

**Parts.** Click a part in **Parts**, such as **Button**, to add it under the chosen node, or drag it to its place on the screen. Each part is a node of your own, which you change as you like: an update of a package does not touch it. The first part adds the `suit` package to your project.

- Where you drop a part says the side that it keeps to: a button that you drop near the top right corner stays there on every screen.
- A thin blue line shows when the part is in line with another or with the middle of the screen (section 2.1).
- **Row**, **Column** and **Panel** line up what is in them, and are as large as what they hold. Choose one and click the parts that you want in it, or drag them in: a line shows where each goes. Drag nodes in **Node hierarchy** to change their order.
- **List** is a panel of one size, for a long menu such as a list of levels: what does not fit scrolls.
- **Add part** is also in the menu of a right click in **Node hierarchy** and **Node view**, in every workspace.

**A side of the screen.** A part keeps to a side by its `onlr.anchor`. Any node can have one: put the node of a score or a picture where you want it, and add `onlr.anchor`. Then choose the side that it keeps to in **Align** and **Valign**: the node stays where it is, and its **Position** counts from that side. A score 10 pixels from the right is 10 pixels from the right on every screen. Under a node with a size, such as a dialog's box, it counts from that box.

- **stretch** makes the node's `onlr.shape` as wide or as high as the screen, with **Position** as the margin, such as for a bar across the top or a dark background behind a menu.
- **Safe area** keeps the node clear of a phone's notch and rounded corners. Turn it off for a background.
- A node that you put into a row, a column or a panel loses its anchor, so that it lines up with the others. To keep a button out of the line, such as a × in the corner of a dialog, add `onlr.anchor` to it there.

**A menu:**

1. Make a node file, such as `nodes/menu.lua`, open it in the **UI** workspace, and click **Panel** in **Parts**.
2. Click **Button** for each button that your menu needs, and **Checkbox**, **Slider** or **Text field** for its settings. Each goes into the panel, below the last. Set their texts in **Inspector**. The panel grows with each.
3. Give a button's node a script with `clicked`:

   ``` lua
   local onlr = require("onlr")
   ---@class play_button : onlr.Component
   local PlayButton = {}

   function PlayButton:clicked()
     onlr.tree.loadRoot("nodes/level1.lua")
   end

   return PlayButton
   ```

4. Add `suit.focus` to the menu's node for players without a mouse. The arrow keys or a gamepad go from button to button, and `Enter`, `Space` or **A** presses the chosen one. Buttons outside a `suit.focus`, such as a pause button beside your running game, take no keys. A script on the menu's node can play a sound in `focused(node)`, which is called when another button is chosen.

**The size of a panel.** It is set in the panel's `suit.layout`:

- **Fit** makes the panel as large as what it holds, with **Padding** around it. Turn it off to give the panel a size of its own, in **Inspector** or with the **Shape** tool (`T`).
- **Largest** is how wide and how high a panel with **Fit** may get. A longer text goes on to the next line, and what is too much scrolls.
- **Scroll** is the same for a panel without **Fit**, as **List** is. Without it, what does not fit stands over the edge.

The player scrolls with the wheel, by dragging the list or its bar, or with a finger, and the keys scroll to the button that they choose. **Node view** shows a list as the player sees it, and scrolls to the row that you choose in **Node hierarchy**. In a script, `scrollTo(node)` of the `suit.layout` goes to a row, such as the last level played.

**Your own look:** `suit.theme` on the menu's node gives every widget under it your colors, or your pictures: an **Image** for **Normal**, **Hovered** and **Active**, where one that you leave out uses the one before. **Edge** is how many pixels at a picture's sides keep their size, so its corners stay sharp on a button of any size. `onlr.paint` has an **Image** and an **Edge** too, for the box of a menu or a dialog.

See the **Interface** room in `samples/gallery`.

### 6.7 Sound

`onlr.audio.source` plays a sound at its node. Turn on **Stream** beside the file for long ones, such as songs. Turn on **Auto Play** for music, or play the sound from a script:

``` lua
self.node.components.onlr.audio.source:play()
```

`play` starts it, `stop` ends it, and `playNew` plays one more over those that still play, for shots and coins that overlap.

**Volumes.** Put an `onlr.audio.mixer` on the top node, and name your kinds of sound in its **Kinds**, such as `music` and `effects`. Write one of them in the **Kind** of each `onlr.audio.source`, and of each `onlr.typing` that has a sound. An options menu sets a whole kind at once: `onlr.tree.findComponent("onlr.audio.mixer"):setVolume("music", 0.5)`.

**Balance them by ear.** Open the **Sound** workspace (`Alt+W`, `8`):

1. **Sounds** lists every sound of your project under its kind. Click one and press `Space` to play it, as loud as in the game. Drag it onto another kind to change its kind. **Not used** holds the files that nothing in your project uses.
2. Without a mixer yet, click **Add a mixer** in **Mixer**, and add your kinds with **+**.
3. Start the music, then play the coin over it, and drag the faders until both sound right. The bar beside a fader shows how loud that kind is now.
4. Or press **Play** and drag the faders while you play: you hear each change in the game at once. **Keep** writes the volumes into your project; without it, they are gone at **Stop**.

**Songs that change.** Give each song its own node with an `onlr.audio.source`, put them on the top node so they play on from level to level, and give both the kind `music`. In the mixer, turn on **Single** for that kind: it then plays one sound at a time. With a **Fade** of 1.5 seconds on both songs, `boss:play()` fades the calm song out and the boss song in.

**An intro that plays once.** In **Part**, **From** and **To** say which seconds of the file play, and **Loop From** where the loop goes back to. With an intro of 8 seconds, set **Loop From** to 8 and turn on **Looping**. Or drag the flags on the sound's **Wave** in the **Sound** workspace: **from** and **to** at its ends, and the blue **loop**. Click the wave to hear it from there, and zoom with `Ctrl` and the wheel.

**Sounds that do not repeat.** Footsteps that sound all the same tire the ear. In **Variation**:

- **More** holds other files that may play instead, each with its **Chance**. Two more with 0.45 and 0.1 leave 0.45 for the first one. To hear them one after another, set **Order** to **in turn**. The bar under the **Wave** does the same: **+** adds a file, and you drag the border between two to say how often each plays.
- **Pitch** of 0.05 plays each up to 5% higher or lower, and **Volume** of 0.1 up to 10% quieter.

**Sounds with a place.** Turn on **Positional** in **Place**, and add `onlr.audio.listener` to the player or the camera: the sound gets louder as they come near, and comes from its side. The file must be mono.

See the **Sound** room in `samples/gallery`.

## 7. Packages

Packages wrap LÖVE libraries as components (DESIGN 11.2):

| Package        | Purpose                                   | Components                                                                                                                               |
| -------------- | ----------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| `astar`        | Grid pathfinding (weighted A* and automatic Jump Point Search on uniform diagonal grids, with unit clearance and live repathing) | `astar.finder`, `astar.mover`                                                                                                            |
| `baton`        | Keyboard/mouse/gamepad action mapping     | `baton.input`                                                                                                                            |
| `binser`       | Save/load `onlr.saved` state (`write`, `read`, `list`, `info`, `exists`, `remove`) | module: `require("binser.save")` |
| `bump`         | AABB collision & sliding                  | `bump.body`, `bump.world`                                                                                                                |
| `flux`         | Property tweening (scripted & Inspector-edited with Node view preview) | `flux.tweens`                                                                                                                            |
| `moonshine`    | Screen effects as shader files            | none: shaders in `effects/` and multi-pass node files in `nodes/`                                                                        |
| `particles`    | LÖVE particle systems                     | `particles.emitter`                                                                                                                      |
| `physics`      | Box2D rigid-body physics                  | `physics.body`, `physics.collider`, `physics.joint`, `physics.world`                                                                     |
| `shadows`      | 2D dynamic lighting, shadows & normal maps | `shadows.caster`, `shadows.light`, `shadows.normal`, `shadows.particles`, `shadows.world`                                               |
| `smiti18n`     | Localization from `languages/*.lua` (live-reloads on edit) | `smiti18n.language`                                                                                                                      |
| `suit`         | In-game UI widgets and layouts            | `suit.button`, `suit.checkbox`, `suit.focus`, `suit.imagebutton`, `suit.input`, `suit.label`, `suit.layout`, `suit.slider`, `suit.theme` (6.6) |
| `tick`         | Node-scoped timers                        | `tick.timers`                                                                                                                            |

> **bump or physics?** Use `bump` for simple grid or box games (platformers, top-down) where you move nodes yourself and want sliding, bouncing, or overlap checks without rotation. Use `physics` when you want gravity, rotation, slopes, forces, friction, or joints simulated by Box2D. Do not put `bump.body` and `physics.body` on the same node.

- Manage packages in **Panel › onlr › Project › Packages**. Each package has a tick that says whether your project has it. Tick or untick several, then click **Apply** to add and remove them all at once, or **Cancel** to put the ticks back. **All** ticks every package; **None** unticks every package that nothing uses. A package that something uses keeps its tick.
- A package that nothing in your project uses is marked `unused`: removing it makes your exported game smaller. Removed packages go to your system's trash. Choose a package to see how many places use it, and click **Show uses** to list them; choose one to go there. If any project script calls `require(...)` dynamically (for example `require(name)`), the panel warns with a **Show** menu of those lines so you do not remove a dynamically loaded package by mistake.
- When ONLR has a newer version of a package (or its files differ from ONLR's copy), its row shows both versions (or `changed`) and **Update**. For third-party/user packages whose `manifest.lua` declares an `https://` `source` (a remote `manifest.lua` URL or GitHub repo URL; `http://` is refused, as anyone on the way could change the code), click **Check updates** to check for newer versions and **Update** (downloads and replaces the package after confirmation, verifying `sha256` when provided) or **Open** in your browser. A project cloned from git offers **Restore packages** for available packages it lists in `manifest.lua`, noting version differences, and warns about any unavailable packages.
- **Add component** also lists the types of packages your project does not have yet, under **Packages**, marked `not in project`. Choosing one adds the package for you, and the Console says so. A dimmed component goes beside one of another package's that your project does not have yet: its tooltip names the package, such as `particles` for `shadows.particles`.
- A collider or a joint without a body on its node or one above it warns in Inspector, with **Add here**, which puts the body on that node, and **Add on root** (a mouse joint needs none); incompatible packages on one node (such as `bump.body` and `physics.body`) warn in Inspector.
- A body or a light needs its world on some node: `bump.world`, `physics.world` or `shadows.world` (for a light or caster, on its node or one above it). Put it on the root node of each level, or on your **Top node** if a top-node body or light needs it. The game does not add one: a tree without it stops with an error that names the body. A body's card warns when no node has its world, with **Add on root**, which puts one on the file's first node so you can change its settings. A light's or caster's card warns when neither its node nor one above it has one (a world on a node beside it does not count), with **Add here** and **Add on root**.
- A node's scale sizes what its package components cover: a `bump.body`'s box, and a `shadows.light`'s reach and cookie. A light on a node stretched one way reaches as far as its longer side.
- **Layers (`physics`, `bump`, `shadows`):** Layers decide which things meet, such as a ghost that passes through walls.
  1. Open **Project settings › Layers**, press **+**, type a name such as `ghost`, and press Enter. A project has up to 16 layers, and `default` is always there.
  2. Choose the ghost's node, and set **Layer** to `ghost` in its **Body** or **Collider**.
  3. In **Collisions**, take the tick off where the row `default` meets the column with the number of `ghost`. Point at a box to read which two layers it is about.
  - **Shadows** says which shapes and normal maps a light ignores: the rows are the light's layer, the columns theirs.
  - Renaming a layer renames it in every node. The **Console** lists the lines of your scripts that still have the old name. **×** removes a layer that no node uses; point at a dimmed **×** to see which files use it.
  - In a script, `onlr.layers.set("collisions", "player", "enemy", false)` changes a pair while the game runs, such as for a power-up.
- **Sensors (`physics`, `bump`):** Turn **Sensor** on in a `bump.body` or `physics.collider` that should notice what touches it and let it through, such as a coin.
- **Node view** shows a `shadows.world`'s lights and shadows as the game does when it starts.
- You can require any package's underlying Lua library directly by its upstream name (e.g. `require("bump")`), or drop custom Lua libraries into `packages/`.
- Every shipped package has a dedicated sample in `samples/` and a room in `samples/gallery`.

## 8. Playing and debugging

- `F5` (**Play**) saves modified files and runs from **Start node**; `F6` (**Play this node**) runs the currently open node file directly. `F7` pauses/resumes, `F8` advances one frame, and `Shift+F5` stops.
- The game plays in the **Game** tab, which Play brings to the front; Stop shows your node file again. The game's window is as large as the tab, so drag the panel's edge to see how your game takes another size. To see the game beside its running nodes, drag the tab next to the Node view.
- While you play, the keys go to the game, `Escape` too. The keys above and those with `Ctrl` or `Alt` stay the editor's. When the game locks the pointer (`love.mouse.setRelativeMode`), press `Alt+W` to get it back, and click in the game to go on.
- **Window** in the **Game bar** plays in a window of its own from the next Play, as your players see it. Use it when your game needs `F5` to `F8`, sets the pointer's place, reads the clipboard, or should show more than 60 frames a second.
- While playing, the editor tints brown (`onlr.playTint`) to mark live state. **Node hierarchy**, **Inspector**, and the **Node view** you used last show live objects: a change there is gone at Stop, unless you keep it. Other Node views keep their files, so you can edit one while the game runs: click it, and Hierarchy and Inspector show that file. The Hierarchy toggle (**Node file** / **Running game**) switches them too, and a file that you choose in a Node view's dropdown takes the game's place there.
- **Keep a value you tuned:** change a value in the Inspector, or drag a node or its **Shape** handles in the running view, until the game plays right. Values inside groups and lists count too, such as an emitter's **Emission** or a polygon's points. The changed row gets a **Keep** button, which writes the value into the node file as one undo step; save it with `Ctrl+S`, or let the next Play do it. What you do not keep is gone at Stop. A node of an instance keeps its value as a change of that instance, and a node that a script spawned in its own node file. A dimmed Keep says in its tooltip why it cannot, such as a node that a script made with `newNode`, which no file has. In a running list, `+` and `×` add and remove items, as in a node file, and **Keep** in the list's heading writes the whole list. A script that counts its list once, in `load`, does not notice a new item. To choose another file or node, change the node file.
- **Change a script while you play:** save it, and the running game goes on where it is with the new code. The Console says "components/player.lua is in the game now". The player keeps its place, and counters and lists keep what they hold; a number that you changed in the file, such as `local SPEED = 200` or a property's default, is the new one. `load` and `start` do not run again, so a change there shows at the next Play, as does one in `main.lua` or a package. A mistake in the file shows as an error, and the game goes on with the code it had.
- **Change an image or a sound while you play:** save it in your image editor, and the running game shows it at once, wherever it is used. Sounds, fonts, shaders and tilesets do the same. When you save a node file, such as `nodes/coin.lua`, the coins that are there stay as they are, and those that the game makes from then on are as you saved them.
- The Node view's window frame has your game's background: black, or the color that `main.lua` sets with `love.graphics.setBackgroundColor`. A color that a component sets shows while the game plays. The frame has the size of the screen that you chose in the **Game bar**, such as a phone's (6.2).
- **Find what makes your game slow:** the **Game bar** shows the frames per second, such as "60 fps". Click it to open **Frame times**: a bar for each of the last frames, blue for `update` and pink for `draw`. A frame has 16.7 ms at 60 fps, which the line marks; a bar above it makes the game stutter. Point at a bar to read that frame, also after you paused or stopped the game. **Show in the game** puts the same graph over your game's own window (`onlr.frameTimesInGame`); an exported game never shows it.
- **Console** shows `print` output, errors (with hints and clickable file/line links), and editor warnings. For something wrong that shouldn't stop the game, call `onlr.warn("...")`: it shows as a warning with a link to the node, once per component and text. An exported game prints it. A line links to what it names: the node with the error, the graph's block, the file that an export wrote, the Export panel for an export's problem, or **Save** for a file that is not saved; a double click follows the first link. Errors freeze the running game so you can inspect its state before stopping. Use **Show**, **Sort**, and source toggles to filter logs (`onlr.clearOnPlay` controls clearing on Play; `console.editor` configures your external editor command).
- Scripts can implement `drawEditor()`, `drawMarks()` (toggled by **Target** overlay), and `bounds()` (for culling and hit-testing in Node view, DESIGN 6.5). A node that draws nothing there and has no `bounds()` shows an icon (4.3). While the game plays, the Node view also shows what a script draws in `draw()`, such as a health bar, unless the script has a `drawEditor()` of its own.

## 9. Export

Open **Panel › onlr › Project › Export**, set the output **Folder** (relative paths like `out` stay inside the project and are excluded from exports), and pick a **Target**:

- **`.love` file:** Cross-platform LÖVE 11.5 archive (no extra dependencies).
- **Linux** (`.AppImage` / `.tar.gz`) / **Windows** (`.zip`): Standalone builds bundling LÖVE. Download each platform's runtime under **Needs** (or set `onlr.linuxRuntime` / `onlr.appimageRuntime` in Settings). Under Linux **Settings**, pick **AppImage (.AppImage)** for a single runnable file (also downloads the 0.9 MB AppImage runtime under **Needs**) or **Archive (.tar.gz)**; both include a `.desktop` file and your project's **Name** and **Icon**. Windows builds embed your project **Icon**, **Name**, and **Game version** in the `.exe` (use an icon ≥ 256 px).
- **Android** (`.apk` / `.aab`): Built with `love-android` and Gradle. Under **Needs**, download `love-android`, point `onlr.jdk` (or `JAVA_HOME`) to **JDK 17** (later JDKs are unsupported by love-android Gradle), and install **Android Studio** with a writable SDK folder (`~/Android/Sdk`, `%LOCALAPPDATA%\Android\Sdk`) containing **API 34**, **NDK 25.2.9519653**, **Build-Tools 34**, and **Command-line Tools**.

  | System  | JDK 17                                          | Android Studio                               |
  | ------- | ----------------------------------------------- | -------------------------------------------- |
  | Arch    | `sudo pacman -S jdk17-openjdk`                  | `yay -S android-studio`                      |
  | Ubuntu  | `sudo apt install openjdk-17-jdk`               | `sudo snap install android-studio --classic` |
  | Windows | `winget install EclipseAdoptium.Temurin.17.JDK` | `winget install Google.AndroidStudio`        |
  | Other   | Eclipse Temurin 17 (`adoptium.net`)             | `developer.android.com/studio` or Flathub    |

  Set **Package id** (reverse domain like `com.yourname.coinrun`), pick **Build** (**Try on a phone (.apk)** debug build, **Google Play (.aab)**, or **Other stores (.apk)**), and create/select a keystore with **Make a key…** (back up your keystore and password outside the project—store updates require the same key).

Dotfiles (`.onlr/`), your script templates (`templates/`) and `AGENTS.md` are always excluded from exports; configure additional exclusions in `manifest.lua`'s `exclude` list (new projects pre-exclude `ONLR.md` notes and editor-only library stubs).

When an exported game stops at an error, LÖVE's error screen also names the node, so ask players for a picture of it:

- A script's error shows its file and line, then the component and the node: `(enemy on the node Bat 3)`.
- An ira-script's error shows the graph, the block and the node: `ira-scripts/door.lua: Set Property open (block s3tc00), on the node Lonely`. Open the graph and press `Ctrl+F` to find the block by its name.

If your `main.lua` sets its own `love.errorhandler`, call `onlr.errors.explain(message)` in it for the same text.

## 10. Keys

**Panel › std › Tool › Keys** shows every key, and changes them: click a key, then press the new one.

| Key                                       | Where                                          | Action                                                          |
| ----------------------------------------- | ---------------------------------------------- | --------------------------------------------------------------- |
| `Ctrl+Z`                                  | Everywhere                                     | Undo                                                            |
| `Ctrl+Y`, `Ctrl+Shift+Z`                  | Everywhere                                     | Redo                                                            |
| `Ctrl+S`                                  | Everywhere                                     | Save all modified files                                         |
| `Ctrl+K`                                  | Everywhere                                     | Open global search                                              |
| `Alt+W`, `1`–`8`                          | Everywhere                                     | Switch to Node, Script, Shader, Tile, States, Animation, UI, or Sound  |
| `F5`, `F6`                                | Everywhere                                     | Play / Play this node                                           |
| `F7`, `F8`, `Shift+F5`                    | Everywhere                                     | Pause / Step / Stop                                             |
| `W`, `E`, `R`, `T`                        | Node view, Transform                           | Move, Rotate, Scale, Shape tools                                |
| `F`                                       | Node view, Hierarchy                           | Frame selected nodes                                            |
| `F`                                       | Graph, States, Animation                       | Frame selected blocks or states / show the whole sheet or strip |
| `Ctrl+F`                                  | Graph                                          | Find a block of the graph                                       |
| `Escape`                                  | Graph                                          | Leave the function shown                                        |
| `Escape` (while dragging)                 | Node view, Inspector, Animation                | Put back what the drag changed                                  |
| `H`, `L`                                  | Node view, Hierarchy                           | Hide / Lock selected nodes in Node view                         |
| `Ctrl+D`                                  | Node view, Hierarchy, Graph, Animation         | Duplicate                                                       |
| `Delete`, `Backspace`                     | Node view, Hierarchy, Graph, States, Animation | Delete                                                          |
| `Delete`                                  | Files                                          | Delete selected files/folder                                    |
| `F2`                                      | Files, Hierarchy, States, Animation            | Rename                                                          |
| `Ctrl+A`                                  | Files                                          | Select all items in current folder                              |
| `Alt+Left`/`Right`, `MouseBack`/`Forward` | Files                                          | Folder history back/forward                                     |
| `Ctrl+C`, `Ctrl+V`                        | Node view, Hierarchy, Graph, Animation         | Copy / Paste                                                    |
| `Ctrl+A`                                  | Node view, Hierarchy, Graph, States, Animation | Select all                                                      |
| `Shift+A`                                 | Node view, Hierarchy                           | Select with children                                            |
| `Shift+A`                                 | Graph, States                                  | Add a block / a state                                           |
| `Ctrl+F`                                  | Hierarchy, Console                             | Filter/search                                                   |
| `Ctrl` (while dragging)                   | Node view                                      | Invert snap setting for this drag                               |
| `B`, `I`                                  | Tile's Node view                               | Brush / Pick tile tools                                         |
| `E`, `F`, `R`                             | Tile's Node view                               | Erase / Fill / Rectangle while painting                         |
| `X`, `Y`, `Z`                             | Node view, Tiles, Palette                      | Flip X / Flip Y / Rotate stamp 90°                              |
| `Space`                                   | Animation                                      | Play / Pause the picture                                        |
| `Left`, `Right`                           | Animation                                      | Choose the frame before / after                                 |

## Glossary

- **Anchor:** The component `onlr.anchor`, which keeps a node at a side of the screen or of the box that it is in.
- **Asset:** Project media file (image, sound, font).
- **Base:** Source node file inherited by an instance.
- **Build:** Standalone exported game bundled with LÖVE for a target OS.
- **Callback:** Function defined by your script and called by LÖVE or ONLR (`update`, `draw`, etc.).
- **Component:** Attachable behavior or visual module on a node.
- **Definition file:** Annotation file (`---@class`, `---@param`) used by LuaLS and the Inspector.
- **Editor:** ONLR workspace UI for authoring, testing, and exporting games.
- **Engine:** ONLR Lua runtime (`packages/onlr/`) embedded in each project.
- **Graph:** Node-and-wire visual script (`ira-script`) or shader (`ira-shader`).
- **Group:** Node component drawing or transforming an entire subtree (e.g. `onlr.camera.view`, `shadows.world`).
- **Inspector:** Panel editing properties of the active selection (node, file, or tileset).
- **Instance:** A node that follows another node file, its base, and can change its values.
- **Ira-script / Ira-shader:** Script or shader created in the Graph editor.
- **LÖVE:** Free 2D Lua game framework (11.5).
- **`.love` file:** Zipped LÖVE game archive runnable by any LÖVE 11.5 installation.
- **Manifest:** `manifest.lua` configuration file for a project or package.
- **Node:** An object of the node tree, with a transform, components, and children.
- **Node file:** `.lua` file storing a node subtree under `nodes/`.
- **OpenECS:** Modular C/Lua application shell powering ONLR's editor.
- **Package:** Bundled or user library under `packages/` with optional components and node files.
- **Part:** A ready node that a package gives, such as a button. The editor copies it into your node file, where it is yours to change.
- **Panel:** Dockable editor view or toolbar.
- **Project:** Game folder runnable by both LÖVE and ONLR.
- **Property:** Named value declared by a component with `onlr.property`.
- **Root:** Active level node file loaded below Top node.
- **Script:** Lua component file under `components/`.
- **Shader:** GLSL fragment shader applied to draws or subtrees.
- **State machine:** A component that keeps a node's state, such as `idle` or `chase`, and the events that change it.
- **Target:** Export output format (`.love`, Linux, Windows, Android).
- **Top node:** Persistent node file loaded above every root level.
- **Variant:** Node file whose root is an instance of another node file.
