# ONLR Guide

This guide explains how to make a game with ONLR. It is written for anyone making 2D games with LÖVE, whether you are new to it or already comfortable with LÖVE's Lua workflow.


**See also:**

- [DESIGN.md](https://github.com/omerfuyar/ONLR/blob/dev/docs/DESIGN.md) explains how each part works, and its sections are named here in brackets, such as (DESIGN 6.2).
- The rules that every part of ONLR keeps to, and what it leaves out, are in DESIGN 0.
- Words that this guide uses are explained in the glossary at its end.
- LÖVE's own functions are in [LÖVE's wiki](https://love2d.org/wiki/Main_Page). A script of ONLR calls them as any LÖVE game does.

---

## Contents

1. Starting
2. The editor
3. A first game
4. Scripts and graphs
5. Node files and instances
6. The camera, the window, shaders and text
7. Packages
8. Playing and fixing
9. Export
10. Keys

- Glossary

---

## 1. Starting

### 1.1 What ONLR is

ONLR is the visual editor [LÖVE](https://love2d.org) never had, without taking LÖVE away. Its name means "ONLR Not Love Runtime": LÖVE stays the runtime, ONLR never changes it, and a project stays a plain, git-friendly LÖVE folder of Lua scripts and plain Lua tables with zero lock-in. A game made with ONLR is a `.love` file that any LÖVE runs.

A LÖVE game is code: `love.load`, `love.update` and `love.draw`, and whatever they call. ONLR adds **nodes** and **components** to it.

- A **node** is a thing in the game, such as the player, a coin or the score. It has a place, an angle, a scale and a name, and it may hold other nodes, its children, which move, turn and scale with it.
- A **component** is what a node does or shows. A node that draws a picture has `onlr.sprite`; a node that the player moves has your script `player`. A node holds any number of components, one of each type, so one node is a whole player: its picture, its body and its script.
- A **node file** holds one node with all that is under it: a level, a menu, or a coin. The game runs one of them at a time, the **root**, and starts with the one that the project names. A node file can hold others as **instances**, such as a level that holds ten coins, each of which may change what it took from the coin (5).
- A **script** is a component type that you write: a Lua file in `components/`. It has the functions that LÖVE has, such as `update(dt)`, `draw()` and `keypressed(key)`, and LÖVE calls them for each node that has it. A script declares its properties, which the inspector shows and a node file keeps, and may call any function of LÖVE (4). An **ira-script** is a script made in the editor as a graph of blocks, and an **ira-shader** a shader made so (4.5).

What each part gives:

- **LÖVE** gives the window, drawing, sound, input, physics, files and the game's loop. ONLR brings no renderer, physics or sound of its own: LÖVE draws everything, in the editor too.
- **The engine**, a Lua library in each project, gives nodes and components, read from the project's files; the life of a component, from its load to its end; node files inside node files; a few components that almost every game uses, such as a sprite, a text, a shape and a camera; and the graphs' code.
- **The packages** wrap libraries that LÖVE games use, such as bump for collision or baton for input, as components (7). A script may also call a library itself, as its own documentation says.
- **The editor** is where you arrange nodes, give them components and set their values; play the game, in a window of its own, with what it prints and its errors in the console; and export it (2, 8, 9).
- **Your code** holds the game's logic. You write scripts in your own code editor: ONLR has none.

The game is still a LÖVE game: `love mygame` runs its folder without the editor, so it works in git, on another computer and with any tool for LÖVE games. ONLR opens only projects that it made, since another game has no nodes to edit.

The editor runs on Linux and Windows, and ONLR is made for LÖVE 11.5. A game exports as a `.love` file, which any LÖVE 11.5 runs, and as a build that runs with nothing installed, for Linux on x86_64, for Windows, and for Android (9).

### 1.2 Getting ONLR

Download the archive for your platform from the [releases](https://github.com/omerfuyar/ONLR/releases), unpack it anywhere, and run `ONLR`, or `ONLR.cmd` on Windows. Nothing is installed. The first time, the **Game** bar holds one button, **Download LÖVE 11.5**: ONLR needs LÖVE to play your game and to draw your nodes, and downloads it only when you click, once for every project and every version of ONLR. Until then, the node view says so. If you already have LÖVE 11.5, choose its program in the setting `onlr.love` (with its **…** button) instead. Its `GUIDE.md` is this guide as it was at that release: follow that one, since a release may lack what this guide shows.

To start ONLR from your system's launcher, as any program, run `ONLR --install` once; `ONLR --uninstall` removes it. Run it again after moving ONLR's folder, since the launcher's entry names it by its full path.

`ONLR gallery` opens the gallery: a project of rooms, each of which shows one thing that ONLR does. Play it, and open its node files to see how each room is made. Page Up and Page Down go from room to room.

To work on ONLR itself, or to run it from its repository, see [README.md](https://github.com/omerfuyar/ONLR/blob/dev/README.md).

ONLR starts as you closed it: with the project that was open, the panels where you put them, and the node files you had open. While no project is open, the **Start** panel lists the projects opened last, and every panel that shows a part of a project says **No project is open.**, with a **Start** button that shows it. `ONLR --fresh` runs as on a new computer instead: ONLR's own layout, no projects opened last and none of your settings, and it keeps nothing when it quits, not even an open project's layout.

Each project keeps its own layout, in its `.onlr/session.lua`. When you open another project, ONLR keeps the layout of the one you leave, and starts again in the other's, which takes about a second; a project opened for the first time keeps the layout you have. A new version of ONLR starts with its own layout, and asks once whether to keep your settings. **Window › Add to launcher** puts ONLR in your system's application menu; once it is there, the same entry says **Remove from launcher**, and takes it out.

### 1.3 A new project

While no project is open, the **Start** panel shows. **File › New project** shows it too, after closing the project that is open, and **Panel › onlr › Project › Start** shows it beside the open project, to make or open another.

1. Under **New project**, give the game its **Name**, and the **Location**, the folder that the project's folder goes in; the line under them shows the folder that **Create** makes, such as `~/Games/my-game/`, which must be empty.
2. Set the **Window**'s size, 1280 by 720 at first, which Project settings change later. A new project keeps small pictures sharp, with the `nearest` **Default filter**; for large, smooth pictures, set it to `linear` in Project settings.
3. Under **Packages**, packages are grouped into **Built-in (LÖVE)** (`audio`, `particles`, `physics`, ticked by default), **First-party** (unticked), and **User's** (when present in your ONLR user packages folder): tick any you want now, or add and remove packages later in the **Packages** panel (7). Each package adds to the exported game. A new project creates a `.gitignore` ignoring `.onlr/`, `out/`, and `packages/` and records ticked non-engine packages in `manifest.lua`, so opening a freshly cloned project offers to restore missing packages automatically.
4. Choose **Create**. The editor makes the project and opens it.

Under **Open**, **Open project…** opens one you have, and a click on one of the projects that you opened last opens it again; **File › Open recent** lists them too.

The project is a folder that LÖVE runs as it is (DESIGN 3.1):

``` text
mygame/
  main.lua          starts the engine; the game's own start goes in love.load
  conf.lua          gives LÖVE the project's settings
  manifest.lua      the project's settings
  components/       your scripts
  shared/           your Lua code that scripts share, such as a score
  nodes/            the node files; start.lua is the first one
  packages/         the engine, in onlr/, and the packages you add
```

Your pictures, sounds and fonts go in any folder you like, such as `images/`. Do not change `packages/onlr/`: it is the engine, and the editor replaces it when it updates the engine.

The editor has a workspace for each kind of editing, which the menu at the right of the title bar switches between, as do **Alt+W**, then **1** to **4**: **Scene**, where you place nodes, **Script**, where you make ira-scripts, **Shader**, where you make ira-shaders (4.5), and **Tile**, where you paint tiles beside a palette (2.2). A file opens in the workspace of its kind. Each has the Action bar, with Undo, Redo and Save, which act on the whole project, at the top of its right column, over the inspector.

### 1.4 The project's settings

The **Project settings** panel, under **Panel › onlr › Project › Project settings** in the title bar, shows `manifest.lua` (DESIGN 3.2) in sections that fold, **Game**, **Nodes**, **Window**, **Phone**, **Graphics**, **Logic** and **Editor**; a click on a section's heading folds it:

- **Name** is the window's title and the name of the exports.
- **Id** names the game to the system, such as `com.example.mygame`. LÖVE keeps the game's saved files in a folder of this name, so two games never share one. Change it before players have saved files, since a new Id starts them in an empty folder.
- **Game version** is your game's own version, such as `0.1.0`, which the Windows build's `.exe` shows in its properties (9).
- **Start node** is the node file that the game starts with. Type its path, press the button beside it for the system's dialog, or the target button for a list of your node files by folder.
- **Top node** is a node file that the game loads once and keeps for the whole game, above every level, such as music that plays on in every level. Most games start without one.
- **Window Size** (`width` × `height`) sets the window's size in pixels, with a proportional link button beside it (new projects start at 1280 by 720). **Resizable** lets the player resize the window, and **Fullscreen** fills the screen. **Window icon** (below the scaling notice) is a picture of the project that the window and the taskbar show, and the Windows build's `.exe` (9); with none, LÖVE's shows.
- **Default filter** is how pictures are scaled: `nearest` keeps pixel art sharp, and `linear` makes large, smooth pictures smooth.
- **Fixed rate** is how many times a second `fixedUpdate` runs (4.2).
- **Phone faces** is the side that the game holds on a phone (9): **Landscape**, the default, or **Portrait**, each turning with the phone between its two ways up, or **Follow the phone**, which turns to every side.
- **Microphone** is on for a game that records sound with `love.audio.getRecordingDevices`. A phone then asks the player to allow the microphone; leave it off otherwise, so a phone asks nothing (9).

Under **Editor** are the editor's settings of this project, which the game never sees: **Snap**, the **Grid** size, **X multiplier** and **Y multiplier** of the grid, which make a cell such as 32 by 16, **Turn step** in degrees and **Scale step** (2.1).

LÖVE draws a game at its own pixels from the window's top left. So a larger window, or a full screen, shows empty space around the game. **Scale to the window**, in the note inside **Window** before **Icon**, scales the game to the window instead (6.2).

## 2. The editor

The editor is made of panels. Each can be moved, put beside another, or put in tabs, by dragging its tab. The title bar's menus, **File**, **Edit**, **Game**, **Panel** and **Window**, hold what acts on the whole project. A panel that was closed opens again from **Panel**, which lists every panel under **onlr**, ONLR's, or **std**, OpenECS's own, and in each by what it is for: **Scene**, **Toolbars**, **Tiles**, **Graphs** and **Project** in **onlr**, and **Project**, **Tool**, **Debug** and **Layout** in **std**, such as **Panel › onlr › Tiles › Palette**; a • marks a panel open in this workspace. It gives the focus to one that is open in the workspace you are in, or opens one there. The menu **Edit** names the change that **Undo** takes back, such as **Undo: Move**. Type in a menu to search it. A bar, such as **Transform**, puts its controls on more lines when its panel is narrow, and stands as a column when you dock it at a side; when they do not all fit, a scrollbar shows at its right, and the wheel over the bar scrolls to the rest.

| Panel           | Where it starts                             | What it does                                                                                                                                                                                                                                                                                                                                                                                                                |
| --------------- | ------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Node hierarchy  | Left                                        | The tree of the node file that is open: choose nodes, rename them, drag them into other nodes.                                                                                                                                                                                                                                                                                                                              |
| Transform       | The bar over the node view, left            | The tool, as icons whose tooltips name them, its pivot, and Snap with the chosen tool's step (2.1).                                                                                                                                                                                                                                                                                                                         |
| Game            | The bar over the node view, right           | Play, Play this node, Pause, Step and Stop, as icons whose tooltips name them; the window size to play in, Turn and Touch; while the game plays, its frames a second.                                                                                                                                                                                                                                                       |
| Node view       | Middle                                      | The node file drawn as the game draws it: choose nodes, and move, turn and scale them.                                                                                                                                                                                                                                                                                                                                      |
| Inspector       | Right                                       | The chosen nodes' place and components, and their values, each component on a card of its own. A node's **Position**, **Rotation** and **Scale** (with a proportional link toggle) are rows of fields side by side, as are **Size** (`width` × `height`) rows on components and tilesets. A click on a component's heading, or on a section's, folds it; a group or a list, such as **Particle lifetime**, starts folded, and a click opens it. In a list, **×** at an item's end removes it, and **+** at the list's end adds one. |
| Project, Export | **Panel › onlr › Project** in the title bar | The project's settings (1.4), and export (9). Each opens as a tab beside the inspector, and closes with its tab.                                                                                                                                                                                                                                                                                                            |
| Viewer          | Under the inspector                         | The picture, sound or text of the file chosen in the files panel.                                                                                                                                                                                                                                                                                                                                                           |
| Action          | The bar over the inspector                  | Undo, Redo and Save, and how many changes there are.                                                                                                                                                                                                                                                                                                                                                                        |
| Files           | Bottom                                      | The project's files: a tree of the folders, and a grid of a folder's files, which a double click on a folder shows. Each shows as a picture of its kind: a node file as linked nodes, a script as code, a manifest as a gear, an image as itself. Select several with marquee drag, **Ctrl+Click**, **Shift+Click**, or **Ctrl+A**, move or delete them together, go back and forward with toolbar buttons, **Alt+Left/Right**, or mouse back/forward buttons, and drop external files into highlighted folders or the grid. **Folders** hides the tree. |
| Console         | A tab beside the files                      | What the game prints, its errors, and the editor's warnings. A click on an error's file opens it in your code editor; a message that names a setting has a link that opens it.                                                                                                                                                                                                                                              |
| Git             | A tab beside the files and the console      | Your project's version control: the files you changed, to commit; what a pull brings and a push sends; the history; the branches (2.3).                                                                                                                                                                                                                                                                                     |
| History         | A tab beside the inspector                  | Everything that you did, with the files that each change changed, which a click undoes or redoes to.                                                                                                                                                                                                                                                                                                                        |
| Search          | The box at the title bar's right, or Ctrl+K | Finds nodes, files, component types, your scripts' functions and the editor's commands. Before you type, it shows what you opened last. **Panel › onlr › Scene › Search** opens it as a panel that stays open.                                                                                                                                                                                                                             |

A tooltip names the keys of what it shows, dimmed after its text.

A few things to know:

- **Choosing** is shared. A node chosen in the node hierarchy is chosen in the node view and shown in the inspector, and the other way round.
- **Lists and trees** work alike everywhere: a click chooses, a double click or Return goes to it, and a tree's arrow, or Right and Left, opens or closes. A double click on a node in the node hierarchy frames it in the node view; on a folder in the files panel's tree it shows the folder in the grid; on a node file it opens it in the node view, and on a script in your code editor; on a console message it goes to the file and line that it names.
- **Numbers in the inspector** are dragged sideways, or typed and ended with Return, Tab or a click elsewhere; Escape drops what you typed. While you drag a number, or a slider beside it, the node view shows each value at once, for every chosen node, and when you let go it is one change, which one Ctrl+Z takes back; Escape before you let go puts the value back. A typed number waits for Return, so typing `300` never shows the node at 3 and 30 first. A number shows at most 3 digits after the point, at its field's right, and typing in it shows the whole number. While the game plays, a value changes the running game when you let go.
- **A value you changed** from its default shows its name in the accent and a round arrow after it: click the arrow to give it the default again. It works the same for a node's own fields, such as Position back to 0, 0, 0, and in the Project settings panel.
- **The lock** at the start of each row in the inspector keeps the inspector from changing that value: click it, and the value is dimmed until you click it again. It does not stop your scripts or the game, and it is the editor's, so the game never sees it.
- **The target button** beside a file, a node or a component lists what the property takes: the project's images for an image, the node file's nodes for a node. Type to search the list. **None** clears the value.
- **Open**, the button after the target, shows the kind of the file, as the files panel does, and opens it where it is edited: a node file in Scene, an ira-script in Script, an ira-shader in Shader, a script or a tileset in your code editor, an image, a sound or a font in the asset viewer. Hover it to read where. On a node or a component, it chooses that node. It is dimmed while the value is empty.
- **Hover a name** in the inspector to read what it is: a component's heading, and each property's name, show the description that its script's `---` comment gives.
- **A colour** is a swatch that fills its row: a click opens a picker, with the numbers and a field that takes a colour typed as `#ff8800`, or short, `f80`. With several nodes chosen whose colours differ, the swatch is empty, and a pick gives all of them the colour.
- **Every change can be undone** with Ctrl+Z, and choosing nodes is in the history too, so Ctrl+Z walks back through everything that you did, from any panel. Values typed one after another into the same field, within a second, are one change, so one Ctrl+Z takes them all back. Undoing past a save marks the file unsaved again. Undoing a change of a node file that no node view shows opens it, and not the other files that the change kept right, such as one that names its nodes. The history holds your last 1000 changes and choices, which `history.limit`, in the settings under **Panel › settings › Settings**, can raise. Making, renaming, moving and deleting files in the files panel are in the history too: Ctrl+Z brings a deleted file back while the editor runs, and the file also goes to the system's trash, which **Show trash** at the end of the files panel's right-click menu opens. In the files panel, **Delete** deletes the chosen file, after asking, and **F2** renames it. A drive that has no trash, such as some USB sticks, sends it to ONLR's own trash folder instead, which **Trash folder** under **fs** in the settings names.
- **Save** with Ctrl+S. Play saves first. A panel whose file has changes that are not saved shows a mark on its tab: a node view, a graph, **Project settings** for the manifest, and the **Tileset** bar for its tileset. Closing such a panel, or Reset layout, asks first: **Discard** takes the changes away, so the file is as it was when you last saved it.
- **If the editor ends without closing the project**, as at a crash or a power cut, your changes that were not saved are not lost: while a file has such changes, the editor keeps a copy of them every 20 seconds in the project's `.onlr/recovery/`. When you open the project again, it lists those files and asks: **Restore** brings the changes back, not saved, for you to look at and save with Ctrl+S; **Discard** deletes the copies. Saving, or closing the project, clears them.
- **Files changed outside the editor**, by your code editor or by git, are read again. When the editor holds changes of such a file that are not saved, or the file was deleted, it asks which to keep. Kept changes are written at the next save.
- **A right click** opens a menu wherever there is one: on a node, on empty space in the node view, on a component's heading in the inspector, and on a file. A component's menu opens its script with **Open script**, in your code editor; an ira-script's says **Open graph**, and opens its blocks in the Script workspace.
- **The editor's colours** are a theme, the setting `ecs.theme` in the editor's settings, under **Panel › std › Tool › Settings** in the title bar: ONLR's LÖVE2D themes `love` (dark, default) and `loveLight` (light), plus the system's dark or light, `dark`, `light`, two of high contrast, a deeper dark, and more. Errors and warnings show in the theme's own colours for them.

### 2.1 The node view's tools

The **Transform** bar, over the node view, chooses what a drag in the node view does. Each tool is an icon, whose tooltip names it, and has a key, as in Unity, which works in the node view and in the bar:

| Tool  | Key | A drag                                                                                                                                                                                                                                                                                         |
| ----- | --- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Move  | W   | Moves the chosen nodes. A drag on the red or green arrow moves them along that axis alone, with a line along it across the view, and so does holding Shift while you drag a chosen node or the middle square: the move keeps to the axis you went farther along first, until you let Shift go. |
| Turn  | E   | Turns them, by the pointer's angle around the ring.                                                                                                                                                                                                                                            |
| Scale | R   | Scales them, by the pointer's distance. A drag on a grip scales one axis alone.                                                                                                                                                                                                                |
| Shape | T   | Sizes the chosen node by its corners and edges: its shape, or, without one, its bounds, which scales it. Drags the points that a script marks (4.3).                                                                                                                                           |

- **Own place**, **Own middle** and **Selection** choose what the chosen nodes turn and scale around: each its own place, each the middle of its own picture, the default, or the middle of all of them together.
- **Snap**, the magnet, keeps every tool to its steps; it is lit while it is on, and a click turns it on or off. The number beside it, with its unit, px, ° or ×, is the step of the tool that is chosen: the grid's size in pixels for Move and Shape, the angle in degrees for Turn, 15 at first, and the scale's step for Scale, 0.1 at first, so a node scales to 1.1 and 1.2, not 1.137. While **Snap** is off, the number is dimmed, and turning **Snap** on lets you type in it; the steps are under **Editor** in the project settings too. Holding Ctrl while dragging turns snapping on or off for that drag.
- For a grid whose cells are not square, such as bricks of 32 by 16, set **Y multiplier** to 0.5 in the Project settings panel, under **Editor**. The node view draws the grid's lines where nodes land.
- The wheel zooms. A drag with the middle button, or with Alt held, moves the view. **F** fits the view to the chosen nodes, also when they were chosen in the node hierarchy, and so does a double click on a node there, or Return; the view glides there.
- A click chooses the node under the pointer, and Shift adds to the choice. A click on empty space chooses nothing. A drag from empty space chooses every node in the rectangle.
- **H** hides the chosen nodes in the node view, and **L** locks them, so a click there does not choose them, as a background that you do not want to move by mistake. Each row of the node hierarchy ends with an eye and a lock, which a click turns for that node alone: a closed eye or a shut lock shows the mark. The game still shows them.

The grey rectangle, named "Window", is the game's window: what is outside any camera shows on the screen where it is drawn there.

The **Overlays** bar, at the right of the Game bar, chooses what the node view you clicked last shows. Each icon is lit while it shows; click it to hide or show it in that view only:

| Icon    | Shows                                                                                                      |
| ------- | ---------------------------------------------------------------------------------------------------------- |
| Grid    | The grid's lines. Snap still keeps to the grid when they are hidden.                                       |
| Window  | The window's frame and its name, or the game's screen when the top node has a `push.screen`.               |
| Axes    | The tool's arrows, ring or grips, and the outlines of the chosen nodes.                                    |
| Target  | The marks that only the editor draws, such as a camera's frame, a light's reach or a shape's outline.      |
| Sparkle | The shaders on their nodes; hidden, the nodes draw plain.                                                  |
| Motion  | Animations, particles and moving shaders, which play while their node is chosen; hidden, they stand still. |

Hide the grid, the window, the axes and the marks to see the scene as the game will show it.

### 2.2 Tiles

A level's tiles are nodes: each layer of tiles, such as the ground, the walls or the treetops, is a node with an **onlr › grid**, drawn by its **Z** as every node is, so the player walks between the ground and the treetops by its own Z. Coins, doors and enemies are nodes of the level too, instances of their node files, which you place, choose and move in the node view as any node.

1. Make a tileset: in the **Tile** workspace (Alt+W, then 4), **New tileset** on the Tileset bar lets you choose an image from your project or browse for any image file on your computer (copying it into `images/`), then set the size of its tiles, its margin and spacing, and a name, and makes a file in `tilesets/`, such as `tilesets/forest.lua`, which the **Palette** and the **Inspector** show. Changing a tileset's tile size, margin or spacing in the Inspector keeps your painted tiles on existing grids aligned by each old tile's centre (and **Ctrl+Z** undoes both together). Its tiles are numbered from 1, from the picture's top left along its rows. Choose tiles in the palette, and give them properties in the Inspector below the tileset settings: **Add property** offers `collidable`, which makes a tile a wall for bodies and paths, and `cost`, what a step into it costs a path. A tile may play an `animation` of tiles, each with its seconds, which you write in the file:

   ``` lua
   return {
     format = 1,
     image = "images/forest.png",
     tileWidth = 16,
     tileHeight = 16,
     tiles = {
       { tile = 2, properties = { collidable = true } },
       { tile = 5, properties = { cost = 4 } },
     },
   }
   ```
2. Make a layer: **Add grid** in the node hierarchy's menu adds a node with an **onlr › grid** of the palette's tileset, or give a node one with **Add component**. Its **Tileset** names the file, **Columns** and **Rows** its size, and **Cells** its rows of tiles, from the top, each the tiles' numbers from the left with spaces between, 0 for none, such as `0 0 2 2 2`. A tile's size is the cell's. `12h` is the tile 12 flipped across, `v` flips it down and `d` along its diagonal, as Tiled does.
3. For walls that stop bodies, give the same node a **bump › body** (enable **Static** on tiles or non-moving walls that never move by script), or a **physics › body** whose **Type** is `static` and a **physics › collider**: each cell whose tile is `collidable` collides. With a `kinematic` body, moving the node moves its tiles as a platform.
4. A script reads and sets cells: `grid:get(column, row)`, `grid:set(column, row, tile)`, `grid:toTile(x, y)` for the cell at a place of the world, and `grid:getProperties(column, row)` for its tile's properties, where `grid` is `self.node.components.onlr.grid`. A wall that a script puts stops a body at once.

A map that you made in [Tiled](https://www.mapeditor.org) comes in with **File › Import map…**: a `.tmx`, a `.tmj` or one that Tiled exported as Lua. It becomes a node file in `nodes/`, which opens in Scene:

- each layer is a node, the first lowest: a layer of tiles a grid, and an object layer a node of its objects;
- an object whose custom property `node`, of the kind file, names a node file of your project, such as `nodes/coin.lua`, is an instance of it, and its other properties, named as `coin.worth`, set its components' values; other objects are nodes with a shape, a sprite or a text;
- its tilesets go into `tilesets/` with their tiles' properties and animations, and their pictures into `images/`; a name that would lead outside those folders, such as `../x`, has its `/` and `\` made `_`, so an import writes only inside your project.

What a node file cannot hold, such as a layer's parallax or a tile's collision shapes, is named in the console. Tiled's isometric and hexagonal maps, infinite maps and compressed layers do not come in, and the console says what to change in Tiled.

Paint a grid in the node view, in the **Scene** or the **Tile** workspace. When the **Tile** workspace shows, it chooses a grid for you, in the file you were editing or else the first file that has one, and its files panel shows `tilesets/`. Its node view's dropdown, at the view's top, follows the Scene or shows another file that has a grid:

1. Choose the grid's node, in the node view or the hierarchy. The palette shows its tileset.
2. Choose a tile in the palette, or drag over a rectangle of them: that is your stamp, and the **Brush** is chosen. **Shift** and a click choose the rectangle from the tile you clicked last, and **Ctrl** with a click or a drag adds tiles to the stamp or takes them out, as in a list. The inspector shows the stamp's tiles. **X** flips the stamp across, **Y** down, and **Z** turns it.
3. Click or drag on the grid to paint. **E** is **Erase**, **F** **Fill**, which fills the touching tiles alike, **R** **Rectangle**, which fills a rectangle that you drag, and **I** **Pick**, which takes a rectangle of the grid's tiles as the stamp; a right drag picks with every tool. Each drag is one change, which **Ctrl+Z** takes back.
4. **W** or **Escape** goes back to moving nodes. While you paint, E, R and F are the tile tools; else they turn, scale and frame, as before.

The gallery's Tile map room shows a level of grids.

### 2.3 Version control

The **Git** panel keeps every version of your project with git, as a list of commits, and shares them through a remote, such as a GitHub repository. It needs the git program: on Windows, Git for Windows, from gitforwindows.org; on Linux, your system's `git`. Without it, the panel says so.

1. Open the **Git** tab, beside **Files** and **Console**. In a project that is not in a repository yet, type your remote's URL if you have one, and click **Make a repository**. A project's `.gitignore` stays as it is.
2. **Changes** lists each file you changed since the last commit, ticked: **M** changed, **A** added, **D** deleted, **?** new. The files panel shows the same letter beside each file's icon, and a dot beside a folder that holds one. Untick a file to leave it out, type what changed in the field at the top, and click **Commit**. When files are not saved, it asks first: **Save and commit** saves them. A double click opens a file; **Discard** takes a file's changes back, after asking.
3. **Incoming**: **Fetch** asks the remote what is new. **To pull** lists the commits that others pushed, each with its files, and **Pull** brings them; **To push** lists yours, and **Push** sends them. git's own login, such as Git Credential Manager or an SSH key, answers the remote; the panel never asks for a password.
4. **History** lists the commits, newest first; click one to see its files.
5. **Branches**: type a name and click **New branch** to try something apart, with your changes; **Switch** goes to another branch, and asks first about changes that are not committed or saved, which go along.
6. When a pull or a switch finds that both sides changed the same lines, **Conflicts** lists the files: **Keep mine** or **Take theirs** chooses a side; or **Open** the file, mend it, and click **Mark resolved**. After a pull, **Commit** finishes it. **Abort** goes back to before.

The panel shows no differences inside a file yet. A conflict in a node file is resolved by keeping one side.

## 3. A first game

This makes a small game: a square that the arrow keys move, coins that it takes, and a score. It shows the parts that every game uses.

### 3.1 The player

1. Open `nodes/start.lua`: double click it in the files panel, or it is open already in a new project.
2. Right click empty space in the node view and choose **Add node here**. Rename it `Player`: press F2 in the node hierarchy, type the name and press Return.
3. In the inspector, press **Add component**, at the inspector's end. A menu opens with **My components**, your own scripts, **Engine**, ONLR's types, and **Packages**, each package's, in submenus by folder and package: `onlr.shape` is **Engine › shape**. Type `shape` while it is open, and it shows only the types that hold it, from every submenu; press Return to add the first, or click it. Escape clears what you typed, then closes the menu. Each type says, dimmed at its end, where it comes from: `script` for your own scripts, `ira-script` for your graphs, a package's name, or `engine`; its tooltip names its file. In the inspector, each component's heading shows the same as a picture before its name, the one its file has in the files panel: green code for your scripts, cyan code for your ira-scripts, a dimmed page of code for the engine's, and a folder with a box for a package's. Its kind is a rectangle of 32 by 32. Set its **Size** (`width` × `height`) to 24 and 24, and its **Origin** to 12 and 12, so the node's place is the square's middle.
4. Add `onlr.paint`. It draws the node's shape. Choose a colour.

A shape alone draws nothing in the game: it is the node's outline, which a paint draws, and which other components use too, such as a body of physics. So one value, the size, has one place, and everything that needs it reads it there.

### 3.2 The player's script

1. In the files panel, right click `components/` and choose **New**, **Script**, named `player`. The editor writes `components/player.lua` from a template. Double click it to open it in your code editor.
2. Write:

``` lua
local onlr = require("onlr")

---@class player : onlr.Component
local Player = {}

Player.speed = onlr.property.number(200, { description = "Pixels a second" })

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

3. Save the file. Choose the Player node, press **Add component**, and click **My components › player**, or type `player` and press Return. The inspector shows **Speed**, 200, which you can change for this node without touching the script.
4. Press **Play**, or F5. The game opens in its own window, and the arrow keys move the square. Close the window, or press **Stop**, to end it.

`self` is the component, and `self.node` is its node. `self.speed` is the value that the inspector shows. Every node with a `player` has a component of its own, with its own speed.

### 3.3 A coin

A coin is a node file of its own, so that the level can hold many of them, and a change to the coin changes every one.

1. Make a script `coin`:

``` lua
local onlr = require("onlr")
local score = require("shared.score")

---@class coin : onlr.Component
local Coin = {}

Coin.worth = onlr.property.integer(1, { min = 1 })
Coin.reach = onlr.property.number(24, { description = "How near the player takes it" })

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

2. Make `shared/score.lua`: right click `shared/` in the files panel and choose **New**, **File**. It is plain Lua, not a component, so every script that loads it shares the same score:

``` lua
local score = { coins = 0 }

function score.add(worth)
  score.coins = score.coins + worth
end

return score
```

3. In the files panel, right click `nodes/` and choose **New**, **Node**, named `coin`. It opens in a node view of its own.
4. Choose its first node, `Coin`, and give it `onlr.shape` with the kind **circle** and a radius of 8, `onlr.paint` in yellow, and `coin`.
5. Go back to `start.lua`'s node view, and drag `nodes/coin.lua` from the files panel into it, twice, at two places. While you drag, the coin shows half seen where it will land. Each is an **instance** of the coin: the coin's nodes, at its own place.

An instance shows in the accent colour in the node hierarchy. Its values are the coin's, unless you change them on the instance: set one instance's **Worth** to 5, and only that coin is worth 5. The inspector marks the value, and a click on the mark puts the coin's value back.

### 3.4 The score

1. Add a node `Score` to `start.lua`, near the window's top left, and give it `onlr.text`.
2. Make a script `hud`, and give it to Score:

``` lua
local score = require("shared.score")

---@class hud : onlr.Component
local Hud = {}

function Hud:update(dt)
  self.node.components.onlr.text.text = "Coins: " .. score.coins
end

return Hud
```

3. Play. The square takes the coins, and the score counts them.

`self.node.components.onlr.text` is the node's text component, by its type's name. So one component reads and changes another's values, as `text` here.

## 4. Scripts and graphs

### 4.1 A component type

A script is a Lua file in `components/` that returns a table (DESIGN 6.1). Its name is its path: `components/player.lua` is `player`, and `components/enemies/bat.lua` is `enemies.bat`. A folder with an `init.lua` is one type, whose other files are its own modules: `components/player/init.lua` is `player`.

Types never inherit from each other. What two types share goes in a module of `shared/` that both load, or in a component of its own that both find on the node. A node with a `health` and a `player` is a player that can be hurt; a node with a `health` and an `enemy` is an enemy that can be.

### 4.2 Functions

The engine calls the functions that a type has, all of them optional (DESIGN 6.3):

| Function                        | When                                                                                                                    |
| ------------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| `load()`                        | Once, when the node enters the game, with its values set. Make here what the component holds.                           |
| `start()`                       | Once, before its first `update`, when every other node has loaded. Find other nodes here.                               |
| `update(dt)`                    | Each frame, with the seconds since the last one.                                                                        |
| `fixedUpdate(dt)`               | At the project's fixed rate, with the same `dt` each time: what must behave the same at any frame rate.                 |
| `lateUpdate(dt)`                | Each frame, after every `update`: what follows another node.                                                            |
| `draw()`                        | Each frame. Draw at 0, 0 to draw at the node: its place, angle and scale are already applied.                           |
| LÖVE's callbacks                | `keypressed(key)`, `mousepressed(x, y, button)`, `resize(w, h)` and every other one, when LÖVE sends it.                |
| `enable()`, `disable()`         | When the component starts and stops running, such as when it, or its node, is turned off.                               |
| `nodePaused()`, `nodeResumed()` | When its node, or one above it, is paused with `node:setPaused` and resumed: hold what runs by itself, such as a sound. |
| `destroy()`                     | Once, when the node is destroyed or the level is replaced.                                                              |

Code outside the functions runs in the editor too, when it draws the node view. So a script does its work in its functions, and the top of the file only declares.

### 4.3 Properties

A property is a value that the inspector shows and that each node sets (DESIGN 6.2). Declare it with a function of `onlr.property`, and read it as `self.name`:

| Function                 | The inspector shows                         | The script gets                        |
| ------------------------ | ------------------------------------------- | -------------------------------------- |
| `bool`                   | A toggle                                    | `true` or `false`                      |
| `integer`, `number`      | A number, and a slider with `min` and `max` | A number                               |
| `string`                 | A text field                                | A text                                 |
| `choice`                 | One of its `choices`                        | The chosen text                        |
| `color`                  | A colour                                    | What `love.graphics.setColor` takes    |
| `image`, `sound`, `font` | A file of the project                       | The LÖVE image, source or font, loaded |
| `file`, `nodeFile`       | A file, or a node file                      | Its path                               |
| `node`                   | A node of the same node file                | The node                               |
| `component`              | A node of the same file with a type         | That node's component                  |
| `vector`                 | Two numbers                                 | A table with `x` and `y`               |
| `vector3`                | Three numbers                               | A table with `x`, `y` and `z`          |
| `curve`                  | A curve, shaped with the pointer            | Its points, and `:at(x)`               |
| `gradient`               | A bar of colours, a marker for each stop    | Its stops, and `:at(t)`, a colour      |
| `group`, `list`          | Properties together, or rows of one kind    | A table, or a list                     |

- A file is set by dragging it from the files panel onto the property, or with the property's button. The button's dialog opens at the file that the property holds, else in the folder for its kind, such as `images/`. A file from outside the project is copied into it first, since a LÖVE game reads only its own folder.
- A node is set by dragging it from the node hierarchy or the node view onto the property, or with **Pick** and a click on the node. Escape, in any of ONLR's panels, ends a pick without setting anything.
- A `---` comment above the type's `---@class` describes the type, and one above a property describes it: the inspector shows them as tooltips, and your code editor shows them too. `description` takes the place of the comment, `label` the name shown, `heading` starts a section that folds and holds the properties up to the next heading, and `when` shows it only while another property has a value, as `{ kind = "circle" }`.

  ``` lua
  ---Jumps when the player presses jump.
  ---@class jumper : onlr.Component
  local Jumper = {}

  ---How high a jump goes, in pixels.
  Jumper.height = onlr.property.number(96)
  ```

- A `curve` is shaped in the inspector, as in Unity and Godot: press the empty part to add a point and drag it, drag a point to move it, and double click a point, or press Delete, to take it away. Right click a point for the way to the next one: **Smooth**, **Straight**, or **Steps**, which holds the point's value until the next point; and for its slope: **Auto slope**, **Flat**, or **Delete** the point. A point that you pressed shows handles, a line along its slope: drag a handle's end to bend the curve there, past its points if you like, as an ease that overshoots and settles. `columns` sets how many parts the curve's grid cuts it into across, 4 when left out. The script reads its y at an x from 0 to 1 with `at`, and makes a curve of its own with `onlr.curve.new(points)`, as the gallery's `pulse` scales its node through each beat:

  ``` lua
  Pulse.size = onlr.property.curve({ { x = 0, y = 1 }, { x = 0.3, y = 1.6 }, { x = 1, y = 1 } }, { min = 0.5, max = 2 })

  function Pulse:update(dt)
    self.clock = ((self.clock or 0) + dt) % self.beat
    local scale = self.size:at(self.clock / self.beat)
    self.node.sclX, self.node.sclY = scale, scale
  end
  ```

  Some packages take a curve themselves: a `particles.emitter`'s **Size over time**, its particles' size over their life, from birth at the left to the end at the right, times **Size multiplier**, with its **Color over time**, a gradient whose alpha fades them (a script's `sizes`, `size` and `colors`); a `flux` tween's `ease`, `tweens:to(self.node, 1, { posX = 300 }):ease(self.swing)`, which moves along the curve; and an `audio.source` with **Falloff** `curve`, whose **Fade** is its volume from **Reference** at the left to **Max** at the right. LÖVE reads a particle's size and colour at eight even places of its life, the lines of **Size over time**'s grid, so a sharp step between two lines blends over a seventh of it. The gallery's rooms Particles, Tweens and Ira-shaders show them.

- A `gradient` is a ramp of colours, shaped in the inspector as in Unity and Godot: press the bar to add a stop in the colour shown there, drag a marker along it to move a stop, and drag a marker down off the bar, or press Delete, to take it away; a ramp keeps two. A press on a marker chooses its stop: the row under the bar shows its colour, which a click opens in the picker, and its place from 0 to 1. **Smooth** blends each colour into the next, **Steps** holds each until the next stop, as a toon shade's bands. The script reads the colour at a place from 0 to 1 with `at`, as a spark that cools over its life:

  ``` lua
  Spark.heat = onlr.property.gradient({
    { position = 0, color = { 1, 1, 0.6, 1 } },
    { position = 0.5, color = { 1, 0.4, 0, 1 } },
    { position = 1, color = { 0.3, 0, 0, 0 } },
  })

  function Spark:draw()
    love.graphics.setColor(self.heat:at(self.age / self.life))
  end
  ```
- `handles = true` on a `vector`, or a list of them, lets the Shape tool drag the points in the node view, as a patrol path's.
- `angle = true` on a `number` makes it an angle: the inspector shows and takes degrees, and the script gets radians, which LÖVE's functions take, as a node's `rot` is. `angle = { kind = "hinge" }` makes it an angle only while `kind` is `hinge`.

  ``` lua
  Turret.aim = onlr.property.number(math.pi / 2, { angle = true }) -- the inspector shows 90

  function Turret:draw()
    love.graphics.rotate(self.aim) -- radians
  end
  ```

### 4.4 Nodes and other components

| To                                           | Write                                                                        |
| -------------------------------------------- | ---------------------------------------------------------------------------- |
| Move this node                               | `self.node.posX = self.node.posX + 10`                                       |
| Turn this node                               | `self.node.rot = self.node.rot + math.rad(90)` (radians; the inspector shows degrees) |
| Read another component of the node           | `self.node.components.onlr.sprite`, `self.node.components.player`            |
| Find a node by its name                      | `onlr.tree.find("Player")`                                                   |
| Find a component by its type                 | `onlr.tree.findComponent("player")`, `onlr.tree.findAllComponents("enemy")`  |
| Make a node from a node file                 | `onlr.tree.spawn("nodes/coin.lua", x, y)`                                    |
| Destroy a node                               | `node:destroy()`; ask `node:isDestroyed()` before using a node that you kept |
| Go to another level                          | `onlr.tree.loadRoot("nodes/level2.lua")`                                     |
| Turn a node or a component off and on        | `node:setActive(false)`, `component:setEnabled(false)`                       |
| Pause a node and all under it                | `node:setPaused(true)`: it still draws, its sounds pause and its bodies hold |
| Call a function on every component of a node | `node:send("hit", 10)` calls `hit(10)` in each that has it                   |
| A point of the node in the world             | `node:toWorld(0, 0)`                                                         |

Nodes have no tags: a type is one. An empty script `enemy` on every enemy, and `onlr.tree.findAllComponents("enemy")` finds them all. As in plain LÖVE, `update(dt)` receives LÖVE's raw `dt` unclamped, so clamp it in your script (`dt = math.min(dt, 0.1)`) if a pause or window drag should not jump movement. The whole list is in DESIGN 7.2.

### 4.5 Graphs

A graph is a script or a shader made of blocks joined by wires, in place of code. An ira-script is a component type, as a script is; an ira-shader is a shader, as a GLSL file is, which `onlr.shader` takes (6.3). An ira-script and a script are both component types: a node holds either, and they read each other's properties.

1. In the files panel, **New**, then **Ira-Script** or **Ira-Shader**, and give it a name. It goes into `ira-scripts/` or `ira-shaders/`, or a package's own, when you chose New there, and opens in a graph panel in the **Script** or **Shader** workspace, which the editor shows. A double click on a graph opens it again; **Alt+W**, then **1**, goes back to the **Scene**.
2. A right click on the board opens the list of blocks, a menu with a submenu for each family, such as **Math** and **Flow**: click one, and it is added where you clicked. Type while it is open, such as `noise`, and it shows only what matches, from every submenu; Return adds the first. Shift+A over the board opens the same menu, and adds the block at the board's middle. Each block's title has its family's colour, such as green for maths.
3. Drag from a pin to a pin to wire them. A dot is a value, in its kind's colour: green for a number, red for a toggle, yellow for a vector, purple for a colour. A block such as **Add** works on any kind: its grey pins take the kind of the wires into it, so it adds numbers, or vectors. A pin that cannot take the wire does not light up.
4. Drop a wire on empty space, and the same menu opens with only the blocks that can take it, so typing searches only those; the one you choose is added where you dropped the wire, and wired. A wire from an input lists your properties first: **Get** one that fits, or **New image property**, say, which adds a property and its block at once, as an image or a gradient input needs.
5. An input without a wire shows a field: type its value there. Some say what they are without one, dimmed, such as a pattern's **uv**, "the drawn place".
6. A right click on a pin takes its wires off.
7. **Add property**, in the list at the left, adds a property, which the inspector will show on each component of the graph: give it a name, a kind and a default. Drag it onto the board for a block that gets it. Or right click the board and choose **New property**, then its kind: it adds the property and its block where you clicked. A **Get Property** block shows the property's default under its name, the same field as the list's, so you can change it in either place.

Choosing and moving are the node view's: a click chooses a block, Shift or Ctrl adds one, a drag on empty space chooses with a rectangle, and a drag moves the chosen blocks. The wheel zooms, the middle button moves the view, and F fits it to the chosen blocks. Delete or Backspace, Ctrl+C, Ctrl+V, Ctrl+D and Ctrl+A work on blocks, from the menu Edit too, but on the text while you type in a block's field, where Tab goes on to the next field and keeps what you typed; Ctrl+Z takes back any change, and Ctrl+S saves the graph.

An ira-script runs as a script does, by its events:

1. Add an event from the list's **Event** family, such as **Frame › Update** or **Keyboard › Key Pressed**: its red block starts a flow when the engine calls that function. Its submenus hold every function that the engine calls in a script, **Frame › Draw** too, and every callback of LÖVE's, under LÖVE's names, such as **Mouse › Mouse Pressed** and **Gamepad › Gamepad Pressed**. A graph holds one block of each event; for two jobs at one event, put a **Sequence** after it.
2. A white triangle is a flow pin. Drag from an event's **out** to the triangle at the top left of a flow block, such as **Branch** or **Print**, to say what runs next. A flow output leads on to one block.
3. Wire values into a flow block as into any block. A value that an event gives, such as Key Pressed's **key**, reaches only the blocks of its own flow; keep a value between events in a property. A block without flow pins, such as **Add** or **Get**, works out its value each time a flow block that needs it runs, so a **Get** after a **Set** reads the new value.
4. Some blocks show fields of their own, such as the part of the place that **Get Place** reads, or the name of a **Message**. A Message's **arguments** field, such as `other, nx, ny`, names what `node:send` passes it, each an output; a **Send**'s gives it an input for each. So a Message named `contact`, with `other`, is what bump's body calls on a hit (7).
5. Drag a property onto the board for a **Get Property** of it; hold **Alt** when you drop it for a **Set Property**. To reach another component of the node, as `self.node.components.door` in a script, add a **Get Component** from the **node** family and choose its type with its button, which opens the menu of Add component: wire its **component** into a Get or a Set, whose dropdown then lists that type's properties, or into one of the type's calls (step 9). A Get or a Set without that wire is its own component's, as `self`.
6. To wait, put a **Delay** in a flow: what its **done** leads on to runs after its **seconds**, such as a door that opens half a second after E. Pressed again while it waits, it does not start over. **Every**, among the events, starts a flow each so many seconds, as a light that blinks; a graph holds as many as you need. Both count the game's seconds on their node, so they wait while the node is paused or the component is off.
7. For a line of maths, add an **Expression** and type it in its field, such as `speed * dt * 2`: each name in it becomes an input, which a wire or its field gives, and `sin`, `floor`, `max` and the rest of Lua's `math` work without `math.`, with `pi`. On a vector it works on `x` and `y` alike. Change the text, and its inputs change with it.
8. For texts, the **text** family has blocks with Lua's patterns: Match's **pattern**, such as `room (%d+)`, gives an output for each capture in brackets, `capture1` and on, and **found**; **Find** gives the same and where the match is, **first** and **last**, looking from **init**; **For Each Match** runs its **do** once for each match in its **text**, with its captures, or the whole **match** when the pattern has none, and **index**, as For Each Child does; Replace gives the **text** with each match replaced by its **replacement**, where `%1` is the first capture, and the **count** replaced. Lua's manual says what a pattern holds: `%a` a letter, `%d` a digit, `+` one or more. The gallery's lamp reads its room from its title so.
9. To call a function, open **Calls** in the list, or type its name in the list: LÖVE's, under **LÖVE** and its module, such as **math › noise**, or **audio › Source › play** for a Source's own; the engine's, under **Engine**, such as **tree › find**, or **Component › setEnabled**; a package's, under **Packages**, such as **bump › body › move**, with its ira-scripts' Messages; and your own, under **My code**: each module in `shared/`, each script's functions in `components/`, and each ira-script's Messages, under `ira-scripts/`. A function of yours is listed when a `---` comment is just above it, with `---@param` and `---@return` lines, as a code editor reads them; one without stays a helper of its file. A call's inputs and outputs are its parameters and what it returns. A call that changes something, such as **play**, runs in a flow, as **Set** does, and its outputs reach the blocks after it; one that only reads or works out a value, such as **getPosition** or **noise**, has no flow pins, as **Add**. Mark a function of yours `---@pure` for that. A method takes its object by a wire: a Source's **play** a Source, from a property of a sound or another call, and **bump › body › move** a Get Component of `bump.body`.
10. A function of several forms, such as `love.math.random`, shows a **form** dropdown, `random(min, max)` and the others: its pins follow the form that you choose.
11. A call follows its function: change the function's parameters in your code editor and save, and its blocks take the new pins when the editor sees the file, and the console names each block that changed; Ctrl+Z takes it back. A block whose function is gone turns red, and keeps its wires until you replace it.
12. When a block or a wire is refused, the console says why, such as "an ira-script has one Update block".
13. Point at a block, or at an entry of the list, to see what it does. Right click a block for its menu: **Duplicate**, **Copy**, **Delete**, **Disconnect**, which takes every wire off it, and on a call **Go to Function**, which opens your function, or a package's, in your code editor at its line, and LÖVE's own on LÖVE's wiki.
14. Under the properties, **Needs** lists the components that the ira-script needs on its node, as a script's `needs`: **Add need** chooses one, and the inspector adds it with the ira-script.
15. Add the ira-script to a node as any component, with **Add Component** in the inspector, and give its properties their values there. Once a node holds it, opening the graph chooses that node: the inspector shows its values, and the Script workspace's node view shows and frames it.

Under the graph, the files panel shows `ira-scripts/`, locked there, in the **Shader** workspace `ira-shaders/`: opening a file elsewhere does not move it. The **Script** workspace has, at the graph's right, the inspector, and a node view over the **Game** bar, so you try what you wire, and a click on a node in the view shows its values beside the graph:

- At first the node view follows the **Scene**: it shows the node file that the Scene's node view shows, and **Play** plays the whole game.
- Click the bar at its top and choose a node file, such as a small test with only a door on it. It lists only the node files whose nodes have the ira-script that you are editing, also inside an instance: the view shows it, and **Play** plays that node file alone. Choose **Follow Scene** to go back.
- A node file that you open while the Script workspace shows, with a double click in the files panel or from the search, opens in the **Scene** workspace, which shows, as Unity opens a scene in its Scene view. The Script workspace stays as it was.
- An error in an ira-script turns its block red, and its message in the console has a link that opens the graph with the block chosen. The block stays red until you change the graph or play again.
- **Copy as Lua script**, under the properties, writes the graph as a script of your own in `components/`, named `<name>_generated.lua` at first. Do not give it the ira-script's own name: a script and an ira-script of one name stop the project loading, and the editor refuses it. You then change it in your code editor; the graph stays as it is.
- **Convert to script**, under it, replaces the ira-script with a script of the same name in `components/`, after asking: the nodes that use it use the script from then on, and the graph goes to your system's trash, where you can get it back.

An ira-shader shows what it does as you wire it, before you save:

- The **Preview** panel, at the graph's right in the **Shader** workspace, under the inspector, draws the shader on a checker. Its button below chooses an image of your project instead, **Checker** goes back, and its time controls are for a shader that moves: the pause button holds time still, Reset sets it back to 0, the seconds field goes to the time you type, and **loop** starts time again at 0 after its seconds, 10 at first, or never for 0. The blocks' pictures show the same time as the Preview.
- Each block shows a picture of its value, as wide as the block: a number in grey, from black at 0 to white at 1, a vector in red and green, and a colour as itself. A block whose value is the same for every pixel, such as **Time** or a property, starts folded, since its picture would be one colour; one that changes across the image, from **Drawn Pixel**, **UV** or **Screen**, starts unfolded. The eye at the end of its title, or **Fold Picture** in its right-click menu, hides or shows it.
- **Drawn Pixel** is the colour of the sprite's pixel being drawn, and **Tint** the colour that the game draws with: LÖVE gives them for each pixel, so nothing sets them. A value of yours is a property, which the inspector shows; a fixed one is the field of an input that no wire feeds.
- A graph that cannot be built keeps its last picture, dimmed, with the error under it, and the block that the error names turns red: point at it for the error.
- **Calls** holds your own GLSL functions, of each `.glsl` file in `shared/`, such as `shared/waves.glsl`: each function of `float` and `vec2` to `vec4` with a `//` comment just above it is a block whose output is **result**. The ira-shader holds the file once, so its functions call each other.
- **Copy as GLSL**, under the properties, writes the shader as a GLSL file of your own, which you then change in your code editor. The graph stays as it is.

## 5. Node files and instances

- **Save as node file**, in a node's right-click menu, moves the node and all under it into a node file of its own, and leaves an instance of it in its place. So a thing that you built in a level becomes one that every level can use. **Ctrl+Z** puts the node back and deletes the new file.
- **Drag a node** from the node hierarchy onto a folder in the files panel to do the same, with the file in that folder of `nodes/`. Drag one of several chosen nodes, and each of them gets a node file of its own, as one change that one Ctrl+Z takes back.
- **New variant**, in the menu of empty space in the node hierarchy, makes a node file that is an instance of the open one, such as a big coin made from the coin: it changes what it needs, and follows the coin in the rest.
- **Open base**, on an instance, opens the node file that it is an instance of.
- In the inspector, a value that the instance changes has a reset button after it, a round arrow: click it to put back the base's value.
- An instance changes values and adds components and children. It removes nothing: turn off what it does not want, with the node's **Active** or the component's **Enabled**.
- A script makes an instance with `onlr.tree.spawn`, as a gun makes a bullet. A `nodeFile` property with `preload = true` loads the node file with the level, so the first spawn does not wait for the disk.

## 6. The camera, the window, shaders and text

### 6.1 A camera

1. Put the level's nodes under one node, such as `World`, by dragging them onto it in the node hierarchy. A line between rows shows where a node will go before or after, and a box around a row shows it will go inside; a node never shows a place inside itself.
2. Give `World` the component `onlr.camera.view`. It shows the nodes under it, moved so that the middle of the window shows its point.
3. Give it `onlr.camera.follow` too, and drag the Player onto its **Target**. The camera follows the player, smoothly. A follow needs a view to move, so adding a follow to a node without one adds the view too. Each card says, in a dim line, what its type needs and what needs it, such as **Needs view** on the follow and **Needed by follow** on the view; a click on a name goes to that card. **Remove component** on the view is dimmed while the follow needs it, and its tooltip says so: remove the follow first. When a node lacks a type that one of its components needs, as when a script's `needs` grew after you added it, the name shows as **view (missing)** in the warning colour, with a line that says the game adds it when it loads: **Add** adds it to the node, so you can set it up.

What is not under the camera, such as the score, stays where it is on the screen. A script moves a camera through its component's `posX` and `posY` (`world.components.onlr.camera.view.posX`), not the node's own place. `onlr.camera.limits` keeps the camera inside the level's edges, and `onlr.camera.shake` shakes it when a script asks. A click's place in the level is `camera:toWorld(love.mouse.getPosition())` (DESIGN 10).

### 6.2 Scaling to the window

A game made for 640 by 360 shows at 640 by 360 pixels, whatever the window's size. To scale it to the window, press **Scale to the window** in the Project settings panel (**Panel › onlr › Project › Project settings**). The editor:

- copies ONLR's `push` package into the project, when it lacks it;
- makes `nodes/top.lua` the top node, when the project has none, and uses that file when it is there already;
- gives the top node a `push.screen` of the window's size, so the game keeps the size that it was made at, and is scaled from it, with bars where the window's shape differs.

Then turn on **Resizable** or **Fullscreen**. In `push.screen`, **Pixel perfect** scales by whole numbers only and **Canvas** draws the game into a picture of its own size first, as pixel art needs (DESIGN 11.10). **Size** says how big the game is: **fixed**, its **Width** by **Height**; **window**, the window's size divided by **Divide**, so 2 draws each pixel of the game as 2 by 2 and a larger window shows more; **expand**, at least Width by Height, and more on the longer side of the window, with no bars, as phones of many shapes need; **keepWidth** or **keepHeight**, that side, and the other as the window's shape gives. A camera under the screen takes the game's size by itself, so leave its **Width** and **Height** at 0. The node view's grey frame shows the screen at the game's size, in every node file, named "Screen". Because the current root (`startNode`) runs as the top node's last child, any persistent HUD placed in the top node draws over the level when given a positive **Z** (such as `100`).

The dropdown on the **Game** bar, **Manifest** at first, lists sizes. Choosing one plays the game in another size, such as a phone's, without changing the project, so you see how the game looks on a screen that it was not made on.

Beside it, two buttons try a phone's game, at the next Play, each lit while it is on: **Turn**, a phone with an arrow round it, plays with the window on its side, its width and height swapped, so a game whose **Phone faces** is **Follow the phone** shows both ways (1.4). **Touch**, a fingertip, plays with the mouse as one finger: a press, a drag and a release of the left button also call `touchpressed`, `touchmoved` and `touchreleased`, and the mouse's own events say `istouch`, as on a phone. One finger only, so try a pinch on a phone.

### 6.3 Shaders

A shader changes the colour of each pixel that is drawn: a flash when the player is hit, a level in gray, or water that ripples. ONLR takes shaders in LÖVE's own form, as `love.graphics.newShader` does.

1. Write a `.glsl` file in your code editor, in any folder, such as `effects/flash.glsl`. A double click on it in the files panel opens it there.

   ``` glsl
   extern number amount; // 0 to 1, default 0.5: how much of the colour
   extern vec4 tint;     // color, default 1 1 1 1

   vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
     vec4 c = Texel(tex, uv) * color;
     c.rgb = mix(c.rgb, tint.rgb, amount);
     return c;
   }
   ```

2. Give the node the component `onlr.shader`. Under **Passes**, press **+**, and drag the file onto the pass's **Shader**, or type its path. The node and all under it draw through it, in the node view as in the game.
3. The inspector shows a row for each of the file's values, its `extern`s, under the pass. Change them there: the node file keeps what you set, and the others start as the file says.
4. **Covers** says how the first pass shades. **draws** shades each thing that is drawn on its own, as a flash needs. **picture** draws the nodes into one picture first, and shades the picture, as a ripple over a whole level needs.

**Notes.** The comment at the end of a value's line tells the inspector what GLSL cannot:

| Write         | For                    | The inspector shows                                                                     |
| ------------- | ---------------------- | --------------------------------------------------------------------------------------- |
| `0 to 1`      | a number or an `int`   | a slider from 0 to 1                                                                    |
| `color`       | a `vec3` or a `vec4`   | a colour, which starts white                                                            |
| `default 0.5` | any value but an image | the value it starts with; for a vector, its numbers parted by spaces: `default 1 0 0 1` |
| `: some text` | any value              | the text, when the pointer rests on the value's name                                    |

Part the words with commas: `// 0 to 1, default 0.5: how much of the colour`. A comment without any of the words is the value's text, so a plain comment works as it always did. Without a note, a number starts at 0, and a vector at 0 in each part.

**Passes.** Add more passes to shade one after another. With **draws**, the first pass shades each sprite, and each later pass shades the whole picture that the one before made: a flash on each enemy, then the room in gray. With **picture**, every pass shades the picture.

**From a script.** A script sets a value of a pass by its name, and the shader gets it before it draws:

``` lua
self.node.components.onlr.shader.passes[1].values.amount = 1
```

An image's path among the values, such as `"images/noise.png"`, gives that image.

A shader's `extern number time` gets the seconds that the game has run, so a shader moves without a script; in the node view it moves while its node is chosen. A shader that does not compile stops the game with its file and its line, as an error of a script does, and the inspector shows the error above the values. One that a phone could not run works on your computer: the console and the inspector warn of it. The gallery's room Shaders shows a flash, a gray, and a banner that bends and grays in two passes.

**An ira-shader.** A shader made of blocks in the graph panel (4.5), in `ira-shaders/`, is used as a `.glsl` file is: drag it onto a pass's **Shader**. Its properties are its values in the inspector, with their defaults and ranges, and a script sets them by their names, as above; a **vector3** property is a `vec3`, three numbers, for a direction or a colour without its alpha; an **image** property's default is an image of the project, which its button in the list at the left chooses, as the inspector's does. Wire what LÖVE gives, from the **Input** blocks, **Image**, **UV**, **Color**, **Screen** and **Time**, through the maths, into the one **Output** block, whose colour is what the shader draws: Image times Color into Output draws as without a shader. **Split** takes a vector or a colour apart into its numbers, `x` to `w`, a colour's red being `x`, and **Combine** puts numbers together. **UV** goes from 0 to 1 across a sprite's image and across a shape's bounds alike, so a graph looks the same on both. **Equal** and **Less** give 1 or 0, so a **Multiply** by one keeps a colour only where it holds. **Sample Image** reads an image's colour at a place: without wires, the drawn sprite where it is drawn; wire a **UV** that maths moved into its **uv** for waves, shakes and outlines, and a **Get Property** of an `image` into its **image** to read another picture. An **Expression** holds a line of maths in GLSL, such as `sin(y * 10 - t * 4)`, whose names are its inputs and whose calls are GLSL's, such as `mix`, `step` and `fract`; write `mod(a, b)` and `pow(a, b)`, as GLSL has no `%` or `^`. A graph that cannot be built stops the game with its file and the block that is wrong, such as `ira-shaders/bands.lua: block c4k8wd: the graph has no property gone`. The gallery's room Ira-shaders shows moving bands on a sprite and a disc, which a click turns off and on, a ripple, and the patterns below.

**Patterns.** The **Pattern** family makes a pattern at each place of what is drawn, its **uv**, which is the drawn place when no wire gives one, so a block alone fills the sprite or the shape: **Noise**, smooth noise from 0 to 1, as clouds or smoke, whose **scale** is how many bumps across and whose **octaves**, 1 to 8, add finer bumps; **Value Noise**, blockier, as static; **Cells**, as stones or scales, the **distance** to each cell's middle and a number of each **cell**'s own; and **Checkers** of two colours. Add time to the **uv** to make one drift. A number becomes colours through a **Gradient**: wire it into its **value**, and shape its ramp on the block, as the inspector's (4.3). Without a **value**, a Gradient goes across its **shape**: **Linear** from left to right, **Radial** out from the middle, **Angle** around it. A property of the kind **gradient**, whose **Get Property** you wire into the block's **ramp**, gives each node its own ramp in the inspector; a shader's gradient holds up to eight stops, and a block's own ramp any number.

**Curves.** A **Curve** block, in the **Math** family, gives its curve's value at its **value**, from 0 to 1, as Godot's and Unity's curve blocks remap a number: shape the curve on the block, as the inspector's, with its smooth, straight and stepped ways and its handles, and set its range under it, **y from** and **to**, for values past 0 and 1. A vector or a colour goes through it number by number, as through **Add**. An ira-script has the same block, which reads its own curve or a curve property's. Without a **value**, it reads the drawn place's x, so the block alone shows its curve across. A noise through a Curve gets a harder or a softer edge; a curve into a Gradient's **value** moves where its colours fall. A property of the kind **curve**, whose **Get Property** you wire into the block's **curve**, gives each node its own curve in the inspector, as the gallery's two skies have, one smooth and one in steps; a shader's curve holds up to eight points, and a block's own any number. A GLSL file declares one as `extern vec4 fade[9]; // curve`.

### 6.4 Text and dialogue

`onlr.text` draws a text. Marks in square brackets colour and move parts of it, and write nothing: type them into the inspector's **Text**, as `The door is [color=#ff4040]locked[/color].`

| Mark                                 | Does                                                   |
| ------------------------------------ | ------------------------------------------------------ |
| `[color=#ff4040]...[/color]`         | Colours the letters.                                   |
| `[shake]...[/shake]`                 | The letters jitter, as if scared.                      |
| `[wave]...[/wave]`                   | The letters bob on a wave.                             |
| `[rainbow]...[/rainbow]`             | The letters' colours go round the rainbow.             |
| `[fade]...[/fade]`                   | Each letter fades in as it shows.                      |
| `[pause=0.5]`                        | Typing stops for half a second.                        |
| `[wait]`                             | Typing stops until your script moves it on.            |
| `[speed=2]...[/speed]`               | The letters type twice as fast; `0.5` is half as fast. |
| `[voice=sounds/king.wav]...[/voice]` | The letters type with that sound, for another speaker. |

A mark takes values by their names, each optional, such as `[wave amplitude=6 frequency=2]` for a bigger, quicker wave, or a main value after `=`: `[shake=3]` shakes 3 pixels. Marks inside marks add up. `[[` writes a `[`, and brackets that are no mark, such as `[1]`, show as they are. In the node view the text shows still, and its marks move while the node is chosen. DESIGN 10.1 lists every value.

**Dialogue.** Give the text's node `onlr.typing` too, and the text types itself, letter by letter: **Speed** is letters a second, **Sound** plays for each letter, every **Sound every** letters, at a **Pitch** between its min and max, so it does not drone. It reads no keys: your script moves it on, so any key, a gamepad's button or a touch does it.

1. Make a node `Line` with `onlr.text`, `onlr.typing`, and a script `talk`. Turn off its **Play on start**, as the script plays the lines.
2. Write `talk`:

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
  if key ~= "space" then
    return
  end
  if typing:isFinished() and self.line < #LINES then
    self.line = self.line + 1
    typing:play(LINES[self.line])
  else
    typing:advance()
  end
end

-- what onlr.typing tells the node
function Talk:waiting()
  print("Press Space")
end

return Talk
```

3. Play. The line types with its pause, stops at `[wait]` until Space, and Space while it types shows the rest at once.

`advance()` moves on past a `[wait]`, or shows the rest of the text up to the next one; `skip()` shows it all. The node is told `typed(letter)` for each letter, `waiting()` at a `[wait]` and `finished()` at the end, so a script there shows a hint or opens the next line. Setting the text's `text` yourself shows it at once. The gallery's room Text shows the marks and a dialogue box.

## 7. Packages

A package is a library of LÖVE's world with components for ONLR (DESIGN 11.2). ONLR ships these:

| Package        | For                                                                                   | Its components                         |
| -------------- | ------------------------------------------------------------------------------------- | -------------------------------------- |
| `anim8`        | Animations of a sprite sheet                                                          | `animation`                            |
| `astar`        | Pathfinding: the cheapest path through the tiles of grids, and walkers that follow it | `finder`, `mover`                      |
| `audio`        | LÖVE's sound, as sources and a listener on nodes, and a mixer of the volumes by kind  | `source`, `listener`, `mixer`          |
| `baton`        | Input actions: keys, mouse buttons and gamepads bound to a game's controls            | `input`                                |
| `binser`       | Saving the game: what the engine's `onlr.saved` keeps, in LÖVE's save folder          | none: `require("binser.save")`         |
| `bump`         | Collision of boxes, as a platformer needs                                             | `world`, `body`                        |
| `flux`         | Tweens: numbers that move to a value over time                                        | `tweens`                               |
| `moonshine`    | Screen effects: blur, glow, vignette, CRT and more                                    | `chain`, `effect`                      |
| `particles`    | LÖVE's particle systems                                                               | `emitter`                              |
| `physics`      | LÖVE's physics: bodies that fall, collide, bounce, turn and join                      | `world`, `body`, `collider`, `joint`   |
| `push`         | The game drawn at a fixed size and scaled to the window                               | `screen`                               |
| `shadows`      | Lights that cast shadows                                                              | `world`, `light`, `caster`             |
| `smiti18n`     | Translation: the game's texts in the player's language                                | `language`                             |
| `statemachine` | State machines: a node's states, and the events that move it between them             | `machine`                              |
| `suit`         | Buttons, labels, sliders and text fields inside the game                              | `button`, `label`, `slider` and others |
| `tick`         | Timers                                                                                | `timers`                               |

- **Panel › onlr › Project › Packages** lists packages grouped into **Built-in (LÖVE)**, **First-party**, and **User's** (when present). **Add** copies one into your project's `packages/`, such as `packages/bump/`, and records it in `manifest.packages`, and its components show in **Add component** at once, under **Packages** and its name: **Packages › bump › body** is `bump.body`. Choose a package to see what it is and what in your project uses it. If a project you open lists missing ONLR packages in `manifest.lua` (such as a fresh git clone where `packages/` is gitignored), the editor offers **Restore packages**. Adding `physics.body` attaches `physics.collider` automatically when the node lacks one (or warns in the Inspector with an **Add collider** button if removed), and clashing components on one node (such as `bump.body` and `physics.body`) display a warning notice.
- When ONLR has a newer version of one that your project holds, its row says so, such as `0.1.0 → 0.2.0`, with **Update**, which replaces the project's copy: changes that you made inside it are lost.
- Every package adds to the size of your exported game. **Remove** takes one away once nothing uses it: the panel lists what does. **Remove unused** takes away every package that nothing in your project uses.
- A package of your own, or someone else's, goes into `packages/` by hand; the panel lists it as the project's own.
- Each package has a sample in ONLR's repository, `samples/`, and a room in the gallery, which show it at work.
- A body of `bump` or `physics`, and a light or a caster of `shadows`, find their package's world, and add one to the level's root node when there is none. The top node loads before any level, so one of these in the top node file needs its world there too: put a `bump.world`, `physics.world` or `shadows.world` on the top node, or the game stops with an error that says so. The levels' bodies then collide in that world as well (DESIGN 11.3).
- With `shadows`, a level's node holds a `shadows.world`, which darkens all under it but where its lights reach; a node with a `shadows.light` is a lamp, and one with an `onlr.shape` and a `shadows.caster` casts shadows. A caster's **Transmission** is the light that passes through it: a cyan one is a pane of glass with a cyan shadow. A light's **Cookie** is a picture that it shines through, such as a window's frame, which **Cookie place** moves, turns and stretches. To keep a player's own body from darkening the torch that they carry, give the player's caster another **Group**, such as 2, and list 2 in the torch's **Ignores**. On a phone, set the world's **Quality** to `low`: its shadows cost a quarter as much, with softer edges. The gallery's room 15 shows each.
- To save the game, add the `binser` package, then give each node that a save should keep an **onlr › saved** component:
  1. **Place** keeps where the node is, **On or off** whether it is on, and **Exists** that it is still there: a coin with **Exists** that the player took stays taken when the save is read. A node that a script spawned is spawned again, where it was, when it has **Exists**.
  2. **Properties** lists what of its components the save keeps: **+** adds a row, whose dropdown offers the properties of the node's components, such as `player.coins`. Numbers, texts, colours, vectors and paths can be saved; images, nodes and curves cannot. What a script keeps in `self` without a property is not saved, so make it a property.
  3. A script saves with `require("binser.save").write("slot1")`, and reads it back with `read("slot1")`, which returns false when there is no such save. Reading loads the saved level, and sets the saved values before its scripts' `start`. The top node's saved nodes, such as the settings, are kept too. The gallery's room 21 shows it: S saves, L loads.
- To translate the game, add the `smiti18n` package:
  1. Make a folder `languages/` with a file for each language, named by it, such as `languages/en.lua` and `languages/de.lua`. Each returns its texts by ids: `return { de = { menu = { start = "Starten" } } }`.
  2. Give the top node a **smiti18n › language** component. **Language** is the one that the game shows, chosen from the files of `languages/`, such as `de`, and **Fallback** the one whose text shows where it has none.
  3. In a text's **Text**, and a SUIT button's or label's, write an id, such as `menu.start`. The game shows its text in the language; the editor shows the id, and the field's tooltip says so. An id that no language knows shows as it is.
  4. A script changes the language with `onlr.tree.findComponent("smiti18n.language").language = "tr"`, and every text follows. A script's own text is `onlr.translate("hud.score", { score = 5 })`, for a text `"Score: %{score}"`; a property of a script declared with `{ translate = true }` is translated as a text's is. The gallery's Translation room shows it.
- For a node that goes through states, such as a guard that is idle, chases and is hurt, add the `statemachine` package and give the node a **statemachine › machine**. Set its **Initial** state, and list its **Events**: each a **Name**, the states it is fired **From**, such as `idle, patrol`, or `*` for any, and the state it goes **To**. A script fires one with `self.node.components.statemachine.machine:fire("see")`, which does nothing from a state that the event does not name, and the node's scripts get `stateChanged(event, from, to)`, where they change what the state shows, such as an animation. The gallery's State machines room shows a guard.
- For a walker that finds its way round walls, add the `astar` package:
  1. Make the level's tiles as grids (2.2): a level's node, with a node under it for each layer, such as Ground and Walls. What a tile is, its properties in its tileset say: give the wall's tile `collidable`, true, the swamp's tile `cost`, 4, and the road's `cost`, 0.5. A tile without `cost` costs 1, and a cell without a tile is open.
  2. Give the level's node an **astar › finder**. It reads every grid under it, or those that **Grids** names, which lie on one another with cells of one size. A collidable tile of any of them blocks the way; the cost is that of the top one, by Z, that names one. **Diagonal** lets a path step to the cells at the corners. While the node is chosen, the node view marks the blocked cells red and writes the costs that are not 1 on their cells.
  3. Give the walker an **astar › mover**, with its **Speed**. A script sends it with `self.node.components.astar.mover:moveTo(x, y)`, a place in the world, which returns false when no way leads there; the walker goes round the walls, round a swamp unless going round costs more, along the road, and its scripts get `arrived()` at the end.
  4. A script puts a wall with `walls:set(column, row, 2)`, where `walls` is the Walls node's `components.onlr.grid` and 2 the wall's tile, or 0 for none. The next path goes round it, and a body of the grid's node stops at it at once. The gallery's Paths room shows it: a click walks the ball, and a right click puts or takes a wall.
- A package may ship graphs beside its scripts: `packages/<name>/ira-scripts/door.lua` is the component **Packages › <name> › door**, and `packages/<name>/ira-shaders/` holds ira-shaders, which a pass names by their paths. The files panel shows them as the project's graphs, and a package's scripts as its scripts; a double click opens one in a graph panel, and **New**, **Ira-Script** on the package's `ira-scripts/` makes one there.
- A package's library is loaded by its own name, as its author documents it: `require("bump")`. ONLR renames nothing, so the library's own documentation holds.
- Any other library works as in any LÖVE game: copy it into `packages/` and `require` it.

## 8. Playing and fixing

- **Play**, F5, saves the project and runs the game from its start node. **Play this node**, F6, runs the node file that is open instead, so a level is tried without playing up to it.
- **Pause**, F7, stops the game where it is, and **Step**, F8, runs one frame of it. **Stop** is Shift+F5.
- While the game plays, the editor turns brown, and the node hierarchy, the inspector and the node view show the running game: click a node in the node view, or choose it in the hierarchy, to see its values as they change, and change one to try it, or drag it with the move, turn or scale tool. The hierarchy's **Node file** shows the node file again. What you change there is gone at Stop, so a value that you like is set again in the node file.
- The **Game** bar shows the game's frames a second, and how long a frame spends in `update` and in `draw`.
- The console shows what the game prints with `print`. An error names its file and line, which a click opens in your code editor, the node and the component that raised it, and often a hint of what it means. The game stops at the error, and the panels show the nodes as the error left them, until Stop.
- The node view runs your scripts' `drawEditor`, `drawMarks` and `bounds` if they have them: `drawEditor` draws how the component looks there, and `drawMarks` what only the editor shows, such as a path, which the node view's **Marks** icon hides (DESIGN 6.5). `bounds` gives the node's outline, by which you click it, and the node view draws only the nodes whose outlines are in it, so a large level stays quick. So draw inside your bounds in `drawEditor`: what you draw past them may not show while the node's outline is out of the view, unless the node is chosen. A script with no `bounds` always draws.
- Each entry of the console names where it comes from: **game**, **preview**, **export**, **onlr** for the editor itself, or **ecs** and OpenECS's plugins for their own lines. The checkboxes under the search hide a source's entries, or show them again, so you read the game's prints apart from the editor's warnings; each console tab keeps its own.
- **Show**, beside the search, chooses the lowest level that shows: Error, Warning, Info, which shows what the game prints, or Debug, which adds OpenECS's debug lines; each shows its level and those above it. Each choice says how many entries it shows.
- The newest entry is at the top of the console. **Sort**, beside **Show**, orders them the oldest first, by level, the errors first, or by where they come from. While you read further down, new entries do not move what you read; back at the top, you see them come. Each console tab keeps its own order, and the setting `console.sort` is the one a new console starts with.
- Play clears the console first. To keep what earlier games printed, turn off `onlr.clearOnPlay` in the editor's settings.
- The console's code editor is a setting, `console.editor`, in the editor's settings.

## 9. Export

The **Export** panel, under **Panel › onlr › Project** in the title bar, writes the game into a folder that you name first, such as `out`. A name that starts at no root is a folder in the project, which every export leaves out of itself. The project's own folder is refused, since each export would then hold the ones before it.

Below the folder, **Target** chooses where you export to, and the panel shows only that target: what it needs, its own settings, and one **Export for** button. The project remembers your choice.

- **.love file**: one file, which any LÖVE 11.5 runs. It needs nothing.
- **Linux** and **Windows**: the game with LÖVE inside, in a `.tar.gz` or a `.zip`, which runs with nothing installed. Each needs LÖVE's runtime for its system, which the section **Needs** lists: done, with where it is below, or missing, in red. ONLR downloads nothing by itself: click **Download** at its right, once, and ONLR keeps the runtime for every project and every version of ONLR. On Linux, the LÖVE that the Game bar downloaded is the Linux runtime too. On Windows, ONLR cannot download the Linux runtime, since only Linux unpacks LÖVE's AppImage: choose a folder that holds it, unpacked on Linux with `--appimage-extract`, in the setting `onlr.linuxRuntime`, which the link under Needs opens. An export whose runtime is missing says so, and writes nothing. Each build leaves only its archive, which holds the game, and no `.love` file beside it.

The Windows build's `.exe` shows your game's icon, the **Window icon** of the project's settings (1.4), and its details: the game's name and its version, which Windows shows in the file's properties. With no window's icon, it keeps LÖVE's. Give the icon at 256 pixels or more, since Windows shows it up to that size, and stretches a smaller one.

- **Android**: a `.apk` or an `.aab`, as **Build** chooses (below). It leaves only that file, which holds the game: **.love file** exports a `.love` file on its own. ONLR builds it as LÖVE's own Android games are built, with love-android, LÖVE's Android project, and its Gradle. So it needs, under **Needs**:
  - **love-android 11.5a**: click **Download**, once, about 27 MB.
  - **JDK 17**, Java's kit, exactly 17, such as Eclipse Temurin 17: love-android's Gradle runs on no later one. ONLR finds it in the usual places, or name its folder in the setting `onlr.jdk`.
  - **Android SDK**: install Android Studio and open it once, which installs the SDK in `~/Android/Sdk`, or `%LOCALAPPDATA%\Android\Sdk` on Windows. ONLR finds it there, in `ANDROID_SDK_ROOT`, or in the setting `onlr.androidSdk`. Keep the SDK in a folder you can write to: a system package's SDK, such as the AUR's `android-sdk` in `/opt/android-sdk`, is old and owned by root, and Android Studio's SDK Manager then says the SDK is missing, out of date or corrupted. Remove that package, which also sets `ANDROID_HOME`, log in again, and choose `~/Android/Sdk` in Android Studio's **Settings → Languages & Frameworks → Android SDK**.
  - **NDK 25.2.9519653** and **API 34**: in Android Studio's SDK Manager, under **SDK Platforms**, tick **Android 14.0 (API 34)**, which love-android builds against. Under **SDK Tools**, tick **Show Package Details**, then **NDK (Side by side) 25.2.9519653**, **Android SDK Build-Tools 34**, and **Android SDK Command-line Tools (latest)**, and **Apply**.

  The tools come from your system's packages, or from their sites:

  | System    | JDK 17                                          | Android Studio                                                                           |
  | --------- | ----------------------------------------------- | ---------------------------------------------------------------------------------------- |
  | Arch      | `sudo pacman -S jdk17-openjdk`                  | `yay -S android-studio` (not `android-sdk`)                                              |
  | Ubuntu    | `sudo apt install openjdk-17-jdk`               | `sudo snap install android-studio --classic`                                             |
  | Windows   | `winget install EclipseAdoptium.Temurin.17.JDK` | `winget install Google.AndroidStudio`                                                    |
  | Any other | Eclipse Temurin 17, from adoptium.net           | from developer.android.com/studio, or `flatpak install flathub com.google.AndroidStudio` |

  Under **Settings**, the **Package id** names the app on a phone and on Google Play, such as `com.yourname.coinrun`. It starts as the game's **Id** (1.4) when that has two parts or more between dots, such as `com.yourname.coinrun`, and ONLR keeps it in the manifest once you export; a plain Id, such as `coinrun`, leaves it empty, and **Needs** asks you to type one. Keep `com.example` only for trying: give your own before Google Play, since the id never changes once the game is there. The version that a phone compares is the **Game version** (1.4), as a number: `1.2.3` is 10203. The phone's icon is the **Window icon**, and the side the game holds is **Phone faces** (1.4).

  **Build** chooses what the export makes:
  - **Try on a phone (.apk)**: an `.apk` signed with Android's debug key, named as the game with `-android.apk`. Copy it to your phone and open it there to install it; the phone may ask you to allow installing from that app first.
  - **Google Play (.aab)**: an `.aab`, named with `-android.aab`, which you upload in Google Play's console.
  - **Other stores (.apk)**: an `.apk` named with `-android-release.apk`, for itch.io and other stores, or to hand out.

  The last two are signed with your own **Key**, a file that proves the game is yours. A store takes an update of a game only when it is signed with the same key, so keep the key and its password safe, with a copy of both, outside the project. To make one, once for all your games:
  1. Choose **Google Play** or **Other stores** under **Build**, then click **Make a key…**.
  2. Type your name or your studio's, which the key shows, and a password of 6 characters or more, twice. Click **Make…**.
  3. Choose where the key file goes, such as `upload.jks` in your documents, not in the project. **Key** shows it.

  A key you have is chosen with the folder button in the **Key** row. Each export asks for the key's password, and ONLR keeps it nowhere. Google Play can reset a lost key, its upload key, from its console; other stores cannot.

  When **Microphone** is on in the project's settings (1.4), the build asks the player to allow the microphone.

  The first build takes several minutes, since Gradle downloads what it needs. The Export panel shows its step, the time it has taken and Gradle's last task, and **Cancel** stops Gradle; until the export ends, the panel's other controls wait, so you cannot start another one. A shader that a phone cannot run, since a phone's GPU reads GLSL ES, stops the export, and the console names its file and its line.

Files whose names start with a dot, such as `.onlr/`, stay out, and so do the patterns of the manifest's `exclude`, such as `notes/` for a folder and all in it, `*.psd` for the files of the project's folder that end so, or `**/*.psd` for those of every folder. Every other file goes in, since a script may name a file in a text. A new project's `exclude` already lists ONLR's files that a game never reads, each package's `ONLR.md` and the definitions that only a code editor reads, such as `packages/bump/bump.lua`; take a line out to ship that file.

## 10. Keys

| Key                  | Where                                  | Does                                             |
| -------------------- | -------------------------------------- | ------------------------------------------------ |
| Ctrl+Z               | Everywhere                             | Undo                                             |
| Ctrl+Y, Ctrl+Shift+Z | Everywhere                             | Redo                                             |
| Ctrl+S               | Everywhere                             | Save                                             |
| Ctrl+K               | Everywhere                             | Search                                           |
| Alt+W, then 1 to 4   | Everywhere                             | Show the Scene, Script, Shader or Tile workspace |
| F5, F6               | Everywhere                             | Play, Play this node                             |
| F7, F8, Shift+F5     | Everywhere                             | Pause, Step, Stop                                |
| W, E, R, T           | Node view, Transform                   | Move, Turn, Scale and Shape tools                |
| F                    | Node view, node hierarchy              | Fit the node view to the chosen nodes            |
| F                    | Graph panel                            | Fit the view to the chosen blocks                |
| H, L                 | Node view, node hierarchy              | Hide, lock the chosen nodes in the node view     |
| Ctrl+D               | Node view, node hierarchy, graph panel | Duplicate                                        |
| Delete, Backspace    | Node view, node hierarchy, graph panel | Delete                                           |
| Delete               | Files                                  | Delete the chosen files or folder, after asking  |
| F2                   | Files                                  | Rename the chosen file or folder                 |
| Ctrl+A               | Files                                  | Select every item in the shown folder            |
| Alt+Left/Right, MouseBack/Forward | Files                      | Go back or forward in folder history             |
| Ctrl+C, Ctrl+V       | Node view, graph panel                 | Copy, paste nodes or blocks                      |
| Ctrl+A               | Node view, node hierarchy, graph panel | Choose every node or block                       |
| Shift+A              | Node view, node hierarchy              | Choose the chosen nodes' children too            |
| F2                   | Node hierarchy                         | Rename                                           |
| Ctrl+F               | Node hierarchy, console                | Search                                           |
| Ctrl, in a drag      | Node view                              | Snap or not, for that drag                       |
| B, I                 | Node view, Tiles                       | The Brush and Pick tile tools                    |
| E, F, R              | Node view, Tiles                       | Erase, Fill and Rectangle, while painting        |
| X, Y, Z              | Node view, Tiles, Palette              | Flip the stamp across, down, and turn it         |
| Delete, Backspace    | Layers                                 | Remove the chosen layer                          |

## Glossary

**Asset.** A file of a project that a game shows or plays, such as an image, a sound or a font.

**Base.** The node file that an instance is made from.

**Build.** A game with LÖVE inside, for one platform.

**Callback.** A function that a game defines and LÖVE calls, such as `love.update`.

**Component.** A part of a node that gives it what it shows or does, with its own properties.

**Definition file.** A file that tells a code editor the fields of a table or the parameters of a function.

**Editor.** The half of ONLR in which you arrange nodes, run the game and export it.

**Engine.** The half of ONLR that runs inside the game: a Lua library that adds nodes and components to LÖVE.

**Graph.** Blocks joined by wires, made in the editor, from which the engine builds a script or a shader.

**Group.** A node that draws with all under it as one, through one of its components, such as a camera.

**Inspector.** The panel that shows and changes the properties of the chosen node's components.

**Instance.** A node that was made from another node file.

**Ira-script.** A script made as a graph.

**Ira-shader.** A shader made as a graph.

**LÖVE.** A free framework that runs 2D games written in Lua.

**`.love` file.** An archive of a game's files, which LÖVE runs.

**Manifest.** A data file that describes the folder it is in: the project's, which describes the whole game, and one for the engine and for each package.

**Node.** A thing of a game, with a name, a place, components and children.

**Node file.** A file that holds one node with all that is under it, such as a level or a coin.

**OpenECS.** The program that gives the editor its windows, panels and plugins.

**Package.** A library as ONLR includes it: the library, its licence, its components, which show it in the inspector, and its node files.

**Panel.** A rectangular area of the editor's window.

**Project.** The folder of a game made with ONLR.

**Property.** A named value of a component, of one kind, which the inspector shows and a node file keeps.

**Root.** The node that the game runs under the top node, with all that is under it, until a script loads another.

**Script.** A Lua file, written by you, that returns a component.

**Shader.** A small program that the graphics card runs for each pixel that LÖVE draws, to change its colour.

**Target.** What an export makes: a `.love` file, or a build for one platform.

**Top node.** The node that the game loads once and keeps, above every root.

**Variant.** A node file that is an instance of another node file.
