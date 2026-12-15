# ONLR Technical Design

This document explains how ONLR is built: its parts, the project's files, the engine, the link between editor and game, and export. What ONLR is, and how a user works with it, is in [GUIDE.md](GUIDE.md), whose words this document uses; section 0 holds the rules that every part keeps to.

**How to read it:**

- Everything here is decided. Open questions and pending work are in [TODO.md](TODO.md).
- Code samples are only illustrations of a file or an interface.
- Samples that need a library use bump, a library for collision. It stands for any library: this document chooses none.
- Technical terms are explained in the glossary at the end.
- "OpenECS DESIGN" names [OpenECS's DESIGN.md](https://github.com/omerfuyar/OpenECS/blob/dev/DESIGN.md), and "OpenECS-std DESIGN" [OpenECS-std's](https://github.com/omerfuyar/OpenECS-std/blob/dev/DESIGN.md). OpenECS changes often, so this document links to them and repeats nothing of theirs. Only the editor depends on OpenECS: section 13, and what sections 1, 2.2, 12.4 and 16 say of the editor.

---

## Contents

0. Rules
1. Conventions
2. Parts
3. Projects
4. Data files
5. Nodes
6. Components
7. The engine's functions
8. The loop
9. Instances
10. The engine's components
11. Libraries
12. The runner and the link
13. The editor
14. Export
15. LÖVE
16. Tests
17. Versions and releases

- Glossary

---

## 0. Rules

ONLR is the visual editor LÖVE never had, without taking LÖVE away: a project stays a plain, git-friendly LÖVE folder of Lua scripts and plain Lua tables with zero lock-in. What follows are the rules every part keeps to — the engine, the editor, the packages and what users are given. A design that breaks one of them is changed, not the rule. When a better design is found, it replaces the old one cleanly without keeping compatibility baggage. The rules that a library keeps to become a package are in 11.2.

### 0.1 Principles

1. **LÖVE is unchanged.** ONLR uses LÖVE's own executables, and a game needs nothing else to run. ONLR ships no changed LÖVE.
2. **A project is a LÖVE game.** LÖVE runs the folder without the editor (3.1).
3. **LÖVE stays in reach.** A script uses LÖVE's names and may call all of LÖVE (6.3).
4. **Data, not generated code.** The editor writes data, and a fixed engine reads it. The only code in a project is the user's, the engine's and that of its libraries. A graph is data too: the engine builds its code in memory, and no file of it is written (6.8).
5. **One renderer.** LÖVE draws everything the user sees of a game, in the editor too (12.3).
6. **The engine's components are written as the user's are.** They use only what a script can use (2.1).
7. **Parts stand alone.** The engine knows no library and nothing of the editor, and a library does not know the engine. The editor knows a game by its files and by what LÖVE tells it (12.5).
8. **Files are Lua tables.** Every data file of ONLR is a Lua file that returns a table, with definitions that guide a code editor (4).
9. **Few dependencies.** A library is included only when it earns its place (11.2).
10. **Easy to set up.** One archive holds everything that making and running a game needs, and nothing is installed (15.3).
11. **Do not lose what is not understood.** A field or a component that the editor does not know is kept when it writes a file (4.2).
12. **Composition, not inheritance.** A node is what its components make it, and a node file is made of nodes and of instances of other node files. No component type inherits another.
13. **One way for one job.** Every package is used the same way. One job is one component type, and its variants are a choice in it, whose inspector shows only what the chosen one uses, such as a shape's kind; different jobs are types of their own, in a folder when they are a family. Values use LÖVE's names, and the same meaning has the same name in every package, such as `origin` for the point that is at the node's place.
14. **One owner per value.** A value that two components of a node would hold is held by one, and the others read it there, such as a node's outline, which drawing, physics, shadows and collision share. So a change is made once.
15. **Modular and indexed.** Each module has one job, dependencies run one way without cycles, and every part names the section that describes it so changes stay local and maintenance stays low.

### 0.2 What stays in the user's code

All of the game's logic. A script may call any function of LÖVE (6.3).

What LÖVE or a library already does has no part of the engine for it: the user's scripts call the library, through a package's components (11.2) or as its own documentation says (11.1). Turning keys and buttons into a game's actions is baton's (11.9), and menus inside the game are SUIT's (11.13). Saving the game is data, as the rest is: `onlr.saved` says what a save keeps of its node, the engine takes the snapshot and puts it back, and the package binser keeps it in LÖVE's save folder (7.3, 11.15), as the owner chose on 2026-12-08.

### 0.3 Not in the design

- Changing LÖVE, or shipping a changed LÖVE.
- A code editor. Users write scripts in their own.
- Opening a game that was not made with ONLR as a project. Such a game has no nodes to edit.

## 1. Conventions

- The engine is Lua for LuaJIT, which LÖVE runs: Lua 5.1 with LuaJIT's additions. It uses no library but LÖVE.
- The editor's plugins follow OpenECS's conventions (OpenECS DESIGN 1, OpenECS-std DESIGN 1.3).
- Lua names use camelCase: `onlr.tree.loadRoot`, `startNode`. Files and folders have lowercase names.
- A node's place has short names, since scripts write them most: `posX`, `posY`, `rot`, `sclX` and `sclY`.
- Functions of one kind share a namespace, such as `onlr.tree`. What acts on a node or a component is its method.
- The engine sets no global. A script gets it with `local onlr = require("onlr")`.
- Every public function, type and file format of the engine has LuaLS annotations in the engine's source. They are the definitions that guide a code editor (4.3), so the source and the hints cannot differ.
- A path in a project uses `/` and starts at the project's folder, as LÖVE's paths do: `images/player.png`.
- Angles are radians, colours are tables of red, green, blue and alpha from 0 to 1, and y grows down, as in LÖVE. The inspector shows and takes angles in degrees (6.2, 13.4), and the node files and scripts keep radians.

## 2. Parts

### 2.1 Layers

A game made with ONLR is built in layers. Each uses only the layers above it in this table:

| Layer              | Is                                                                                              | Written by                      | Uses                           |
| ------------------ | ----------------------------------------------------------------------------------------------- | ------------------------------- | ------------------------------ |
| 1. LÖVE            | The runtime: the window, drawing, sound, input, physics and files.                              | LÖVE's authors                  |                                |
| 2. Libraries       | Lua code for LÖVE games, such as a library for collision (11).                                  | Their authors                   | LÖVE, or nothing               |
| 3. The engine      | Nodes, components, properties and the loop (5 to 9).                                            | ONLR                            | LÖVE                           |
| 4. Components      | What nodes show and do: the engine's own (10), a package's (11.2), and the user's scripts (6) and graphs (6.8). | ONLR, a package's author, the user | The engine, LÖVE and libraries |
| 5. The game's data | The project's manifest and node files, which name component types and hold their values (3, 4). | The user, through the editor    | Component types, by name       |

- The engine and the libraries do not know each other. A component is where they meet: it is called by the engine, and it calls a library.
- All three kinds of component are the same thing to the engine. The engine's own and a package's can do nothing that a script cannot.
- The editor is not a layer of the game. It is another program: it reads and writes the game's data, and asks the runner (12) what the components declare and how the nodes look.

### 2.2 In this repository

| Part           | In this repository       | Is                                                                                                              | Runs in |
| -------------- | ------------------------ | --------------------------------------------------------------------------------------------------------------- | ------- |
| Engine         | `packages/onlr/`         | The Lua library that every project holds a copy of, as `packages/onlr/` (8.3).                                  | LÖVE    |
| Packages       | `packages/`              | The packages that ONLR ships, each in a folder of its own beside the engine, such as `packages/bump/` (11.2).   | LÖVE    |
| Editor         | `plugins/`, `preset.lua` | OpenECS plugins and their preset (13).                                                                          | OpenECS |
| Runner's files | `plugins/onlr/runner/`   | The Lua code that the engine loads when the editor starts it: the link and the views (12). No project holds it. | LÖVE    |
| Samples        | `samples/`               | Small projects, which are the tests (16).                                                                       | Both    |

## 3. Projects

### 3.1 The folder

``` text
mygame/
  main.lua                  starts the engine
  conf.lua                  gives LÖVE the project's settings
  manifest.lua              the project's manifest
  components/               the scripts: the component types that the user writes
    coin.lua                  the type coin
    player/                   the type player, with modules of its own
      init.lua
      states.lua
  ira-scripts/              the ira-scripts: graphs that are component types (6.8)
    door.lua                  the type door
  ira-shaders/              the ira-shaders: graphs that are shaders (6.8)
    water.lua
  shared/                   the user's code that components share: Lua, and GLSL
    score.lua
  packages/                 the engine, packages and libraries
    onlr/                     the engine
    bump/                     a package
  nodes/                    the node files
    level.lua
    coin.lua
  tilesets/                 the tilesets, data files, whose tiles onlr.grid's cells name (11.7)
    forest.lua
  images/                   assets, in any folders of any name
    player.png
  .onlr/                    the editor's own files for this project
  .gitignore                keeps .onlr/ out of git
  .luarc.json               tells a code editor where the definitions are
```

- LÖVE's file functions and its `require` read a game's files only from the game's own folder. So the engine and the files that start it are in the project, and `love mygame` runs it.
- The editor writes `main.lua` and `conf.lua` once, when it makes the project. They are the user's afterwards:

  ``` lua
  -- main.lua
  -- Code outside functions runs in the editor too, when it draws the node view.
  -- The game's own start goes in love.load.
  require("packages.onlr").start()
  ```

  ``` lua
  -- conf.lua
  function love.conf(t)
    require("packages.onlr").conf(t)
  end
  ```

- `onlr.conf` gives LÖVE the settings that the project's manifest holds (3.2). So LÖVE's settings are changed in the manifest, by the project settings panel or by hand, and neither the user nor the editor changes `conf.lua`.
- Both files load the engine as `packages.onlr`, which LÖVE finds in the project's folder as it is. When the engine loads, it adds `packages/` to the places where `require` looks, and answers to the name `onlr` too. LÖVE reads `conf.lua` before any other file of the game, so from then on a script writes `require("onlr")`, and a library is loaded by the name its author gives (11.1).
- `components/` holds the scripts. The editor offers them when the user adds a component, and makes new scripts there. Inside it:
  - A Lua file is a component type: `components/coin.lua` is `coin`.
  - A folder with an `init.lua` is one component type, and the other files in it are that component's own modules, which the editor does not offer: `components/player/init.lua` is `player`, and it loads `components.player.states` with `require`.
  - A folder without an `init.lua` only groups what is in it: `components/enemies/bat.lua` is `enemies.bat`.
  - A file and a folder of one name cannot be side by side, such as `enemies.lua` and `enemies/`, since the name would be a type and a group at once (6.1). The editor says so, and the engine refuses both.
- `nodes/` holds the node files (5). Every Lua file in it, in any folder of it, is one: `nodes/level.lua`.
- `ira-scripts/` holds the ira-scripts, each a component type named by its path, as a script is in `components/`: `ira-scripts/door.lua` is `door` (6.8). `ira-shaders/` holds the ira-shaders, each a Lua file. A GLSL file is in any folder, as an image is (6.7).
- `shared/` holds the user's Lua code that is not a component and that components share: what keeps a value when the root changes, such as a score, and functions that many scripts use. The engine does not read it: scripts load it with `require`, as in any LÖVE game. Its `.glsl` files hold GLSL functions, which an ira-shader calls (6.8). Its name is not taken; a new project has it.
- `packages/` holds what the game uses and was not made for this game alone, each in a folder of its own: the engine in `packages/onlr/`, packages, and libraries. The user adds to it, by hand or in the editor.
- `packages/onlr/` is the engine's. The editor replaces it when it updates the engine (3.3), so the user does not edit it. Each project holds its own copy, so `love mygame` runs it and an export holds it.
- `.onlr/` holds what the editor keeps for this project on this computer, such as LÖVE's definitions (4.3). It is not exported, and not in git: when the editor makes the project, it writes a `.gitignore` that names it.
- The names `main.lua`, `conf.lua`, `manifest.lua`, `components/`, `ira-scripts/`, `nodes/`, `packages/`, `ira-shaders/` and `.onlr/` are taken. Every other name is the user's.

### 3.2 The project's manifest

``` lua
---@type onlr.Project
return {
  format = 1,
  name = "My game",
  id = "org.example.mygame",
  gameVersion = "0.1.0",
  loveVersion = "11.5",
  startNode = "nodes/menu.lua",
  topNode = "nodes/game.lua",
  window = {
    height = 1080,
    width = 1920,
  },
  defaultFilter = "nearest",
  exclude = {
    "notes/*",
  },
}
```

| Field             | Holds                                                                           |
| ----------------- | ------------------------------------------------------------------------------- |
| `format`          | The version of this file's format.                                              |
| `name`            | The game's name: its window's title, the name of its exports, and the Windows build's product name (14.2). |
| `id`              | The name of the game to the system, such as its saved files' folder: a reversed domain, such as `com.example.coinrun`, or a plain name. New project writes the project's name in lowercase letters and digits. |
| `gameVersion`     | The game's own version, which the Windows build's executable shows (14.2).      |
| `loveVersion`     | The version of LÖVE the game is made for.                                       |
| `startNode`       | The node file that the game starts with, as its root (5).                       |
| `topNode`         | The node file of the top node, which the game loads once and keeps, and under which each root runs (5). An empty node when left out. |
| `window`          | The game's window, as LÖVE's `t.window`, with its names: `width` and `height` in pixels, and any other field of it, such as `resizable`, `fullscreen` or `highdpi`. The engine adds none of its own. LÖVE draws a game at its own pixels from the window's top left, so a window that the user makes larger, or a full screen, shows empty space around the game; a `push.screen` on the top node scales the game to the window (11.10), which the project settings set up in one click. |
| `modules`, `audio`, `console` and LÖVE's other settings | As in LÖVE's `t`, under LÖVE's names. LÖVE's `identity` is `id`, and its `version` is `loveVersion`. |
| `defaultFilter`   | How images are scaled, as `love.graphics.setDefaultFilter` takes it: `linear`, LÖVE's default, or `nearest`, which keeps pixel art sharp. The engine sets it in both players, before anything loads (12.1). With `linear`, an image that is scaled by a number that is not whole, or drawn between two pixels, blends its neighbouring pixels, which blurs small pictures; a game of pixel art names `nearest`. A new project names `nearest` (13.2), since a game of small pictures is the common case for LÖVE, and pixel art blurred by `linear` looks broken, while a large image scaled down with `nearest` only looks rough; a game of large or smooth pictures sets `linear` in the project settings. |
| `fixedRate`       | How many times a second `fixedUpdate` is called (6.3). 50 when left out.        |
| `exclude`         | Patterns of files that an export leaves out. A pattern names a path from the project's folder, part by part: in a part, `*` stands for any part of a name; a part `**` stands for any folders, or none, so `**/notes.txt` names `notes.txt` in every folder; and a pattern that ends with `/` names a folder, with all that it holds. A new project starts with ONLR's non-runtime files listed here so the author sees and controls them (14.1). |
| `orientation`     | How a phone shows the game: `landscape`, the default, `portrait`, or `any`, which turns with the phone (14.3). Only a phone's build reads it. |
| `android`         | The Android build's own settings: `packageId`, the app's identity, such as `com.mystudio.coinrun`, which the first Android export fills (14.3). |

- LÖVE's settings are here, and not in `conf.lua`, since two things need them: LÖVE, before it opens the window, and the project settings panel, to show and change them. The editor does not run `conf.lua`, which is the game's code.

### 3.3 Updating the engine

- The editor ships one version of the engine, and works on a project that holds that version. The engine's manifest in `packages/onlr/` names its version (8.3).
- When the editor opens a project that holds another version, or no engine, it asks the user, then replaces `packages/onlr/`. If the user declines, the project stays closed.

## 4. Data files

### 4.1 Rules

- Every data file that ONLR writes is a Lua file that returns one table: the manifests, the node files and the graphs (6.8).
- The table is plain data: numbers, texts, booleans and tables, and no function.
- The engine and the editor read a file in one way, by running it with the engine's `library/data.lua`, with LuaJIT: LÖVE's in the game, and OpenECS's in the editor, which loads that file from ONLR's own engine (13.1). The file runs with Lua's basic functions and its `string`, `table` and `math` libraries, and nothing else. It cannot reach LÖVE, the engine, the editor or another file.
- The basic functions are those that compute: `assert`, `error`, `getmetatable`, `ipairs`, `next`, `pairs`, `pcall`, `rawequal`, `rawget`, `rawset`, `select`, `setmetatable`, `tonumber`, `tostring`, `type`, `unpack` and `xpcall`. Those that load code or reach outside are left out, such as `require`, `load`, `dofile` and `print`. Each file gets its own copies of the three libraries, so it changes nothing for another file. `getmetatable` gives nothing for a text, since every text shares one metatable, whose `__index` is the real `string` of the game or the editor.
- So a file that a person writes may compute its table, such as a manifest that works out the window's size. Its code must be LuaJIT 2.1's Lua without the syntax that OpenECS's LuaJIT takes from LuaJIT 3.0, such as `+=`, which LÖVE 11.5's lacks.
- A file's kind is known by its folder, without reading it: a node file is in `nodes/`, a script in `components/`, an ira-script in `ira-scripts/` and an ira-shader in `ira-shaders/` (3.1). No file's name has a second ending.
- Each file has a `format` number. The engine and the editor read only the one that they know, and say so of another (17).

### 4.2 How the editor writes them

- A node file is the editor's to read and to write, and its format is made for that. A node is named by its id and a component by its type's name, so each change names what it changes, wherever that has moved since.
- The editor writes data only: the table's values. A save writes the whole file again, so code and comments that a person wrote in it are not kept.
- So the editor asks before it replaces such a file. It knows one when it reads it: the file's text differs from what the editor would write for the same table. The ends of lines are not compared, so a file whose line ends git changed on Windows is not taken for one that a person wrote.
- A file is written with OpenECS-std's `fs.write`, beside the old one as a hidden `.<name>.new`, and then renamed over it, so it is never left half-written (OpenECS-std DESIGN 10).
- A file is written in one way only, so the same table always gives the same text, and changes to different nodes, or to fields on lines apart, merge in git:
  - One field on each line, indented by two spaces, and each item of a list on its own line. Lines end with LF.
  - A node's fields in the order of section 5's table, after `format`, and so are the fields of an instance's change (9). A manifest's fields are in the order of section 3.2's table, with LÖVE's other settings in the order of their names. The fields of every other table, such as a node's components and a component's values, are in the order of their names.
  - A key that is a name in Lua is written as it is, and any other in brackets. The keys of an instance's `changes` are paths of ids (9), and are always in brackets: `["c0in7x"] = {` and `["ch3st9/g1nt4k"] = {`.
  - A whole number from -2^53 to 2^53 without a point, such as `250`. Any other number with the fewest digits that read back as the same number, such as `0.1`, and an endless one as `math.huge`, and one that is no number as `0/0`. So the game and the editor read the same value.
  - A text in double quotes, with `\\`, `\"` and `\n`, and every other byte below 32 as three digits, such as `\009`. So the game and the editor read the same text.
- A value that equals its default is left out, so a file holds only what the user set. In an instance, the value in its base is the default (9).
- A node's `id` is six random characters, lowercase letters and digits, such as `c0in7x`. The editor gives it once. Nodes are named by id wherever one refers to another, never by their place in a list.
- An id is unique in its file, and no further. When a file holds an id twice, such as after a merge in git, the editor gives one of the two nodes a new id, and says so.
- Two changes on neighbouring lines, such as a node's `name` and its `posX`, and two nodes added at the end of one list of children conflict in git, as in any text. A node file with git's marks of a conflict does not load: the node view shows the error, and the user resolves it in a text editor.
- A field or a component type that the editor does not know is kept as it is, and written back. A node's field that section 5 does not name is written after those it names, in the order of the names.
- LuaJIT cannot read a node file of much more than 30,000 nodes. The editor warns well before a file gets there. A tile map is one component, not a node for each tile.

### 4.3 Definitions

- The first line of each file names its type, such as `---@type onlr.NodeFile`, so a code editor with the Lua language server completes and checks its fields.
- The types are in the engine's source, in the project's `packages/onlr/` (1). LÖVE's own definitions, from [LuaCATS/love2d](https://github.com/LuaCATS/love2d), are a submodule of ONLR's repository, in `dependencies/love2d/`. The editor copies them into `.onlr/love2d/` when it makes a project, and when it opens one whose `.onlr/` lacks them, as a cloned project's does, since git ignores `.onlr/`. So a code editor completes and checks LÖVE's functions in a project's scripts.
- The editor writes `.luarc.json` once, when it makes the project. It names LuaJIT as the Lua version, `.onlr/` as a library, and `packages/` as a place where `require` looks (11.1). It turns off the warning of a file that is loaded by two names, since `conf.lua` and `main.lua` load the engine as `packages.onlr` and scripts as `onlr` (3.1):

  ``` json
  {
    "runtime.version": "LuaJIT",
    "runtime.path": ["?.lua", "?/init.lua", "packages/?.lua", "packages/?/init.lua"],
    "workspace.library": [".onlr"],
    "diagnostics.disable": ["different-requires"]
  }
  ```

- A script names its type with an annotation, under the type's name: `---@class player : onlr.Component`.
- The editor writes a definition of `node.components` (6.1) into `.onlr/components.lua`, with a field for each component type of the project, and writes it again when a type is added or removed. So a code editor knows what `self.node.components.player` is.

## 5. Nodes

``` lua
-- nodes/level.lua
---@type onlr.NodeFile
return {
  format = 1,
  id = "l3v1q0",
  name = "Level",
  components = {
    bump = {
      world = {
        cellSize = 32,
      },
    },
  },
  children = {
    {
      id = "k3f9pl",
      name = "Player",
      posX = 100,
      posY = 500,
      components = {
        onlr = {
          sprite = {
            image = "images/player.png",
          },
        },
        player = {
          speed = 250,
        },
      },
      children = {
        {
          id = "p7c2sh",
          name = "Shadow",
          posY = 44,
          z = -1,
          components = {
            onlr = {
              sprite = {
                image = "images/shadow.png",
              },
            },
          },
        },
      },
    },
  },
}
```

- A node file returns one node, with `format` beside the node's own fields (4.1). Every other node of the file is under that one: its child, or a child of one of those.

| Field of a node    | Holds                                                                         | Default |
| ------------------ | ----------------------------------------------------------------------------- | ------- |
| `id`               | Its id, unique in its file.                                                   |         |
| `instance`         | In an instance, its base and its changes (9). Such a node has `id` and `instance`, and no other field. | |
| `name`             | Its name. Names need not be unique.                                           |         |
| `posX`, `posY`     | Its position in its parent, in pixels.                                        | 0       |
| `rot`              | Its angle in its parent, clockwise.                                           | 0       |
| `sclX`, `sclY`     | Its scale in its parent.                                                      | 1       |
| `z`                | Its order in drawing, added to its parent's.                                  | 0       |
| `active`           | Whether it and its children update, draw and get events.                      | true    |
| `componentOrder`   | The order of its components: the names of their types. Types that it does not name come after those it names, in the order of their names. Left out, the order is the names'. | |
| `components`       | Its components, by their types' names (6.1). Each is a table of its properties' values, and of `enabled`, which is true when left out. | |
| `children`         | Its children, nodes too.                                                      |         |

- The game runs one root at a time: a node, with all that is under it, which `onlr.tree.root` gives. The game starts with the manifest's start node (3.2), and `onlr.tree.loadRoot` puts another in its place (7). A level and a coin are node files alike: the game loads the level as its root, and the level holds the coin as an instance (9).
- Above the root is the top node: the node of the node file that the manifest names (3.2), which the game loads once, before the first root, and keeps for the whole game. What outlives the root is under it, such as a music player or a pause menu, and the root runs as its last child. When the manifest names none, the top node is an empty node. While the top node loads, there is no root yet: `onlr.tree.root` is `nil` until the first root loads. So `onlr.tree.spawn` and `onlr.tree.newNode` without a parent, called then, fail with an error that says the root is not loaded yet: a script of the top node gives them `onlr.tree.top`, or a node of its own, as the parent.
- The top node, with all under it, is the tree. So the tree has one top, and a group on the top node holds the whole game, such as a library that scales the game to the window.
- A script keeps a node of the root when the root changes by moving it under the top node, or under a node of the top node's own (7). Moved there without an index, it goes before the root, so it updates before the root, and draws before it at the same `z`, as the top node's other nodes do. So does a node that `onlr.tree.spawn` or `onlr.tree.newNode` puts under the top node.
- What a root has one of, such as the world that its bodies collide in, is a component of the root. No node is made only to hold one.
- Nodes update, and get events, in the order of the tree: a parent, then its children, and siblings in the order of their list, so the top node's own nodes before the root. `z` plays no part in it. So what must update before every other node, such as what reads the input for the whole game, is a component of the top node.
- Nodes draw by `z`, the lowest first. A node's z is its own added to its parent's, so a child with a negative `z` draws behind its parent. Nodes of the same z draw in the order of the tree.
- The engine does not order by y. A game seen from above, which draws what is lower on the screen later, sets a node's `z` from its `posY` in a script, and the next draw follows it (6.4).
- A node can draw as a **group**, when one of its components has the function `drawTree(draw)` (6.3). Then the node and all under it draw together, at the node's place in the order of drawing, and by `z` among themselves. The engine calls `drawTree` in place of drawing them, and gives it `draw`, which draws them. So the component sets something up before they draw and ends it after: a camera's view (10), a canvas, a shader, or a library that works in the same way.
- Any node can be a group, at any depth, and a group can hold others. A group's nodes draw nowhere else, whatever their `z`: a child with a `z` of 100 draws over the rest of its group, not over what is outside it.
- `drawTree` may call `draw` more than once, such as once for each half of the window in a game for two players, or not at all. Each call draws the group's nodes once, so a group costs what drawing its nodes that many times costs, and one call costs no more than drawing them without a group.
- A node with two such components draws through both, the first in its components' order outermost.
- A node's components load, update and draw in the node's order, `componentOrder`, and each after those that it needs (6.6). The inspector shows them in that order, and moves them (13.4), so what the author sees from the top down is the order in which they run, as in Unity. The field stays out of the file until the user moves a component. A component added later, by the editor or by a script, goes where its name sorts among those that the list does not name. What must draw in another order than its node's other components is a child with a `z` of its own.
- The engine keeps each node's place in the world, from its own and its parents', as a LÖVE transform.

## 6. Components

### 6.1 A component type

A component type is a Lua file that returns a table. A script is one:

``` lua
local onlr = require("onlr")

---@class player : onlr.Component
local Player = {}

Player.speed = onlr.property.number(200, { description = "Pixels a second" })
Player.image = onlr.property.image()

function Player:load()
  self.jumps = 0
end

function Player:update(dt)
  if love.keyboard.isDown("right") then
    self.node.posX = self.node.posX + self.speed * dt
  end
end

function Player:draw()
  love.graphics.draw(self.image)
end

function Player:keypressed(key)
  if key == "space" then
    onlr.tree.spawn("nodes/bullet.lua", self.node.posX, self.node.posY)
  end
end

return Player
```

- A type's name says where its file is:

  | Type                | Its name                                   | Its file                    |
  | ------------------- | ------------------------------------------ | --------------------------- |
  | A script            | Its path in `components/`: `player`, `enemies.bat`. | `components/player.lua` (3.1) |
  | An ira-script      | Its path in `ira-scripts/`: `door`.             | `ira-scripts/door.lua` (6.8)     |
  | A package's         | The package's name, then its path in the package's `components/`: `bump.body`. | `packages/bump/components/body.lua` (11.2) |
  | The engine's own    | `onlr.`, then its path in the engine's `components/`: `onlr.sprite`. | `packages/onlr/components/sprite.lua` (10) |

- The engine looks for a type in the project's `components/` and `ira-scripts/` first, then in the packages'. So a script or a graph cannot have the name of the engine or of a package, and a script and a graph cannot have one name: the editor says so, and the engine refuses both.
- Each part of a type's name is a name in Lua, since a script reads it so: `components.enemies.bat`. The editor makes no file or folder in `components/` whose name is not one, and the engine refuses such a type.
- A node has at most one component of a type. Giving it a second is an error.
- The engine loads a type's file with `require`, under the name that its path gives: `components.player`, or `packages.bump.components.body`. So a script that loads a type's file the same way gets the same table. An ira-script's type is built from its graph instead (`graph.loadScript`, 6.8), and a script reaches it only through its components. A script and an ira-script of one name are refused, with `a script and an ira-script cannot have one name: door`.
- A node keeps its components in `components`, by their types' names. A dot in a name is a table in a table: `bump.body` is `components.bump.body`. A node file writes them so (5), and a script reads them so: `self.node.components.bump.body`.
- In the game, `components` holds a table for the engine's name, for each package's and for each folder of `components/`, also on a node that has none of their types. Such a table is empty and cannot be changed. Reading any other name from `components`, or from one of its tables, is an error. So `self.node.components.bump.body` is `nil` on a node without a body, and a misspelt name, such as `components.plyer` or `components.bmup.body`, is an error.
- Each component of a node is a table of its own, which finds its functions in its type. So `self` is the component, and what a function keeps in `self` belongs to that one node.
- `self.node` is the node. `self:setEnabled(false)` turns the component off, and `self:isEnabled()` says whether it is on (6.4). The engine gives every type these two functions.
- A type does not inherit another. What two types share is a module that both load (3.1), or a component of its own that both find on the node.

### 6.2 Properties

- A type declares a property as a field, with a function of `onlr.property`: `Player.speed = onlr.property.number(200)`.
- When the engine loads a type, it reads these declarations, then puts each property's default in the declaration's place. From then on `Player.speed` is 200, and a property without a default is `nil`.
- A component reads a property under the same name: `self.speed`. It holds the values that its node file gives, which the engine sets before `load`, and finds the others in its type. A default that is a table, such as a colour, is copied into each component, so changing one changes no other.
- A property is a plain field of the component, so another component reads and sets it the same way: `self.node.components.player.speed`, or another node's `other.components.coin.worth`.
- Each function takes the default value, then optionally a table of options (below). A default that is left out is false for `bool`, 0 for a number, an empty text for `string`, the first choice for `choice`, white for `color` and an empty list for `list`. A kind that names a file, a node or a component has no default and takes the options only. `component` takes the type's name first, `vector` its two numbers, `vector3` its three, `curve` its points, a line from `min` to `max` when left out, `gradient` its stops, black to white when left out, `group` a table of properties, and `list` one property.
- Each declaration gets a number when its function is called. The inspector shows a type's properties by that number, which is the order its file declares them in.
- Each function's annotation names what the component gets, so a code editor knows that `self.speed` is a number.
- A property cannot be named `enabled`, `node` or `needs`, which a component or its type has (6.1, 6.6), or as a function of its type. Nor can it have the name of a function that the engine calls (6.3, 6.5), such as `update`, or of one of LÖVE's callbacks, every key of `love.handlers`, such as `focus` or `visible`: its default would stand where the engine looks for the function. The engine refuses such a type when it loads it, with an error that names the file and the property, and it calls only what is a function.

| Function of `onlr.property` | The inspector shows                               | The component gets                           |
| --------------------------- | ------------------------------------------------- | -------------------------------------------- |
| `bool`                      | A toggle.                                         | A boolean.                                   |
| `integer`, `number`         | A number field, kept in `min` and `max` if given, and a slider beside it when both are. | A number.              |
| `string`                    | A text field.                                     | A text.                                      |
| `choice`                    | One of its `choices`.                             | The chosen text.                             |
| `color`                     | A colour.                                         | A table that `love.graphics.setColor` takes. |
| `image`                     | An image file of the project.                     | A LÖVE image.                                |
| `sound`                     | A sound file of the project, and whether LÖVE streams it. | A LÖVE source of its own.            |
| `font`                      | A font file of the project and a size.            | A LÖVE font. Without a file, LÖVE's default font at that size. |
| `shader`                    | A shader of the project: a GLSL file or an ira-shader (6.7). | A LÖVE shader.                   |
| `tileset`                   | A tileset of the project, a data file of `tilesets/` (11.7). | An `onlr.Tileset`: its image cut into tiles, and each tile's properties and animation. |
| `file`                      | A file of the project, of the endings in `extensions` if given. | Its path.                      |
| `nodeFile`                  | A node file of the project.                       | Its path.                                    |
| `node`                      | A node of the same file.                          | The node.                                    |
| `component`                 | A node of the same file that has a component of the type. | That component.                      |
| `vector`                    | Two number fields in one row.                     | A table with `x` and `y`.                    |
| `vector3`                   | Three number fields in one row.                   | A table with `x`, `y` and `z`: a direction, or a shader's `vec3`. |
| `curve`                     | A curve, shaped with the pointer, its ways smooth, straight or in steps (13.4). | An `onlr.Curve`: its points, and `at(x)`. |
| `gradient`                  | A bar of colours with a marker for each stop (13.4). | An `onlr.Gradient`: its stops, its blend, and `at(t)`. |
| `group`                     | The properties it holds, under one heading.       | A table with a field for each.               |
| `list`                      | Rows of one kind, which the user adds and removes. | A list of what that kind gives.             |

- A kind is a value or a reference. A value is held in the node file as it is: `bool`, `integer`, `number`, `string`, `choice`, `color`, `vector`, `vector3`, `curve`, `gradient`, `group` and `list`. A reference names something else of the project: `image`, `sound`, `font`, `shader`, `tileset`, `file`, `nodeFile`, `node` and `component`.
- `onlr.property.values` is the kind of the `values` of each of `onlr.shader`'s passes (10): a table of a shader's values by their names, which a node file keeps as it is, but for a text, which is an image's path, and the component gets that image. The inspector shows a row for each value that the shader of the same `group` declares, as the preview read it (6.7, 12.5). An instance's change lays its fields over the base's one by one, as a `group`'s are (9). A script draws through a shader with its own properties and needs no such kind.
- A `curve` is points from x 0 to 1, each `{ x = , y = }`, with y from `min` to `max`, 0 and 1 when left out, such as a tween's ease, a particle's size over its life or a sound's volume over a distance. A point may also have `blend`, the way from it to the next point, `"smooth"`, the default, `"linear"`, straight, or `"steps"`, which holds its y until the next point's x, and `slope`, its own slope, dy over dx in the curve's units, in place of the automatic one. A node file keeps a point's `blend` and `slope` only when they are set. The component gets an `onlr.Curve` (`library/curve.lua`): the points, read as `self.fade[1].y`, and `at(x)`, the y at an x, `self.fade:at(time / duration)`, which gives the first point's y before 0 and the last one's after 1. Between two points it goes as the first one's `blend` says: smooth is a cubic through them with their slopes, straight a line, and steps the first one's y. A point's automatic slope is Fritsch and Carlson's, the harmonic mean of the slopes to the points beside it, 0 where they differ in sign, so a smooth curve that rises never dips; a slope of the point's own may take the curve past its points, and past `min` and `max`, as a tween's ease that overshoots and comes back needs. The inspector draws it with OpenECS-std's `ui.curve`, which computes the same curve, and an ira-shader's Curve block the same in GLSL (6.8), so what the author shapes is what the game reads. A script makes one of its own with `onlr.curve.new(points)`, as an ira-script's Curve block does. The first and the last points stay at x 0 and 1. Straight segments, steps and slopes were built on 2026-12-08, as the owner chose that day. Its limits, as they are now: one slope for both sides of a point, so a corner that a smooth curve turns at is made of a straight or a stepped way, not of two handles, as Unity's broken tangents are; the automatic slope reads the points beside it whatever their ways; and no curve of colours, which a `gradient` is (below).
- A `gradient` is a colour ramp: stops from 0 to 1, each `{ position = , color = { r, g, b, a } }`, at least two, which a node file keeps with its blend, `{ stops = { ... }, blend = "smooth" }`, such as a fire's colour over its life or a health bar's from green to red. The component gets an `onlr.Gradient` (`library/gradient.lua`): its stops in the order of their places, its `blend`, and `at(t)`, the colour at a place as four numbers, `love.graphics.setColor(self.ramp:at(age / life))`, the first stop's before it and the last one's after it. Between two stops it blends straight, or with `blend = "steps"` holds each stop's colour until the next, as a toon shade's bands do. The inspector draws it with OpenECS-std's `ui.gradient`, which blends the same way, and an ira-shader's Gradient block computes the same in GLSL (6.8), so what the author shapes is what the game reads. A component's gradient holds any number of stops; an ira-shader's holds up to eight (6.7). Built on 2026-12-07, as the owner chose that day. Its limits, as they are now: a blend of one way for the whole ramp, no blend of each stop's own; colours blended in sRGB, as LÖVE's `setColor` takes them, not in linear light; and an ira-script declares none, as no block of its graph reads one (6.8).
- `group` and `list` take other properties: `onlr.property.group({ width = onlr.property.number(32), height = onlr.property.number(32) })` is read as `self.box.width`, and `onlr.property.list(onlr.property.image())` as `self.frames[1]`.
- The options:

  | Option        | Taken by                  | Is                                                                                       |
  | ------------- | ------------------------- | ---------------------------------------------------------------------------------------- |
  | `description` | Every kind                | A text that the inspector shows with the property, as its name's tooltip. Without it, the `---` comment above the property's line is (below). |
  | `label`       | Every kind                | What the inspector shows in place of the name (13.4).                                      |
  | `heading`     | Every kind                | A section that the inspector starts at the property, under the heading, which holds the type's properties up to the next heading and folds, to part them, such as the emitter's Emission and Motion (13.4). |
  | `when`        | Every kind                | The values of other properties of the type that the property is shown with: `{ kind = "circle" }`, or one of a list, `{ kind = { "line", "polygon" } }`. The inspector hides it otherwise, so a component of one job with variants shows only what its chosen variant uses. The component has it all the same. A name that the type does not declare is an error when the type loads. |
  | `blend`       | `gradient`                | `"smooth"`, the default, or `"steps"`: the blend of the default's stops. A node file's gradient keeps its own. |
  | `min`, `max`  | `integer`, `number`, `curve` | The least and the most value, a curve's at its bottom and top. The inspector keeps the value between them, and a number with both shows a slider; the engine does not check it. |
  | `columns`     | `curve`                   | How many equal parts the lines of the inspector's curve cut it into across, 4 when left out: the emitter's `sizes` has 7, a line at each of the eight places where LÖVE reads it (11.6). |
  | `choices`     | `choice`, which needs it  | The texts to choose from.                                                                |
  | `stream`      | `sound`                   | What the property starts with: LÖVE streams the file while it plays, as music needs, in place of decoding it whole when it loads. The user may change it for each component. |
  | `size`        | `font`                    | The size that the property starts with. 12, LÖVE's own, when left out.                    |
  | `extensions`  | `file`                    | The endings of the files that the inspector offers, such as `{ "json", "lua" }`. Every file when left out. |
  | `angle`       | `number`                  | `true`: the value is an angle in radians, or radians a second, which the inspector shows and takes in degrees, as it does a node's `rot` (13.4); the component and the node file have radians, as LÖVE's functions take them. A table in `when`'s form, `{ kind = "hinge" }`, makes it an angle only while those properties have those values, as a joint's `lower` is an angle for a hinge and a slide in pixels for a prismatic joint. Inside a `group` or a `list`, the table names the component's properties too. |
  | `handles`     | `vector`, `list` of `vector` | `true`: the node view's Shape tool drags the point, or each point of the list, in the node's space, and adds and removes a list's points (13.3), as a polygon's corners or a script's patrol path need. |
  | `preload`     | `nodeFile`                | The node file loads with the component's own, so a spawn of it waits for no file (below). |
| `pick`        | `string`                  | What the inspector offers in a dropdown, in place of a text field: `"property"`, the properties of its node's components that a save keeps, as `player.coins`, as `onlr.saved`'s list does (7.3, 10); `"name"`, the names of the files of the project's `folder`, without their endings, as `smiti18n.language`'s `language` offers `de` for `languages/de.lua` (11.16). A value that is not offered shows as it is. |
| `folder`      | `string` with `pick = "name"`, which needs it | The project's folder whose files' names the dropdown offers, such as `"languages"`. |
| `translate`   | `string`                  | `true`: the node file keeps an id, such as `menu.start`, and the component gets its text in the game's language, set again when the language changes (7.4). The inspector says so in the field's tooltip. |

- An option that the kind does not take, such as a misspelt one, is an error when the type loads.
- A type's descriptions are its `---` comments, as LuaCATS writes them and the language server shows them, so one text serves the code editor and the inspector: the lines above its `---@class` describe the type, which the inspector shows as its heading's tooltip, and the lines above a property's line describe the property, which the inspector shows as its name's tooltip when it has no `description` (13.4). The editor reads them from the type's file, again when the file changes (`shared.typeDocs`). Every type of the engine and of the packages has one. Their limits, as they are now: a field of a `group` has only its `description`, as its line is inside the group's; and an ira-script's type and properties have none, as a graph is no Lua file (6.8).
- One job is one type (0.1), and its variants are a `choice` with `when` on the properties of each, as `onlr.shape`'s `kind` is (10) and a joint's is (11.4), not a type for each variant. A node holds one component of a type (5), so a node of two shapes holds the second on a child node.
- A node file keeps a colour as a list of four numbers, a vector as a table of `x` and `y`, and a `vector3` as one of `x`, `y` and `z`. A value of another kind than its property's is an error, as a path that names no file is (below).
- A node file keeps a file as its path, and a font as a table of its `path` and its `size`. It keeps a sound as its path while it streams as the type says, and otherwise as a table of its `path` and `stream`, `{ path = "sounds/song.ogg", stream = true }`; a script gives either. It keeps a node, and a component, as the node's id, or as a path of ids when the node is inside an instance (9). When the file loads, the engine gives the component the node or the component itself.
- The engine loads each file once, and components that name the same file share it. A sound is the exception: each component gets its own source, so two can play at once. When a root replaces another, the engine keeps the files that the new root names too, and lets go of the others. It lets go of files at no other time: a file that a destroyed node named stays loaded until the root changes.
- A `nodeFile` property with `preload` loads that node file, and the files that it names, when its component's node file loads, as the files of its own properties load. The node files that their own such properties name load too. So `onlr.tree.spawn` of it reads nothing from disk. A node file without it loads when it is first spawned or loaded as the root.
- A value of a property that the type no longer declares is kept in the node file (4.2), and the component does not get it.
- A path that names no file is an error in the game, which names the node file, the node and the property. In the node view, the component gets `nil` and its node is marked, as for a `drawEditor` that fails (6.5), and the inspector marks the path.

### 6.3 Functions

The engine calls the functions that a type has. All are optional.

| Function             | The engine calls it                                                                                   |
| -------------------- | ----------------------------------------------------------------------------------------------------- |
| `load()`             | Once, when its node enters the tree. The properties are set, and every node that enters with it exists. The component makes here what it holds. |
| `enable()`           | When the component starts to run: after `load`, and each time it is turned on again.                 |
| `start()`            | Once, before the component's first `update`. Every `load` before it is done, so the component looks at others here. |
| Any callback of LÖVE | When LÖVE sends the event, with what LÖVE gives: `keypressed(key, scancode, isrepeat)`, `mousepressed(x, y, button)` and every other one. |
| `fixedUpdate(dt)`    | At a fixed rate, which the manifest names (3.2), with the same `dt` each time: before `update`, as many times in a frame as the time since the last one asks, and at most 8. What must behave the same at any frame rate, such as LÖVE's physics, steps here. |
| `update(dt)`         | Each frame, with the seconds since the last one.                                                      |
| `lateUpdate(dt)`     | Each frame, after every `update`. What follows another node, such as a camera, moves here.           |
| `draw()`             | Each frame, with the node's place applied, so drawing at 0, 0 draws at the node.                     |
| `drawTree(draw)`     | Each frame, in place of drawing its node and all under it, with a function that draws them (5).      |
| `disable()`          | When the component stops running: each time it is turned off, and before `destroy`.                  |
| `nodePaused()`, `nodeResumed()` | While the component runs, when its node, or a node above it, is paused or resumed (6.4), so it holds what runs by itself, such as a sound. |
| `destroy()`          | Once, when its node is destroyed, or the root that it is in is replaced.                              |
| `bounds()`           | When the editor asks for the rectangle that the component covers, in the node's own space. The node view uses it to choose nodes (12.3), and draws only the nodes whose bounds are in it (6.5). |
| `drawEditor(chosen)` | In the node view, in place of `draw`, with whether the component's node is chosen (6.5).              |
| `drawMarks(chosen)`  | In the node view, above every node: what only the editor shows, such as a camera's frame (6.5).      |
| `drawTreeEditor(draw)` | In the node view, in place of `drawTree` (6.5).                                                     |

- The engine passes on every event that LÖVE has, by its name, so it needs no list of them, and an event of a newer LÖVE reaches scripts too. So a type's function with the name of one of LÖVE's callbacks, such as `focus` or `resize`, is called for that event.
- A type may have more functions of its own, which other components call: `self.node.components.bump.body:move(x, y)`.
- Around each component's `draw`, the engine applies the node's place and takes it off again. It also sets back the shader that was set before the `draw`, when the `draw` changed it, so a script that sets a shader and forgets `love.graphics.setShader()` shades nothing drawn after it. It compares LÖVE's shader before and after, and sets it only when it differs, since setting a shader ends a batch of LÖVE's draws. It changes nothing else of LÖVE's drawing state, as plain LÖVE code expects to set its own colours. The engine's own components set back what they change, such as the colour. In the node view, all of the state is kept (6.5).

### 6.4 When functions are called

- A component's life is `load`, `enable`, `start`, then each frame its events, `fixedUpdate`, `update`, `lateUpdate` and `draw`, and at its end `disable` and `destroy`. Pausing its node adds `nodePaused` and `nodeResumed`.
- A component runs while it is `enabled`, and its node and every node above that are `active`. Only a component that runs gets `start`, events, `fixedUpdate`, `update`, `lateUpdate`, `draw` and `drawTree`. A node whose `drawTree` does not run draws as a node without one.
- A script can pause a node with `node:setPaused` (7). Then the node and every node under it still draw, and their components get no `start`, events, `fixedUpdate`, `update` or `lateUpdate` until it is resumed. Pausing takes effect at once, and a resumed component gets its functions from the next frame on, as one that starts to run does. Pausing is not turning off: `enable` and `disable` are not called. Each component that runs gets `nodePaused` at once instead, in the reverse of the tree's order, as `disable`, and `nodeResumed` when it is resumed, in the tree's order, as `enable`, so it holds what its library runs by itself, such as a sound that plays or a body that Box2D moves (11.3). A component that starts to run under a paused node gets `nodePaused` right after its `enable`, and one that stops running while paused gets `disable` alone, so every `nodePaused` of a component that runs on has its `nodeResumed`. The names say that the node was paused, so they do not clash with a component's own `pause` and `resume`, as `audio.source` and `anim8.animation` have, named as LÖVE's are. So a pause menu under the top node pauses the root, and the level stays on the screen behind it. A node file does not hold it: every node starts unpaused.
- `load` and `destroy` are called once each, whatever the node and the component are set to. They make and free what the component holds.
- `enable` and `disable` are called each time the component starts and stops running, so every `enable` has its `disable`. What a component gives to others while it runs, such as a body's box in its world, is given in `enable` and taken back in `disable`.
- `start` is called once, before the component's first events and `update`: when the frame in which it started to run ends, or, in the top node and the first root, when both have loaded (8.1).
- In a frame, each function is called for the whole tree before the next one is (8.1). It goes through the tree in the tree's order, and through a node's components in theirs (5). `draw` goes in the order of drawing.
- What starts goes in the tree's order, and what ends goes in the reverse. When many components start at once, `load` and `enable` go parents first. When many end, `disable` and `destroy` go children first, and on one node a component goes before those that it needs. So a component finds what it needs from its `load` to its `destroy`.
- When the top node or a root loads, the engine makes all its nodes, then calls `load` of every component, then `enable` of every component that runs.
- What a script makes exists at once: an instance from `onlr.tree.spawn`, a node from `onlr.tree.newNode`, and a component from `node:addComponent` (7). `onlr.tree.find`, `onlr.tree.findComponent`, `node:getChildren()` and `components` give it, and its `load` and `enable` are called before the function that made it returns. Its `start` and its other functions are called from the next frame on. So a script sets values on what it made, and `start` finds them.
- `component:setEnabled` and `node:setActive` take effect at once, as making does. A component that stops running gets `disable` before the function returns, and from then on no call but `enable` or `destroy`. One that starts to run gets `enable` before the function returns, and `start` and its other functions from the next frame on. `node:setParent` does the same for the components that it starts or stops.
- A node whose `z` `node:setZ` changed, and a node that `node:setParent` moved, draw in their new order from the frame's next draw. The other functions follow the new order from the next one that the frame calls: a node that an `update` moved has its `lateUpdate` in its new place in the same frame. A list that is being walked keeps its order to its end.
- `node:destroy()` marks the node and every node under it, and their `isDestroyed()` is true from then on. A destroyed branch goes whole: `node:setParent` takes no node out of it, and puts none into it. The top node and the root are not destroyed so: `onlr.tree.loadRoot` ends the root. They stay in the tree, and their functions are called, until the frame ends. Then the engine calls `disable` and `destroy` of their components and takes them out of the tree. A component that holds another node asks `isDestroyed()` before it uses it.
- `node:removeComponent(type)` does the same to one component: it stays, and its functions are called, until the frame ends. Then the engine calls its `disable` and `destroy` and takes it off the node, and the node can get a component of that type again.
- `onlr.tree.loadRoot` does the same to every node of the root when the frame ends, and their `isDestroyed()` is true from then on. Then it makes the new root in the old one's place among the top node's children. The top node and its own nodes stay.
- What a function returns is not used. `quit` is the exception: as in LÖVE, the game does not quit when `love.quit` or a component's `quit` returns true.

### 6.5 In the node view

- The node view shows nodes that do not run: no `load`, `update` or event reaches a component.
- There the engine calls `drawEditor` in place of `draw`. A type that looks the same in the editor as in the game says so: `Sprite.drawEditor = Sprite.draw`. The engine's own components do.
- `drawMarks(chosen)` draws what only the editor shows, such as the outline of a shape, the frame of a camera or a light's reach, as Unity's `OnDrawGizmos` does. The engine calls it after every node has drawn, above them all and outside every group, so no shader shades it, and not when the node view's Marks are off (13.3). `drawEditor` draws only how the component looks, so a node view without marks shows the scene as the game would. Both are LÖVE code, written with the component by its author.
- There the engine does not call `drawTree`. It calls `drawTreeEditor(draw)` in its place, when the type has it, and otherwise draws the group's nodes as if there were no group. So a camera, which has none, does not move the view, and `onlr.shader`, which has one, shows its shader there (10).
- A type without `drawEditor` or `drawMarks` shows nothing in the node view. Its `draw` is not called there, since it may need what `load` or `update` sets.
- `loadEditor`, when a type has it, is called there once its node's components are made, in the order that they load (6.6), and again after each change of a value of the node's components. It sets up from the values what `drawEditor` or another component shows, as Unity's `OnValidate` does: anim8's sets its sprite's `quad` to the first frame (11.5). It is LÖVE code: the tree's functions change nothing there, as in `drawEditor`, one that fails marks its node, and one that never returns stops the preview only. It is not `load`, which may start what the editor must not run, such as a sound or a body of a world.
- `updateEditor(dt)`, when a type has it, is called there on the components of the chosen nodes only, 30 times a second, with the seconds since the last call, and the view is drawn again after it: so an emitter emits and an animation plays while its node is chosen, as Unity plays a chosen particle system, and the rest of the file stands still. What it moves is the editor's own, such as the picture that `drawEditor` keeps, and goes at the next change. It is called only while the editor has taken the view's last frame, so a slow link gives fewer steps, each of more seconds, up to a tenth of a second. One that fails marks its node, and is not called again until its node is made again. Limits: each step sends a whole frame through the link (12.4), so a chosen moving node costs the editor about what dragging does: on the owner's computer, Linux with an NVIDIA card, a chosen animation of the animation sample cost the editor's plugin about 34 ms a second, 3.4% of it, and the node view drew 26 frames a second, measured with OpenECS-std's profiler on 2026-11-20; nodes that are not chosen do not move, as the view would cost that much all the time; a script's `update` is not called, so what a script moves stays still.
- `drawEditor` may keep in `self` what it builds from the component's values, such as a map read from a file. When a value of the component changes, the preview makes the component anew from the node file's values, so what it kept is built again from the new ones.
- The node view draws only the nodes whose bounds, all their components' together, are in the view, or near its edges (12.4), so a view of a part of a large level is as quick as a small one. So `drawEditor` draws inside its component's bounds, which is also the outline that the node view shows. A node with no bounds always draws, as do the chosen nodes, so an emitter's particles show while it plays, the nodes that a group's `drawTreeEditor` draws, which it may draw elsewhere, and every `drawMarks`, such as a light's reach, which may reach far past its node's bounds. A limit, which the owner chose on 2026-12-05: an emitter's still picture of its particles (11.6) reaches past its emission area, which is its bounds, so while the area is out of the view and the emitter is not chosen, its particles do not show at the view's edge.
- A `drawEditor` or a `drawMarks` that fails marks its node in the view, and the rest draws on.
- `drawEditor` is code, so it can do anything. The node view is kept safe from it:
  - The engine saves all of LÖVE's drawing state before each `drawEditor` and `drawMarks` and restores it after, so a colour or a shader that one component sets does not reach the next.
  - The engine's functions that change the tree (7) change nothing there, and report an error.
  - The preview's nodes are a copy. The editor holds the node file and only sends it (12.2), so nothing that a component does there reaches the project's files.
  - A `drawEditor` that never returns stops the preview only, which the editor starts again (12.1).

### 6.6 Types that need others

``` lua
Player.needs = { "bump.body" }
```

- A type names the types that its components need on their node, in `needs`. An entry may be a list of types, of which the node needs one: `bump.body`'s `{ "onlr.shape", "onlr.grid" }` collides with its node's outline or with its grid's cells (11.3, 11.7). The first of the list is the one that is added when the node has none of them, and the inspector shows them as "onlr.shape or onlr.grid" (13.4). Built on 2026-12-09, for the grid.
- The script's author writes `needs`. The engine does not work it out from the script's code.
- A node that gets a component gets those that it needs too, each with its defaults, when the node lacks them: in the editor, at Add Component (13.4); in the game, when a node file loads, and at `node:addComponent`.
- A node file can lack a needed type, as when a type's `needs` grew after its component was added. The game adds it with its defaults when the file loads, as above, and the file stays as it is. The editor adds nothing by itself, so a file changes only by the author's hand: the inspector warns on the card and offers Add (13.4).
- The editor does not remove a component that another of the node needs, and names the other, unless the node keeps another of a list that it needs; its inspector says what each component needs and what needs it (13.4). `node:removeComponent` of such a component is an error, unless the node keeps another of the list.
- A component loads, updates and draws after those that it needs (5). So its `load` finds them loaded, and `self.node.components.bump.body` is there without a check.
- Types cannot need each other in a circle. The engine refuses such a type, and says so.

### 6.7 Shaders

``` glsl
// effects/flash.glsl
extern number amount;
extern vec4 tint;

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  vec4 c = Texel(tex, uv) * color;
  c.rgb = mix(c.rgb, tint.rgb, amount);
  return c;
}
```

- A shader is a file of the project, of one of two kinds:

  | Kind           | Its file                                                                                     | Written by                            |
  | -------------- | -------------------------------------------------------------------------------------------- | ------------------------------------- |
  | A GLSL file    | A `.glsl` file in LÖVE's own form, as `love.graphics.newShader` takes it, in any folder.     | The user, in their code editor.       |
  | An ira-shader | A Lua file in `ira-shaders/`: a graph whose blocks make a colour (6.8).                          | The editor, in the graph panel (13.9). |

- The `shader` property takes either, and gives a LÖVE shader (6.2). The engine loads each file once, and the components that name it share it, as they share an image. So `onlr.shader` (10) and a script's own property use the same files.
- A shader's values are its `extern`s, LÖVE's word for GLSL's `uniform`, which it takes too. An ira-shader's are its properties, with their defaults and options (6.8). A GLSL file's are read from its text: each `extern` or `uniform` outside its functions, of a type of this table:

  | Its type in GLSL           | The inspector shows                                                   | It starts at |
  | -------------------------- | --------------------------------------------------------------------- | ------------ |
  | `float`, LÖVE's `number`   | A number field, and a slider beside it with a range.                  | 0            |
  | `int`                      | A number field of whole numbers, and a slider beside it with a range. | 0            |
  | `bool`                     | A toggle.                                                             | false        |
  | `vec2`, `vec3`, `vec4`     | Two, three or four number fields in one row; with `color`, a colour.  | 0 each; with `color`, white |
  | `Image`, `sampler2D`       | An image of the project.                                              | A white pixel |
  | `vec4 name[11]` with `gradient` | A gradient, as a `gradient` property's (6.2, 13.4).              | Black to white |
  | `vec4 name[9]` with `curve` | A curve, as a `curve` property's (6.2, 13.4).                            | A line from 0 to 1 |

  A value of another type, such as a matrix or another list, is not shown, and a script sends it itself.
- **A gradient** is an array of `gradient.SIZE`, 11, `vec4`s, whose note says `gradient`: the colours of up to eight stops, `g[0]` to `g[7]`, their places four in a `vec4`, `g[8]` and `g[9]`, and the count of stops with 1 for steps, `g[10].x` and `g[10].y`. A ramp of fewer stops repeats its last one, so the stops past the count keep its colour. The node file keeps the value as a `gradient` property's, `{ stops = { ... }, blend = }`, and the engine sends it as the array, through `gradient.uniform`; a ramp of more than eight stops is cut to its first eight. An ira-shader reads it with `onlr_ramp(g, t)`, which its Gradient block declares (6.8); a GLSL file declares its own function, or copies that one from an ira-shader's built GLSL. Built on 2026-12-07, as the owner chose that day: eight stops, as a shader's values are of a size fixed when it compiles, and few ramps need more.
- **A curve** is an array of `curve.SIZE`, 9, `vec4`s, whose note says `curve`: a `vec4` for each of up to eight points, its x, its y, its slope, the automatic one worked out by the engine, and its way, 0 smooth, 1 straight and 2 steps, then the count of points, `c[8].x`. A curve of fewer points repeats its last one, so the array's eighth `vec4` is always the last point. The node file keeps the value as a `curve` property's, a list of points, and the engine sends it as the array, through `curve.uniform`; a curve of more than eight points keeps its first seven and its last. An ira-shader reads it with `onlr_curve(c, x)`, which its Curve block declares (6.8); a GLSL file declares its own function, or copies that one, with `onlr_segment`, from an ira-shader's built GLSL. Built on 2026-12-08, as the owner chose that day: an array of the points, as the gradient's is, over a texture baked from the curve, which costs a texture and a sample, and holds the curve only as finely as its pixels.
- **Notes.** A comment at the end of a value's line is its note, which tells the inspector and the engine what GLSL cannot say: a range, a colour, a default, and what the value is for.

  ``` glsl
  extern number amount; // 0 to 1, default 0.5: how much of the colour
  extern vec4 tint;     // color, default 1 0 0 1
  extern int steps;     // 1 to 8, default 4
  extern bool on;       // default true
  extern number speed;  // how fast it moves
  ```

  | A note's word | Taken by                      | Says                                                                                     |
  | ------------- | ----------------------------- | ---------------------------------------------------------------------------------------- |
  | `A to B`      | `float`, `number`, `int`      | The least and the most value: the inspector shows a slider between them, and keeps a typed value inside them, as `min` and `max` do (6.2). |
  | `color`       | `vec3`, `vec4`                | The value is a colour: the inspector shows a colour, and it starts white. A `vec3`'s colour has no alpha, so the file keeps three numbers. |
  | `default V`   | Every type                    | What the value starts with. A vector's default is its numbers, parted by spaces, such as `default 1 0 0 1`; a `bool`'s is `true` or `false`; a gradient's is five numbers for each stop, its place and its colour, `default 0 0 0 0 1 1 1 1 1 1`; an image's is its path in the project, such as `default images/noise.png`, which the engine loads as a property's file is (`library/data.lua`), so an image that no node sets is not white. |
  | `gradient`    | `vec4 name[11]`               | The array is a gradient (above). Without it, the array is a script's to send. |
  | `curve`       | `vec4 name[9]`                | The array is a curve (above). Without it, the array is a script's to send. Its default is each point's x and y, then, when the point is not smooth or has a slope of its own, its way, `smooth`, `linear` or `steps`, and its slope or `auto`: `default 0 1 steps auto 0.5 0.5 1 0`. A range after the word, `curve, -1 to 2, default ...`, is the y at its bottom and top in the inspector, as a number's is its least and most. |
  | `steps`       | A gradient                    | Its default blends in steps.                                                             |

  - The words are parted by commas, in any order. After a colon comes the note's text, which the inspector shows when the pointer rests on the value's name.
  - A note that has none of the words is all text, so a plain comment, such as `// how fast it moves`, is the value's description, and changes nothing else.
  - A word that the value's type does not take, a default of the wrong count of numbers, and a word that ONLR does not know are passed over, without an error: the note is a comment, and LÖVE never reads it.
  - A note names every value of its line, so `extern number a, b; // 0 to 1` gives both the range.
- A value that the node file does not set starts as the table and the note say, on every draw: components that name one file share its shader (6.2), so the engine sends every value of the file before each draw, the component's own or its start, and one component's value never stays for the next.
- `time` is the engine's: a shader's `extern number time` gets the seconds that the game has run, the sum of its frames' `dt`, before each frame draws. It does not go back to 0, as the owner left to ONLR on 2026-12-08: a wrap would jump every shader that moves with it at once, a scroll or a wave, at a moment that the author did not choose; a shader that wants a loop takes its own, `mod(time, 4.0)`, as the Preview's loop of 10 seconds is the editor's alone (13.9). The inspector does not show it, and a value of the user's own cannot have its name. So a game that the editor pauses stands still, and Step moves it by one step (12.1). In the node view it is 0, and moves while the node of the shader's component is chosen (6.5). LÖVE's own values, such as `love_ScreenSize`, work as in LÖVE. The engine keeps the shaders that have `time` in a weak table, so a shader that the game drops is still collected. LÖVE releases a shader when it is collected, while LuaJIT keeps it in a weak table until the next collection, so sending `time` skips a released shader and forgets it, and fails only on another error.
- A shader that does not compile is an error in the game, which names its file, its line, and the node and the property that name it, as a path that names no file is (6.2). In the node view, the node is marked and draws without the shader, and the inspector marks the shader's row with LÖVE's message.
- **An ira-shader** is loaded as a GLSL file is: `library/shader.lua` reads its graph as a data file (4), so the preview reads the editor's copy of it (12.2), builds its whole GLSL with `graph.glsl` (6.8) and compiles that, once, and the components that name it share it. Its values are its properties: `graph.glsl` writes each as an `extern` whose note (above) says the property's range, colour, default and description, and the engine reads them from that text as it reads a GLSL file's. So the inspector, `onlr.shader`'s `values` and a script's `passes[1].values.amount = 1` treat both kinds alike. A property's kind gives its type: `number` a `number`, `integer` an `int`, `bool` a `bool`, `vector` a `vec2`, `vector3` a `vec3`, `color` a `vec4` with `color`, `image` an `Image`, and `gradient` an array of `vec4`s with `gradient`, `extern vec4 fire[11]; // gradient, steps, default ...`. A GLSL file's `vec3` without `color` is a row of three numbers, as a `vector3` is, and the node file keeps its value as a list of three numbers, as every value of a shader.
- An ira-shader's error names its file and its block, as a GLSL file's names its file and its line: `ira-shaders/wave.lua: block c4k8wd: the graph has no property gone`. A graph that cannot be built (6.8) is such an error, and so is LÖVE's error at a line of the built GLSL, which names the line's block; an error at a line of the wrapper, such as a property's `extern`, names none. The preview's answer of a shader's values (12.5) holds the error's block too, and an ira-shader's values even when its blocks do not build.
- LÖVE compiles a shader as GLSL on a computer and as GLSL ES on a phone, which is stricter: a number such as `1` must be `1.0` where a decimal is meant. The preview checks every shader as GLSL ES too, with `love.graphics.validateShader` (12.5). A shader that fails there still works on the computer: the console warns, with its file and its line, and the inspector marks the row. An export for Android refuses it, and names it (14.3), as one for iOS will.
- A shader that starts with LÖVE's `#pragma language glsl3` asks for newer GLSL, which the check takes as GLSL ES 3.00; its warning says that a phone without OpenGL ES 3 cannot run it. The GLSL that an ira-shader builds is LÖVE's default, GLSL ES 1.00 on a phone, which every phone that LÖVE runs on takes.
- A script may draw through a shader itself, as in LÖVE: it declares `onlr.property.shader()`, and calls `love.graphics.setShader` and `shader:send` in its `draw`. The engine sets the shader back after the `draw` (6.3).
- The limits:
  - A note is read from the line of its value only: a note on the line above, or on a line of its own, is not one.
  - On a phone whose pixel shaders lack high precision, `time` holds fewer digits as it grows, so a shader that moves with it gets coarse after some minutes of play.
  - An ira-shader's property cannot be named as `effect`'s arguments, `color`, `tex`, `uv` and `screen`, nor `time`, a word of GLSL's or LÖVE's, such as `float` or `Texel`, or a name that starts with `gl_` or `love_` or holds `__`: its graph does not build, and the error names the property.
  - A gradient's array holds eight stops; a component's own `gradient` property, and a Gradient block's own ramp, which is built into the GLSL, hold any number (6.2, 6.8). A curve's array holds eight points, and a Curve block's own curve any number.
- What is built, as of the seventh of the milestones in TODO.md, "Shaders and graphs": the engine's part, `library/shader.lua` and `onlr.shader`, with ira-shaders, and the editor's: the preview's answers, the check as GLSL ES, the inspector's rows, the shader in the node view, and the Android export's refusal of a shader that fails as GLSL ES (14.3).
- The engine reads a GLSL file's values from its text, with its comments, its lines of `#`, such as `#define`, and its functions' bodies left out. So a value that a `#define` names or makes is not found; LÖVE takes it all the same, and a script sends it.
- LÖVE leaves a value out of a shader when its code does not use it, so the engine sends a value only when `Shader:hasUniform` finds it, and asks once for each name. A value that the code does not use is not an error.

### 6.8 Graphs

A graph is made of blocks, joined by wires between their pins. The user makes it in the graph panel (13.9), and the engine builds code from it when the game loads it.

| Kind           | Its folder | Is                                         | The engine builds |
| -------------- | ---------- | ------------------------------------------ | ----------------- |
| An ira-script | `ira-scripts/`  | A component type, as a script is (6.1).    | Lua               |
| An ira-shader | `ira-shaders/` | A shader, as a GLSL file is (6.7).         | GLSL              |

``` lua
-- ira-scripts/door.lua: a door that opens half a second after E is pressed
---@type onlr.Graph
return {
  format = 1,
  properties = {
    {
      kind = "bool",
      name = "open",
    },
  },
  blocks = {
    {
      id = "b3x9mz",
      type = "flow.branch",
      x = 240,
      y = 0,
      inputs = {
        condition = "c4k8wd.result",
      },
      flow = {
        ifTrue = "d2l5qa",
      },
    },
    {
      id = "c4k8wd",
      type = "math.equal",
      x = 0,
      y = 140,
      inputs = {
        a = "k7p1fe.key",
      },
      values = {
        b = "e",
      },
    },
    {
      id = "d2l5qa",
      type = "flow.delay",
      x = 480,
      y = 0,
      flow = {
        done = "s8d1nf",
      },
      values = {
        seconds = 0.5,
      },
    },
    {
      id = "k7p1fe",
      type = "event.keypressed",
      x = 0,
      y = 0,
      flow = {
        out = "b3x9mz",
      },
    },
    {
      id = "s8d1nf",
      type = "property.set",
      x = 720,
      y = 0,
      values = {
        name = "open",
        value = true,
      },
    },
  },
}
```

- A graph's file is a data file (4), the editor's to read and to write, as a node file is, and written as section 4.2 says. A person does not write it.

  | Field        | Holds                                                                                                     |
  | ------------ | --------------------------------------------------------------------------------------------------------- |
  | `format`     | The version of the file's format (4.1).                                                                   |
  | `properties` | Its properties, in the order that the inspector shows them: each a `name`, a `kind` of section 6.2, a `default` and its `options`. An ira-script's are its type's properties, of the kinds `bool`, `integer`, `number`, `string`, `vector`, `color` and `curve`; an ira-shader's are the shader's values (6.7), of the kinds `bool`, `integer`, `number`, `vector`, `vector3`, `color`, `image`, `gradient` and `curve`. |
  | `needs`      | An ira-script's: the types that its components need on their node (6.6).                                 |
  | `blocks`     | Its blocks, in the order of their ids.                                                                    |

  | Field of a block | Holds                                                                                                 |
  | ---------------- | ----------------------------------------------------------------------------------------------------- |
  | `id`             | Its id, unique in its file, as a node's (4.2).                                                        |
  | `type`           | Its type: what it does, and its pins.                                                                 |
  | `x`, `y`         | Its place in the panel.                                                                               |
  | `inputs`         | Its inputs that a wire feeds: by the input's name, the block and the output that feeds it, `"c4k8wd.result"`. |
  | `flow`           | Its flow outputs that a wire leads on: by the output's name, the block that runs next, `"s8d1nf"`.     |
  | `values`         | The values of its inputs that no wire feeds, which the panel shows as fields in the block.            |

- A pin of a type that names `graphs` is shown only in those kinds of graph, as Get's `component`, an ira-script's only: `wires.typesFor(types, graphKind)` gives the types as a kind of graph has them, which every function of `wires.lua` that takes a graph's kind reads, and the editor too.
- A pin is an input or an output of a block. A value pin carries a value, which an ira-script's blocks give as Lua values and an ira-shader's as GLSL's `float`, `vec2`, `vec3` and `vec4`. A flow pin carries no value: it says what runs next. Only an ira-script has flow pins.
- A value pin has a kind, one of 6.2's, so the graph and the inspector speak of the same values: `bool`, `integer`, `number`, `string`, `vector`, `color`, `image` and `node`. An ira-shader's pins are `number`, `vector`, `vector3` and `color`, GLSL's `float`, `vec2`, `vec3` and `vec4`: `vector3`, three numbers, is for a colour without its alpha or a direction. An ira-script's pins have no `vector3`: a Get or a Set of another component's `vector3` property has a `vector3` pin, which joins only another `vector3` pin, as the maths blocks of an ira-script take no `vector3`. An ira-shader has no `bool`: a type's `bool` pin is a `number` there, 1 or 0.
- A block's `any` pins share one kind, as `add`'s two inputs and its result do, so one `add` adds numbers, vectors or colours. The wires into them decide it: an `integer` and a `number` together make a `number`, and in an ira-shader the larger vector wins; a wire of another kind is refused. A block that no input decides takes the kind of the first input that it feeds. An `integer` wire into a block that takes no `integer`, as `divide`, makes it a `number`. A type may limit the kinds that its `any` pins take, as `add` takes no `bool`. While nothing decides them, they are `any`, the fields of the block's inputs are numbers, and the block builds as numbers. A block whose last such wire is taken off is `any` again.
- A wire that would leave another wire of the graph unjoinable is refused, with why: `Add would then give a vector, which Less's input a cannot take`. So is a wire from a block into itself, and one that makes a loop.
- A wire joins an output to an input of the same kind, or an `integer` output to a `number` input, and an `any` pin to any kind that it takes. In an ira-shader, a number and a vector of any size also meet, as below. The engine's `library/wires.lua` says which kinds a graph's pins have and which wires can join; it requires nothing, so the editor runs the same file (13.9), as it does `instances.lua`.
- A value input takes one wire, and a flow output leads on to one block; a value output may feed many inputs, and many outputs may lead on to one block. So each wire is written once, at its end that takes one, and a graph has no list of wires for two changes to conflict in.
- The engine knows the types of blocks, each a file of its own family in the engine (8.3), with its pins and the code that it builds. The editor asks the preview for them (12.5), as it asks for a component type's properties, so the two never disagree. A type is named by its family and its own name, `math.add`, and its file gives, for each:

  | Field      | Holds                                                                                                         |
  | ---------- | ------------------------------------------------------------------------------------------------------------- |
  | `label`    | What the list of blocks and the block's title show, `Add`.                                                    |
  | `doc`      | What the block does, in a sentence, which its tooltip and its entry's in the list of blocks show (13.9).                |
  | `graphs`   | The kinds of graph that offer it: `"script"`, `"shader"`, or both.                                            |
  | `inputs`   | Its value inputs, in order: each a `name`, a `kind`, and the `default` that a new block's field holds. An ira-shader's input may have `given`, the GLSL that it is when no wire feeds it, as a pattern's `uv` is `uv`, the drawn place, and Sample Image's `image` is `tex`, the drawn image, and `givenLabel`, what the block shows in place of a field, `the drawn place`; a label without `given` is an input whose block builds something of its own while no wire feeds it, as a Gradient's `value`, its shape's place. |
  | `outputs`  | Its value outputs, in order: each a `name` and a `kind`.                                                     |
  | `accepts`  | The kinds that its `any` pins take; every kind when left out.                                                 |
  | `property` | Whether the block names one of the graph's properties in its values' `name`, which the block shows as a dropdown; its pins of the kind `property` take that property's kind: a `choice`, `file` or `nodeFile` gives a `string`, and in an ira-shader an `integer` gives a `number`. A block that names no property of the graph has pins of the kind `none`, which join nothing, and the graph does not build. |
  | `result`   | Whether the block is the graph's result, as an ira-shader's Output: a graph has one.                          |
  | `declares` | An ira-shader's: the declarations outside `effect` that its code needs, each of which the shader holds once, however many blocks need it, as `time`'s `extern number time;` and a pattern's functions: a text, a list, or a function of the block that gives a list, as a Gradient needs `onlr_ramp` only while a wire gives it a ramp. |
  | `flowIn`   | Whether a flow leads into it; an ira-script's only.                                                           |
  | `flowOuts` | Its flow outputs' names, in order; an ira-script's only.                                                      |
  | `event`    | An event's: the function of the component type that it is, such as `update`, or `message`, whose values' `name` names it. |
  | `arguments`| An event's: its function's arguments, in order. Those that are outputs have their names, so `key` is the argument `key`. |
  | `scope`    | The flow output whose blocks its value outputs reach: an event's `out`, and `forEach`'s `do` (below).        |
  | `tick`     | A type that waits across frames, `delay` and `every`: the lines that the type's `update` runs for the block each frame (below). |
  | `options`  | The values that the block names and that are no pins, which the block shows as fields: each a `name`, a `default`, and `kind = "string"` for a text field, or `choices` for a dropdown, as Get Place's `name`, `posX` to `sclY`, or `types = true` for a dropdown of the project's component types, which the editor knows, as Get Component's `type`. |
  | `group`    | The submenu of its family in the list of blocks that holds it, as an event's `Keyboard` (13.9).                |
  | `pinsOf`   | A type whose pins one of its options gives: `{ option = "expression", rule = "expression" }`, whose names are inputs, `rule = "captures"`, a pattern whose captures are outputs, before the type's own, and with `whole = true` the output `match` when it captures nothing, `rule = "pattern"`, which only checks the pattern, `rule = "arguments"`, a list of names, `"other, nx, ny"`, which are outputs, or inputs with `side = "inputs"`, of the kind `value`, as Message's and Send's, `rule = "component"`, a component type's name, whose output `component` is of that type's class, as Get Component's, or `rule = "call"`, a call's pins (below). `wires.typeOf(types, block)` gives a block's type with those pins, which the engine and the editor read in place of the type's own; an option that gives none, such as a pattern that is wrong, is the block's problem (`wires.check`). When the option changes, the editor drops the wires and the values of the pins that it no longer gives. |
  | `build`    | The code that it builds: given its inputs' code, the kind of its `any` pins and the graph's kind, the code of its outputs. A flow block's gives its Lua statements, and in their places the blocks that its flow outputs lead on to, `{ flow = "ifTrue", depth = 1 }`. |

- `graph.build` gives a graph's code as text and, for each line, the id of the block that it came from. A block that gives values is a line of its own, a `local` for each of its outputs that a wire reads, after the lines of the blocks that feed it, so the code reads in the order that the values are made; an output that no wire reads is not built, as Match's `found` when only `capture1` is wired, unless no output of the block is read. An input that no wire feeds builds its block's value, else its type's default, as a literal of its kind. An ira-script's code reads its component as `self`, as the body of a method does; an ira-shader's names the value, as a GLSL `extern`.
- A local is named as a person would name it, after what it holds, so the built code reads as a script written by hand: a Get's property, `local speed = self.speed`; a Get Place's part, `posX`; a Get Component's type, `local door = self.node.components.door`; else the output's own name, `capture1`, `child`, `x`, or, when that says nothing, `result`, `value` or a call's `number`, the call's function, `random`, else the block's label in lower camel case, `add`. A name that another block's output took in the same function gets a number, `add2`, so the same block built twice, before each flow block that needs it, keeps its name. A name that is a word of the language, or that the code needs, takes the block's label, else `Value` after it: in Lua its keywords, `self`, `onlr`, `love`, the globals that the blocks' code reads, as `math` and `select`, the type's table and the function's arguments, `notValue`; in GLSL its keywords and functions, effect's arguments, `time`, the shader's properties and the functions of `shared/` that it calls, `mixValue`, `tintValue`. An event's outputs are its function's arguments, `key`. `graph.lua`'s lamp of the gallery:

  ``` lua
  function Lamp:start()
    do
      local title = self.title
      local capture1 = (select(1, string.match(title, "room (%d+)")) or "")
      self.room = capture1
    end
    ...
  end
  ``` A wire that cannot join, a type that the engine does not know, or a loop of wires, is an error that names the block (below).
- An ira-script's blocks:

  | Family     | Blocks                                                                                                   |
  | ---------- | -------------------------------------------------------------------------------------------------------- |
  | `event`    | Every function that the engine calls in a component (6.3, 7.1) and every callback of LÖVE's, which the engine's loop passes to each component that has it (8.1), each a block that starts a flow by its output `out`, with its arguments as outputs, under LÖVE's names, in a submenu of the list for each group: Frame, `load`, `enable`, `start`, `fixedUpdate`, `update` and `lateUpdate`, with `dt`, `draw`, `disable` and `destroy`; Keyboard, `keypressed`, with `key`, `scancode` and `isrepeat`, `keyreleased`, `textinput`, with `text`, and `textedited`; Mouse, `mousepressed` and `mousereleased`, with `x`, `y`, `button`, `istouch` and `presses`, `mousemoved`, `wheelmoved` and `mousefocus`; Touch, `touchpressed`, `touchmoved` and `touchreleased`, with `x`, `y`, `dx`, `dy` and `pressure`; Gamepad, `gamepadpressed`, `gamepadreleased` and `gamepadaxis`, whose `joystick` is a `love.Joystick`; Joystick, `joystickpressed` and the rest; Window, `resize`, `focus`, `visible`, `displayrotated`, `filedropped`, `directorydropped`, `lowmemory`, `threaderror` and `quit`; and Editor, `loadEditor`, `updateEditor` and `drawEditor` (6.5). `drawTree`, `drawTreeEditor` and `bounds`, which take a function or give values, are a script's. `message` is a function that `node:send` names (7.2), such as a package's, by its option `name`, whose option `arguments`, `other, nx, ny`, names its arguments, each an output of the kind `value`, as Lua passes them, so bump's `contact` gives the other node and the normal. `every`, Every, starts a flow each `seconds`, its input, which starts at 1; it is no function of the type, so a graph holds many, each its own count (below). |
  | `flow`     | `branch`, which goes on by `ifTrue` while its `condition` holds, else by `ifFalse`; `sequence`, which runs its outputs `then1` to `then4` one after another; `forEach`, For Each Child, which runs its output `do` once for each child of its input `node`, with `child` and `index`, from 1, as outputs, then `done`, as graphs have no list kind; and `delay`, Delay, which goes on by `done` after its input `seconds`, which starts at 1 (below). |
  | `property` | `get` and `set` the graph's own properties; `set` is an ira-script's only. In an ira-script each has an input `component`, its own, `self`, when no wire feeds it: a wire from a Get Component makes it get or set that component's property, `door.open`, which its dropdown names from the type's properties, as the editor knows them; the block keeps the property's kind in its values' `kind`, as the engine knows no other type's properties, so its pin has that kind, or `value` without one. |
  | `node`     | `get` and `set`, Get Place and Set Place, a part of a node's place that the option `name` chooses, `posX` to `sclY`, a `number`; `getName` and `setName`, its `name`; `getComponent`, Get Component, another component of the node, of the type that the option `type` chooses from the project's types, `self.node.components.door`, whose output `component` is of the type's class, which the property family's Get and Set read and write and whose methods the calls take, as a script's code does; `send`, which calls `node:send` (7.2) with the option `name` and, as its inputs, the arguments that its option `arguments` names, an input without a wire passing `nil`; and `root` and `top`, Root and Top Node, `onlr.tree.root` and `onlr.tree.top` (5). Each but those two has an input `node`, which is the component's own node when no wire feeds it, so the same blocks reach a child that `forEach` gives. |
  | `math`     | Numbers, texts and toggles, and what joins them: `add`, `subtract`, `multiply`, `divide`, `equal`, `less`, `and`, `or`, `not`, `min`, `max`, `clamp`, `random` and `expression` (below). `equal` and `less` give a `bool`, as `and`, `or` and `not` take; those three and `random` are an ira-script's only. An `expression` runs on each number of a vector or a colour, as `add` does. |
  | `text`     | `match`, `find`, `forEachMatch` and `replace`, with Lua's patterns (below): an ira-script's only. |
  | `debug`    | `print`, which prints its `any` `value` as Lua's `print` does, a vector as its `x` and `y` and a colour as its four numbers; played from the editor, the console shows each line (12.1). |

- The list of blocks shows the families in the engine's order, `graph.lua`'s `FAMILIES`: `event`, `flow`, `input`, `property`, `node`, `math`, `pattern`, `text`, `call`, `debug` and `output`, those that the graph's kind offers, and each family's types in the order that its file lists them. Every family is built.
- An ira-script holds one block of each event, as Unreal's graphs do: a second Update is refused, with why, `an ira-script has one Update block: a Sequence after it runs two jobs` (`wires.canAdd`), and two jobs at one event are two outputs of a `sequence` after it. A `message` is weighed by its `name`, so two of different names are two functions, and one that names none yet is added; a graph whose file holds a second is an error that names it (`wires.check`). An `every` is no function, so a graph holds many. Decided with the owner on 2026-12-03.
- A value that an event's block gives, such as `keypressed`'s `key`, reaches only the blocks that its own flow runs: a wire from it into a block that another event runs is refused, with why, `key is given by Key Pressed, and Update runs apart from it`, so a value is kept across events only in a property, which the author sets. Decided with the owner on 2026-12-03. So do `forEach`'s `child` and `index`, which reach only the blocks that its `do` runs: `index is given by For Each Child, and Update runs apart from it`. A type's `scope` names the flow output whose blocks its values reach. The rule weighs each flow block, through the blocks without flow that feed it: a value reaches it when every flow that runs it goes through its giver's scope. `wires.canJoin` refuses a value wire, and a flow wire, that would break it, and `wires.check` names the flow block of a graph that breaks it.
- A flow that leads back to a block that it ran is a loop, which `wires.canJoin` refuses, `the flow would make a loop`, as a loop of wires is. Many flow outputs may lead on to one block, which is then built in each of their places.
- A block without flow pins, such as `math.add` or `property.get`, is built just before each flow block that needs it, each time that one runs, as Unreal's pure nodes are, so a `property.get` after a `property.set` reads the new value.
- `graph.lua(g, name)` gives an ira-script's whole Lua, a component type as a script's file is (6.1), which the engine loads and Copy as Lua script writes (13.9), and for each of its lines its block's id, none for the type's own lines; or nil and the problem, which names its block. `name`, the type's name, such as `door`, names its table, `Door`, and its annotation, `---@class door : onlr.Component`; without it, the table is `Script`. It holds `local onlr = require("onlr")`, the table, each property declared with `onlr.property` as a script declares it, `Door.speed = onlr.property.number(2, { max = 10, min = 0 })`, and `needs`; then, for each event whose `out` leads on to a block, in the order of the list of blocks, the type's function of its name, `function Door:keypressed(key, scancode, isrepeat)`, whose arguments are the event's, and whose lines are the blocks of its flow, in the order that they run: before each flow block, the lines of the values that it needs, then its statements, the blocks that its flow outputs lead on to in their places, as `if`'s branches, then the block that it leads on to after it. A flow block whose values would stay to the end of a function, as before another flow block, keeps them in a `do` block of its own, so a long flow holds no more locals than Lua allows. A property is a component's field, `self.open = true`; a node's place, `self.node.posX`; another component's property, `self.node.components.watch.calls`.
- `delay` and `every` count the seconds of their component's `update`, so they wait while its node is paused or it is off. A `delay` that is started again while it waits does not start over, as Unreal's Delay. `graph.lua` builds them into the type's `update`, which it adds when the graph has no Update block: first each one's `tick`, in the order of the list of blocks and then of their ids, then the Update block's flow. Each keeps what it counts in a field of its component named after it, which the inspector does not show:
  - A `delay` that a flow leads into, and that leads on, starts by `self._delay_<id> = { left = seconds }`, its `seconds` read then, and keeps the flow of its `done` as a function of the field, which its tick runs once `left` reaches 0, after it takes the field away. The function runs in the place where the flow started it, so a value that the flow's event gave, such as Key Pressed's `key`, is the one of that start, and a Get in it reads the value when it runs.
  - An `every` adds each frame's `dt` to `self._every_<id>`, and runs its flow when the count reaches its `seconds`, read each frame, keeping what is over, up to one more `seconds`. So it runs at most once a frame, and after a long frame it runs again in the next, never many times at once. It first runs after its `seconds`, not at once.
  - A Message named `update` would be the type's `update` too, so a graph that has one beside a `delay` or an `every` is an error that names it.
- An ira-shader's blocks:

  | Family     | Blocks                                                                                                   |
  | ---------- | -------------------------------------------------------------------------------------------------------- |
  | `input`    | What LÖVE gives a shader, each with one output, whose label says that LÖVE gives it, so nothing in the graph sets it: `image`, Drawn Pixel, the colour of the drawn image at the place being drawn, `Texel(tex, uv)`, its output `color`; `uv`, that place, from 0 to 1 across the image, `uv`, a `vector`; `color`, Tint, the drawn thing's own colour, as `love.graphics.setColor` gives it, `color`; `screen`, the place on the screen in pixels from the top left, `position`, a `vector`; and `time`, the engine's (6.7), `seconds`, a `number`. A shape is drawn without an image, so its `image` is white, and its `uv` goes from 0 to 1 across its bounds, as a sprite's goes across its image (10). And `sample`, Sample Image, an image's colour at a place, `Texel(image, uv)`, its output `color`: its input `image` is the drawn one, `tex`, when no wire gives one, so a `uv` moved by maths makes waves, shakes and outlines, and a wire from a Get of an `image` property reads another image; its `uv` is the drawn place when no wire gives one. LÖVE samples outside 0 to 1 as the image's wrap says, its edge by default. |
  | `property` | `get` a property: a value that the inspector shows on the component that uses the shader.               |
  | `pattern`  | Patterns at a place, each with an input `uv` that is the drawn place when no wire gives one, so a block alone fills the sprite or the shape: `noise`, Noise, smooth gradient noise, Perlin's, from 0 to 1, of a `scale`, 8, how many bumps across, and the option `octaves`, 1 to 8, 4 at first, each twice as fine and half as strong, `value`; `valueNoise`, Value Noise, blockier, a number of its own at each whole place blended between them, of a `scale`, 8, `value`; `cells`, Cells, Worley's, a point in each square of a `scale`, 5: `distance` to the nearest point and `cell`, a number of that point's own from 0 to 1; `checkers`, Checkers, of a `count` across, 8, and two colours `a` and `b`, black and white, `color`; and `gradient`, Gradient, a colour ramp's `color` at a place, whose `ramp`, of the kind `gradient`, is the block's own when no wire gives one, a bar in the block that the inspector's control edits (13.9), and a gradient property's when a Get gives one (6.7); its place is its `value` when a wire gives one, else its option `shape`'s: `Linear`, uv's x, `Radial`, the distance from the middle, 1 at the edges' middles, or `Angle`, around the middle from 0 to 1. Each declares the functions that it calls, named `onlr_`, as `onlr_noise`, which the shader holds once. Their hash wraps a place to 289 before it multiplies it, so the noises and the cells repeat every 289 whole places, and a far place, such as a UV that time moves on, keeps the fraction that a float of 32 bits loses above about 8 million, where every place gave 0 and drew black. Decided with the owner on 2026-12-07; built that day. |
  | `math`     | Numbers and vectors, and what joins them: `add`, `subtract`, `multiply`, `divide`, `min`, `max`, `clamp`, and GLSL's functions on each number, `mix` (`a`, `b`, `t`), `step` (`edge`, `value`), `smoothstep` (`low`, `high`, `value`), `sin`, `cos` and `fract` (`value`), whose pins are `any`, as `add`'s; `length`, of an `any` `value`, gives a `number`; `split` takes an `any` `value` apart into the numbers `x`, `y`, `z` and `w`, GLSL's names, so a colour's red is `x`, and a number that it lacks is 0; `equal`, whose `any` vectors are equal when each of their numbers is, and `less`, of two numbers, give a `number`, 1 or 0, as `step` does, so a `multiply` or a `mix` takes it: `float(a < b)`; and `combine` puts the numbers `x`, `y`, `z` and `w`, which start at 0, 0, 0 and 1, together into `xyzw`, a `color`, `xyz`, a `vector3`, and `xy`, a `vector`, as Shader Graph's Combine gives RGBA, RGB and RG; `curve`, Curve, of both graphs, the y of its `curve` at its `value`, as Godot's and Unity's curve blocks remap a number: its `value` is `any`, as `add`'s, and a vector or a colour goes through the curve number by number, as GLSL's functions do; in an ira-shader its `value` is the drawn place's x when no wire gives one, so a block alone shows its curve across. Its `curve`, of the kind `curve`, is the block's own when no wire gives one, a curve in the block that the inspector's control edits (13.9), with its range beside it in the block's values, `curveRange`, or a curve property's when a Get gives one (6.7). An ira-shader builds its own curve into the code as a function of its own, `onlr_curve_` and the block's id, so it holds any number of points, and a property's through `onlr_curve`; both call `onlr_segment`, a way between two points as `Curve:at` computes it, so the shader's curve is the game's, and each has overloads for a `vec2`, a `vec3` and a `vec4`. An ira-script builds its own curve once, at the script's top, `local curve_<id> = onlr.curve.new({ ... })`, through its type's `heads`, the lines that a block holds there, and reads either with `at`: `curve_cv0wn0:at(value)`, `{ x = self.fade:at(place.x), y = self.fade:at(place.y) }`. Built on 2026-12-08, as the owner chose that day; any value and the ira-script's block added the same day, as the owner asked, since a curve is maths; and `expression` (below), in GLSL. |
  | `output`   | `color`, Output, whose input `color` starts white: the colour that the shader gives. An ira-shader has one: a second is an error that names it (`wires.check`), and a graph without one does not build as a shader. A type is the graph's result by its field `result`. |

  A wire between two sizes of vector takes the first numbers of the longer, or repeats a single number into each, or gives a missing alpha 1, as Shader Graph does.

  An `image`, a `gradient` and a `curve` are no values that GLSL ES keeps in a local: a Get of such a property gives each block that reads it its code, the property's name, in place of a line of its own (`INLINE` in `graph.lua`), so `Texel(picture, uv)`, `onlr_ramp(fire, t)` and `onlr_curve(fade, x)` read the `extern` itself. Their pins join only their own kind (6.2). A block's picture of one shows the image drawn across, the ramp from left to right, or the curve's y from left to right, as grey.
- `graph.glsl(g)` gives an ira-shader's whole GLSL, which the engine compiles (6.7) and Copy as GLSL writes (13.9), and for each of its lines its block's id, none for the wrapper's lines; or nil and the problem, which names its block. It holds an `extern` for each property, with its note (6.7), then a type's declaration that a block it needs has, once, as `time`'s `extern number time;` (a type's field `declares`), then `vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen)`, whose lines are those of the blocks that the Output block needs, in `graph.build`'s order, and `return` of its input. A block that the Output block does not need is not built. Its numbers are written with a point, so it is GLSL ES 1.00 as a phone takes it.
- `graph.blockGlsl(g, id, output)` gives a shader of one block's value, for its picture in the graph panel (13.9): only the blocks that it needs, with every property's `extern`, returning its output, its first when none is named, as a colour, as Unity's Shader Graph shows a value: a `number` `v` as `vec4(vec3(v), 1.0)`, a `vector` as `vec4(v, 0.0, 1.0)`, a `vector3` as `vec4(v, 1.0)`, a `color` as it is, an `image` as `Texel(image, uv)` and a `gradient` as `onlr_ramp(g, uv.x)`. The Output block's is the whole shader. It fails only on a problem of the blocks that it needs, so a block's picture shows while another block of the graph is wrong.
- When the engine loads a graph, it builds its code once, as text in memory, and compiles it: an ira-script's Lua with Lua's `load`, into a component type as a script's (6.1), and an ira-shader's GLSL with `love.graphics.newShader`. So a frame runs compiled code, as fast as a script or a GLSL file that does the same, and never reads a block. Nothing is written into the project, so a graph has one file (0.1).
- The built code is plain to read, a line for each block, each local named after what it holds (above). Copy as Lua script and Copy as GLSL write it into a file of the user's, and Convert to script replaces an ira-script with it (13.9).
- The engine keeps, for each line of the built code, the block that it came from. An error in a graph's code names the graph's file and the block, and the error that the game sends names the block's id (12.2). So the console's link opens the graph in a graph panel with the block chosen. An ira-shader's error when it compiles names its block in the same way, and so does a graph that cannot be built, such as one whose wire joins pins that cannot meet.
- The engine loads an ira-script with `graph.loadScript(path, name)`: it builds its Lua with `graph.lua`, loads it with Lua's `load` under the graph's file's name, and keeps each line's block. So an error at run time reads `ira-scripts/door.lua:12: attempt to index ...`, line 12 of the built Lua, and its stack names the same lines. `graph.blockAt(path, line)` gives a line's block; `graph.errorBlock(text)` gives the file and the block that an error's message, or its stack, names first, from such a line or from a graph that cannot be built, `ira-scripts/door.lua: block c4k8wd: the graph has no property gone`; and `graph.explain(message)` gives a message whose first place is such a line in that second form. The runner adds the block to the error that it sends (12.2).
- An ira-script and a script are both component types, so a node holds both, and they reach each other as any two components do: a script reads `self.node.components.door.open`, and a graph's Get Component and Get read a script's property, `self.node.components.watch.calls`, and call its methods.
- **An ira-script does what a script's code does, in the same way.** Decided with the owner on 2026-12-03: what a graph's blocks reach, and how, is what a script's code writes, so what a user learns in one stays true in the other. So another component is reached in two steps, as `local door = self.node.components.door` then `door.open = true` or `door:open()`: Get Component gives the component, and Get, Set and a method's call take it; a Message and a Send take as many arguments as a script's function and `node:send`; the events are every function that the engine calls, and LÖVE's callbacks, `draw` too; a node's `name`, `onlr.tree.root` and `onlr.tree.top` have blocks; a component's `isEnabled` and `setEnabled` are calls of the engine's `onlr.Component`; and an ira-script's Message is a method of its type, which the calls list under it, as a script's function `Door:open` is. Get Component's component is an object of its type's class, `door`, which comes from `onlr.Component`, so it joins a method of its type and any parameter of an `onlr.Component`.
- When the blocks cannot do something, a graph calls code, as Unity's Custom Function and Unreal's calls of C++ do, and keeps its own logic in files, never in the graph. Decided with the owner on 2026-12-03:
  - **Calls.** A graph's list offers, as blocks, every function that a component's code can call: LÖVE's, from its definitions (4.3); the engine's, such as `spawn` and `find` (7.2); a package's and a component type's own, from their annotations, as `bump.body:move` (6.1, 11.2); and the project's, a function of a module of `shared/` or of a component type, from its LuaCATS annotations. The pins come from the code itself: a `---@param` is an input, a `---@return` an output, of the kind that its type gives. An ira-shader's list offers the GLSL functions of the project's `shared/`, as an ira-script's offers its Lua functions there, whose own types give the pins: `float`, `vec2`, `vec3` and `vec4`. So a call keeps its function's own names, and changes when the code does. Decided with the owner on 2026-12-03: only a function that a comment documents is listed, of the project's own code and of the packages', a `---` comment before a Lua function, of LuaCATS, and a `//` comment before a GLSL function, so the author's comment says that a graph may call it, and a file's helpers stay its own; and the GLSL functions live in `shared/*.glsl`, beside the Lua modules of `shared/`, so the project's shared code is in one folder in both languages.
  - **Expression.** An `expression` block holds one line of maths, `a * 2 + sin(t)`, in Lua or GLSL as its graph is: each name in it that is not a function is an input of the kind `any`, which its wire decides, as `add`'s pins (above); an input without a wire is a number, and the result takes the inputs' kind. It gives a value and holds no statements: anything longer is a function in a file. Built on 2026-12-03, in the `math` family: its option `expression`, `a * 2 + b` at first, is read by `wires.expression` into tokens and the names of its inputs, in the order that they first come; a name followed by `(` is a call, and `pi` is a number in both kinds of graph. It holds numbers, names, `+ - * / % ^`, calls and brackets, and no word of Lua. `wires.expressionProblem` names a call of a function that the graph's kind lacks, and in an ira-shader `%` and `^`, which GLSL writes as `mod` and `pow`. Built, each name is its input's code in brackets, a call of an ira-script's is `math.`'s, and in an ira-shader each whole number is a float: `abs(sin((time_t1me00) * 2.0 + 3.14159265358979))`. An input cannot be named `expression`, the block's own text. Its limits: the result has the inputs' kind, so in an ira-shader a function that gives a number of vectors, such as `length(v)` or `dot(a, b)`, does not compile; use `length`'s own block. A wrong expression is the block's problem, which turns it red.
  - **Built on 2026-12-03.** The editor reads the annotations, with the engine's `library/annotations.lua`, which it runs as it does `wires.lua`, and `plugins/onlr/calls.lua` gathers them: LÖVE's definitions (4.3), read once, under `LÖVE › <module>`, a method under its class, `LÖVE › audio › Source`, and of `love.lua` only `getVersion` and its like, the rest being LÖVE's callbacks; the engine's `onlr.tree`, `Node`'s methods and `Component`'s, `isEnabled` and `setEnabled`, which `component.lua` declares as a class's fields of funs, `---@field isEnabled fun(self: onlr.Component): boolean`, and the methods of its own components, as the camera's (10), from the project's own engine, under `Engine`; each package's definitions (11.2), `packages/bump/bump.lua`, whose functions of the table of its name, `---@class bump`, are called as `require("bump").newWorld`, and whose classes' methods are under their class, `Packages › bump › World`, and the methods of its component types, `Packages › bump › body`; and the project's own, read each time the list opens: each module of `shared/`, under `My code › shared/<name>`, called as `require("shared.<name>").<function>`, the methods of its component types in `components/`, under `My code › components/<name>`, and its ira-scripts' Messages, each a method of its type whose arguments are inputs of the kind `value`, under `My code › ira-scripts/<name>`, and a package's ira-scripts' under `Packages › <package>`. A component type's methods are those of the table that its file returns, whatever it names it, each of the type's class, as Get Component gives it; the functions that the engine calls in a component, the event family's and `drawTree`, `drawTreeEditor` and `bounds`, are no calls. A function whose name starts with `_`, or marked `---@deprecated`, is left out; of the project's and the packages', a function that no `---` comment documents too. A call's block, of the type `call.function`, keeps its call in its file, `call = { code, label, method, pure, inputs, outputs, forms, file }`, so the engine builds it, and a game and an export run it, without annotations; `wires.typeOf` gives its pins (`pinsOf = { rule = "call" }`), and a code that is not a function's path, `love.audio.play` or `require("shared.maths").lerp`, is the block's problem (`wires.isCode`), so a graph's file builds no other Lua. A `---@param` is an input, in the function's order, and `name?` or `type?` one that may be left out, which without a wire or a value passes `nil`, nils at the end left out; each value of a `---@return`, `---@return number x, number y`, is an output, named as it, else `result`. A flow call declares its outputs' locals before the values that it takes, so the blocks after it reach them: `local count` then `count = require("shared.maths").remember(lerp)`, a call's local being named as any other's (above); a value call with several outputs is a call for each, `(select(2, love.mouse.getPosition()))`. Kinds: `number`, `integer`, `string`, `boolean` as `bool`, `onlr.Node` as `node`, `love.Image` as `image`; an alias of texts, as `love.FilterMode`, a `string` with a dropdown of its texts; a generic's name in backticks a `string`; a class its own kind, `love.Source`, which takes an object of a class that comes from it, from `wires.CLASSES`, LÖVE's classes and theirs, so an image joins `love.graphics.draw`'s `love.Drawable`, or from the classes that a call's output keeps, its `parents`, which `annotations.scan` reads from `---@class Enemy : Actor` and the engine reads without annotations, so a class of the project's own, or of a package's, takes its subclasses, and a component type's class comes from `onlr.Component`; and any other type, a table, a function or a union, `value`, which joins any pin, as Lua takes it. Only a number's and a text's inputs show a field. Pure, which ONLR decided: LÖVE's functions whose names start with `get`, `is` or `has`, and `love.math`'s that only compute, as `noise`, `random`, `gammaToLinear` and `triangulate`; the engine's readers, marked `---@pure` in its files, `tree.find` and `findComponent`, `Node:getParent`, `toWorld` and the rest; and the user's marked `---@pure`. A function that gives nothing is a flow block however it is marked.
  - **Overloads.** A function of several forms, `---@overload fun(max: number):number` beside its own signature, as `love.math.random()`, `random(max)` and `random(min, max)`, is one block whose option `form` is a dropdown of its forms, each named by its parameters, `random(min, max)`, the function's own first; its pins are the chosen form's, as an Expression's follow its text, and a change of form drops the wires of the pins that it no longer has. The call keeps each form's pins in `forms`, and the block's values the chosen form's label; a form's values take the names of the function's own in their places, so a wire from `number` stays when the form changes. A function of several forms is pure when each form gives a value. A form that the call does not have is the block's problem. Decided with the owner on 2026-12-03.
  - **An ira-shader's calls.** An ira-shader calls the GLSL functions of the project's `shared/`, `shared/noise.glsl`, which `annotations.glsl` reads: each whose type and parameters' types are `float`, `vec2`, `vec3` or `vec4`, as `in` takes them too, under `My code › shared/noise`, a value block whose output is `result`. The call keeps its file, `file = "shared/noise.glsl"` (`wires.isGlslFile`), and `graph.glsl` puts each file that the needed blocks call once before `effect`, read with `love.filesystem`, its lines naming the block that calls it, so an error in it names the block. An ira-script's calls are Lua's and an ira-shader's GLSL's: a call of the other kind is the block's problem. Built on 2026-12-03.
  - **Refreshing a call.** A call's block keeps the pins that its function had, so a game builds it without annotations. When a graph opens, and when the editor saves a file or a Lua file changes on disk, the graph panel reads the annotations again and gives each call's block that changed its function's new call, as one change of the project's history that Undo takes back, whose wires and values of pins that are gone drop, as when an option changes them; the console names each changed block, the function, and the wires taken off. A call's function is found again by its code, a method's class and an ira-shader's file. A block whose function is gone, as its annotations or its file are, is red, with why as its tooltip, and keeps its pins. Decided with the owner on 2026-12-03.
  - Its limits: a `...` is no input; an `---@overload` whose parameters are no names, or a GLSL function of an `int` or a `bool`, is not offered; a package's modules other than its definitions, as `physics/find.lua`, are not listed; and the calls' kinds from the annotations are not checked against the values at run time.
  - **The list of calls.** The list of blocks holds the calls in submenus by where each comes from, `Calls › LÖVE › audio › Source`, `Calls › Engine`, `Calls › Packages › bump`, `Calls › My code › shared/math`, as the core's menus open a submenu beside their menu (OpenECS's `panel:openMenu`, as a panel tab's right click opens Move › Left), and not as one long list with headings. So the right click's list of blocks becomes a core menu, with its search at the top. Typing in its search gives way to one flat list of every match, each with its place in grey after it, `Play   LÖVE › audio › Source`, so two of one name are told apart; an empty search shows the submenus again. Decided with the owner on 2026-12-03.
  - **Methods.** An object's method, such as `Source:play` or `Body:applyForce`, is a block whose first input is the object, of a kind named after its class, `Source`, which joins only a pin that gives one: a property whose kind holds it, such as a sound, or a call that returns one; a component type's method takes a Get Component's `component` (above). A subclass joins its parents' pins, as a `love.Image` joins a `love.Drawable`'s, and a class of the project's own its parents', which `annotations.scan` records from `---@class door : onlr.Component`. Decided with the owner on 2026-12-03.
  - **Flow or value.** A call is a flow block, as `set` is, so it runs once where its flow puts it, and its outputs reach the blocks after it in that flow, as `forEach`'s reach its `do`. A function whose annotations hold `---@pure` is a value block, as `add` is, built before each flow block that needs it (above): the user's, such as a `lerp`, and LÖVE's that only compute, such as `love.math.noise`, which ONLR's list marks so. Decided with the owner on 2026-12-03.
  - **The expression's functions.** An expression calls only maths: Lua's `math` in an ira-script, `sin`, `cos`, `abs`, `floor`, `min`, `max`, `sqrt` and the rest, without `math.`, and GLSL's built-in functions in an ira-shader, `sin`, `mix`, `step`, `length` and the rest. Every other name is an input. Decided with the owner on 2026-12-03.
  - **Patterns.** An ira-script's `text` family holds blocks that work on texts with Lua's patterns, as `string.match`, `string.find`, `string.gmatch` and `string.gsub` take them, which LÖVE has, so they need no library and Copy as Lua script gives the same pattern: `match`, whose option `pattern`, `"(%a+)%s+(%d+)"`, makes an output of each capture, a `string`, as an expression's names make inputs, and `found`, a `bool`; and `replace`, of a `text`, a `pattern` and a `replacement` such as `"%1!"`, which gives the new `text` and the `count` replaced. An ira-shader has no texts, so no `text` blocks. Decided with the owner on 2026-12-03: Lua's patterns, not regular expressions, which would be a library in every game. Built on 2026-12-03: `match`'s captures are its outputs `capture1` and on, each a `string`, or a `number` for `()`, which gives a place (`wires.captures`), before `found`; its `pattern` starts as `(%a+)`. A capture that does not match gives an empty text, or 0, so the blocks after it get a value of its kind. `replace`'s `pattern` is an option, as `match`'s, and its `text` and `replacement`, `%1` at first, are inputs, so a wire gives the replacement. A pattern that is wrong, with a bracket left open or a `%` at its end, is the block's problem. Its limits: each capture is its own `string.match` of the same text, and `replace`'s `text` and `count` each their own `string.gsub`, as a block of several outputs builds each.
  - **Find and For Each Match.** Decided with the owner on 2026-12-03, built the same day. `find`, Find, gives where its `pattern` is in its `text`, from its input `init`, 1 at first, as `string.find`: its captures, as `match`'s, then `found`, a `bool`, and `first` and `last`, the places of its first and last letters, 0 when it is not there. `forEachMatch`, For Each Match, is a flow block that runs its output `do` once for each match of its `pattern` in its `text`, as `string.gmatch` gives them, with its captures as outputs, or the whole `match`, a `string`, when the pattern captures nothing, and `index`, from 1, then `done`, as For Each Child does; its values reach only the blocks of its `do` (its `scope`). It builds `for capture1_x in string.gmatch(text, pattern) do` in a `do` block of its own that counts the index.
- The limits:
  - In LÖVE's own error screen, as in an exported game, an error at run time names the line of the built Lua, not the block: `graph.explain` is not applied there, as a game may set its own handler (8.1). Copy as Lua script shows the line. Lua's messages cut a file's name longer than about 60 characters, which then names no block.
  - A Message's and a Send's arguments are of the kind `value`, which joins any pin, as the engine does not know what a message carries: a wire of another kind than the value that comes is an error at run time, as in a script.
  - A touch's `id`, which no kind of pin carries, is an argument of the touch's events and no output.
  - A Get Component of a node without the component gives `nil`, and a Get, a Set or a call of a method on it is an error at run time, which names that block, as indexing `nil` is in a script. The engine does not check a type's or a property's name before the game runs, as it does not load the other type; Get and Set keep the other type's property's kind as the editor chose it, which a change of that type does not follow.
  - `forEach` goes over the node's list of children as it stands, as `ipairs` over `node:getChildren()` does in a script: a child that its `do` moves away with `node:setParent` makes it pass over the next.
  - A block that many flow outputs lead on to is built in each of their places, so its lines repeat in the built Lua.
  - An event whose `out` leads on to nothing builds no function, so the engine calls nothing for it.
  - An ira-script's property is of a kind that `onlr.property` declares with a default or with options alone: not a `group`, a `list`, a `component` or `values`. The graph panel offers `bool`, `integer`, `number`, `string`, `vector` and `color` (13.9).
  - A graph's properties are all shown in the inspector: a graph keeps no value of its own that the inspector does not show.

## 7. The engine's functions

### 7.1 A map

Every function that the engine calls in a component, and what makes it call it. A type defines those that it needs (6.3). A script calls the engine's own functions (7.2), and LÖVE's.

| When                                | The engine calls, in each component that has it                                   | Because of                                                          |
| ----------------------------------- | --------------------------------------------------------------------------------- | ------------------------------------------------------------------- |
| Its node enters the tree            | `load`, then `enable` if the component runs                                        | The top node or a root loading (8.1), `onlr.tree.spawn`, `onlr.tree.newNode` and `node:addComponent` |
| Before its first frame              | `start`                                                                           | The end of the frame in which it started to run                     |
| Each frame                          | For each event, LÖVE's callback of it; then `fixedUpdate`, `update`, `lateUpdate`; then `draw`, or `drawTree` for a group | The loop (8.1)                                     |
| Its node is paused, or resumed      | `nodePaused`, or `nodeResumed`: it keeps drawing, and gets no other call while paused | `node:setPaused`                                                    |
| It stops running, or starts again   | `disable`, or `enable`                                                            | `node:setActive`, `node:setParent` and `component:setEnabled`       |
| It leaves the tree                  | `disable` if it runs, then `destroy`, when the frame ends                         | `node:destroy`, `node:removeComponent` and `onlr.tree.loadRoot`              |
| Another component asks              | A function of the type's own                                                      | `node:send`, or a call such as `body:move(x, y)`                    |
| The editor shows a view             | `loadEditor` once its node is made and after a change, `updateEditor` while its node is chosen, `drawEditor`, `drawMarks`, `drawTreeEditor` and `bounds`, and nothing else | The node view (6.5, 12.3)                                           |

### 7.2 Functions for scripts

These are the engine's functions for scripts. The rest is LÖVE. The engine's source documents each.

| Function                                                                                                             | Does                                                                                                        |
| -------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| `onlr.start()`                                                                                                       | Starts the engine, from `main.lua`: makes the engine's loop LÖVE's (8.1).                                   |
| `onlr.conf(t)`                                                                                                       | Sets LÖVE's settings from the project's manifest, from `conf.lua` (3.1).                                    |
| `onlr.loop.load()`, `onlr.loop.event(name, ...)`, `onlr.loop.update(dt)`, `onlr.loop.draw()`, `onlr.loop.endFrame()` | The steps of the engine's loop, which a game's own `love.run` calls (8.1).                                  |
| `onlr.tree.top`, `onlr.tree.root`                                                                                    | The top node and the root (5).                                                                              |
| `onlr.tree.loadRoot(path)`                                                                                           | Ends the root and loads another node file as the root, when the current frame ends.                         |
| `onlr.tree.find(name)`                                                                                               | Gives the tree's first node of that name, in the tree's order (5).                                          |
| `onlr.tree.findAll(name)`                                                                                            | Gives a list of the tree's nodes of that name, in the tree's order.                                         |
| `onlr.tree.findComponent(type)`                                                                                      | Gives the tree's first component of a type, in the tree's order.                                            |
| `onlr.tree.findAllComponents(type)`                                                                                  | Gives a list of the tree's components of a type, in the tree's order.                                       |
| `onlr.tree.spawn(path, x, y, parent)`                                                                                | Makes an instance of a node file at a place in its parent, the file's own when left out, and returns it (9). |
| `onlr.tree.newNode(name, parent)`                                                                                    | Makes an empty node in its parent, and returns it.                                                          |
| `node:addComponent(type, values)`                                                                                    | Gives the node a component of a type that it lacks, and returns it.                                         |
| `node:removeComponent(type)`                                                                                         | Takes the node's component of a type off it when the current frame ends (6.4).                              |
| `node:send(name, ...)`                                                                                               | Calls the function of that name in each of the node's components that runs and has it.                      |
| `node:isActive()`, `node:setActive(active)`                                                                          | Whether the node runs, with all that is under it (6.4), and turns it on or off.                             |
| `node:isPaused()`, `node:setPaused(paused)`                                                                          | Whether the node, or a node above it, is paused (6.4), and pauses or resumes it with all under it.          |
| `node:getZ()`, `node:setZ(z)`                                                                                        | The node's `z` (5), and changes it.                                                                         |
| `node:getParent()`, `node:getChildren()`                                                                             | The node's parent, `nil` for the top node, and the list of its children.                                    |
| `node:setParent(parent, index)`                                                                                      | Moves the node, with all that is under it, to the end of another node's children, or to `index` among them. Under the top node, the end is before the root, which stays its last child (5). |
| `node:destroy()`, `node:isDestroyed()`                                                                               | Destroys the node and its children when the current frame ends, and says whether it was destroyed.          |
| `node:toWorld(x, y)`, `node:toLocal(x, y)`                                                                           | Turn a point of the node's space into the world's, and back.                                                |
| `node:setWorldPosition(x, y)`                                                                                        | Moves the node to a point of the world, whatever its parents' places are.                                   |
| `component:isEnabled()`, `component:setEnabled(enabled)`                                                             | Whether the component is on (6.4), and turns it on or off.                                                  |
| `onlr.richtext.parse(text)`, `rich:draw(font, limit, align, scale, time, shown, appeared)`, `onlr.richtext.plain(text)` | A text's marks, parsed once, and drawing it with them; its text without them (10.1). |
| `onlr.font.sharp(font)`, `onlr.font.apply(font)`                                                                     | The font at the size that the drawing shows it, and the scale to draw it at; `apply` also sets that scale (10). |
| `onlr.save.snapshot()`, `onlr.save.restore(snapshot)`                                                                | What the game's `onlr.saved` components keep now, as a plain table, and putting it back (7.3).              |
| `onlr.translate(id, ...)`, `onlr.setTranslator(fn)`                                                                  | The text of an id in the game's language; and what a package of translation gives the engine (7.4).          |
| `onlr.readData(path)`                                                                                                | The table of a file that holds a Lua table and runs no code, such as a game's own table of levels, read in a node file's sandbox (4.1); in the editor's preview, the file as the editor holds it, saved or not (12.2). |

- A node's fields are `name`, its place, `posX` to `sclY`, and `components`, which holds the components themselves (6.1). A script reads and sets them as plain fields: `self.node.posX = 10`. No function stands before a component: `self.node.components.onlr.sprite`.
- What the engine must act on when it changes is read and changed through functions, as the values of LÖVE's own objects are: whether a node is active or paused, its `z`, its parent and children, and whether a component is enabled. So a change that does more than set a value is always a call, and never looks like a plain assignment. A node file holds them as plain values (5), apart from whether a node is paused, which only a script sets.
- A node's `id` and `instance` are only the files' (9).
- A `parent` that is left out is the root.
- The list that `node:getChildren()` gives is the engine's own: a script reads it and does not change it.
- `node:setParent` keeps the node's own place, so the node moves with its new parent. To keep it where it is in the world, a script calls `node:setWorldPosition` after. A node cannot be moved under itself or a node under it, and the top node and the root cannot be moved.
- No node has tags: a component type is one. With an empty script `enemy` on every enemy, `onlr.tree.findAllComponents("enemy")` gives them all.
- When each function takes effect is in section 6.4.
- The functions that declare properties are in `onlr.property` (6.2). The engine's components have functions of their own, such as the camera's (10).
- A function takes a type's name as one text, dots and all: `onlr.tree.findComponent("bump.world")`.
- `onlr.tree.findComponent` finds what a root has one of. A component that many others need, such as the world that bodies collide in, is a component of the root (5), and the others find it by its type.
- `node:addComponent` takes the properties' values as the component gets them, such as a LÖVE image. An image, a sound and a font may also be given as a node file holds them, such as a path.
- `node:send` is a call, as `body:move(x, y)` is: it reaches every component of the node that runs, paused or not, and one that was made in the same frame.
- `node:send` is how a component makes an event of its own. The engine calls `keypressed` in every component when LÖVE reports a key; in the same way, a component that finds a contact calls `self.node:send("contact", other)`, and every component of that node that defines `contact(other)` is called. The name is agreed between the two components, and the engine does not know it.

### 7.3 Saving

What a save keeps is data on the nodes, as everything else of a game is: a node with `onlr.saved` (10) is kept by a save, and the component says what of it, so the author writes no code to save a level's state. The engine gives the snapshot and puts it back, and a package turns it into bytes and keeps them, as `binser`'s save does (11.15), since the engine knows no library (0.1). Planned with the owner on 2026-12-08, who chose a component that holds what is saved over a mark on each property's declaration, so one place says what a node keeps.

``` lua
-- in nodes/level.lua: the player keeps its place and its coins, and a coin stays taken
components = {
  player = { speed = 200 },
  onlr = {
    saved = { properties = { "player.coins" } },
  },
},

-- any script
local save = require("binser.save")
save.write("slot1")   -- keeps the game in the save folder, as slot1.sav
save.read("slot1")    -- loads the saved root, and sets its saved nodes back before they start
```

- `onlr.save.snapshot()` gives what every `onlr.saved` of the tree keeps now, as a plain table of numbers, texts, booleans and tables, which any library can write: the root's node file, and for the top node and the root, each saved node's place, whether it is on and the properties that it names, the nodes of their files that were destroyed, and the spawned nodes that are saved.
- `onlr.save.restore(snapshot)` loads the snapshot's root in place of the root when the frame ends, as `onlr.tree.loadRoot` does (5), then, before any of its components starts: sets each saved node's place and properties, as a script does after a spawn (6.4), and turns it on or off; destroys the nodes that were destroyed; and spawns the saved spawned nodes again, where they were, with what they kept. The top node stays, and gets what the snapshot keeps of it: its saved nodes' values, its destroyed nodes, and its saved spawned nodes, in place of those that it holds now. So `start`, and all that comes after, finds the saved values, and `load` the file's.
- A node is found in a save by its path of ids in the node file that made it (9): the top node's file, the root's, or for a node that `onlr.tree.spawn` made, that node's own file, as each spawned node is a scope of its own, kept under the node that it was spawned in. So the ids that the editor gives are what keeps a save right, and a save outlives a change of a node file that keeps its nodes' ids.
- A saved node that is destroyed is noted, when its `onlr.saved` has `exists`, in the file that made it, so a taken coin stays taken in every later save, also after a read. A spawned node is kept when its own `onlr.saved` has `exists`; the saved nodes under it are kept with it.
- A property is named by its type and its name, `player.coins`, and a save keeps values and paths: `bool`, `integer`, `number`, `string`, `choice`, `color`, `vector`, `vector3`, `file`, `nodeFile`, and `group` and `list` of those (6.2). A property of another kind, an image, a node or a curve, a component that the node lacks, or a property that its type does not declare, is an error that names the node and the property, when the snapshot is taken. A value goes back through the same conversion as a node file's.
- The limits, as they are now:
  - A field that a script keeps in `self` and declares no property for, such as a timer's count, is not saved: what must be saved is a property.
  - A node that `onlr.tree.newNode` made, and one under it, has no id: a save does not keep it, nor a node spawned under it.
  - A spawned node that is not saved takes the saved nodes under it with it: they are not kept.
  - A curve, a gradient, a reference and a shader's values are not saved (above).
  - A save keeps one root: a game whose rooms each keep their own state saves each room before it leaves it, under a name of its own.
  - Whether a node is paused is not saved, as no node file holds it (6.4).
### 7.4 Translation

A text that the player reads is held as an id, such as `menu.start`, and the game shows it in the player's language. A string property declared with `translate = true` keeps the id in the node file, and its component gets the language's text: `onlr.text`'s `text`, the texts of SUIT's button, label and checkbox (11.13), and any script's own. A package gives the engine the texts, as `smiti18n.language` does (11.16), since the engine knows no library (0.1). Planned with the owner on 2026-12-08, who chose a property's option, so every text shares one way, and dotted ids, which stay when a word of a language changes.

``` lua
-- components/hud.lua
Hud.greeting = onlr.property.string("hud.hello", { translate = true })

-- languages/de.lua
return { de = { hud = { hello = "Hallo" }, menu = { start = "Starten" } } }
```

- `onlr.setTranslator(fn)` gives the engine the function that turns an id into a text, or `nil` for none, and sets every translated property of the game again from its ids. A package calls it when its language starts, and again when it changes. So a node file's ids, a type's default, and the ids that a script gives `node:addComponent`, become texts when their component gets its values, and again at each change of the language.
- An id that the translator does not know, and every id while there is no translator, shows as it is, so a missing text is seen, and an empty one stays empty. A translation holds marks (10.1), which move with its words.
- A text that a script sets is the script's: a change of the language leaves it, and sets only the properties whose texts are still those that the engine gave. A script that makes a text, such as a score, makes it with `onlr.translate(id, ...)`, which gives the text of an id now, with what the translator takes beside it, such as smiti18n's values for its `%{name}`s: `onlr.translate("hud.score", { score = 5 })`. Made each frame, it follows the language.
- A `list` or a `group` of such strings is translated item by item.
- The limits, as they are now:
  - The node view shows the ids, as the preview has no language: the top node, which holds it, is not loaded there (6.5).
  - The inspector edits the id as a text, and does not show its translation, nor offer the ids that the languages hold.
  - A translated text that a script has set does not come back to its id: the script sets it again, or `onlr.translate`s it.

## 8. The loop

### 8.1 A frame

- `onlr.start` sets `love.run`, LÖVE's own loop. The engine's loop does what LÖVE's does, and adds the tree. Each step that it adds is a function of `onlr.loop`, so a game that sets its own `love.run` calls them from its own loop:
  1. It calls `love.load`, if the game defines it, then `onlr.loop.load()`, which loads the top node and the first root: the manifest's start node, or the node file that Play names (12.1).
  2. For each event, it calls LÖVE's handler of it, as LÖVE's loop does, which calls the game's own callback, such as `love.keypressed`. Then `onlr.loop.event(name, ...)` calls the components' function of that name.
  3. It calls `love.update(dt)`, then `onlr.loop.update(dt)`, which calls the components' `fixedUpdate` as often as the time asks (6.3), then their `update`, then their `lateUpdate`. `update` and `lateUpdate` receive LÖVE's raw `dt` unclamped, as `love.update` does; `fixedUpdate` caps at 8 steps a frame, and a game that wants bounded `dt` clamps it in its own scripts.
  4. It clears the window and calls `onlr.loop.draw()`, which calls the components' `draw` in the order of drawing, and each group's `drawTree` in its place (5). Then it calls `love.draw()`, which draws over the nodes in the window's own space.
  5. It shows the frame.
  6. It calls `onlr.loop.endFrame()`, which takes out what was destroyed, loads a new root if a script asked for one, and calls `start` of the components that started to run (6.4).
- The events go through LÖVE's own table of handlers, `love.handlers`, as in LÖVE's loop. So a library that adds to it, such as one that draws an interface and hears the keys, works as in any game.
- So code written for plain LÖVE in `main.lua` keeps working beside the nodes, such as an interface drawn in `love.draw`.
- The engine runs on LÖVE's main thread, as a LÖVE game does. A script may use `love.thread` as in any game.
- An error is LÖVE's: the game stops and LÖVE's error handler shows it, as in any game. A game may set its own handler, as LÖVE allows. Played from the editor, the stopped game still shows its nodes there (12.6).
- In an exported game the loop does this and nothing else. What serves the editor is not in the project: the engine loads it from the editor's plugin, and only when the editor starts it (12.1).

### 8.2 How the tree is kept

- A node is a Lua table with the fields of section 7. A component is a Lua table of its own values, which finds its type's functions and defaults through a metatable. A script reads and sets their fields as plain fields, and the engine does not watch them.
- What the engine keeps of a node is in fields of the node whose names start with an underscore, which are the engine's. Their definitions mark them as `package`, so a code editor leaves them out of a script's completion and warns when a script reads one; the engine's files that read them turn that warning off. What it keeps of a component is in a record of its own, outside the component, so every field of a component is the script's.
- What changes which functions run, or their order, is not a field: a node's `active`, whether it is paused, its `z`, parent and children, and a component's `enabled`. The engine keeps them, and a script reaches them through functions (7), so the engine knows of each change when it is made.
- All nodes share one metatable, and the components of a type share one, so LuaJIT compiles a script's code once for every component that runs it.
- For each function that a frame calls, the engine keeps one flat list of the tree's components that have that function, in the order of the tree: for `fixedUpdate`, `update` and `lateUpdate`, and for each event from the first time LÖVE sends it. The list of `draw` is in the order of drawing instead, and each group has one of its own (5). A frame walks the list of `update` and the list of `draw`, and an event walks the list of its name. So the engine walks no tree and asks no component what it has while the game runs, and a node costs a frame nothing for what its components do not define.
- The lists change only when a component starts or stops running, when a node is paused or resumed, when a node is moved, or when a `z` changes, at the moments that section 6.4 names. What changes builds as little as it can, the next time a list is walked, so a frame in which nothing changed builds none:
  - A component that stops stays in its lists, which pass over it, so a node that is destroyed or turned off builds nothing, unless its `drawTree` draws a group, which builds the groups again. One that starts again before the lists are built again runs where it was.
  - A component that starts to run joins the end of its lists when it comes after their last component in the tree's order, as one of a node spawned last under the root does, and its draw joins its group after the draws of its `z` and the lower ones, when they come before it. Else the lists, or the groups, are built again from the tree.
  - A `z` that changes builds the groups of drawing again, and not the lists of the updates; a node that is moved, or paused or resumed, builds them all.
  - When many components stopped since the last build, a quarter of the lists, the next start builds them again, so they do not grow.
  - The components that start at a frame's end are sorted in the tree's order; when many start, as when a level loads, the tree is walked instead.
- A node's place is plain fields, which the engine does not watch. It compares them when it uses the node's place in the world: to draw, and in `toWorld`, `toLocal` and `setWorldPosition`. Each node keeps that place as a LÖVE transform, and the engine works it out again only for a node whose place, or whose parent's transform, differs from the one it used last.

### 8.3 The engine's files

Each file of the engine holds one thing. The engine is laid out as a package is (11.2): what a game calls and what the editor reads at the top, and its own modules in `library/`, which `init.lua` joins. A game requires `onlr`, never a file of `library/`.

| In `packages/onlr/`                                 | Holds                                                                                                                                                      |
| --------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `manifest.lua`                                      | The engine's name and its version, as a package's manifest holds them (11.2).                                                                              |
| `init.lua`                                          | What `require("onlr")` gives: `start`, `conf`, and the namespaces of the files below. It joins them, sets where `require` looks (3.1), and does nothing else. |
| `library/loop.lua`                                  | `onlr.loop`: the loop and its steps (8.1).                                                                                                                 |
| `library/tree.lua`                                  | `onlr.tree`: the root, the tree and its lists (8.2).                                                                                                       |
| `library/node.lua`                                  | Nodes and their functions (7).                                                                                                                             |
| `library/component.lua`                             | Component types (6.1): finding and loading a type's file, a script's or an ira-script's, and a node's `components`.                                        |
| `library/life.lua`                                  | The life of components (6.4), and the lists that a frame walks (8.2).                                                                                      |
| `library/build.lua`                                 | Making nodes from node files: their fields, components and values (9).                                                                                     |
| `library/instances.lua`                             | The walk over a node file's nodes and its instances, with their changes and ids (9), which the editor's trees share. It requires nothing.                   |
| `library/property.lua`                              | `onlr.property` (6.2), and turning a node file's values into a component's.                                                                                |
| `library/curve.lua`                                 | `onlr.Curve`, what a `curve` property gives a component: its points and `at(x)` (6.2); a curve as a shader's array and as GLSL (6.7, 6.8).                |
| `library/gradient.lua`                              | `onlr.Gradient`, what a `gradient` property gives a component: its stops, its blend and `at(t)` (6.2); a gradient as a shader's array and as GLSL (6.7, 6.8). |
| `library/font.lua`                                  | `onlr.font`: fonts at the size that the drawing shows them (10).                                                                                           |
| `library/richtext.lua`                              | `onlr.richtext`: a text's marks, parsed, laid out and drawn (10.1).                                                                                        |
| `library/shader.lua`                                | Shaders (6.7): loading a GLSL file or an ira-shader, reading its values, checking it as GLSL ES, and `time`.                                              |
| `library/graph.lua`                                 | Graphs (6.8): reading a graph, building its code, loading an ira-script as a component type, and naming the block of a line of it. `onlr` does not join it: a game uses a graph through its component or its shader, never the builder, which the preview runs for the editor (12.5). |
| `library/wires.lua`                                 | The kinds of a graph's pins, and which wires can join (6.8). It requires nothing, so the editor loads it from the project's engine (13.9).                 |
| `library/blocks/`                                   | The types of blocks (6.8), a file for each family: each type's pins and the code that it builds: `event.lua`, `flow.lua`, `input.lua`, `property.lua`, `node.lua`, `math.lua`, `pattern.lua`, `text.lua`, `call.lua`, `debug.lua` and `output.lua`. |
| `library/data.lua`                                  | Reading data files (4), and loading the files that properties name.                                                                                        |
| `library/formats.lua`                               | The definitions of the data files' formats (4.3). Only a code editor reads it.                                                                             |
| `components/`                                       | The engine's components (10), one in each file: `sprite.lua`, `text.lua`, `typing.lua`, `shape.lua`, `paint.lua`, `shader.lua`, and the camera's in `camera/`: `view.lua`, `follow.lua`, `limits.lua` and `shake.lua`.                                                   |
| `license.txt`                                       | The engine's licence, which an export holds (14.1).                                                                                                        |

- The engine is in `packages/` as a package is, with its components in `components/`. So the editor finds the engine's components and a package's in one way. ONLR's repository keeps it so too: its `packages/` holds the engine and the packages that ONLR ships, with the same files that a project holds. Its source carries its own definitions (4.3), so it needs no definitions file.
- `conf.lua` loads the engine before LÖVE has loaded its modules for drawing, input and the rest (3.1): only its file functions are sure to be there. So no file of the engine uses another part of LÖVE while it loads, only when its functions run.

## 9. Instances

``` lua
-- nodes/coin.lua
---@type onlr.NodeFile
return {
  format = 1,
  id = "c0in7x",
  name = "Coin",
  components = {
    coin = {},
    onlr = {
      sprite = {
        image = "images/coin.png",
      },
    },
  },
  children = {
    {
      id = "g1nt4k",
      name = "Glint",
      posX = 4,
      posY = -4,
      components = {
        onlr = {
          sprite = {
            image = "images/glint.png",
          },
        },
      },
    },
  },
}
```

``` lua
-- in nodes/level.lua: an instance that is twice as large, worth more, and with its glint off
{
  id = "t1r6bz",
  instance = {
    base = "nodes/coin.lua",
    changes = {
      ["c0in7x"] = {
        name = "Big coin",
        posX = 700,
        posY = 540,
        sclX = 2,
        sclY = 2,
        components = {
          coin = {
            worth = 5,
          },
        },
      },
      ["g1nt4k"] = {
        active = false,
      },
    },
  },
},
```

- A node file holds another as an instance: a node with an `id` of its own and `instance`. Any node file can be held so, as any can be loaded as the root (5).
- A node file's first node may be an instance too. The file is then a variant of its base, such as `nodes/bigcoin.lua`, a coin that is worth 5. A variant is held and loaded as any node file, and a change to its base reaches it.
- `instance` holds all that the instance is, in one table:

  | Field     | Holds                                                                                         |
  | --------- | --------------------------------------------------------------------------------------------- |
  | `base`    | The node file that the instance is made from.                                                 |
  | `changes` | What the instance changes in the base's nodes: for each changed node, an entry under its id.  |

- The instance is the base's nodes with the changes laid over them: what a change writes replaces the base's, and what it leaves out is the base's.
- Every node of the base is changed in the same way, the first one and those under it. In the sample, `c0in7x` is the coin itself and `g1nt4k` is its glint.

  | In a change                                                     | Does                                                                                         |
  | --------------------------------------------------------------- | -------------------------------------------------------------------------------------------- |
  | `name`, `posX`, `posY`, `rot`, `sclX`, `sclY`, `z`, `active` and `componentOrder` | Replaces the same field of the node. A `componentOrder` replaces the base's list whole. |
  | `components`                                                    | Is laid over the node's components, name by name: each value replaces that property's. A component that the node lacks is added to it. |
  | `children`                                                      | Adds nodes under the node, after its own children. They are nodes of the file that writes them, with ids of that file. |

- A value replaces a property whole. A group is the exception (6.2): it is laid over field by field.
- So an instance changes values, and adds components and children. It removes nothing: what it does not want of its base, it turns off, with `active = false` for a node and `enabled = false` for a component, as the sample does with the glint. What is off still loads, and stays in the tree.
- A node of the base may be an instance too. A change names a node inside it by a path: the inner instance's id, a slash, and the node's id in that instance's base, such as `ch3st9/g1nt4k`. The inner instance's own changes are laid over first, then the outer one's.
- A node file cannot hold itself, directly or through another.
- An id is read in the file that writes it, since the tree holds an id once for each instance:
  - A property that names a node holds an id of its own file. In a base, it gives each instance's own node.
  - From outside, a node inside an instance is named by a path too: the instance's id, a slash, and the node's id in the base, such as `t1r6bz/g1nt4k`. The instance's first node is named by the instance's id alone.
  - Ids are for the files and the editor. The engine turns each into its node when a file loads, and a script never looks a node up by id.
- A change or a reference that names no node, such as after a merge in git, is an error in the game, which names the node file and the id, as a path that names no file is (6.2). The editor clears such names when it deletes a node (13.6).
- A change to a node file reaches every instance of it, apart from what the instance's changes write.
- When the base later gets a component that an instance added, what the instance wrote is from then on a change of the base's component. Nothing else is needed.
- An instance's nodes are nodes of the tree as the others are: `onlr.tree.find` and `onlr.tree.findComponent` look through them too.
- The engine and the editor walk instances with one file, the engine's `library/instances.lua`, so this section lives in one place. The walk reads each node file, lays an instance's changes over its base's nodes in their order, and reads each id in the file that writes it; what a node is, and what laying an entry over it does, is its caller's. The engine makes nodes with components; the editor makes the nodes that its panels show, each with where a change of it is written (13.1). The editor goes on past an instance whose base does not load, which becomes a node with an error, and marks an instance's change that names no node (13.6); a game stops at both; in the node view, the engine notes both on their nodes, so an instance whose base does not load is an empty node with its error, drawn with a node's red outline, and its neighbours and the rest of the file are still drawn.
- `onlr.tree.spawn` makes an instance while the game runs, and calls `load` and `enable` of its components before it returns (6.4).

## 10. The engine's components

The engine has twelve component types: `onlr.shape`, a node's outline, `onlr.grid`, a layer of tiles (11.7), three that draw, one that types a text, one that draws through a shader, `onlr.saved`, which says what a save keeps (7.3), and the camera's four in the folder `camera/`: the view, and three that help it. A folder of types (6.1) keeps a family together, so `onlr.camera.follow` is found beside `onlr.camera.view`. They are written as scripts are, with the functions of section 7 and LÖVE alone.

| Type          | Is                                                                                                  |
| ------------- | --------------------------------------------------------------------------------------------------- |
| `onlr.sprite` | An image, or a part of one.                                                                         |
| `onlr.text`   | A text in a font, with marks that colour and move parts of it (10.1).                               |
| `onlr.typing` | Types its node's text letter by letter, with a sound, and tells its node (10.1).                     |
| `onlr.shape`  | A node's outline: a rectangle, a circle, a polygon or a line. It draws nothing in the game.          |
| `onlr.paint`  | Draws its node's `onlr.shape`, filled or as an outline, in a colour.                                 |
| `onlr.grid`   | A layer of tiles: cells that name the tiles of a tileset, which it draws, and which bodies and paths read (11.7). |
| `onlr.shader` | Draws its node and all under it through shaders, in passes (6.7): the first on each draw alone or on all of them as one picture, and each later one on the picture. |
| `onlr.saved`  | What a save keeps of its node: its place, whether it is on, whether it exists, and properties of its components (7.3). |
| `onlr.camera.view` | A view: it draws its node and all under it as a group (5), moved, turned and zoomed so that the middle of its screen shows its point. |
| `onlr.camera.follow` | Moves its node's camera to follow a node, smoothly, with a deadzone.                          |
| `onlr.camera.limits` | Keeps what its node's camera shows inside a rectangle, such as a level's edges.               |
| `onlr.camera.shake`  | Shakes its node's camera when a script asks, and the shake fades.                             |

- A camera shows only what is under its node. So a level puts its world under a node with the camera, and what stays on the screen, such as a score, beside that node. The score draws at the window's pixels, and the camera does not move it.
- What no camera holds draws as plain LÖVE does, with 0, 0 at the window's top left.
- A camera's screen is what it draws into, of the size of its `width` and `height`: when they are 0, as they are by default, the game's screen, `onlr.getScreenSize()`, which is the window's unless a component that scales the game set its own with `onlr.setScreenSize(width, height)`, as `push.screen` does (11.10). So a camera under a screen follows a game whose size changes with the window, and a camera's own `width` and `height` still win. The engine knows nothing of push: any component that scales the game calls the same function, and `nil, nil` when it stops. Things that read `love.graphics.getWidth()` themselves still get the window's.
- A camera's properties move it, not its node's place, which moves the world under it. A script follows the player by setting them in `lateUpdate`: `camera.posX, camera.posY = player.posX, player.posY`.
- `camera:toWorld(x, y)` turns a point of the camera's screen into the point of the world that the camera shows there, in the space of `node:toWorld` (7). `camera:toScreen(x, y)` turns it back. So a click finds its place in the level: `camera:toWorld(love.mouse.getPosition())`. In a game that a library scales, the library first turns the pointer's place into the game's, such as with push's `toGame`.
- A package of a camera library gives a component that draws a group in the same way (11).

Their properties use LÖVE's names wherever LÖVE has one:

| Type          | Property          | Kind                                          | Default    | Is                                                                                               |
| ------------- | ----------------- | --------------------------------------------- | ---------- | ------------------------------------------------------------------------------------------------ |
| `onlr.sprite` | `image`           | `image`                                       |            | The image.                                                                                       |
|               | `quad`            | `group` of `x`, `y`, `width` and `height`     | 0          | The part of the image to draw, as a LÖVE quad. A `width` or a `height` of 0 draws the whole image. |
|               | `origin`          | `vector`                                      | 0, 0       | The point of the image, in its pixels, that is at the node's place. The node turns and scales around it. |
|               | `color`           | `color`                                       | white      | What the image is multiplied by, as `love.graphics.setColor` does.                               |
| `onlr.text`   | `text`            | `string`, translated                          | empty      | The text: an id, which shows in the game's language (7.4), or a text that no language knows, which shows as it is. |
|               | `font`            | `font`                                        | LÖVE's default, 12 | The font.                                                                                |
|               | `color`           | `color`                                       | white      | The text's colour.                                                                               |
|               | `width`           | `number`                                      | 0          | Where lines wrap, as the limit of `love.graphics.printf`. 0 wraps nothing.                       |
|               | `align`           | `choice` of left, center, right and justify   | left       | How the lines lie within `width`.                                                                |
| `onlr.typing` | `speed`           | `number`                                      | 30         | Letters a second. 0 shows the text at once.                                                      |
|               | `sound`           | `sound`                                       |            | Played for each letter that is not a space or a sign.                                            |
|               | `soundEvery`      | `integer`                                     | 2          | Letters for each sound: 1 plays it for every letter.                                             |
|               | `pitch`           | `group` of `min` and `max`                    | 0.9, 1.1   | Each sound's pitch is chosen between them, so it does not drone.                                 |
|               | `playOnStart`     | `bool`                                        | true       | Types the text when the component starts. Otherwise the text shows whole until a script calls `play`. |
| `onlr.shape`  | `kind`            | `choice` of rectangle, circle, polygon and line | rectangle | The shape. The inspector shows only the properties of the chosen kind (6.2).                   |
|               | `width`, `height` | `number`                                      | 32         | A rectangle's size.                                                                              |
|               | `radius`          | `number`                                      | 16         | A circle's.                                                                                      |
|               | `points`          | `list` of `vector`                            |            | A polygon's corners, or a line's points, in the node's space.                                    |
|               | `origin`          | `vector`                                      | 0, 0       | A rectangle's and a circle's: the point of the shape that is at the node's place, as a sprite's (above), a rectangle's from its top left and a circle's from its middle. The node turns and scales around it. A polygon's and a line's points are in the node's space already, so they have none, and one value has one owner. |
| `onlr.grid`   | `tileset`         | `tileset`                                     |            | The tileset whose tiles the cells name (11.7). Its tiles' size is the cells'.                    |
|               | `columns`, `rows` | `integer`                                     | 20, 15     | The grid's size in cells.                                                                        |
|               | `cells`           | `list` of `string`                            | empty      | Each row from the top, its tiles from the left parted by spaces, 0 for none, with `h`, `v` and `d` after a flipped tile (11.7). |
|               | `color`           | `color`                                       | white      | What the tiles are multiplied by, as `love.graphics.setColor` does.                              |
| `onlr.paint`  | `mode`            | `choice` of fill and line                     | fill       | Filled, or as an outline. A line shape is a line in either.                                      |
|               | `lineWidth`       | `number`                                      | 1          | The width of a line and of an outline, as `love.graphics.setLineWidth`.                          |
|               | `color`           | `color`                                       | white      | The shape's colour.                                                                              |
| `onlr.shader` | `covers`          | `choice` of draws and picture                 | draws      | How the first pass shades. `draws`: each draw of its nodes goes through the shader alone, as a hit's flash or an outline needs. `picture`: its nodes draw into one picture, which then draws through the shader, as a blur or a ripple over a whole level needs. |
|               | `passes`          | `list` of a `group`: `shader`, and `values` (6.2) | empty   | The shaders, in the order that they shade, each with its values: a GLSL file or an ira-shader. |
| `onlr.saved`  | `place`           | `bool`                                        | true       | The node's place, turn, scale and `z`.                                                           |
|               | `active`          | `bool`                                        | false      | Whether the node is on, as `node:setActive` sets it. The inspector names it On or off.           |
|               | `exists`          | `bool`                                        | true       | A node of a file that is destroyed stays destroyed, as a taken coin; a spawned node is spawned again (7.3). |
|               | `properties`      | `list` of `string`, with `pick`               | empty      | The properties that the save keeps, each its type and its name, such as `player.coins`: the inspector offers those of the node's components that a save keeps (6.2). |
| `onlr.camera.view` | `posX`, `posY`    | `number`                                      | 0          | The point, in its node's space, that the middle of its screen shows.                             |
|               | `rot`             | `number`                                      | 0          | Its angle, clockwise. What it shows turns the other way.                                         |
|               | `zoom`            | `number`                                      | 1          | How large the camera shows its nodes: 2 is twice as large.                                       |
|               | `width`, `height` | `number`                                      | 0          | The size of its screen, in pixels. 0 is the game's screen, `onlr.getScreenSize()`.               |
| `onlr.camera.follow` | `target`    | `node`                                        |            | The node that the camera follows. A script may set it.                                           |
|               | `offset`          | `vector`                                      | 0, 0       | Added to the target's place: the camera shows a point ahead of it or above it.                   |
|               | `smoothing`       | `number`                                      | 0.1        | About the seconds that the camera takes to catch up. 0 keeps it on the target.                   |
|               | `deadzone`        | `vector`                                      | 0, 0       | A rectangle around the camera's point in which the target moves and the camera does not.         |
| `onlr.camera.limits` | `x`, `y`, `width`, `height` | `number`                    | 0, 0, 640, 360 | The rectangle, in the camera's node's space, that all the camera shows stays in.            |
| `onlr.camera.shake` | `amplitude`  | `vector`                                      | 8, 8       | The farthest it moves, across and down.                                                          |
|               | `angle`           | `number`                                      | 0.05       | The farthest it turns, an angle (6.2).                                                           |
|               | `frequency`       | `number`                                      | 15         | How fast it shakes.                                                                              |
|               | `decay`           | `number`                                      | 1.5        | How much of a shake of 1 fades in a second.                                                      |

- A text draws at the size that the drawing shows it. LÖVE makes a font's letters at the font's size, so a node's scale, a camera's zoom or the node view's zoom would stretch those pixels and blur them. `onlr.text` measures how much the drawing scales, the larger of its two axes, takes the same font at that size, and draws it at the inverse scale; when the drawing neither turns nor stretches, it also puts the text's place on a whole pixel of the screen. These are `onlr.font.sharp` and `onlr.font.apply`, which a script that draws text uses the same way, and SUIT's widgets use too (11.13). A font of a size is loaded once, and asking for it again, as each draw does, finds it with no new key or table, so a scaled text makes no garbage. The limits:
  - A font that the engine did not load, such as one that a script made with `love.graphics.newFont`, draws as LÖVE draws it, stretched.
  - A size is made at most 512, and each size that a scale gives is a font of its own: a text whose scale a tween moves makes many, which the engine lets go when the root changes (6.2).
  - A text that a node stretches more on one axis is sharp along the larger one only.
  - Lines that wrap, of a `width`, are measured with the sharp font, so they may break a little apart from where `bounds` says.
  - Under push's canvas (11.10), the scale of the canvas is not in the drawing, so the text is as sharp as the game's own size.
- One value has one owner (0.1): `onlr.shape` holds a node's outline, and what uses an outline reads it there, each time it uses it. `onlr.paint` draws it, `physics.fixture` collides with it (11.4), a shadow caster casts a shadow of it (11.14), and `bump.body` takes its rectangle (11.3). So the user sizes a wall once, and its look, its collision and its shadow follow. Each needs `onlr.shape` (6.6). A level's tiles have one owner in the same way, `onlr.grid`: `bump.body` and `physics.fixture` on its node, which need `onlr.shape` or `onlr.grid`, make its collidable cells collide, and `astar.finder` reads its cells and their costs (11.7, 11.18).
- `shape:outline()` gives the shape in its node's space, the origin taken off a rectangle and a circle, as LÖVE's functions take it: a rectangle's `x`, `y`, `width` and `height`, a circle's `x`, `y` and `radius`, or the `points` as one list, x, y, x, y. `shape:drawShape(mode)` draws it with LÖVE in the colour that is set; a polygon of fewer than 3 corners, or a line of fewer than 2 points, draws nothing. `outline` makes a new table at each call, for what reads the shape now and then, such as a body when it starts; `drawShape`, which draws at each frame, makes none: a rectangle and a circle draw from the shape's values, and a polygon's or a line's points go into one list that the shape keeps and fills again.
- While a shader is set, as an `onlr.shader` of the node or a node above it sets it (6.7), a filled shape draws as a mesh, a fan as `love.graphics.polygon` fills, whose UV goes from 0 to 1 across the shape's bounds, so a shader's `uv` goes across a shape as across a sprite's image, and a graph by `uv` looks the same on both. A circle has LÖVE's count of corners for its radius at a scale of 1. The shape keeps its mesh, and makes it again only when its values change. Without a shader the UV shows nowhere, and LÖVE's own `rectangle`, `circle` and `polygon` draw it, which LÖVE batches into few draws. The limit: a mesh is a draw of its own, so 5000 shapes under one shader take about 12 ms a frame to draw, against about 7 ms with LÖVE's batched shapes, measured offscreen on the owner's computer; shapes without a shader keep their speed. An outline has no UV, as a line has no inside.
- In the node view, an outline that no `onlr.paint` draws shows as a thin green line of one pixel at any zoom, as a collider's does in Unity, so a node of a shape alone is seen and chosen; on a node that paints it, the line shows when the node is chosen.
- Each pass holds its shader's values (6.7) in `values`, a table with a field for each. The inspector shows them under the pass's shader, one row each, as the file and its notes declare them, and a node file keeps those that the user set, as `passes = { { shader = "effects/flash.glsl", values = { amount = 0.5 } } }`. A script sets one as a field, `shader.passes[1].values.amount = 1`, and the shader gets it before the next draw. Components that name one file share its shader, so each pass sends all of its file's values before it draws (6.7).
- `onlr.shader` is a group (5). With `draws`, it sets its shader, sends its values, draws its nodes, and sets back the shader that was set before it. LÖVE has one shader at a time, so a shader under it replaces it for the nodes under that one: a player's flash and its level's tint do not add up. Shaders add up in passes, which shade one after another, or under a `picture`, which shades what the shaders under it drew. With `picture`, it draws its nodes into a canvas of the size of what it draws into, the window or push's canvas (11.10), at the screen's pixel density, so it stays sharp on a phone. It clears the canvas to transparent, draws its nodes with the drawing's place, then draws the canvas through the shader with none, as `moonshine.chain` does (11.11). So what drew before its node shows where its nodes draw nothing, and a `picture` above other shaders takes in what they drew.
- With more than one pass, the nodes draw into a picture: through the first pass's shader with `draws`, or as they are with `picture`, when the first pass shades the picture too. Each later pass draws the picture before it through its shader into another picture, and the last into what the drawing goes into. So a flash on each sprite and a ripple over the group are one component of two passes, and three passes cost three pictures' drawing but only two canvases, which they take in turn. A pass without a shader is passed over, and with no pass the nodes draw as if there were no component.
- A picture is drawn through its shader with LÖVE's own blending, as `moonshine.chain` draws its effects: a shader that gives a colour to a transparent pixel, as a tint does, leaves it transparent.
- In the node view, `onlr.shader` draws as in the game, through `drawTreeEditor` (6.5), with `time` at 0. While its node is chosen, its `updateEditor` moves `time`, so a shader that moves with it plays, as an animation does.
- The limits of `onlr.shader`, as they are now:
  - Each `draws` sets its shader twice, and each set ends a batch of LÖVE's draws. So many nodes with a shader each cost many draws; one shader on their parent shades them all at the cost of one.
  - Shaders under a `draws` do not add up, as above; passes do.
  - A `picture`, and each pass after the first, costs a canvas of the screen's size: two at most.
  - A picture holds colours multiplied by their alpha, and LÖVE's blending multiplies them again, so a half-transparent edge, such as an image's soft border, darkens a little in a picture. A shader that knows it divides its colour by its alpha first.
  - An instance's change to one pass's value is a change of the whole list of passes, as a `list`'s change is (9): the instance keeps every pass as it was then, and a later change of its base's passes does not reach it.
- A sprite, a grid, a text and a paint have `drawEditor` (6.3), as they look, a grid's `updateEditor` plays its animated tiles while its node is chosen, and its `drawMarks` its edge, and a text's `updateEditor` moves its effects while its node is chosen (10.1); a typing has none, as typing is seen in the game; a shape, a camera's view and its limits have `drawMarks`, as only the editor shows them; and all but the paint have `bounds`. `onlr.paint`'s node is chosen by its shape's bounds; the camera's follow draws its deadzone as a mark and has no `bounds`, and its shake shows nothing. A camera's `drawMarks` draws the frame of what it shows, in blue and 3 pixels wide, named "Camera" inside its top left, at the same size at any zoom.
- The camera's helpers are components beside `onlr.camera.view` on its node, which need it (6.6), and a game takes those that it wants. They change the camera's own properties, so a script can do all that they do, and they leave it to one when it sets the camera itself.
  - `onlr.camera.follow` moves the camera's `posX` and `posY` in `lateUpdate` (6.4), after the scripts and the physics moved its target. Its smoothing is the same at any frame rate. `snap()` puts the camera on its target at once, as when the follow starts, a level begins, or the player is put elsewhere.
  - `onlr.camera.limits` moves the camera's point so that all it shows, at its zoom and its angle, is inside its rectangle; a view larger than the rectangle is centred on it. It does so in `lateUpdate`, and `clamp()` does it at once: the follow calls it after each move, so the two agree whichever updates first. In the node view it draws its rectangle, orange.
  - `onlr.camera.shake` shakes when a script calls `shake(amount)`: 0.3 is a bump, and 1, the most, an explosion. Shakes add up and fade. The shake grows as the square of the amount, and moves by LÖVE's noise, smooth from frame to frame. It sets the camera's `shakeX`, `shakeY` and `shakeRot`, which are not properties: the camera adds them to its point and its angle when it draws, and nowhere else, so a shake does not move the camera's point that the follow and the limits set.
  - A script reaches them by the folder: `self.node.components.onlr.camera.follow`, and the view as `components.onlr.camera.view`.
  - `camera:getSize()` gives the size of its screen, which the limits use; divided by its zoom, it is the size of what it shows.
- The limits of the camera's helpers, as they are now:
  - A target is a node of the same node file, as every node property is (6.2). A target of another file, such as a player that the level spawns, is set by a script.
  - A shake can show past the limits by its amplitude.
  - `camera:toWorld` and `toScreen` take no shake, so a click during a shake is off by it.
  - The follow and the limits run in `lateUpdate`; a script that sets the camera in its own `lateUpdate` after them is not limited until the next frame.

### 10.1 Marks and typing

A text holds marks: tags in square brackets that colour and move parts of it, and tell typing where to pause and wait. `onlr.text` draws them, and `onlr.typing`, beside it, types the text letter by letter, as a game's dialogue needs. Planned with the owner and built on 2026-12-08, in place of the SYSL-Text package (11.2), whose marks they follow: square tags, as SYSL-Text and Godot write them, with named values, as Godot's.

``` text
Welcome, [color=#ffd040]traveller[/color]![pause=0.4] The door is [shake]locked[/shake].[wait] [speed=0.3]...[/speed]
```

- A tag opens with `[name]` and closes with `[/name]`, which ends the last open tag of that name; a tag that is never closed goes to the text's end. A tag takes a main value after `=`, and named values after a space, each optional: `[wave]`, `[wave=4]`, `[wave amplitude=4 frequency=2]`. A value left out is the default below; one that is not a number where a number is wanted is the default too.
- `[[` is a plain `[`. A tag of a name that is none of these, such as `[1]`, or that is written wrong, such as `[wave spread]`, is plain text, as Godot shows it, so a text that holds brackets shows them.
- Spans of letters nest, and add up: a `[wave]` inside a `[shake]` moves its letters by both. Of two colours, speeds or voices, the inner one wins.

| Tag        | Main value  | Named values, and their defaults                              | Does                                                                                          |
| ---------- | ----------- | ------------------------------------------------------------- | --------------------------------------------------------------------------------------------- |
| `color`    | `color`     |                                                               | Colours its letters: `#rgb`, `#rrggbb` or `#rrggbbaa`, multiplied by the text's `color`.      |
| `shake`    | `amplitude` | `amplitude` 1.5 pixels, `frequency` 15                        | Each letter jitters, smoothly, by LÖVE's noise, as `onlr.camera.shake` moves (10).            |
| `wave`     | `amplitude` | `amplitude` 3 pixels, `frequency` 1 a second, `spread` 0.5    | The letters bob on a wave, each `spread` radians behind the one before.                       |
| `rainbow`  | `frequency` | `frequency` 0.5 a second, `spread` 0.08                       | The letters' colours go round the rainbow, each `spread` of a turn behind the one before.     |
| `fade`     | `time`      | `time` 0.25 seconds                                           | Each letter fades in over its time from when it shows: as it is typed, or when the text appears. |
| `pause`    | `seconds`   | 0.5                                                           | Typing stops for that long.                                                                   |
| `wait`     |             |                                                               | Typing stops until a script calls `advance`.                                                  |
| `speed`    | `speed`     | 1                                                             | Its letters type that many times as fast.                                                     |
| `voice`    | `sound`     |                                                               | Its letters play that sound file, such as `sounds/king.wav`, in place of the typing's `sound`. |

- The names of the values are the camera's shake's, `amplitude` and `frequency` (0.1, principle 13), and offsets are in the node's pixels, so a text's shake and a camera's are set alike.
- `onlr.richtext` is the shared part, so whatever draws a text reads its marks in one way: `onlr.text`, a script's own dialogue box, and a translated text, whose translations keep their marks. `onlr.richtext.parse(text)` gives an `onlr.RichText`: the text's letters as UTF-8 characters, its `plain` text, each letter's colour and effects, and what typing does before each letter, its `stops`, `speeds` and `voices`. A text is parsed once, and the same text gives the same table while something holds it, so a text that is drawn at each frame makes no garbage. `rich:draw(font, limit, align, scale, time, shown, appeared)` sets the font and draws it as `love.graphics.printf` would, in the colour that is set. `onlr.richtext.plain(text)` gives the text without its marks, which `onlr.text`'s `bounds` measures.
- A text whose letters neither move nor fade, and that shows whole, draws with one `love.graphics.printf` of LÖVE's coloured text, as fast as a text without marks. Otherwise each letter draws on its own, where `printf` would have put it: the lines that LÖVE's `getWrap` gives, each letter at the width of what comes before it on its line, aligned as `printf` aligns, a line by its width without the spaces at its end, and a justified line with each space's share of the room floored, as LÖVE 11 does. `samples/text` checks that both ways give the same pixels in every align. A text's letters are laid out once for each font, and again when its `width` or `align` changes.
- The font is the sharp one (10, `onlr.font`), so marks and typing keep a text sharp under a scale, a camera's zoom and the node view's.
- `onlr.text` keeps its own clock, `time`, which its `update` moves, and notes when each letter is first shown, for `fade`. Its field `shown`, which is no property, is how many letters show, from the first, and all of them when it is `nil`: `onlr.typing` sets it, as `onlr.camera.shake` sets the camera's `shakeX`.
- `onlr.typing` needs `onlr.text` (6.6). It types at `speed` letters a second, each letter after the one before by `1 / (speed × the [speed] of the letter)`, waits at each `[pause]`, and stops at each `[wait]`. It plays `sound` for each letter that is not a space or a sign, `%s` or `%p`, every `soundEvery` of them, from the first: it stops the sound and plays it again, so a blip is cut by the next one, at a pitch chosen between `pitch.min` and `pitch.max`. A `[voice]`'s sound is loaded once for each typing, with `love.audio.newSource`, as a script loads one.
- It tells its node with `node:send` (7.2): `typed(letter)` for each letter shown, `waiting()` at a `[wait]`, and `finished()` when the whole text shows. So a script beside it shows a hint while it waits, or opens the next line when it finishes.
- It reads no keys: the game's script moves it on, from a key, a baton action (11.9), a touch or a SUIT button, as the owner chose on 2026-12-08, as a game's keys are its own (0.2).

  | Function of `onlr.typing` | Does                                                                                         |
  | ------------------------- | -------------------------------------------------------------------------------------------- |
  | `play(text)`              | Types a text from its start: sets `onlr.text`'s `text` to it, or, without one, types the text that it has again. |
  | `advance()`               | At a `[wait]`, types on. While typing, shows at once the rest up to the next `[wait]`, where it waits, or to the end. When finished, does nothing. |
  | `skip()`                  | Shows the whole text at once, past every `[wait]`, and finishes; no `waiting` is told.      |
  | `isWaiting()`, `isFinished()` | Whether it stopped at a `[wait]`, and whether the whole text shows.                      |

- A script that sets `onlr.text`'s `text` itself, without `play`, shows it at once, and the typing is finished, without `finished()`. With `playOnStart` off, the text shows whole until a script calls `play`. Turned off, a typing shows its text whole. A `speed` of 0 shows the text at once at `play`.
- In the node view a text shows every letter, still, and its effects move while its node is chosen, by its `updateEditor` (6.5), as a chosen animation plays. Typing is not shown there: it is seen in the game.
- `samples/text` tests the marks, their drawing by pixels, and typing; the gallery's room Text shows them, with a dialogue box whose script moves its lines on with Space.
- The limits, as they are now:
  - Only these effects. Effects of the game's own, written as these are, that a tag names; a tag that changes the size or the font; and an image inside a text are not built (TODO, Engine).
  - A named value that a tag does not take, such as a misspelt one, is passed over, as Godot does, and the default stands.
  - An offset of an effect is not put on a whole pixel, so a waving letter of a pixel font is drawn between pixels.
  - Each moving letter is a draw of LÖVE's own, which LÖVE batches when they share a font; a text of thousands of moving letters costs as many.
  - SUIT's label and button draw their text through SUIT, so a mark shows there as it is written (11.13; TODO, Libraries).
  - A sound that `[voice]` names that is no file is an error when its first letter is typed.

## 11. Libraries

### 11.1 Using a library

- A library is Lua code that its author wrote for LÖVE games. The engine does not know it, and it does not know the engine (2.1).
- A project keeps its libraries in `packages/`, where `require` looks (3.1), so a script loads a library by the name its author gives:

  ``` lua
  local bump = require("bump")
  ```

- `require("bump")` finds `packages/bump.lua` or `packages/bump/init.lua`. A library that the user copies in works the same way, with or without a package.
- The file's name is what `require` looks for. A library whose repository is a folder with its file inside, such as `bump.lua/bump.lua`, is copied so that the file is `packages/bump.lua`.
- A script calls the library as the library's own documentation says. ONLR puts nothing between them and renames nothing.

### 11.2 Packages

A package is a folder in `packages/`, named as the library is loaded. It holds what a project holds, in the same folders.

ONLR includes a library as a package when it is widely used and simple to understand, and keeps the rules below. Fewer is better: each one included is one to keep working (0.1). For a job that a library does well, ONLR includes the library before it writes its own, and the engine gets a component of its own only for a job that no such library does, or for what nearly every game uses, such as sprites, text and cameras (10). A system of LÖVE's own that is hard to compose, whose objects the game makes, keeps in step with its own and ends, such as its physics and its particles, is wrapped as a package with no library inside (11.4). A package's components are a help, not a wall: a script may use the library through them, call the library itself, or both.

A library becomes one of ONLR's packages only when it keeps every rule below, checked against its code and its licence before it is proposed. These rules are the owner's, written here on 2026-12-08; a library that breaks one is left out, or shipped as ONLR's own copy changed to keep it (below), never kept as an exception.

1. **It works as components.** Its job is shown as components that compose with the engine's and the other packages' on nodes (11.3). A framework that tells the author how to write a game, its own objects, scenes or loop, is no package: ONLR's nodes and components are that.
2. **It runs everywhere LÖVE does.** It is plain Lua that LÖVE 11's LuaJIT runs, with no compiled module and no binding to a native library, so the exported `.love` runs with LÖVE on every platform that LÖVE runs on, without a build.
3. **One system for each job.** It does no job that the engine or another package does, as LDtk's levels beside `onlr.grid`'s tiles, or a second collision of boxes beside `bump`. A better library for a job replaces the package that does it.
4. **It leaves LÖVE alone.** It does not take `love.run`, replace LÖVE's callbacks or LÖVE's functions, or set a global; it returns a module. Adding to `love.handlers` is fine (8.1).
5. **A game may ship it.** Its licence is MIT, zlib or ISC, or one as free.
6. **It is kept.** It is maintained, or small and finished.

The libraries were checked against these rules on 2026-12-08, each against its code, its licence and its last commits, and the owner decided:

- **Kept:** bump for collision of boxes, beside `physics` for every other shape (11.3, 11.4); anim8 (11.5); flux and tick (11.8); baton (11.9); push (11.10); SUIT (11.13); Shädows (11.14).
- **Built:** binser, for saving the game (0.2, 7.3, 11.15), smiti18n, for translation (7.4, 11.16), and lua-state-machine, for state machines (11.17), on 2026-12-08.
- **Removed:** STI, for tile maps, on 2026-12-09: the owner chose the engine's `onlr.grid`, a layer of tiles on a node, with Tiled's maps brought in by the editor's Import (11.7, 13.10).
- **Built:** astar, for pathfinding (11.18), on 2026-12-09, in place of Jumper, which the owner approved on 2026-12-08: Jumper costs only the distance, and the owner wanted cells that cost more, such as a swamp.
- Typing and effects of a text are `onlr.text`'s and `onlr.typing`'s own, built on 2026-12-08 (10.1), in place of SYSL-Text, which would be a second system of text beside it (rule 3).
- **Left out**, with the rule each breaks:

  | Library | Rule | Why |
  | ------- | ---- | --- |
  | slick | 3 | Collision beside bump and `physics`: bump does boxes, and `physics` every other shape. Its licence is MPL-2.0 too. |
  | LDtk's loaders | 3, 4, 6 | Levels beside the grids' tiles (11.7). One is archived and sets a global; the other cannot read a file inside a `.love`; LDtk's releases stopped in January 2024. |
  | bitser | 2, 3 | Its buffers use LuaJIT's FFI, which its README calls slow where the JIT is off, as on Android and iOS, and not endian-safe. binser does its job. |
  | Talkies | 1, 4 | Sets the global `msgFifo`; one queue of dialogue for the whole game, laid out in the window's space, which calls `setDefaultFilter` while it draws. |
  | Love-Dialogue | 1, 3, 5 | Its own characters, frames, tweens and transitions, beside anim8 and flux; no licence file. |
  | Erogodic | 5, 6 | No licence file, only a "public domain" badge; no commit since 2020. |
  | narrator | 2 | Parsing Ink's `.ink` files needs lpeg, a compiled module. |
  | Shöve | 4 | Replaces LÖVE's `setCanvas`, and sets the default filter for the whole game. A fork of push by another author, not its successor. |
  | Retained interface libraries | 1, 3 | Each keeps its own tree of widgets and their layout, beside ONLR's nodes. SUIT's widgets keep their state on their nodes. |
  | Scene managers, such as roomy | 1, 4 | Their own scenes, beside a root (5); roomy's `hook` replaces LÖVE's callbacks. |
  | lovebird | 4 | Replaces the global `print`. Its job is the editor's console and inspector while the game plays (12.6). |
  | lurker | 4 | Replaces `love.update`, `love.draw` and `love.keypressed`. Its job is the editor's, which reads a changed file again (12.5). |
  | jprof | 4 | Sets the global `_prefix`, and needs the global `PROF_CAPTURE`. Measuring is OpenECS's profiler's, and the measure skill's. |
  | love-loader, lily | 3 | Loading in a thread is the engine's own job, when it loads a root (6.2; TODO, Engine). Both keep the other rules, so either could serve the engine. |

| In `packages/bump/`     | Is                                                              | Read by                                   |
| ----------------------- | --------------------------------------------------------------- | ----------------------------------------- |
| `manifest.lua`          | The manifest, which describes the package (4.1).                | The editor. The game never loads it.      |
| `init.lua`              | Code: one line that returns the library.                        | The game, at `require("bump")`.           |
| `bump.lua`              | The library's definitions (4.3), named as the package, and written with it, since most libraries ship none. | A code editor only. |
| `library/`              | The library's own files, with its licence, changed by ONLR where a package needs it (below). | The game, through `init.lua`.             |
| `components/`           | Component types, one in each file: `world.lua` is `bump.world`, and `body.lua` is `bump.body`. | The game, when a node file names the type. |
| `ira-scripts/`, `ira-shaders/` | Graphs (6.8), beside the scripts: an ira-script of `ira-scripts/door.lua` is the type `bump.door`, as a script of `components/` would be, and an ira-shader is named by its path, `packages/bump/ira-shaders/glow.lua`. | The game, as the project's graphs; the editor, which opens them in a graph panel. |
| `nodes/`                | Node files that the package ships, which a project holds as instances (9). | The game and the editor, as the project's node files. |

``` lua
---@type onlr.Package
return {
  format = 1,
  name = "bump",
  description = "Collision of boxes",
  version = "0.1.0",
  license = "0BSD",
  library = {
    version = "3.1.7",
    source = "https://github.com/kikito/bump.lua",
    license = "MIT",
  },
}
```

- The package's `version` is its own, and grows whenever ONLR changes the package, such as a component of it, even with the same library; its `license` is that of ONLR's files in it. The library's own version, where it comes from and its licence are in `library`, so the editor can tell a newer package from a newer library, and offer either (below). A library that names no version gives its last commit.

- The manifest and `init.lua` stay two files. The editor reads the manifest as any data file (4.1), which cannot load the library. So the manifest describes the package and holds none of its code.
- `library/` holds the library's code. A package adapts its library with the library's public functions and the ways that it offers to be extended, such as SUIT's `draw` of a widget, where they do what the package needs. Where they do not, ONLR changes the library's code itself, in the package's `library/`, rather than working around it in a component or waiting for the library's author: a library that sets a global, a fault, or a function that the package needs and the library lacks, such as flux's `stop` of a group (11.8). ONLR maintains such a copy, and keeps no change for its author; decided by the owner on 2026-12-08. A change keeps every rule of this section, and the library's own documentation true: it adds and fixes, and renames or changes no documented function, so a user who knows the library still knows it (11.1). Each change is marked in its code with `ONLR:`, and a note in `library/`, `ONLR.md`, says what was changed and how to change a newer version the same way, so the copy can still take its author's newer versions. `flux`, `tick`, `push`, `moonshine`, `suit`, `shadows`, `binser`, `statemachine` and `astar` are so (11.8, 11.10, 11.11, 11.13, 11.14, 11.15, 11.17, 11.18). A package never replaces one of LÖVE's functions, nor reads or writes a library's fields that its documentation, or its `ONLR.md`, does not give.
- A component type is one file, since its name is its file's (6.1). The names start with the package's: `bump.body` is `packages/bump/components/body.lua`. A package's ira-script is a type of the same names, read with its scripts into one space, so a script and an ira-script of one name are refused in a package as in the project, and Add component shows it beside the package's scripts, with the package's mark (13.4). Decided with the owner on 2026-12-07, so a package can ship a component as a graph; built that day, tested by `samples/graphs`, whose own package, `packages/demo/`, git keeps. The files panel shows a package's graph and script as the project's, as their kinds' folders match at any depth (13.7). A graph's Calls list a package's ira-scripts' Messages under the package, as `sum:boost` under Packages › demo, as they list the project's under My code (6.8); built on 2026-12-08. The types are written as scripts are (6), and the editor offers every one of them (13.4).
- A node file of a package is named by its path, as the project's are: `packages/bump/nodes/box.lua`.
- A package adds nothing to the engine and changes nothing in it. A game uses a package's library with its components, without them, or both.
- A package may wrap a system of LÖVE's own instead of a library (above), as `physics` wraps `love.physics` (11.4). It has no `library/`, no `init.lua` and no definitions file, since a script calls LÖVE as it always does. A module that its components share is a file of the package's own, which they require by its path: `physics/find.lua` is `require("physics.find")`. Its manifest has no `library`.
- The editor's Packages panel copies a package into a project when the user adds it, and deletes its folder when the user removes it (13.11). In the project, the package is the project's own copy, and an export holds it, so a game removes those that it does not use.
- The editor adds ONLR's own packages only, as the owner chose on 2026-12-09: ONLR's are in its `packages/`, beside the engine (2.2), each as a project holds it. A package of the user's, or of anyone's, is copied into `packages/` by hand, and the panel lists it as the project's own, with no Update.
- The user does not change a package in the project, as they do not change the engine (3.1). To change one of its components, they copy it into `components/` under another name. When ONLR ships a newer version of a package that a project holds, the panel offers it, and updating replaces the package's folder whole.

### 11.3 A package's components

A package's components show a library in the inspector. The sample is a package for bump, a library that keeps boxes in a world of its own and tells which ones a moving box hits. bump's world is not the tree: it is bump's own list of boxes, and it knows nothing of nodes.

``` lua
-- packages/bump/components/body.lua: a box that collides
local onlr = require("onlr")

---@class bump.body : onlr.Component
local Body = {}

-- its box is its node's outline, which a paint may draw too (10)
Body.needs = { "onlr.shape" }

function Body:box()
  local o = self.node.components.onlr.shape:outline()
  return o.x, o.y, o.width, o.height
end

function Body:load()
  local world = onlr.tree.findComponent("bump.world") or onlr.tree.root:addComponent("bump.world")
  self.world = world:get()
end

function Body:enable()
  local ox, oy, w, h = self:box()
  self.x, self.y = self.node:toWorld(ox, oy)
  self.world:add(self, self.x, self.y, w, h)
end

function Body:disable()
  self.world:remove(self)
end

function Body:move(x, y)
  local ox, oy = self:box()
  local hits
  self.x, self.y, hits = self.world:move(self, x + ox, y + oy)
  self.node:setWorldPosition(self.x - ox, self.y - oy)
  for _, hit in ipairs(hits) do
    self.node:send("contact", hit.other.node, hit.normal.x, hit.normal.y)
    hit.other.node:send("contact", self.node, -hit.normal.x, -hit.normal.y)
  end
end

function Body:update()
  local ox, oy, w, h = self:box()
  local x, y = self.node:toWorld(ox, oy)
  self.world:update(self, x, y, w, h)
  self.x, self.y = x, y
end

return Body
```

``` lua
-- packages/bump/components/world.lua: the tree's one world
local onlr = require("onlr")
local bump = require("bump")

---@class bump.world : onlr.Component
local World = {}

World.cellSize = onlr.property.number(64)

function World:get()
  self.world = self.world or bump.newWorld(self.cellSize)
  return self.world
end

return World
```

``` lua
-- components/player.lua: the user's script, which needs a bump.body on its node
---@class player : onlr.Component
local Player = {}

Player.needs = { "bump.body" }

function Player:load()
  self.body = self.node.components.bump.body
end

function Player:update(dt)
  local x, y = self.node:toWorld(0, 0)
  if love.keyboard.isDown("right") then
    x = x + 200 * dt
  end
  self.body:move(x, y)
end

function Player:contact(other)
  print("hit " .. other.name)
end

return Player
```

What the sample shows is what every package does. The packages are made by different authors, so these rules are what make them work together, and a package that breaks one is changed to keep it, not written down as an exception. The engine's own components keep them too (10).

- **What a root has one of** is a component of the root (5): here `bump.world`. It is made with the root and ends with it, so each root has its own, and its node file keeps its settings. It is not a module that lives through the whole game. A component that needs it finds it with `onlr.tree.findComponent`, and adds it to the root when the tree has none. A second world, of a node file that is held in another, is not used.
- **While the top node loads** there is no root yet (5), so a component of the top node, or of a node under it, that finds no world has no root to add one to: that is an error that names the component, its node and the world, and says to put the world on the top node. So a game whose top node holds a body, such as a player who outlives the levels, puts the world on the top node too. `onlr.tree.findComponent` finds the top node's world first, so every root's bodies collide in it, and a world in a root's file is not used. The physics and shadows packages do the same (11.4, 11.14). The samples' tests check each with `check.whileTopLoads` (16).
- **What the library must be told** is told by the component, in its `enable` and `disable` (6.4), and in its `nodePaused` and `nodeResumed` when its node is paused.
- **A value has one owner** (0.1): the box is the node's `onlr.shape`, which the body needs and reads each time it uses it, so a paint draws the same box that collides, and a script that resizes the shape resizes the box. The node's scale sizes the box. bump's boxes do not turn, so a turned node's box is the straight rectangle around its turned shape, which collides where its corners are not, and the body prints once, naming its node, that it collides so; a shape of another kind is an error that names the node. bump asks for each box to be added to its world; the body does that while it runs, so the user does not, and a node that is turned off collides with nothing. On a node with `onlr.grid` in place of a shape, the body is the grid's collidable cells, a box for each, which the grid owns as the shape owns its outline (11.7): the body needs one of the two (6.6).
- **Where a node is** has one truth: the node's own place (5). A library that keeps a place of its own, as bump does for each box, holds a copy, and the package's component keeps the copy in step. After `move`, the node takes the library's answer. When a script sets the node's place itself, the component tells the library, in its `update`. The body compares the box, read from the shape's values, with its copy at each frame, and makes no garbage when they are the same.
- **What a script asks of the library** is a function of the component: `body:move(x, y)`. Each public function, of a component and of the definitions (11.2), has a `---` comment, with its `---@param` and `---@return` lines, so a graph's Calls list it (6.8), and a helper of the file, without one, stays its own. The script names the body in `needs` (6.6), so its node always has one.
- **What the library reports** reaches scripts with `node:send`, as a function that the script defines: `contact(other)`. Both nodes of a contact are told.
- **What the editor shows** is `bounds`, for choosing the node, and `drawMarks`, for the outline. Here the shape gives both (10). A component that draws in the game draws in the node view as the game would at its start, through `drawEditor` or, for a group, `drawTreeEditor` (6.5); what moves with time plays there while its node is chosen, through `updateEditor`.

What every package does beyond the sample:

- **A script's change applies by itself.** A script or a tween changes a component's property as a field, and the component takes it in the next frame, or when a script next calls it: it compares the values that it gave the library with its properties, without making garbage, and gives the library what differs. No component asks a script to call a function to apply a change. Only a property that says what happens when the component starts, such as `autoPlay` or `anim8.animation`'s `first`, is read then alone.
- **Who moves a node.** A component whose library keeps a place moves the node by the library's rule, by the kind of its body: a body that the library moves, such as a dynamic body of Box2D or a bump body after `move`, owns its node's place, and a script or a tween that sets it moves the body there at once. A body that the library does not move, a kinematic or static one, follows its node, so a tween or an animation moves a platform, and the body carries what stands on it. A component that sets another's property each frame, as `anim8.animation` sets its sprite's `quad`, owns that property, and says so.
- **Time.** A component moves on in `update` by the time of each frame, as animations, tweens, timers and particles do; one that steps a simulation steps in `fixedUpdate` (8.1), as physics does; one that follows what moved, as a sound's listener and a camera's follow do, moves in `lateUpdate`.
- **Pause and turning off.** A node that is turned off stops all that its components do in their library: its bodies leave their world, its sounds pause, its widgets and particles neither draw nor take the pointer, and turning it on goes on from where they were. A node that `setPaused` pauses (6.4) is frozen in time: its sounds pause, its particles, animations, tweens and timers hold, its bodies stop and keep their speed, and its widgets draw but take no pointer; resuming goes on from there. What moves on in `update` holds by itself, as a paused node gets none; `audio.source` pauses its sounds in `nodePaused`, and `physics.body` makes its body inactive, LÖVE's `Body:setActive(false)`, so Box2D leaves it out of its steps and contacts and it keeps its speed, while its world neither moves it nor follows its node.
- **Groups.** A component that draws its node and all under it, a group (5), changes only those nodes, and never what drew before its node: what a group darkens, blurs or shades is its own nodes, so a group does what its place in the tree says. It draws where the drawing is, so a camera above it moves, turns and zooms it as it does any node (10), measures with the size of what it draws into, the window or a `push.screen`'s canvas (11.10), and nests in any other group.
- **Events** reach scripts with `node:send` (11.3), named for what happened, in the past or as a thing: `contact`, `clicked`, `changed`, `animationEnd`, `soundEnd`, `particlesEnd`, `tileChanged`. The first argument is the other node, when there is one, and each package says what follows.
- **Errors** name the component, its node and what is wrong, and say what to do when it is not plain, as the world that a top node lacks does.

### 11.4 Packages of LÖVE's systems

A package of LÖVE's own system follows 11.3 too. The first is `physics`, which wraps `love.physics`, LÖVE's Box2D. LÖVE asks the game to make a world, bodies, shapes and fixtures, to keep them in step with what it draws, and to route Box2D's callbacks; the package's components do that, so a node gets physics by its components alone:

| Type              | On                                   | Does                                                                                         |
| ----------------- | ------------------------------------ | -------------------------------------------------------------------------------------------- |
| `physics.world`   | The root                             | The root's one world, with its gravity, as `bump.world` is (11.3). Each root has its own; a body of the top node needs one on the top node (11.3). |
| `physics.body`    | A node                               | A body: static, dynamic or kinematic. While the game runs, a dynamic body moves its node, and a kinematic one follows it. |
| `physics.fixture` | The body's node, or a node under it | Its node's `onlr.shape` (10), or each collidable cell of its `onlr.grid` (11.7), fixed to the nearest body above it, with its `friction`, `restitution`, `density` and whether it is a `sensor`, as LÖVE's fixture has them. |
| `physics.joint`   | The body's node, or a node under it | A joint of its `kind`, hinge, weld, distance, rope, prismatic, wheel, friction, motor or pulley, that holds the nearest body above it to the body that its `other` names, at its node's place. |

- A fixture collides with the node's own outline, which `onlr.paint` draws and a shadow caster casts (10), so the user sizes it once. On a grid's node it is a box for each collidable cell, each a fixture of Box2D, made again alone when its cell changes (11.7). A rectangle is Box2D's box, a circle its circle, a polygon its polygon, and a line its edge, or its chain of more than two points, which the fixture's `loop` closes from its last point to its first. A body turns around its node's place, so a box centred on it has the shape's `origin` at its middle.
- A node has one component of each type (5), so a body of many fixtures holds them on nodes under its own, each with its shape. The user builds a body's outline by placing nodes in the editor. A fixture takes its node's place, angle and scale in the body when the body starts.
- The world steps in its `fixedUpdate` (6.3). Before each step, a body follows its node by its `type` (11.3): a kinematic body takes the speed that brings it to its node's place and angle in the step, so a script, a tween or an animation that moves a platform's node moves the platform, and it carries what stands on it; a static or a dynamic body whose node a script moved or turned goes there at once. After the step, each dynamic body sets its node's place and `rot`. So a kinematic body is moved by moving its node: a speed that a script sets on it with LÖVE's `setLinearVelocity` is replaced at the next step. `meter` is how many pixels are a meter, which love.physics is told when the world is made, and `gravity` is in pixels a second, each second, which a script changes as a field: the world sets it before its next step.
- `body:get()` and a fixture's `get()` give the body and the fixture of love.physics, for all of LÖVE's own functions on them, such as `applyLinearImpulse`: the package wraps LÖVE and hides nothing of it.
- Where a node is has one truth, the node's place (11.3): after Box2D's step, a dynamic body sets its node's place; when a script sets a body's node itself, the body is moved there.
- Contacts reach scripts as messages to the two bodies' nodes, `contact(other, nx, ny)` and `contactEnd(other)`, as bump's do, and never as Box2D's callbacks: Box2D tells of them during its step, when nothing may change the world, so the world tells the nodes after it. The normal points away from the other node, so a body that lands on the ground gets 0, -1.
- A node that is turned off takes its body out of the world, and turning it on puts it back (6.4).
- A polygon takes 3 to 8 corners that make a convex polygon, as Box2D does. A new one has none, and collides with nothing until it has 3; more than 8, or a polygon that is not convex, is an error that names its node. A line collides with nothing until it has 2 points.
- A joint is one type with a `kind`, whose inspector shows only the properties of the chosen kind (6.2). It is Box2D's joint of its kind, named as LÖVE names it, but for the hinge:
  - a hinge is the revolute joint: the bodies turn around its node's place, with a limit of the angle, `limit`, `lower` and `upper`, and a motor, `motor`, `motorSpeed` and `motorTorque`;
  - a weld holds the bodies as one;
  - a distance keeps its node's place and the other body's `otherAnchor` as far apart as they were, or springs towards it with a `frequency` and `damping`;
  - a rope lets them come no further apart than its `length`;
  - a prismatic joint lets them slide along its `axis`, in its node's space, and not turn, as a lift or a piston, with a limit of the slide in pixels and a motor, whose force is `motorForce`;
  - a wheel lets the other body turn freely on its node's place, which slides along its `axis` on a spring of `springFrequency` and `springDamping`, as a car's wheel, with a motor. A car's body holds a joint for each wheel on a node under it, an axle, whose `other` is the wheel, so the axis stays in the car's space; a positive `motorSpeed` turns the wheel clockwise, since y grows down, and the car drives right, as the gallery's physics room shows; the spring's least is 0.01 times a second, since Box2D's wheel without a spring fails into numbers that are not numbers, NaN, which then spread to every body that it touches, and LÖVE's own default, 2, is the property's;
  - a friction joint slows the bodies' sliding and turning against each other, up to `maxForce` and `maxTorque`, as a top-down game's floor slows what is on it;
  - a motor joint pushes the other body towards where it was when joined, by `maxForce`, `maxTorque` and `correction`, as a platform that a script moves with LÖVE's `setLinearOffset`;
  - a pulley hangs its node's place and the other body's `otherAnchor` from `groundAnchor` and `otherGroundAnchor`, points of the world given in their nodes' spaces, by one rope, with a `ratio`.
  - a mouse joint pulls the other body, by the point where the joint's node was when joined, towards where its node is now, on a spring of `springFrequency` and `springDamping`, up to `maxForce`, as a hand that drags it: a heavier body needs more force. Its node needs no body of its own, and a script moves it, such as to the mouse, which the joint follows before each step. So a game drags what the player clicks by turning on a node with a mouse joint, naming the body in `other`, and moving the node with the pointer, as the gallery's physics room does.
  `other` is for all, and `collide` for all but the mouse joint. A joint is made when both bodies run, and ends when either stops, as Box2D ends a joint whose body is destroyed; it is made again when that body starts again. `get()` gives the joint of love.physics.
- Before each step, each body sets what a script changed since the last one, so a script changes physics as it changes any other field:
  - a body's properties, such as `type` or `gravityScale`, and a fixture's, such as `friction`, with LÖVE's setters;
  - a fixture whose node moved, turned or scaled under its body, as an animation might move it, or whose shape changed, such as a resized box, is made again, since Box2D's shapes do not change;
  - a joint whose node moved under its body, or whose `kind`, bodies, `collide`, anchors, `axis` or `ratio` changed, is made again, since Box2D takes them only when it makes a joint; the values that tune it, such as a motor's speed, a limit or a spring, are set on it without making it again.
  A fixture or a joint made again starts afresh: Box2D's contacts with it begin again, and a distance or a rope that was as far as they were when joined takes the distance that they are now.
- The limits, as they are now:
  - A body checks each fixture and joint before each step, also when nothing changed: it compares the values that they are made from with those of the last check, kept in a list, and sets only the properties that differ, with setters that each type makes once. So a step makes almost no garbage, and costs a little for each body.
  - A joint's `otherAnchor` and `otherGroundAnchor` are taken in the other body's node's space when the joint is made. A node under the other body that moves does not move them.
  - `meter` is LÖVE's one setting for every world, set when a world is made. A script that changes it afterwards changes nothing, as Box2D's bodies were sized by the old one.
  - Box2D's gear joint, which joins two other joints, has no component.

### 11.5 Animations of a sprite sheet

`anim8` wraps kikito's anim8, which cuts an image into a grid of frames and tells which frame shows at each moment. Its one type, `anim8.animation`, needs `onlr.sprite` on its node (6.6) and draws nothing: each frame it copies the rectangle of anim8's frame into the sprite's `quad` (10), and the sprite draws it. So the sprite's colour and origin, and the node's place, turn and scale, hold for every frame, and a scale of -1 on x flips the animation.

| Property                  | Is                                                                                                   |
| ------------------------- | ---------------------------------------------------------------------------------------------------- |
| `frameWidth`, `frameHeight` | A frame's size, in the image's pixels.                                                             |
| `left`, `top`, `border`   | Where the first frame starts, and the space between frames, as `anim8.newGrid` takes them.           |
| `animations`              | A list of animations, each a `name`, whether it `loop`s, and its `frames`: a list of runs of the grid, each its `columns` and `rows`, such as `"1-4"` and `"1"`, and the `duration` of each of its frames in seconds. |
| `first`                   | The animation that plays first. Empty, the first of the list plays.                                  |

``` lua
-- components/player.lua: chooses the animation by what the player does
function Player:update()
  local animation = self.node.components.anim8.animation
  animation:play(love.keyboard.isDown("right") and "walk" or "idle")
end

function Player:animationEnd(name)
  print(name .. " ended")
end
```

- `play(name)` plays an animation from its first frame. The one that plays already goes on, so a script may call `play` each frame; `play(name, true)` starts it again. A name that is not in the list is an error.
- An animation that does not loop stops on its last frame, and its node is told `animationEnd(name)` (11.3). `isPlaying()` says whether one plays; `pause()` and `resume()` hold its frame and go on.
- An animation plays its runs one after another. So a frame that shows longer, such as a punch's hit, is a run of its own with its own `duration`, and an animation that goes on in the next row of the sheet is two runs: `"7-8"` of row `"1"`, then `"1-4"` of row `"2"`.
- A range read backwards plays backwards: `"4-1"`. A run's frames are taken row by row, as anim8 takes them.
- A script that changes the sprite's image or a property, a run's `duration` too, changes what plays: the component compares them with what it made the animations from, each frame and when a script calls it, without making garbage, and makes them again when one differs. The animation that plays goes on at its frame, or, when it is gone, the first plays. A change of `first` alone makes nothing again.
- Two animations of one name are an error, and so is an animation with no runs.
- `get(name)` gives anim8's animation, the current one without a name, for all of anim8's own functions on it, such as `gotoFrame`.
- The limits, as they are now:
  - The node view shows the first frame of the animation that plays first, through `loadEditor` (6.5), and plays it while its node is chosen, through `updateEditor`; one that does not loop starts again at its end there, and tells no node. A sprite without an image shows nothing, and a range that the grid lacks marks the node.
  - The animation moves on in `update`, by the time of each frame of the game.

### 11.6 Particles

`particles` wraps LÖVE's particle systems, as `physics` wraps `love.physics` (11.4): it holds no library. Its one type, `particles.emitter`, is a system at its node. Its properties are the system's settings, named as LÖVE's setters name them, so `emissionRate` is `setEmissionRate` and LÖVE's wiki explains each: the `image` of a particle (a small white circle without one), `bufferSize`, `insertMode`, `emissionRate`, `emitterLifetime`, `particleLifetime`, `emissionArea`, `direction`, `spread`, `speed`, the accelerations, `linearDamping`, `size` and `sizes`, `sizeVariation`, `colors`, `rotation`, `spin`, `spinVariation` and `relativeRotation`. A setting that LÖVE takes as two numbers, a least and a most, is a group of `min` and `max`.

- A particle's size and colour over its life are a curve and a gradient (6.2), as Unity's and Godot's are, from its birth at the left to its end at the right: `sizes`, a `curve` from 0 to 1, times `size`, the most, so making every particle larger is one number and the curve keeps its shape; and `colors`, a `gradient` whose stops' alpha fades it. LÖVE's `setSizes` and `setColors` take up to eight values, which it spreads evenly over a particle's life and blends straight between, and a script cannot reach one particle. So the emitter reads the curve and the ramp at those eight places, 0, 1/7 and so on to 1, and gives them to LÖVE. A smooth curve and a smooth ramp look as they are drawn; a sharper shape is coarser, as below. `sizeVariation` is LÖVE's: each particle goes through a random part of `sizes`, up to all of it at 1. Chosen by the owner on 2026-12-08, in place of lists of up to eight sizes and colours: one way to shape them, and a list of evenly spaced values is a curve whose points are evenly spaced. The inspector names them by their parts, with their `label`s: `size` is Size multiplier, `sizes` Size over time and `colors` Color over time, as the owner asked that day; a script reads LÖVE's names, which their descriptions give.

- A particle may go through the frames of a sprite sheet over its life, from the first at its birth to the last at its end, as LÖVE's `setQuads` does. The image is cut by a grid as `anim8.animation`'s is (11.5), with its words: `frameWidth` and `frameHeight`, 0 for the whole image, and the `columns` and `rows` that it takes, such as `"1-4"`, `"4-1"` backwards, or empty for all, row by row. Each frame shows for an equal part of the particle's life, so there is no duration. A range that the image lacks is an error.
- `space` says where the particles live. In `world`, a particle stays where it was emitted, as smoke does: the system follows its node, and turns its `direction` with the node. In `local`, the particles move, turn and scale with their node, as a ring around a player does.
- With `autoPlay` it emits from its start, as a sound plays with its own (11.12). A script calls `play()`, `stop()`, `emit(count)` and `reset()`; `emit` works also on a stopped emitter, as an explosion needs. The function is `play`, not LÖVE's `start`, which the engine calls at a component's start (6.4).
- When it stops emitting, at the end of its `emitterLifetime` or at `stop`, and its last particle dies, its node is told `particlesEnd()` (11.3), once until it emits again. A node that plays an explosion destroys itself there.
- `getCount()` gives the particles that live, and `get()` LÖVE's system, for all of LÖVE's own functions on it, such as `setQuads`.
- A script that changes a property, such as `emitter.emissionRate = 50`, a group's field or a list's colour, changes the system: the emitter compares its properties with what it set the system from, each frame and at `play` and `emit`, without making garbage, and sets them all again when one differs. The particles that live keep what they had. `autoPlay` is read only when the emitter loads.
- The node view shows the system after it has run for a particle's lifetime, at most 5 seconds, made once and kept until a value changes (6.5). While its node is chosen, the picture goes on emitting, through `updateEditor` (6.5). It also draws a cross at the node and the emission area.
- The limits, as they are now:
  - In `world`, the node's scale does not size the particles, and its turn turns only the `direction`, not the emission area.
  - A node that is turned off draws nothing, and its particles stand still until it is on again.
  - The node view's picture moves only while its node is chosen, and is drawn at the node also for a `world` emitter, so moving the node moves the particles that it emitted.
  - LÖVE reads `sizes` and `colors` at eight even places of a particle's life and blends straight between them: a step of the curve or of a ramp in steps blends over a seventh of the life, and a bump of the curve narrower than that may be lost. The curve's grid has a line at each of the eight places, its option `columns` of 7, as the owner asked on 2026-12-08; the ramp marks none, as OpenECS-std's `ui.gradient` has no grid.
  - The image's `offset`, which a particle turns around, has no property: a script sets it on `get()`. LÖVE turns a particle around the middle of its image, or of its frame.

### 11.7 Tiles

A layer of tiles is a node with the engine's `onlr.grid` (10), as Godot 4's TileMapLayer is: its cells are a value of the node file, and its tiles come from a tileset, a data file of `tilesets/`. A level of a ground, walls and treetops is three such nodes, drawn by their `z` as every node is (5), so a player walks between the ground and the treetops by its own `z`, and a coin, a door or an enemy is a node of the level, an instance of its node file (9), which the Scene shows, chooses and moves as any node. The grid is the one owner of its tiles (0.1): it draws them, a script reads and sets them, and `bump.body`, `physics.fixture` and `astar.finder` read them (11.3, 11.4, 11.18), as they read `onlr.shape`. Chosen by the owner on 2026-12-09, in place of STI, whose maps a package drew and whose objects a package made, so the editor would have had to know a package's rules to show them (TODO, Libraries). Tiled's maps come in through the editor's Import, which makes a node file and tilesets of them (13.10).

``` lua
-- tilesets/forest.lua
---@type onlr.TilesetFile
return {
  format = 1,
  image = "images/forest.png",
  tileWidth = 16,
  tileHeight = 16,
  margin = 0,
  spacing = 0,
  tiles = {
    { tile = 2, properties = { collidable = true } },
    { tile = 5, properties = { cost = 4 }, animation = { { tile = 5, duration = 0.1 }, { tile = 6, duration = 0.1 } } },
  },
}
```

``` lua
-- in nodes/level.lua: the ground, a layer of tiles, whose collidable cells a static body's fixtures make solid
{
  id = "gr0und",
  name = "Ground",
  components = {
    onlr = {
      grid = {
        tileset = "tilesets/forest.lua",
        columns = 8,
        rows = 3,
        cells = {
          "0 0 0 0 0 0 0 0",
          "0 0 0 5 5 0 0 12h",
          "2 2 2 2 2 2 2 2",
        },
      },
    },
    physics = { body = { type = "static" }, fixture = {} },
  },
},
```

- **A tileset** is a data file in `tilesets/`, the project's or a package's: one image, cut into tiles of `tileWidth` by `tileHeight`, with `margin` pixels at its edges and `spacing` between tiles, numbered from 1 at its top left along its rows. `tiles` lists the tiles that have something of their own: `properties`, the game's values by their names, and `animation`, frames of a tile and its seconds, which play in turn. A tile's properties are what the packages read: `collidable`, true for a tile that bodies stop at and paths go round, and `cost`, what a step into it costs a path (11.18); a game reads any other with `grid:getProperties(column, row)`. Its name is its file's. A tileset is one image: a collection of images, as Tiled has, is not one, and Import makes its tiles that are placed as objects nodes with `onlr.sprite` (13.10). A property of the kind `tileset` names one, which the component gets loaded, an `onlr.Tileset` of its image cut into LÖVE quads and its tiles, with `getProperties(tile)` (6.2); components that name one file share it.
- **The cells** are `cells`, a `list` of texts, a row on a line from the top, each the row's cells from the left, parted by spaces: a tile's number, 0 for none. A row that `cells` lacks, or that ends early, is empty there. So a changed tile is a changed line in git, and Undo, Save, instances and variants work for cells as for any value (9). A cell keeps Tiled's flips after its number: `h` flips the tile across, `v` down, and `d` along its diagonal, Tiled's way of turning a tile, which with `h` or `v` turns it by a quarter, so `12hd` is the tile 12 turned clockwise. `columns` and `rows` are the grid's size; a cell's size is its tileset's tiles', so one value has one owner (0.1). The grid's top left corner is at its node's place, the node's turn and scale turn and scale it, and a camera above it moves it, as every node.
- **Drawing.** The grid draws its cells with one of LÖVE's sprite batches, as `onlr.sprite` draws an image, multiplied by its `color`, made again when a cell changes; an animated tile moves on in its `update`, and in the node view while its node is chosen (6.5). The node view draws it as the game does (6.5), and its edge while it is chosen.
- **Scripts.** `grid:get(column, row)` gives a cell's tile and its flips, `"hv"`, from 1; `grid:set(column, row, tile, flips)` sets one, which writes its row's text again, so a save keeps it; `grid:getProperties(column, row)` gives its tile's properties; `grid:toTile(x, y)` gives the cell at a place of the world, and `grid:toWorld(column, row)` a cell's top left corner in the world; `grid:getCellSize()`, `grid:contains(column, row)` and `grid:getTiles()`, every cell's tile as rows of numbers, for what reads many at once, as `astar.finder` does.
- **A changed cell** tells the grid's node `tileChanged(column, row)` (11.3): at once for `set`, and at the grid's next `update` for a row of `cells` that a script wrote itself, of each cell that differs. `bump.body` and `physics.fixture` on the node make that cell's collision again, so a wall that a script puts stops a body in the same frame, and `astar.finder`'s next path goes round it (11.18). The gallery's Paths room puts and takes walls so, and the `tilemap` sample's test checks it (16).
- **Collision.** `bump.body` and `physics.fixture` need `onlr.shape` or `onlr.grid` (6.6). On a grid's node they make its collidable cells collide, each cell whose tile's `collidable` is true:
  - `bump.body` makes each such cell a box of bump's world, the straight rectangle around the cell in the world, which other bodies stop at, and whose contact names the grid's node, with the box's `column` and `row`; its `solid` lets them pass. Its node does not move by `move`, which is an error: a script moves the node, and the boxes follow it, put again when it moved. `getBoxes()` gives them, by `row * 65536 + column`.
  - `physics.fixture` makes each such cell a box fixed to the nearest body above, as a fixture of a shape is (11.4): a static body makes a level's walls, and a kinematic one a platform of tiles that its node moves, which carries what stands on it. `get(column, row)` gives a cell's fixture.
- The limits, as they are now:
  - Only whole cells collide, and every cell is a box of its own: half a tile, a slope, or the shapes that a tile holds in Tiled's collision editor, are a node with `onlr.shape`; Import says which tiles lost their shapes (13.10). Box2D's boxes side by side may catch an edge of a sliding body at their seams, as each cell is a fixture.
  - A grid draws every cell in one batch, and makes the batch again when any cell changes; animated tiles change only their own.
  - Orthogonal grids only. A layer's parallax and offset are its node's place, which Import sets; parallax is not.
  - An instance's change of `cells` replaces the whole list, as a `list`'s does (9): a variant of a level that changes a tile keeps every row, and a later change of its base's tiles does not reach it. A variant that adds tiles adds a grid's node of its own over the base's, which keeps them apart.
  - A tileset's tiles have properties of their own; a grid has none, so what Tiled sets on a whole layer is set on its tiles.
  - A tileset is read once while it is loaded, and again when any file changes on disk in the editor's preview, as its image may be the one.

### 11.8 Tweens and timers

Two packages of rxi's, made to be used together: `flux` moves numbers to other values over time, a tween, and `tick` calls a function after a delay, or every few seconds. Each gives a node a component that holds a group of its own, which moves on in the component's `update`: `flux.tweens` and `tick.timers`. A script names them in `needs` (6.6).

``` lua
-- components/door.lua: slides open over half a second, and closes three seconds later
local Door = {}

Door.needs = { "flux.tweens", "tick.timers" }

function Door:open()
  local tweens, timers = self.node.components.flux.tweens, self.node.components.tick.timers
  tweens:to(self.node, 0.5, { posY = self.node.posY - 64 }):ease("quadout")
  timers:delay(function() self:close() end, 3)
end
```

- The group is the node's, not the game's. So a node's tweens and timers stop with it: they wait while it is turned off or paused (6.4), and end when it is destroyed, and none calls a function of a node that is gone. A game that wants tweens of its own, beside the tree, uses the libraries as they are: `require("flux")`.
- `tweens:to(obj, time, vars)` is flux's own: it moves any table's numbers, the node's `posX` as a sprite's `color[4]`, and returns flux's tween, whose functions chain: `ease`, `delay`, `onstart`, `onupdate`, `oncomplete` and `after`. A tween of a value that another tween moves takes it over.
- `ease` takes one of flux's eases by its name, such as `"quadout"`, or a `curve` property (6.2), `:ease(self.swing)`, whose y at each part of the time is the part of the way: a curve from 0 to 1 eases as a name does, one with a step holds, and one whose handle takes it past 1 overshoots and comes back, as `backout` does. It also takes a function of the part of the time, `function(p) return p * p end`. At its end the tween is at its value, whatever the curve's last y. ONLR's copy of flux takes them, as its `library/ONLR.md` says. The gallery's Tweens room slides a box by a curve. Built on 2026-12-08, as the owner chose that day.
- `timers:delay(fn, seconds)` and `timers:recur(fn, seconds)` are tick's own, and return tick's event: `:stop()` on it ends one timer, and `:after(fn, seconds)` chains another.
- `stop()` ends every tween or timer of the node; `tweens:stop(obj)` ends those of one table. A stopped tween stays where it is, and calls no `oncomplete`. It is safe to call in a tween's or a timer's own function, as is flux's `stop` of one tween and tick's of one event: the packages ship ONLR's copies of flux and tick (11.2), which, while a group updates, only mark what stops and take it out after the walk, where the libraries took it out at once by moving another into its place, which updated one twice or broke the walk. `library/ONLR.md` of each says how to change a newer version the same way.
- `count()` gives the tweens or the timers that wait or run.
- The limits, as they are now:
  - A tween or a timer moves on in `update`, by the time of each frame, never in `fixedUpdate`. A tween of a physics body's node fights the body's own motion (11.4).
  - A tween ends with the node of its component, not with the table that it moves. A tween of another node that is destroyed goes on moving numbers that nothing reads, until it ends.
  - The node view shows nothing of them: it runs no `update` (6.5).

### 11.9 Input actions

`baton` wraps tesselode's baton, which reads keys, mouse buttons and joysticks as a game's own controls. Its one type, `baton.input`, is a player's controls. A script asks for a control by its name, such as `jump`, and never for a key, so the game's keys are set in one place, in the inspector, and a gamepad works as the keyboard does.

| Property                 | Is                                                                                                        |
| ------------------------ | --------------------------------------------------------------------------------------------------------- |
| `controls`               | A list of controls, each a `name` and its `sources`, as baton writes them, apart by commas: `key:left, key:a, axis:leftx-, button:dpleft`. |
| `pairs`                  | A list of pairs, each a `name` and the four controls that are its `left`, `right`, `up` and `down`, read as one stick. |
| `deadzone`, `squareDeadzone` | How far a stick moves before it counts, and whether a pair's deadzone is a square or a circle.       |
| `joystick`               | Which joystick is this player's, by the order they were connected: 1 is the first, and 0 reads none. Two players are two nodes, of joysticks 1 and 2. |

``` lua
-- components/player.lua: walks by the pair move, and jumps
local Player = {}

Player.needs = { "baton.input" }

function Player:update(dt)
  local input = self.node.components.baton.input
  local x = input:get("move")
  self.node.posX = self.node.posX + x * 120 * dt
  if input:pressed("jump") then
    self:jump()
  end
end
```

- `get(name)` gives a control's value from 0 to 1, or a pair's x and y from -1 to 1, and `getRaw(name)` the same before the deadzone takes its part off. `down`, `pressed` and `released` say whether it is held, went down this frame, or went up this frame. `getActiveDevice()` says whether the keyboard and the mouse or the joystick was used last, for a game that shows "press Enter" or "press A".
- The input reads its sources in its `update`. A script that reads it in its own `update` gets this frame's controls when the input updates first: on the script's node, which `needs` gives (6.6), or on a node above.
- A joystick that is connected or taken out reaches the component as LÖVE's events, `joystickadded` and `joystickremoved` (6.3), and it takes the joystick that its number names again.
- A script that changes the controls, the pairs, the deadzone or the joystick, as a game's menu of keys does with `input.controls[1].sources = "key:j"`, binds them again: the input compares them with what it bound, each frame before it reads the controls, without making garbage. The controls start again, as none were down. A source or a pair that is wrong is an error then, as when the input loads.
- A source of no kind, and a pair that names no control, are errors that name them when the input loads, as baton itself does not check them. A control that is not there is baton's error when a script asks for it.
- `getJoystick()` gives the joystick that is the player's, or nil, and `getPlayer()` baton's player.
- The limits, as they are now:
  - `pressed` and `released` are true for one frame. A script that reads them in `fixedUpdate` misses them in a frame with no fixed step, and sees them twice in a frame of two (3.2).
  - A script on a node that updates before the input's node reads the controls of the frame before.
  - The mouse's place and its wheel, and touches, are not sources: baton reads the mouse's buttons only. A script reads them with LÖVE's own functions.
  - A joystick is chosen by the order of connecting, not by its name or its id.
  - The inspector takes the sources as text. It does not listen for a key to bind.

### 11.10 Scaling to the window

`push` wraps Ulydev's push, which draws a game at a fixed size, such as 320 by 180, and scales it to the window, with bars where the window's shape differs. Its one type, `push.screen`, is a group (5): on the top node, it holds the whole game, so every root draws at the game's size. The manifest's `window` stays the window's size, and the screen's `width` and `height` are the game's.

- `size` says how the game's size is found, so a game picks the way that suits it, as Godot's stretch aspects and Unity's Canvas Scaler offer, asked for by the owner on 2026-12-06: `fixed`, the default, is `width` by `height`, scaled to the window with bars where the shapes differ; `window` is the window's size divided by `divide`, a whole number, so 1 draws at the window's pixels and 2 makes each pixel of the game a square of 2 by 2, and a larger window shows more of the game, as many pixel-art games do; `expand` keeps at least `width` by `height` and adds to the side where the window's shape is longer, so no bars show and nothing stretches, as phones of many shapes need; `keepWidth` and `keepHeight` keep that side and give the other as the window's shape does, as a side-scroller keeps its height. Every size but `fixed` follows the window: a resize sets push up again for the game's new size. `Screen.sizeFor(size, width, height, divide, windowWidth, windowHeight)` gives the size, rounded to whole pixels, and `screen:getGameSize()` the size now; the screen sets the engine's screen to it, `onlr.setScreenSize` (10), so a camera under it takes it. `stretched` matters to `fixed` alone, as the others take the window's shape.
- `pixelPerfect` scales by whole numbers only, so each pixel of the game is a square of the window's, as pixel art needs; `stretched` fills the window with no bars; `borderColor` is the bars' colour, which ONLR's copy of push draws around the game, so the game where nothing draws shows LÖVE's background, not the bars'. ONLR's copy also leaves the window's mode as the manifest made it, with its setting `keepwindow`; push set the mode at each setup, where LÖVE may make the window anew (11.2). `canvas` chooses how the game is scaled. Without it, the default, push scales the drawing itself and cuts it to the game's rectangle with a scissor, so what the game draws is drawn at the window's pixels: text (10) and large images stay sharp. With it, the game draws into a canvas of the game's size, and push scales the canvas, as pixel art needs, so each pixel of the game is a block of the window's. A canvas of the window's size would make the screen do nothing but draw the bars, so it is not offered. A game of pixel art turns `canvas` and `pixelPerfect` on, and sets the manifest's default filter to `nearest` (3.2), so the scaled canvas is not blurred. `screen:hasCanvas()` says which way the screen draws.
- A place in the window, such as the mouse's, is not a place in the game: `screen:toGame(x, y)` turns it into one, or nil on a bar, and `toReal` turns it back. So a click under a camera is `camera:toWorld(screen:toGame(love.mouse.getPosition()))`.
- A camera under the screen names the game's size as its own, in its `width` and `height` (10). Without them it takes the window's, and its middle is off.
- The window's new size reaches the component as LÖVE's event `resize` (6.3).
- push is one table for the whole game, so a game has one screen: a second that starts to run while one runs is an error that names the first one's node.
- In the node view, the screen draws its frame, green and named "Screen", as a camera draws its own (10), at the game's size for the preview's window. The grey frame of every node view is the game's screen too, at its size for the manifest's window (13.3).
- `get()` gives push, for its own functions, such as `setShader`, which draws the scaled game through a shader at the window's size.
- The project settings set it up in one click, Scale to the window, under the window's Resizable and Fullscreen, which say what they do without it. The click copies ONLR's push package into the project when it lacks it, names `nodes/top.lua` the top node when the manifest names none, the file that is there, as a reset of Top node leaves it, or a new one, and gives the top node a `push.screen` of the manifest's window size, so the game keeps the size it was made at and is scaled from it. Once the top node has a screen, the settings say so in place of the button. The node file and the manifest change as one, which Ctrl+Z takes back; the copied package and a new top node's file stay, as files that the user makes do.
- The limits, as they are now:
  - What `love.draw` draws, after the nodes (8.1), is at the window's pixels and is not scaled.
  - With `canvas`, everything under the screen draws at the game's size, text too. A game that wants text at the window's size there draws it outside the screen, or in `love.draw`.
  - A script changes `width`, `height`, `pixelPerfect`, `stretched` and `canvas` as fields: the screen sets push up again before it next draws, or turns a place with `toGame` or `toReal`. Setting it up makes push's canvas anew, so a script does not change them each frame. `borderColor` is set at each draw.
  - Without `canvas`, the game's place in the window may fall between two pixels when the scale is not whole, which `linear` blurs a little; `pixelPerfect` keeps it whole.

### 11.11 Screen effects

`moonshine` wraps vrld's moonshine, a chain of shaders that a scene is drawn through: blur, glow, a vignette, a CRT's glass and others. `moonshine.chain` is a group (5) that draws its node and all under it through the effects. Each effect is a component type of its own beside it on the same node, in the folder `effect/` and named as moonshine names the effect, whose properties are the effect's parameters with moonshine's defaults: `moonshine.effect.vignette`, `crt`, `scanlines`, `glow`, `gaussianblur`, `fastgaussianblur`, `boxblur`, `chromasep`, `desaturate`, `pixelate`, `posterize`, `filmgrain`, `colorgradesimple`, `godsray`, `dmg` and `sketch`. Each needs the chain (6.6).

- The effects apply in the chain's own order, not in the node's `componentOrder` (5), so a script changes the look by changing one list: its property `order` lists the effects' names, such as `pixelate` then `crt`, in the order they apply, and those it does not name apply after, by their names. A game composes its look by adding and removing components, as it does for anything else, and by `order`. A script that changes `order` makes the chain anew.
- An effect whose component is turned off is skipped. A property that a script or a tween changes, such as a vignette's `opacity` that flux moves when the player is hurt (11.8), reaches the effect in the next frame: the chain sends each parameter that changed, before it draws.
- An effect that joins or leaves the node makes the chain anew.
- The chain draws into canvases of the size of what it draws into: the window, or push's canvas under a `push.screen` that has one (11.10). It draws its nodes with the drawing's place, as a camera above it set it, and its result with none, so they are not moved twice.
- The chain's effects show only in the game: it has no `drawTreeEditor` (6.5).
- `get()` gives moonshine's chain, made when it first draws.
- The effects measure with the size of what the chain draws into: the window, or the screen's canvas under a `push.screen` with `canvas` (11.10), so a glow's or a blur's reach is in the game's pixels at any scale. moonshine's effects measured the window, with `love.graphics.getWidth`, and `glow` made a canvas of the window's size; in ONLR's copy of moonshine (11.2), each chain keeps its size, and its effects measure it with moonshine's own `getWidth`, `getHeight`, `getDimensions` and `newCanvas`, which give the size of the chain whose effect is made, set or drawn, and the window's outside one. So LÖVE's functions are never replaced, and the group's nodes see the window's. A new size makes the chain anew.
- moonshine's `fog` effect is not shipped: its file names no licence, and it was translated from another's code. The rest are MIT, or in the public domain, as each file says.
- The limits, as they are now:
  - A colour of an effect is the inspector's colour without its alpha.
  - Each frame the chain compares every parameter with what it sent. `fastgaussianblur` and `glow` make their shaders anew when theirs change, so a tween of them is slow.

### 11.12 Sound

`audio` wraps LÖVE's own sound, `love.audio`, as `physics` and `particles` wrap theirs (11.4): it holds no library. LÖVE plays a file through a source, which a game makes, plays, loops and stops by hand; the package's components do that at a node, so a sound is placed and set in the editor.

| Type             | Is                                                                                                       |
| ---------------- | -------------------------------------------------------------------------------------------------------- |
| `audio.source`   | A sound at its node. LÖVE decodes it whole when it loads, its `static` source, for short sounds such as a jump or a coin; or, with Stream, streams it as it plays, its `stream` source, for music and other long sounds. |
| `audio.listener` | Where the game hears from: LÖVE's one listener, at its node.                                             |
| `audio.mixer`    | The game's volumes: every sound's, and that of each kind of sound, such as music and effects.            |

- Streaming is part of the `sound` property's value (6.2): the inspector shows a Stream toggle beside the file. Music is a source with Stream, `autoPlay` and `looping` on, not a type of its own (0.1). By default a source waits for a script.
- Its properties are LÖVE's setters' names: `sound`, `autoPlay`, `looping`, `volume` and `pitch`, its `kind` (below), and for a sound with a place `positional`, `attenuation`, a group of `reference` and `max` as `setAttenuationDistances` takes them, and `rolloff`. A value that a script or a tween changes, such as music's `volume` that flux fades out (11.8), reaches LÖVE in the next frame.
- A script calls `play()`, `pause()`, `stop()`, `isPlaying()`, `seek(seconds)`, `tell()` and `getDuration()`, which are LÖVE's, and `get()` for LÖVE's source itself, such as for `setFilter`. `play` plays on a sound that plays already, as LÖVE does; `playNew()` plays a new copy over those that play, as shots and footsteps need, and gives its source. `stop` stops the copies too.
- When a sound plays to its end, its node is told `soundEnd()` (11.3), and not at `stop`. A node that plays a last sound and goes destroys itself there.
- A node that is turned off pauses its sounds and its copies, and turning it on plays them on (6.4). Its destroy stops them, so a level's sounds end with the level, and music on the top node plays on through every level (5).
- A sound with a place, `positional`, plays from its node's place in the world, and follows it: louder near the listener, and from its left or its right. Nearer than `reference` it plays at its volume, and it fades until `max`, by the listener's `distanceModel`. Without a place, a sound plays at the listener, wherever that is.
- With `falloff` `curve`, it fades by `fade`, a `curve` (6.2) of its volume over the distance, from `reference` at its left to `max` at its right, in place of the distance model: each frame the source works out its distance to LÖVE's listener, sets its volume to `volume` times the curve's y there, and gives OpenAL a `rolloff` of 0, so OpenAL fades it no more and only turns it to its side. Nearer than `reference` it is the curve's first y, and farther than `max` its last, so a sound that is silent far away ends at 0. `rolloff` is shown only with `falloff` `model`, the default. Built on 2026-12-08, as the owner chose that day.
- The listener sets LÖVE's listener in `lateUpdate`, after what it follows moved: at its node's place, or, on a camera's node, at the camera's point (10), so the game hears what the screen shows. Its `distanceModel` is `love.audio.setDistanceModel`'s. A game has one listener at a time, as LÖVE has; a second that runs is an error. Without one, LÖVE's listener stays at 0, 0.
- The mixer holds the game's volumes, so an options menu sets them in one place. Its `master` is every sound's, `love.audio.setVolume`. Its `kinds` list the kinds of sound, each a `name` and a `volume`, and a source whose `kind` names one plays at its own volume times its kind's: a slider of the music's volume calls `onlr.tree.findComponent("audio.mixer"):setVolume("music", value)`, or a script sets the list, and every sound of the kind, its copies too, takes it in the next frame. `getVolume(name)` gives one. A source of no kind, an empty `kind`, plays at its own volume.
  - A game has one mixer, on its top node, so the volumes outlive the levels (5); a second that runs is an error, and so are two kinds of one name, and a source or a script that names a kind that the mixer lacks.
  - Without a mixer, every sound plays at its own volume, and LÖVE's master volume is whole: a mixer turned off sets it back to 1.
- The node view draws a speaker at a source's node, and for a chosen sound with a place, its `reference` and `max` as circles. The preview plays nothing (12.1).
- The limits, as they are now:
  - A sound with a place must be mono, as OpenAL, under LÖVE, places only mono sounds. A stereo file with `positional` is an error that names its node.
  - `playNew`'s copies take a later `volume`, `pitch` and place as the sound does, and not `looping`, as each plays once.
  - The listener and a camera's follow both move in `lateUpdate`, in their node's `componentOrder` (5). A listener above the follow in the inspector hears from where the camera was a frame before; the user moves it below.
  - LÖVE's effects, such as reverb, and its filters have no property: a script sets them on `get()`.
  - A sound has one kind. ripple's tags, several for one sound, whose volumes multiply, are not offered.
  - A fade curve's volume follows the listener as it was set in the frame before, as the listener moves in `lateUpdate`, after the sources' `update`.

### 11.13 An interface inside the game

`suit` wraps vrld's SUIT, a small library of buttons, labels, checkboxes, sliders and text fields, for a game's menus and its screens of settings. SUIT is immediate: a game asks for each widget every frame, with its place and its size, and SUIT answers whether it was clicked; nothing is kept between frames for an editor to place. So the package gives a component for each widget, which asks SUIT for itself each frame. The user places widgets on nodes in the editor, and sees them in the node view.

| Type               | Is                                                                     | Tells its node              |
| ------------------ | ---------------------------------------------------------------------- | --------------------------- |
| `suit.button`      | A box with a text.                                                     | `clicked()`                 |
| `suit.label`       | A text.                                                                | `clicked()`                 |
| `suit.checkbox`    | A box that a click checks, with a text beside it: `checked`.           | `changed(checked)`          |
| `suit.slider`      | A bar that the pointer drags from `min` to `max`: `value`.             | `changed(value)`            |
| `suit.input`       | A field that the keyboard types into after a click on it: `text`.      | `changed(text)`, and at Enter `submitted(text)` |
| `suit.imagebutton` | A button that is an image, with others while hovered and held.         | `clicked()`                 |

- A widget's top left corner is at its node's place. A text's widget has a `width` and a `height`, where 0 fits the text, a `font`, and its text's `align` and `valign`, as SUIT names them.
- The texts of a button, a label and a checkbox are translated (7.4): each holds an id, or a text that no language knows, which shows as it is. A text field's `text` is what the player types, and is not.
- A script reads and sets the values, such as `checkbox.checked` or `input.text`, which the widget shows from the next frame. A change by the pointer or the keyboard sets the value, then tells the node (11.3). A script that wants a menu's button calls nothing: its node's script has `clicked`.
- `getState()` gives SUIT's state, `normal`, `hovered`, `active` while the pointer holds it, or `hit` in the frame of a click; `isHovered()` whether the pointer is over it. A text field's `grabFocus()` gives it the keyboard, and `hasFocus()` says whether it has it. `get()` gives the game's SUIT, for what the widgets do not do.
- The game has one SUIT, which every widget asks, in the tree's order. SUIT ends its frame once a frame, after every widget asked: it reads the mouse's button then, and forgets the keys.
- A widget draws in its node's `draw`, where SUIT would have drawn it from `love.draw`: ONLR's SUITs draw what a widget gives SUIT's `registerDraw` at once, into the widget's own drawing, in place of keeping it until SUIT's `draw`. So it draws in the node's order of drawing, with its node's place, and a camera above it moves and zooms it as it does any node (10). A menu is drawn at the window's pixels by putting it where no camera holds it. A widget's text draws at the size that the drawing shows it, as `onlr.text`'s does (10): the widget draws through SUIT's theme at the inverse of the drawing's scale, with the font at that size.
- The pointer is taken in the widget's own space: when it draws, the widget keeps how its node's space lies in the drawing, and turns the pointer into it in the next update. Under a `push.screen` with a canvas (11.10), the pointer is first turned into the game's, by the screen's `toGame`; without one, the drawing that the widget kept holds push's scale already. So a widget under a camera, a turned node or a scaled game is clicked where it shows.
- The look is SUIT's theme, which every widget shares: a script sets its colours, `require("suit").theme.color.hovered.bg = { 1, 0.5, 0 }`, or its `cornerRadius`. A `suit.theme` component gives the widgets on its node and every node under it colours of their own: `normal`, `hovered` and `active`, each a `bg` and an `fg`, and a `cornerRadius`, with SUIT's theme's as defaults. A widget takes the nearest theme above it that runs, its own node's first. So a red Quit button has a theme on its node, and a whole pause menu shares one on its parent.
- Of two widgets under the pointer, the one drawn on top, the later in the order of drawing (5), takes it, and those under it see no pointer: so a popup over a menu is clicked, and not the menu's button under it. A label is a widget too, so a label drawn over a button takes its clicks.
- The node view draws a widget as it is with no pointer over it, by a SUIT of its own, and its rectangle is what it draws.
- The package ships ONLR's copy of SUIT (11.2), changed in one place: a text field's scissor is turned into the pixels of what it draws into, so a field on a moved or scaled node cuts its text to its box where it shows. `library/ONLR.md` says how to change a newer version the same way.
- The limits, as they are now:
  - The pointer is turned with what the widget drew in the frame before: a node that moved this frame is clicked where it was, and the widget on top is the one that was on top in the frame before.
  - A text field cuts its text to its box with a scissor, which LÖVE keeps straight: in a turned node it cuts to the box's straight bounds.
  - A widget that its node's `setPaused` pauses still draws, as it was, and takes no pointer.
  - SUIT's keyboard reads one key a frame, and all the text typed in it, which ONLR's copy of SUIT adds together (11.2): two keys pressed in one frame, such as two Backspaces, act once. A held Backspace repeats only when the game turns LÖVE's key repeat on, `love.keyboard.setKeyRepeat(true)`.
  - SUIT's layout, which places widgets in rows and columns, is not used: nodes place them.
  - A widget's text draws through SUIT's theme, so a text's marks (10.1) show there as they are written.

### 11.14 Light and shadows

`shadows` wraps Matías Hermosilla's Shädows, which darkens a scene but where lights reach it, and casts shadows from shapes in a light's way. Its world draws the light into a canvas: dark, of its `color`, where no light reaches, and each light's colour, fading with distance, where one does. The canvas is multiplied over the scene, so a white ground under a white light shows as it is, and in the dark it is black.

| Type                    | Is                                                                                        |
| ----------------------- | ----------------------------------------------------------------------------------------- |
| `shadows.world`         | A group (5): it draws its node and all under it, darkened but where the lights reach. Its `color` is that of the dark, and its `quality`, `low`, `medium` or `high`, how sharp its shadows are. |
| `shadows.light`         | A light at its node: `radius`, `color`, the `arc` that it lights around its node's way, an angle (6.2), soft edges, `blur` and `sizeRadius`, a `cookie` that it shines through with its `cookiePlace`, and the casters' groups that it `ignores`. |
| `shadows.caster`        | Its node's `onlr.shape` blocks light and casts shadows (10): a rectangle, a circle or a convex polygon. A line casts nothing. Its `transmission` is the colour of the light that passes through it, and its `group` a number from 1 to 32. |

- A light and a caster belong to the nearest `shadows.world` on their node or above it, as a physics fixture belongs to the nearest body (11.4). Without one, a world is added to the root, as a body of physics or of bump adds its world (11.3); a world on the root darkens all of the game. While the top node loads there is no root, so a light or a caster of the top node without a world on its node or above it is an error that says so (11.3). So a level puts the world on the node of all that it lights, and a world's lights light only its own casters.
- Lights and casters follow their nodes: a light takes its node's place and its angle, which turns a beam, and a caster its node's place, angle and scale. Before the world draws, each is given its node's place in the world, and a caster's shadow is moved only when its outline moved in the world, since Shädows makes the shadows of the lights that reach a moved shape again. The caster reads the outline's points from the shape's values and compares them in the world with those that it gave last, in one list that it keeps, so a caster that did not move makes no garbage.
- A value that a script or a tween changes, such as a light's `color` that flickers or its `radius`, shows in the same frame. Each component compares what it gave Shädows last with its properties, and gives it only what differs (11.3).
- `quality` is Shädows' preset of the world's settings: `low` draws the shadows at half the size, without smoothing their edges, `medium` at three quarters with twice the samples, and `high`, the default, at full size with four times. Drawn in software, as on a weak GPU, the gallery's room of lights took 84 ms a frame at `high` and 23 at `low` on 2026-12-08; on a desktop GPU both take about 2. A change makes Shädows' canvases again, so a game sets it once, as from a menu of settings, not at each frame.
- A caster's `transmission` is Shädows' `SetTransmission`: black, the default, blocks all light, white lets all through, and a colour tints the shadow, as glass does. Its alpha is not used. The glass itself is the node's paint or sprite, as any shape's is.
- A light's `cookie` is an image that masks the light, Shädows' `SetCookie`: white lets the light through, black and transparent block it, and a colour tints it. The image is centred on the light, and its longest side spans the light's reach. `cookiePlace` moves it along its node's axes, by `offset` in pixels, turns it from the node's way by `angle`, and stretches it by `scale`, above 0. Shädows turns a cookie with its light, whose angle is a quarter turn more than the node's way (above), and moves it along the light's axes: so the component gives Shädows the offset's y as its x, the offset's -x as its y, and the angle less a quarter turn, and the image shows as it would drawn at the node. A cookie costs no shadows made again, so a tween may turn it at each frame.
- Groups: a caster's `group` is one of 32, and a light that lists it in its `ignores` casts no shadow from it, as a torch that its carrier's own body does not darken. They are Shädows' masks of casters: group n is its bit n - 1, given to the caster's shadow shape, `SetShadowMask`, and a light's mask is all but the bits of its `ignores`. A number outside 1 to 32, or not whole, is an error that names the component and its node. Shädows' other masks, of which lights a camera shows, have no property, as the world has one camera (below).
- The light follows a camera above the world fully, its angle too (11.3). Shädows draws the light of a square of the world, unturned, around the middle of what the world draws into, into its world's camera's canvas, `GetCamera().Canvas`; its side is that rectangle's diagonal, so the square covers it at any angle, and Shädows makes its canvas again only when the rectangle's size changes. The world then multiplies the light into its nodes turned and scaled as the drawing is. So the light's canvas is about twice the rectangle's area. The scale is the drawing's along its x axis: a camera above that stretches one axis more than the other is not followed. Shädows draws into its canvases with no scissor, since a scissor of what the world draws into, such as `push.screen`'s, means nothing there, and LÖVE would put it on other rows of a canvas of another size.
- The world darkens its own nodes only, and not what drew before its node (11.3): its nodes draw into a picture of their own, cleared to transparent, the light is multiplied into the picture, and the picture draws where the nodes would have. So a sky drawn before the level's world stays bright, and a score drawn after it is not darkened. The picture costs one canvas of the size of what the world draws into, and one more drawing of it each frame.
- The world draws the light where the drawing is, as `moonshine.chain` does (11.11): a camera above it moves and zooms the light with the world (10). Its canvas is of the size of what it draws into, the window or push's canvas under a `push.screen` that has one (11.10).
- A caster reads its node's `onlr.shape` before each draw, so a shape that a script resizes casts its new shadow, and one whose `kind` changes casts a shadow of the new kind.
- A node that is turned off takes its light or its caster out of the world, and turning it on puts it back (6.4).
- `get()` gives Shädows' own object, for what the components do not do: the world's `LightWorld`, with its rooms, stars and cameras, a light's `Light`, with `SetImage`, and a caster's shadow shape, which is made again when the shape's kind changes.
- Shädows sets a global, `shadows`, through Lua's `module`. So the package ships ONLR's copy of it, changed so that it sets none, and the `lights` sample checks so (11.2). The copy also renames a uniform of its drop shadows, `textureSize`, which GLSL 1.30 and later have as a function, so Windows drivers' stricter compilers refused the shader. `library/ONLR.md` lists the changes.
- The node view shows a light's reach, or its beam, and the shape's outline (10). The light itself shows only in the game, as the world has no `drawTreeEditor` (6.5).
- The limits, as they are now:
  - A light's `radius` does not grow with its node's scale.
  - Soft edges, `blur`, which is on by default, cost each frame in proportion to the light's area. On a weak GPU they are what costs: drawn in software, as the checks draw, the gallery's room of two lights of radius 260 and 420 took 90 ms a frame with them and 9 without, where every other room takes about 1.5. A game for phones sets its world's `quality` to `low`, or turns `blur` off on its large lights.
  - Each caster is a body of Shädows' own. Shädows' bodies of many shapes, its heights, its images, normal maps and height maps, its rooms and its stars have no component: a script makes them on `get()`. Nor do its cameras, more than the world's one, as for a split screen, its layers of what a camera lights, its particle lights, and its overlay of what it draws, for finding faults. A particle light draws a LÖVE particle system as its light, around the light's place; `particles.emitter`'s particles of the space `world` are at their places in the world instead (11.6), so the two do not yet meet.
  - The cookie's place does not grow with its node's scale, as the radius does not.
  - A polygon is meant to be convex, as a physics fixture's is (11.4); a concave one is not tested.
  - Each caster that moves makes the shadows of the lights that reach it again, which is slow for many moving casters.

### 11.15 Saving the game

`binser` wraps bakpakin's binser, which turns Lua's values into bytes and back, as the engine's snapshot needs (7.3). It has no component: `onlr.saved`, the engine's, says what a save keeps, as `onlr.shape` says what a body collides with (10), and the package's module `binser.save` writes and reads it, so a script saves the game in one call:

``` lua
local save = require("binser.save")

function Menu:keypressed(key)
  if key == "f5" then
    save.write("slot1")
  elseif key == "f9" and not save.read("slot1") then
    print("nothing is saved yet")
  end
end
```

| Function                  | Does                                                                                                   |
| ------------------------- | ------------------------------------------------------------------------------------------------------ |
| `save.write(slot)`        | Keeps `onlr.save.snapshot()` as `<slot>.sav` in LÖVE's save folder, in place of a save of that name.   |
| `save.read(slot)`         | Puts the save back with `onlr.save.restore` (7.3), and returns true; false, with nothing changed, when there is none. |
| `save.exists(slot)`       | Whether there is a save of that name.                                                                  |
| `save.remove(slot)`       | Deletes it, when it is there.                                                                          |

- A save's name is a text without slashes, such as `slot1` or `auto`, so every save is a file of the save folder, which LÖVE keeps for each game by its `identity`, the manifest's `id` (3.2). A file of another game, or one that is no save, is an error that names it.
- A script calls the library itself for what it keeps apart from the nodes, such as the settings of the game: `love.filesystem.write("settings.bin", binser.serialize(settings))`. binser keeps numbers, texts, booleans, `nil`, tables, and the classes and resources that a script registers.
- `library/` is ONLR's own copy of binser (11.2): its `writeFile`, `appendFile` and `readFile` opened their files with Lua's `io.open`, which cannot write inside a `.love`, and read from the folder that LÖVE started in; in LÖVE they go through `love.filesystem`, in the save folder. `packages/binser/library/ONLR.md` says how to change a newer version the same way, and the `save` sample's test checks them (16).
- The limits, as they are now:
  - binser keeps a function as its bytecode, which a read loads and runs. A snapshot holds none, but a save file that someone else made is code: a game reads only its own saves.
  - A save is written at once, on the frame that asks: a large one waits for the disk.
  - There is no list of the saves, nor a time of each: a script keeps them, such as with `love.filesystem.getDirectoryItems` and `getInfo`'s `modtime`.
### 11.16 Translation

`smiti18n` wraps Oval-Tutu's smiti18n, a fork of kikito's i18n.lua, which keeps a game's texts by dotted ids in each language, with plural forms, values filled into a text and a fallback language. Its one type, `smiti18n.language`, is the game's language, on the top node, so it outlives the levels (5): it loads every Lua file of the project's `languages/`, each the texts of one language, as the owner chose on 2026-12-08, and gives the engine its translator, so every translated property shows that language's text (7.4).

| Property   | Is                                                                                                   |
| ---------- | ---------------------------------------------------------------------------------------------------- |
| `language` | The language that the game shows: the name of a file of `languages/`, such as `de` for `languages/de.lua`, which the inspector offers in a dropdown (6.2). A script changes it as a field. |
| `fallback` | The language whose text shows where `language` has none, `en` by default.                             |

``` lua
-- languages/de.lua: one language, by its name, then its texts by their ids
return {
  de = {
    menu = { start = "Starten", quit = "Beenden" },
    hud = { score = "Punkte: %{score}" },
  },
}

-- a script of the options menu
local language = onlr.tree.findComponent("smiti18n.language")
language.language = "de"   -- every translated text is German from the next frame
```

- A script that sets `language` or `fallback` changes the texts in the next frame, as a field of every package does (11.3), and the language's node is told `languageChanged(language)`. A language whose file the folder lacks is an error that names the file.
- `getLanguages()` gives the names of the folder's files, such as `{ "de", "en", "tr" }`, for a menu of languages.
- Turned off, the component takes the translator back, and the texts show their ids.
- smiti18n's own functions are the script's, through `require("smiti18n")`: a plural by `count`, a list of languages in their order of preference, numbers, money and dates written as a language writes them. `onlr.translate(id, values)` gives its text with values (7.4).
- `library/` holds the files of smiti18n's folder `smiti18n/`, as its author ships them: it keeps every rule of 11.2, and reads its files with `love.filesystem`, inside a `.love` too, so ONLR changes nothing in it. Its repository's `locales/`, a phrase book of 650 phrases of games in 53 languages, is not shipped: a game's texts are its own.
- The limits, as they are now:
  - The languages' files load once, when the component first loads: a file changed while the game runs shows at the next run.
  - smiti18n reads a list of a language's file by its keys, not by numbers: `hud.tips.jump`, not `hud.tips.1`.
  - The node view and the inspector show ids (7.4).

### 11.17 State machines

`statemachine` wraps kyleconroy's lua-state-machine, which keeps a state and the events that move it, after Jake Gordon's javascript-state-machine. Its one type, `statemachine.machine`, is a node's state machine: the states that a guard, a door or a menu goes through, such as idle, chase and hurt, whose events the inspector lists as data, and a script fires. The owner chose on 2026-12-08 to leave it all to the package: the engine holds no state of a node, and what follows a state is a script.

| Property  | Is                                                                                                    |
| --------- | ----------------------------------------------------------------------------------------------------- |
| `initial` | The state that the machine starts in. Read when it loads (11.3).                                       |
| `events`  | Each event: its `name`, the states that it is fired `from`, one, several parted by commas, such as `idle, patrol`, or `*` for any, and the state that it goes `to`. An event of one name may be listed again with other states, as lua-state-machine takes it. |

``` lua
-- components/guard.lua: fires the events, and follows the state
function Guard:update()
  local machine = self.node.components.statemachine.machine
  if self:seesPlayer() then
    machine:fire("see")       -- false, and nothing changes, when the state is not one that see is fired from
  end
end

function Guard:stateChanged(event, from, to)
  self.node.components.anim8.animation:play(to)
end
```

- `fire(event, ...)` fires an event: the machine goes to its state, and its node is told `stateChanged(event, from, to)` (11.3). It returns false, and changes nothing, when the event is not fired from the state that the machine is in, or a callback of the library refused it; an event that the machine lacks is an error that names it. `getState()`, `is(state)` and `can(event)` read it.
- `get()` gives lua-state-machine's machine, for all of its own functions and callbacks: an event's method, `fsm:see()`, `onbefore<event>` that returns false to refuse, `onleave<state>` that returns the library's `ASYNC` and waits for `transition(event)`, as a door that waits for its animation to end.
- The machine is made when the component loads, so another component's `start` may fire its events. A script that changes `events` makes the machine again, in the state that it is in, with the callbacks that a script gave it, in the next frame or when it next calls the component (11.3).
- An event cannot be named as a function or a field of the library's machine, such as `is` or `current`, which it would hide: that is an error that names it.
- `library/` is ONLR's own copy of lua-state-machine (11.2): its `can` failed for an event that the machine lacks, and its `todot`, which writes the machine as a Graphviz graph, wrote with `io.open`; in LÖVE it writes into the save folder. `packages/statemachine/library/ONLR.md` lists the changes, and the `statemachine` sample's test checks them (16).
- The limits, as they are now:
  - The initial state is lua-state-machine's: it is set without an event, so no `stateChanged` is told for it. A script reads `getState()` in its `start`.
  - A machine has no time of its own: a state that ends after a while is a timer's, such as `tick.timers` (11.8), that fires an event.
  - The node view shows nothing of the machine: no picture of its states and events.

### 11.18 Pathfinding

`astar` wraps xiejiangzhi's astar, which finds the cheapest path through any map whose neighbours and costs a function gives. Its two types find a path through the cells of grids (11.7), and walk it: a guard that walks to the player round walls, or a unit that a click sends across a level. Planned with the owner on 2026-12-08 and 2026-12-09:

- The grid is the one owner of tiles (0.1): a tile is set in its node file, by a script with `grid:set`, or by Import from Tiled (13.10), and read by the finder and by the bodies (11.7) in one place. Weighed on 2026-12-09: STI's maps as the owner, which the finder read through `sti.map`; the owner chose the engine's `onlr.grid` that day, so the finder needs no package beside its own.
- What a tile is, its properties in its tileset say, as `collidable` says what collides (11.7): a tile that collides is blocked for paths too, so one wall stops a body and a path; and `cost` is what a step into it costs, such as 4 for mud and 0.5 for a road, more than 0, and 1 when it has none. A cell that holds no tile is open, and costs 1.
- The finder reads the grids that its `grids` names, or every grid of its node and under it, so it goes on the level's node, whose children are its layers of tiles. A cell is blocked when a tile of any of them collides there; else its cost is that of the topmost tile, by the `z` that they draw at, that names one, so a road on the walls' grid over a swamp costs the road's. The grids lie on one another: one cell's size, and their cells at the same places; grids of other sizes or places are an error that names them. Its area is the largest grid's.
- astar was chosen over Jumper on 2026-12-09, since Jumper costs only the distance: its Jump Point Search, the fastest of its finders, needs every open cell to cost the same. So `astar` has no Jump Point Search, and no clearance for units larger than a tile.

| Type            | Property   | Is                                                                                                   |
| --------------- | ---------- | ---------------------------------------------------------------------------------------------------- |
| `astar.finder`  | `diagonal` | Steps go to the 8 tiles around, not only the 4 beside. A diagonal step costs its tile's cost times the square root of 2, and never cuts a blocked tile's corner. On by default. |
|                 | `grids`    | The nodes whose `onlr.grid` it reads, which lie on one another. Empty reads every grid of its node and under it. |
| `astar.mover`   | `finder`   | The finder whose grids it walks on, a component of the same file. Empty: the game's first `astar.finder`. |
|                 | `speed`    | How far it walks in a second, in the world. 80 by default.                                           |

``` lua
-- components/guard.lua: walks to the player, and waits there
function Guard:update()
  local mover = self.node.components.astar.mover
  if not mover:isMoving() and self:far() then
    mover:moveTo(player:toWorld(0, 0))    -- false, and it stays, when no way leads there
  end
end

function Guard:arrived()
  self.node.components.anim8.animation:play("wait")
end
```

- `finder:find(fromX, fromY, toX, toY)` gives the cheapest path between two places in the world: the middles of the tiles that it steps into, x, y, x, y, as `love.graphics.line` takes them, without the first tile's, and its cost; nil when an end is outside the grids or blocked, or no way leads there. `finder:findCells(fromColumn, fromRow, toColumn, toRow)` gives the same by cells, columns and rows from 1, as a grid's `get` and `set` take them. `finder:isOpen(column, row)` says whether a tile can be stepped into, `finder:toTile(x, y)` gives a place's tile, as the map's `toTile`, and `finder:toWorld(column, row)` the middle of a tile in the world.
- It reads the grids each time that it finds a path, so a cell that a script sets, or a cost that it changes in a tile's properties, `grid.tileset:getProperties(tile).cost`, is in the next path.
- A `cost` that is not a number more than 0 is an error that names the tile and its tileset; so is a node of `grids` without `onlr.grid`.
- While its node is chosen, the node view marks what the finder reads (6.5): a blocked tile red, and a tile whose cost is not 1 its cost, written small in it, so the author sees what the tiles mean without running the game.
- `astar.mover:moveTo(x, y)` finds a path from where its node is, in the world, and walks it, from tile middle to tile middle, at its speed, moving its node with `setWorldPosition` (7); it returns false, and stops, when there is no path. When it reaches the end it stops, and its node is told `arrived()` (11.3). `stop()`, `isMoving()` and `getPath()`, the points that are left, read and stop it.
- `library/` is ONLR's own copy of astar (11.2): it required its heap at the top of Lua's path, which a package's `library/` is not, and its heap of open cells read an order that changed under it and held a cell twice, so 2 searches of 3,000 on random grids of 12 by 12 gave a path that cost more than the cheapest, measured on 2026-12-09. `packages/astar/library/ONLR.md` lists the changes, and the `paths` sample's test checks every path's cost against a search of every tile (16).
- The limits, as they are now:
  - A walker walks its path as it was found: a tile that changes under a path that it walks does not change its way, and a script calls `moveTo` again, as when its target moves.
  - The walker goes from where it is to the middle of the next tile, so a walker that stands off its tile's middle may cross a corner of a blocked tile on its first step.
  - Orthogonal grids only (11.7): the finder steps through columns and rows of the grids' cell size. A node's turn and scale turn and scale the grids, and the path with them.
  - A cell is open or blocked, never half, as only whole cells collide (11.7).
  - The finder searches the whole path in one call, and reads each cell it reaches through every grid that it reads: a search across a very large level, of thousands of cells, costs its frame that time.

## 12. The runner and the link

### 12.1 The runner

- The editor starts LÖVE itself, unchanged, as a program of its own on the project's folder. Arguments tell the engine that the editor started it, the mode, where the editor listens, and where the runner's files are: `--onlr-runner=FOLDER`, `--onlr-mode=preview` or `game`, `--onlr-port=PORT`, for Play this node `--onlr-start=PATH`, and for a window size that Play chose `--onlr-size=WIDTHxHEIGHT`.
- The runner's files are the Lua code that serves the editor: the link and the views. They belong to the editor, in its plugin's `runner/` folder (13.1), and no project or export holds them. The engine loads them with Lua's own `loadfile`, which reads any path, where LÖVE's file functions read only the game's folder (3.1). So a project and its exports hold nothing of the editor, and both ends of the link are of one version of ONLR.
- A runner runs in one of two modes:

  | Mode    | Runs                                        | Draws into                                     |
  | ------- | ------------------------------------------- | ---------------------------------------------- |
  | Preview | Views: node files drawn and not updated (12.3). | Frames for the node views (12.4).           |
  | Game    | The game.                                   | LÖVE's own window, and frames for the node views that show it (12.6). |

- The preview runs while a project is open, and has no window that the user sees.
- LÖVE starts every game by running its `conf.lua` and `main.lua`, so the preview runs them too, and the code of each script that is outside its functions when the editor asks about the script (12.5). It does not call `love.load`, nor a component's `load` or `update` (6.5). So what both the game and the node view need, such as the default filter, is in the manifest (3.2), and the engine sets it in both runners.
- In the preview, the engine sets LÖVE's volume to 0, so a sound that the game's code plays there is not heard. On Linux the editor starts it with SDL's offscreen video driver, `SDL_VIDEODRIVER=offscreen`, so it opens no window and still draws with the graphics card. On Windows that driver cannot start LÖVE, whose runtime there has no EGL. So there LÖVE opens its window, and the runner's files hide it as soon as the engine loads them, with SDL's `SDL_HideWindow` through LuaJIT's FFI. The window opened on the screen, and showed black for a moment at each start of the preview, which restarts at each change of a script (12.5), as the owner saw with 0.2.0; so `runner.conf` opens it borderless and far outside the screen, at -20000 by -20000, where it is never seen before it is hidden. It keeps the manifest's size, since a game's code may read it. Not yet checked on Windows: whether its button shows in the task bar for that moment (TODO). The preview then draws into canvases, as on Linux.
- Play saves the project (13.6), then starts a second runner with the manifest's start node as its first root, as an exported game starts. Play this node does the same with the node file of the node view that has the focus. The top node runs above it (5). When the file in focus is the top node's, Play this node plays as Play does. Stop ends it, and so does closing its window.
- In the Script workspace, Play plays what its node view shows (13.9): the game from its start while the view follows the Scene, and while it shows a node file of its own, that file as the first root, as Play this node does, so a small test of an ira-script plays alone. Play, the Game bar's and F5, asks OpenECS for the node view of the shown workspace (`ecs.layout.findByType`), and plays that view's own file when it has one and shows.
- The Game bar's window dropdown chooses the size of the game's window when it plays: the manifest's own, or another, such as a phone's (360 by 800, 390 by 844, and 800 by 360 on its side), a tablet's or a common screen's. So the author sees how the game lays itself out on a screen it was not made on, without changing the manifest, which an exported game keeps. The project's editor settings keep the choice (13.3). The runner sets the size after the manifest's settings, and turns off `fullscreen`. Beside it, on the same row, the buttons Turn and Touch try a phone's game: the window on its side, and the mouse as one finger (14.3), as the owner chose on 2026-12-04. Each is an icon, a phone with an arrow round it and a fingertip, lit in the accent while it is on and dimmed while off, as the Overlays bar's are, as the owner chose on 2026-12-05, so each is seen at a glance in little room and the dropdown works as the Transform bar's pivot does. Limits: the window is that many pixels on the author's screen, not a phone, so its pixel density, touch and safe areas are the computer's; a game whose `conf.lua` sets the window after `onlr.conf` keeps its own size; a size taller than the author's screen is shrunk by the system, as 13.2 says of the manifest's.
- While a game plays, the editor takes the colour of the setting `onlr.playTint`, a brown, mixed into the theme's colours (OpenECS DESIGN 12.4): about a third of it into the space around the panels, which is the title bar's too, and the rows of tabs, a quarter into the tabs and the panels, a fifth into the buttons, and two fifths into the lines around them. Fields and text keep their colours. So the author sees at once that what they change now is in the running game, and gone at Stop (12.6), and the text stays readable. It is set through OpenECS's settings for the run only, `ecs.setting.setForRun` (OpenECS DESIGN 12.2), so the user's own colours are never written, and come back at Stop, or when the editor ends while a game plays. A tint that is not a colour of the form `#RRGGBB` is taken whole.
- Pause stops the game, and Step runs one frame of it. While it is paused, the engine's loop handles LÖVE's events for LÖVE alone, such as quit, and draws, but calls nothing of steps 2 and 3 of a frame (8.1). Step runs those steps once, with `dt` of one fixed step (3.2), so it runs one `fixedUpdate`. Resume goes on.
- The game is LÖVE as an exported game runs it: the window, the keyboard, the pointer, the gamepads and the sound are LÖVE's own, and the engine stands in for nothing.
- What a mode draws into is the one difference between the modes. Starting a runner, the link, the console and the errors are the same code for both, so the editor's other parts do not know where the game is drawn.
- A runner is another program, so a game that fails or never returns leaves the editor running. The editor shows what happened, and starts the runner again when asked.
- The editor gives the preview two seconds for each answer, each timed from when it was first asked, so a view that the preview draws at every frame, such as one of a shader that moves, does not hide another answer that never comes. It waits for a frame only from a view that the preview draws again: after a node file is sent, the views of that file, and after an ira-shader every view, while an ira-script draws none again; so a view of another file, which the preview leaves as it is, does not end the preview. A view that closes, or shrinks to no size, owes no frame, as the preview draws it no more. When it does not answer, as when a `drawEditor` never returns, or the game's code fails before the engine has loaded, the editor ends it, shows in the console the last hundred lines that it printed, among them the error that ended it, and starts it again at the next change. The editor keeps no more of the preview's lines, and none of the game's, which reach the console as they are printed. When it stops twice in a row, it does not start again until the user asks, with Restart LÖVE link, in the Game menu, or the link of the console's message that says so.
- The editor reads what a runner prints, and shows it in the console, each line an entry, which stacks on the one before it when it repeats it (OpenECS-std DESIGN 31). In a runner, the engine turns off the buffer of the game's output, so each line shows when it is printed. Play clears the console first, with `console.clear()`, unless the setting `onlr.clearOnPlay` is off; the console itself knows nothing of games.
- Each entry names its source, which the console's checkboxes show or hide: `game` for what the game prints and its errors, `preview` for the preview's errors and what it printed before it ended, `export` for what an export says, and `onlr` for the editor's own warnings. The console also takes in the log's lines, each with its plugin as its source, `onlr` for the editor's own, so a misuse that the editor or OpenECS reports reaches the user without a terminal. Its Show dropdown shows the entries from a level up. OpenECS-std's console starts at Warnings, from its setting `console.show`; ONLR's preset sets it to Info, so the game's prints show and the log's debug lines do not.
- A message that names a setting carries a link that opens it, as Open the setting onlr.love, and one that names a folder a link that opens it in the file manager: OpenECS-std's console makes them of every entry's text, and its setting's link calls OpenECS-std's `settings.show`, which opens the Settings window at that setting (OpenECS-std DESIGN 31). The console depends on OpenECS-std's settings for them, so a test, which loads only what its preset needs, has the Settings window too. ONLR's messages name the setting that helps: LÖVE that did not start names `onlr.love`, and an export's runtime `onlr.linuxRuntime` or `onlr.windowsRuntime` (15.2). The message that the preview stopped twice in a row carries a link that restarts it.

### 12.2 The link

- The link is a TCP connection on this computer: the editor listens on a free port of `127.0.0.1`, and the engine connects to it with LuaSocket, which LÖVE ships. Each player has a link of its own.
- A message is a Lua table written as text, and may carry a block of bytes after it, such as a frame's pixels when they do not go through memory (12.4). Each message starts with a line of the sizes of both, in bytes: `52 0`, then the text, then the block. Both ends write and read messages with one file, `plugins/onlr/runner/wire.lua`, which the runner loads as one of its parts and the editor with `loadfile`, so they cannot drift apart; it requires nothing. It writes a key that is a name as `name=`, and a whole number by `tostring`, as LuaJIT's `string.format` is not compiled and slows the large messages, such as a running game's bounds.
- The editor adds what arrives to one buffer of the runner's, a `string.buffer`, and reads each message where it lies in it: a block is given to its handler as an array of the buffer's bytes, read during the call only, so a frame is copied once on its way to the graphics card, into the buffer. The node view takes a frame only when its block holds 4 bytes for each pixel of its size.
- Both ends send each message at once, with `TCP_NODELAY`: the runner sets it on its connection, and OpenECS-std's net on every connection (OpenECS-std DESIGN 9). Without it, a message of the editor's waited for the runner's acknowledgement of the last, which Linux delays up to 40 ms while the runner sends nothing back, as when two frames are on their way (12.4): a pan of 5000 nodes spread past the view showed 32 frames a second, and shows 96 with it, measured on 2026-12-06 with OpenECS's Release build, offscreen.
- The editor reads a link as soon as something arrives on it: it watches the connection with OpenECS-std's `net.watch` (OpenECS-std DESIGN 9), which calls it on the main thread at the next pass of OpenECS's loop, so a frame waits for no timer. A message that has not all arrived, such as most of a frame, waits in the buffer, and the next arrival reads on. A timer, fifty times a second, reads what the runners print, sees them end, and takes a link's first connection. Before 2026-12-05 a timer read the links every 4 milliseconds, and a frame waited up to that, and a whole pass of the loop, before the editor saw it; on the owner's 280 Hz screen that was about one refresh.
- A message's `type` names it. The tables below give each message's type, and the runner's files document its fields.
- When a runner has connected, it sends `hello`, with its mode and the engine's version.
- A runner never waits to send. What the system does not take at once, such as the rest of a large frame, waits, and goes at the runner's next frame, so an editor that stops reading for a while stops neither the game nor the link. While messages wait, only the newest `values`, `tree` and `stats` are kept. When more than 64 MB waits, the runner closes the link, as the editor reads nothing. At an error, the runner waits at most two seconds for the error to go, since the preview ends then.

| The editor sends | Type                      | To              | For                                                                                                        |
| ---------------- | ------------------------- | --------------- | ---------------------------------------------------------------------------------------------------------- |
| A file           | `file`                    | The preview | A node file, a graph or a tileset as the editor holds it, saved or not, its text in the block: at each change in the editor or on disk, and when the preview starts, each with changes. A file that does not load goes as its text on disk, so its views go empty. The preview reads it in place of the project's file. A tileset, which a component reads with `onlr.readData`, makes every view again, as the preview does not know which read it (13.10). |
| A change         | `change`                  | The preview | One edit of a node's own fields in such a file, such as a moved node, or of its components' values, such as a dragged point. |
| A view           | `view`                    | The preview, and the game | Which node file to draw, from where, at what size, which nodes are chosen, and which the user hid (12.3, 13.3); or, with `closed`, that the view is gone. The game gets a view of the running game, with its place, zoom, size and chosen running nodes, and `fresh` when the editor lacks some of its nodes' bounds (12.6). |
| A shader's view  | `shaderView`              | The preview | An ira-shader to draw, for the Preview panel, on which picture, at what size and whether its time stands still; or, of the kind `blocks`, a picture of each of a graph panel's blocks that it names, each of a size (13.9); or, with `closed`, that it is no more. |
| Shader shown     | `shaderShown`             | The preview | The editor has taken a shader's view's last frame, so the next may come.                                |
| Shown            | `shown`                   | The preview, and the game | The editor has taken a view's oldest frame on its way, and its slot of memory may be written again (12.4). |
| Memory           | `memory`                  | The preview, and the game | With `ok = false`, that the editor cannot open the memory that the frames lie in, so they go through the link (12.4). |
| A question       | `question`                | The preview | What a component type declares, what a shader's values are, which types of blocks there are, or a graph's built code; with `whole`, an ira-shader's whole shader, as Copy as GLSL writes it (12.5). |
| Reload           | `reload`                  | The preview | A file of the project that is not Lua changed, such as an image.                                           |
| Stop             | `stop`                    | Both runners    | The runner ends.                                                                                           |
| Pause, Step, Resume | `pause`, `step`, `resume` | The game | The game stops, runs one frame, or goes on (12.1).                                                      |
| Watch            | `watch`                   | The game | Whether to send the running tree, as `tree`, and which running nodes' values to send, or none (12.6).      |
| A running change | `set`                     | The game | A new value for a running node (12.6).                                                                     |

| The engine sends | Type     | From            | For                                                            |
| ---------------- | -------- | --------------- | -------------------------------------------------------------- |
| Hello            | `hello`  | Both runners    | The runner has connected: its mode and the engine's version.   |
| A frame          | `frame`  | The preview, and the game | The picture of a view, with the memory and the slot that its pixels lie in (12.4). |
| Memory gone      | `memoryGone` | The preview, and the game | A view's memory was made again or closed, so the editor closes its end (12.4). |
| A shader's frame | `shaderFrame` | The preview | A shader's view's picture, opaque, over a checker, with its time; for the kind `blocks`, its blocks' pictures one under another, in the order of the ids that it names (13.9). |
| A shader's error | `shaderError` | The preview | Why a shader's view's graph does not build or compile, with the block that the error names; with no message, that it builds again. |
| Bounds           | `bounds` | The preview, and the game | The nodes' bounds and places, when they change (12.3); the game's as records of numbers in the block (12.6). |
| An answer        | `answer`, `shaderAnswer`, `blocksAnswer`, `buildAnswer` | The preview | What a question asked, or why its file does not load (12.5): a type's properties, a shader's values, the types of blocks, or a graph's built code with each line's block, else its error with the block that it names. |
| The tree         | `tree`   | The game | The running tree's nodes, when it changes (12.6).              |
| Values           | `values` | The game | The watched nodes' places and values (12.6).                   |
| Stats            | `stats`  | The game | The frames a second, and the time of update and draw (12.6).   |
| An error         | `error`  | Both runners    | Its message, file, line and stack, and what raised it; and `graph` and `block`, the file and the id of the graph's block that it names, by `graph.errorBlock` (13.1, 6.8). |
| Halted           | `halted` | The game        | The game stopped at its error, and keeps answering the link (12.6). |

- A change carries a node's own fields, its name, its place, its `z` and whether it is active, and values of its components that a node file holds as they are, such as a shape's `width` or its `points` that the Shape tool drags (13.3). The preview sets them on the view's nodes, so a drag draws at once; a component reads them where it uses them, as `onlr.shape`'s users do (10). For any other edit, and at a drag's release, the editor sends the file again, and the preview makes the views' nodes anew.
- A node file that does not load leaves its view empty, and its error names the view.

### 12.3 Views

- The preview only draws, and what it draws are views.
- A node view shows a view of an open node file. Other files, such as an image or a sound, are shown by the asset viewer (13.1) as the files they are; how the game draws them shows in the node view.
- The preview makes a view's nodes from its node file, and makes them again only when that file or a file that they come from, such as an instance's base, changes, or when the view shows another file. It then forgets the old nodes: the engine lets go of their components and of the files that they held, so a long session keeps only the views that show. LuaJIT's compiled code may still hold a value of the code that it compiled, such as one old node, until LuaJIT flushes it; that is bounded, and not the preview's, so the link's test of it flushes first (16). A file that does not load is read again only when a file changes, not when the view moves.
- The preview draws a view when the editor asks: after a change, or when the view moves, and 30 times a second while a chosen node has `updateEditor` (6.5). It runs no loop of frames otherwise, so it uses the processor only when something changed or moves.
- What is drawn is split by what it depends on:

  | Drawn by                    | What                                                                  | Because                                                       |
  | --------------------------- | --------------------------------------------------------------------- | ------------------------------------------------------------- |
  | The preview, in LÖVE    | Each component's `drawEditor` (6.5), its picture, and `drawMarks`, its own outlines. | It depends on the component, and its author writes LÖVE code. |
  | The panel, over the frame   | The grid, the outline of the chosen nodes, and their handles.        | It depends on the pointer and the tool, and is the same for every component. |

- The engine sends every node's `bounds` (6.3), in the node's own space, with the node's place in the world: when a node file loads, and when its nodes change, not with each frame. The panel places them in the view itself, so moving the view sends nothing, and a turned node's outline turns with it. The panel draws its part from them and finds the node under the pointer from them, so a click needs no answer from the player.
- After a `change` (12.2), such as each step of a drag, the preview sends only the bounds of the changed nodes and of the nodes under them, whose places moved with them, as `changed`, which the panel puts in place of what it had; the list of all of them, in the order of drawing, goes when a file loads, when a node's `z` changes the order, and when a component fails. So a drag of one node in a file of 5000 sends a few hundred bytes, where it sent a megabyte of Lua text that the preview took about 50 ms to make and write and the editor 16 ms to read, measured on 2026-12-05 with `samples/speed`. The running game sends those of the nodes in its view with each frame (12.6).
- A node without `bounds` covers no rectangle, such as one whose only component is a script. The panel draws a small marker at its place, so it can be seen and chosen.

### 12.4 Frames

- The engine draws a view into a canvas of the view's size, and reads the canvas back. Its pixels do not go through the link: the engine writes them into memory that it shares with the editor, a region for each view, which `runner/memory.lua` makes with LuaJIT's FFI and nothing of LÖVE, POSIX's `shm_open` and `mmap` on Linux and macOS, and a mapping of the system's paging file on Windows; both ends load that file, as `wire.lua` (12.2). The frame's message names the region, its size and the slot that the pixels lie in, and the editor opens the region at its first frame and hands the pixels to the graphics card from where they lie. So a frame is copied once on each side, from the canvas into the region and from the region to the graphics card, and the system copies none. A region holds a slot for each frame that may be on its way (below), at the frame's size, and is made half as large again as its frames need, rounded up to 64 KB, so a view that grows a little keeps it. It is made again only when the view's frames no longer fit, or need less than a quarter of it; the engine then sends `memoryGone`, and the editor closes its end. A region made for each new size cost both ends a map and an unmap at each step of a divider's drag, which the owner's profile of 2026-12-06 showed as the editor's largest Lua cost, `memory.lua:close`, 25 ms of each second; with the room, a step of a drag in the gallery costs the game 1.5 ms of CPU in place of 3.2, and the editor nothing of it. What a region holds past its frames costs the system no memory until it is written. On POSIX the editor takes the region's name away when it opens it, so a region whose two ends closed leaves nothing behind, and only a runner that ends between making a region and the editor's reading of its first frame leaves its name in `/dev/shm`. When the engine cannot make a region, or the editor cannot open one, which then sends `memory` with `ok = false`, the frames go through the link from then on, their pixels after the frame's message as they are.
- The engine sends a frame only when the editor has taken all but one of those on their way, so two at most are on their way, and a slow editor never fills the link or the memory. The editor says so with `shown` after it handed the frame to the graphics card, as its slot may be written again then, and the engine draws the next one while the editor shows this one. With both, a pan of `samples/speed` in the node view went from 50 to 70 frames a second, measured on 2026-12-06 with OpenECS's Release build, offscreen, the middle of three runs. The bounds that changed go after the frame, so the editor shows it before it reads them.
- The preview keeps a view's order of drawing (5), and each group's, from one draw to the next, and makes it again only when the order may have changed: when the view's nodes are made again, when a `change` sets a node's `z` or whether it is active, or a component's values, whose `loadEditor` may make a group, and after a chosen node's `updateEditor` ran, which may set a `z`. So a pan of a view of 5000 nodes does not sort them at each frame: the preview's draw of `samples/speed` went from 15 to 9 ms. Its nodes never run, so the engine's own marks of a changed order, which follow the running nodes, do not tell it.
- The preview draws only the nodes whose bounds are in the view, or less than 64 of the screen's pixels past its edges, for a shader of a group that reads the pixels beside its own (6.5). It keeps each node's bounds as a rectangle in the world, made when the node first draws, and drops a node's, and those of the nodes under it, when a `change` sets its fields or its values, and before its `updateEditor` runs, which may change what it draws or where. So a pan, which changes no node, works out none, and a drag works out the dragged nodes only; a node out of the view is passed over with four comparisons. In a copy of `samples/speed` whose nodes are spread over 3000 by 4000 pixels, of which a view of 1200 by 650 shows a sixteenth, a pan's or a drag's draw went from 10 to 2 to 3 ms; with every node in the view, as in `samples/speed` itself, the draw takes as long as before, about 10 ms. Each node's place in the world is worked out once a draw, with a number of the preview's draw that counts down, where the game's count up (8.2), so a view of the running game never takes a place from before the game moved its nodes.
- A frame names the place and the zoom that it was drawn from. The panel draws the frame, the grid, the outlines and the handles all from that place and zoom, not from where the view has moved to since. So the nodes stay on the grid, and the panel's drawing on the nodes, while the user moves the view and the next frame is on its way.
- A frame that goes through the link is bigger than what the system holds of a connection at once, so it arrives in parts; each part wakes the editor's watch of the link (12.2), which reads on, and the frame is shown once it has all come. The editor never waits for the rest.
- LÖVE holds a pixel as red, green, blue and alpha, and OpenECS-std's gpu textures as blue, green, red and alpha. The engine draws the view's canvas once more through a shader that swaps red and blue, then reads it back. So the graphics card does it, and the panel takes the pixels as they come.
- The engine clears a view's canvas to transparent, so the panel's grid shows behind the nodes (13.3). LÖVE's canvases hold colours multiplied by their alpha, as gpu's textures do, so the shader changes nothing else.

### 12.5 What the editor learns from LÖVE

- The editor never loads a script. To show a type's properties, it asks the preview, which loads the file as the game would and answers with the type's properties (6.2): their names, kinds, defaults and options, in their order. It answers with the types that the type needs too (6.6).
- When a Lua file of the project other than a node file changes on disk, such as a script or the manifest, the editor starts the preview again, which takes about a tenth of a second, and asks again. So nothing of the old code stays in it.
- The editor does not read a shader or build a graph either. It asks the preview for a shader's values (6.7), which the preview reads from a GLSL file's text or an ira-shader's properties, with the result of checking the shader as GLSL ES: so the inspector shows `onlr.shader`'s rows, and the console warns of a shader that a phone cannot run. It asks again when the file changes, or when the editor's copy of a graph does, and asks for each shader only when the inspector shows it. The answer holds the values with their notes, the error of a shader that does not compile, or of an ira-shader that cannot be built, with the block that it names, or the warning of one that fails as GLSL ES, which the inspector shows above the values' rows. It asks once for the types of blocks (6.8), when the preview says hello, which the graph panel's list offers, and asks for a graph's built code when the user copies it (13.9): the preview builds it from the editor's copy of the file, and answers with the code and each line's block, or with the error and the block that it names.
- When what the preview answered of the types may be old, as after a script changed, a rename in the files panel or a package copied in, which may change their names, the editor asks the preview for each type again, without starting it again when it runs. Until a type's new answer comes, the inspector and the rest of the editor use its last one, so a card keeps its rows and the inspector does not jump while the preview starts again, about a tenth of a second (`project.typeAnswered`). Only while the preview is down does such a card say that its kinds may be old. Found on 2026-12-04: each card showed its values without their kinds for a moment, which moved Add component by hundreds of pixels.
- While the preview is down, such as after an error in `main.lua`, the node view shows the error, and the inspector shows the values that the node file holds, without their kinds.

### 12.6 The running game

- While the game plays, the node hierarchy, the inspector and the node views show the running tree in place of a node file, from Play on, until the hierarchy's Node file or Stop. A change made there changes the running game only, and is gone at Stop. The panels mark that they show the running game: the node view's title is Running game.
- The editor asks the game for the tree. The engine sends each node's name, its children and its components' types, and sends the tree again when it changes, at most four times a second. It knows of a change by a number that the engine raises at each change of the tree, a node that joins, leaves, moves or is turned on or off, and a component that joins or leaves, and by each node's name, which is a field and raises nothing: so a tree that did not change costs a walk of its names, and is neither made nor written. A running node has no id of a file (9), so the engine gives each a number for the link.
- For the chosen nodes, the engine sends their places and their components' values ten times a second. A reference is sent as what it names: a file as its path, and a node or a component as the node's number.
- A value that the user changes is sent to the game, which sets it between two frames, as a script sets a field. A node's active and a component's enabled are set through their functions (7).
- The game stops at an error, as a LÖVE game does (8.1), and in place of Unity's Pause on Error, which a game's error cannot have, it keeps answering the link while LÖVE's handler shows the error: the node hierarchy's running tree and the inspector's values show the nodes as the error left them, and a value can still be read, until Stop. The Game bar says that the game stopped at an error. Nothing runs any more, so no frame updates or draws, and Pause, Step and a changed value do nothing a game would show. LÖVE 11.5's own handler is `love.errhand`, which the runner calls; a game that sets its own `love.errorhandler` in `main.lua` replaces the runner's, and the editor gets the error from its print alone.
- Twice a second, the game sends its frames a second, and the mean time that a frame spent in update and in draw, in milliseconds. The Game bar shows them while the game plays, so the user sees what makes a game slow. The engine's loop measures the times only when a runner runs it; the time of draw leaves out `love.graphics.present`, which waits for the screen. A game with its own `love.run` sends its frames a second alone.
- While the game plays, the node views show the running game with the node hierarchy and the inspector, as Unity's Scene view does in Play: Play turns all three to it, and the hierarchy's Node file turns them back. The game draws its running tree for each such view as the preview draws a node file (12.3): each node by its `drawEditor`, a group by its `drawTreeEditor`, from the view's place and zoom, into a canvas of the view's size, with all of LÖVE's drawing state saved before and restored after, so the game's own state stays as it set it. It draws only the nodes in the view, by the preview's rule (12.4), but works out each node's rectangle anew for each frame, as its nodes move at each frame. With each frame it sends the bounds of the nodes in the view, of the chosen nodes, and of the nodes above them, which the view needs to drag a node in its parent's place: each with its place, its rectangle, its errors, and its fields of place, which a drag starts from. A node out of the view goes at the next frame that shows it. The bounds go as numbers, not as text: each node is a record of 18 doubles in the message's block, which `runner/records.lua` writes and reads, as both ends load it: the node's number, its parent's, its place in the world, its bounds in its own space, its fields of place, and whether it has errors, which the message's text holds. The game writes the records straight into a buffer with LuaJIT's FFI, with no table for each node, and the editor turns each into the table that a node view reads, as the preview's text gives it. The first frame of a view sends them all; each next one only those that changed since, or that came into the view, and the numbers of all of them in the order of drawing only when that order changed, as when a node came or went; the editor puts the changed in place of what it had, and keeps those that the order names. So a game whose nodes stand still sends next to nothing: `samples/speed` with its nodes standing still went from 20 to 79 frames a second with a view open, its bounds from 518 KB a frame to none, measured the same way as 12.4. And a game whose nodes all move sends 703 KB of numbers a frame, which the editor reads in 3 ms, where 658 KB of text took it 20: `samples/speed` went from 18 to 92 frames a second with a view open, and the view from 18 to 28 of its 30, measured on 2026-12-06. The preview's bounds stay text, as it sends them all only when a file loads, and then the edited nodes' only (12.3). An editor that lacks a node that a message names, as after it cleared the view, asks for them all again with `fresh` in its `view` message. So a game whose nodes are spread past the view pays for what it shows: in a copy of `samples/speed` whose 5000 nodes are spread over 3000 by 4000 pixels, the game with a view open went from 12 to 69 frames a second, and with every node in the view, as in `samples/speed` itself, from 12 to 16, measured offscreen on 2026-12-06. It sends at most 30 frames a second, and a frame only while fewer than two are on their way (12.4), between two of its own frames, also while it is paused. The preview's views and the game's share one runner file, `runner/scene.lua`. A running node is known by its number (above), so a click in the view chooses the running node, which the node hierarchy and the inspector show, and a drag of the move, turn or scale tool sets the running nodes' places as it goes, as the inspector sets a value; nothing goes into the history, and Stop takes it back. The limits, as they are now:
  - One running node is chosen at a time, as in the node hierarchy.
  - The Shape tool's handles, the right-click menu, Pick, dropping files, and the eye and the lock do nothing in a view of the running game; the Shape tool's drag moves, as the move tool does.
  - A view of the running game costs the game a second drawing of the nodes in the view, the bounds of each node, and a read of its pixels, in each of its frames that sends one. With 5000 nodes in the view that all move, as in `samples/speed`, every node's bounds change at each frame, so each frame sends all of their records, which the editor reads in about 3 ms; the game drew 92 frames a second, from 150 without the view.
  - After the game stopped at an error, the view shows its last frame, and draws no more.
- The engine sends none of the tree and the values unless the editor asks, and an exported game holds none of it (8.1).
- A game that sets its own `love.run` does not run the engine's loop (8.1). The game then reads the link when the game's frame ends, and Pause and Step do nothing.

## 13. The editor

### 13.1 Plugins and panels

- The editor is an OpenECS tool: a preset and plugins, in Lua unless a part needs C. The user never sees or writes them.
- It builds on OpenECS's standard plugins (OpenECS-std DESIGN): process starts the runners, net carries the link, fs watches the project, compress and hash serve export, web downloads LÖVE, and ui and draw make the panels.
- Every panel is a panel type that a plugin registers (OpenECS DESIGN 4), and the preset only places them. No panel is built into the editor, so the user opens, moves and groups them as in any OpenECS tool.
- The preset places the asset viewer under the inspector, in the same column, so a file that a click chooses shows beside its details (13.7).
- A panel that needs nothing of ONLR, such as the files panel, the asset viewer, the console and the Git panel, is a standard plugin that knows nothing of ONLR and serves any OpenECS tool: OpenECS-std's `files`, `viewer`, `console` and `git` (OpenECS-std DESIGN 29, 30, 31 and 35).
- Such a plugin is told what ONLR needs through its functions. The files panel takes handlers: what a click shows, how a file opens, which files it makes, what a rename and a delete do, and what the question before a delete adds. It drags a file as a list of paths, as another application's files come. The console takes lines, each with its source (12.1), and the folder that their files are in. The Git panel takes the project's folder, and handlers that name the unsaved files and save them (13.12).
- A panel of ONLR's own, such as the inspector or the node hierarchy, is built from generic parts, such as ui's elements. A part that it needs and that knows nothing of ONLR is added to the standard plugin that it belongs to, not written inside ONLR, and not worked around.
- The same thing looks and works the same in every panel, as ui gives it to every plugin (OpenECS-std DESIGN 5): a group of rows is ui's `ui.section`, a box whose heading folds it, whose fold ui keeps in the panel's state; a row of a name and its control is `ui.property`, whose name takes two fifths of the row, so every control starts at one place, and whose fields fill the rest, the text of each at its left, a number's with its unit, such as `px` or `°`; a reset is ui's icon `reset`, after the control, taking its room from it; a line that tells something, done, a warning or an error, is `ui.notice`; and a choice among many, such as a type or a scope, is a core menu with a submenu for each folder. A panel has no title of its own, as its tab names it, and its view has ui's padding of 8. Agreed with the owner on 2026-12-05; the fixed share, the text at the left and the reset's icon chosen by the owner on 2026-12-06, after seeing names of one width push the controls of each card to its own place.
- The panels follow ui's rules for panels alike (OpenECS-std DESIGN 5). Beside them: there is one inspector, which shows what is chosen by its kind, a node's components, a tileset's settings or another file's details, and no part of the editor has an inspector of its own; a component hides the fields that its other values make unused, such as `onlr.paint`'s `lineWidth` while it fills, as the component declares, not as a case of the inspector's; and a closed panel can be opened again from a menu, without resetting the layout.
- What ui does not give, since it knows nothing of a project, ONLR composes from ui's elements in `fields.lua`, not in ui: a reference to a file of the project (13.4), `fields.reference`, with its target's menu, `fields.pickButton`, and a panel's empty state, `fields.empty`, a dimmed sentence at its top that says what to do, with a button where one does it, such as No node is chosen. The lock of a property is the inspector's (13.4).

ONLR's own panels and functions are one plugin, `onlr`, whose names all start with `onlr.`, such as `onlr.play` and the panel type `onlr.view`. It has a file for each part:

| In `plugins/onlr/`                      | Holds                                                                                         |
| --------------------------------------- | --------------------------------------------------------------------------------------------- |
| `init.lua`                              | Loads the parts, and registers the functions that they give as the plugin's.                  |
| `project.lua`, `format.lua`, `resolve.lua` | The open project: its manifest, its node files, the chosen nodes, the chosen tool, and the records it gives to the project's history (13.6). It reads and writes the files, and watches the folder. `format.lua` reads a file with the engine's `data.lua`, and `resolve.lua` makes a file's tree with the engine's `instances.lua` (9), both loaded from ONLR's own engine in `packages/onlr/`, beside the plugin, not from the project's copy. |
| `nodeview.lua`, `runners.lua`, `link.lua`, `hints.lua` | The node view, the runners and the link, and the functions Play, Play this node, Pause, Step and Stop. |
| `menus.lua` | The title bar's menus File, Edit and Game, and its search box, which the plugin registers (13.2). |
| `panels.lua`, `hierarchy.lua`, `inspector.lua`, `tools.lua`, `settings.lua`, `search.lua`, `shared.lua`, `fields.lua` | The other panels of ONLR's own: the node hierarchy, the inspector, the bars Transform, Game, Overlays and Action, the project settings and the search. `fields.lua` holds ONLR's own elements, made of ui's, that these panels share (below). The History panel is OpenECS-std's (13.6). |
| `graph.lua`                             | The graph panel (13.9).                                                                       |
| `startpanel.lua`, `packagepanel.lua` | The Start panel, which makes and opens projects while none is open (13.2), and the Packages panel (13.11). |
| `tile.lua`, `tilepanels.lua`, `palette.lua` | The tile tools (13.10): their state, the stamp and the edits of grids and tilesets; the Tiles and Tileset bars, the functions of their keys and the tileset's inspector; and the palette. The node view paints with them (`nodeview.lua`). |
| `tileimport.lua` | Import (13.10): a map of Tiled's read, and made a node file of grids and tilesets. |
| `export.lua`, `exe.lua`, `runtimes.lua` | Export (14), the Windows executable's icon and details (14.2), and LÖVE's runtimes (15).      |
| `runner/`                               | The runner's files (12.1), which the editor names to LÖVE and never loads itself.              |

- The parts call each other's functions as Lua functions, and other plugins call them as `onlr.*`.
- Each panel type is a class, as OpenECS's Lua panels are (OpenECS DESIGN 1.1), such as the node hierarchy's `Hierarchy`, the inspector's `Inspector` and the node view's `View`: its panels' states are objects of it, whose methods draw them and take their events.
- The panels built with ui are `ui.panelType`'s (OpenECS-std DESIGN 5): their `view` gives the elements, and ui draws them, on the GPU where there is one, as its setting `ui.gpu` is on by default, gives them the events first and forgets the panel when it closes; a type's own `event` gets only the events that no element took, such as the node hierarchy's F2 and Ctrl+A, or a drop on the inspector outside its elements. The node view draws its own GPU surface, so it registers its functions itself. The graph panel registers its own too, with ui's `ui.show` and `ui.event`, as `ui.panelType` does, so it reads whether Alt is held at a drop before ui gives the drop to the board (13.9).

- The project's data lives in `project.lua`, not in a panel (OpenECS DESIGN 10). Panels show it, change it through its functions, and hear of changes through its events.
- Every panel can be open many times. What belongs to the project is one, in `project.lua`: its files, the chosen nodes, the chosen tool, snapping and the history. So two node views of one file show the same nodes, two inspectors show the same chosen nodes, and a change made in one panel shows in every other at once.
- The tools are four panel types, each a `bar` of ui's styles (OpenECS-std DESIGN 5), in one row that wraps, so a narrow panel takes the rest to a second line and every control stays visible. The Action bar's count of changes takes what room is left on its first line, and a narrow bar cuts it with an ellipsis; its tooltip shows it whole. The tools and the game's functions are OpenECS-std's icons, each named with its key by its tooltip, so Transform, Game and Overlays each fit one line of their row in the window of 1920 by 1080 that the preset opens, `ecs.windowWidth` and `ecs.windowHeight`, the screen that the layout is made for, as the owner chose on 2026-12-04; a narrower window wraps them, and a row dragged taller shows a bar's two lines:

  | Panel type       | Title     | Holds                                                                                   | The preset puts it      |
  | ---------------- | --------- | --------------------------------------------------------------------------------------- | ----------------------- |
  | `onlr.transform` | Transform | The tool, the pivot, and Snap with the chosen tool's step (13.3).                       | Over the node view, at the left, where its tools act. |
  | `onlr.game`      | Game      | Play, Play this node, Pause, Step and Stop; the size of Play's window, a dropdown whose tooltip names it Window, with Turn and Touch, icons lit while on; and while a game plays, its state and its frames a second. | Over the node view, beside Transform; in the Script workspace, under its node view (13.9). |
  | `onlr.overlays`  | Overlays  | An icon for each overlay of the node view that had the focus last, lit while it shows (13.3). | Over the node view, at the Game bar's right, 236 wide, as the owner chose on 2026-12-04. |
  | `onlr.action`    | Action    | Undo, Redo and Save, with the history's count, such as 3 of 5 changes, not saved.       | At the top of the right column, over the inspector, in each workspace. |

- Workspaces are kinds of editing, as Blender's are: the preset holds Scene, Script, Shader and Tile, in that order, so the title bar's workspaces' menu and Alt+W, then 1 to 4, show them (OpenECS DESIGN 6.10). A file opens in the workspace of its kind: a node in Scene, an ira-script in Script, an ira-shader in Shader (13.9), a tileset in Tile (13.10). Every workspace has the Action bar, as the history and Save act on the whole project. Play does not switch workspaces: the game plays in the node view, where it is edited.
- A tool that comes later adds its own workspace when it comes, never before, so the menu holds only what can be used, and room is left for the user's own (OpenECS allows 10): an animation's, with a timeline; a user interface's, with the node view framed to the screens' sizes; a sound's; and one for a running game, with the game large, its tree and watched values, which the user chooses, as Play stays where it is.
- The preset's Scene workspace, as the owner drew it for a window of 2000 by 1054: a left column of 290 holds the node hierarchy over two thirds of the height; beside it, Transform, Game and Overlays share a row of 40 pixels over the node view; under both, across them, the files panel and the console are tabs, the files first; a right column of 440 holds the Action bar of 40 pixels at its top, as the owner asked on 2026-12-03 so that it is in the same place in every workspace, the inspector and OpenECS-std's History panel as tabs under it over two thirds of the rest, and the asset viewer under them. The three columns are shares of the window in those proportions, 290, 1270 and 440, not fixed sizes, so a narrower window gives the side columns less too: at the preset's 1920 by 1080 they are about 280 and 420, and Transform and Game, which share their row 9 to 11 by what they hold, each fit one line beside Overlays.

- A control's tooltip names its keys with ui's `keys`, after its text, dimmed. Play, Play this node, Pause, Step and Stop are on F5, F6, F7, F8 and Shift+F5, and Save on Ctrl+S, for the whole editor, which the plugin binds with no scope, below the preset's and the user's keys (OpenECS DESIGN 7.8), as the title bar's menus and the bars act anywhere: in the files panel, the console, the viewer and export too. OpenECS-std's history binds Ctrl+Z, Ctrl+Y and Ctrl+Shift+Z for every tool, and they act on the project's history in every panel too (13.6); the tools' keys work in the node view and in the Transform bar.
- What belongs to one panel is its own state (OpenECS DESIGN 4): where a node view looks from and its zoom, which nodes a node hierarchy has open, and which components an inspector has folded.
- The asset viewer shows a file of the project as what it is, with the standard loaders: an image with image, a sound with audio and mixer, and a text with syntax. It shows no video, since OpenECS-std's video does not read LÖVE's Ogg Theora.
- The console is a log whose lines may name a file and a line, which a click opens in the user's code editor. Opening a file at a line in the user's code editor runs a command that is a setting, `console.editor`. The console first checks that the command's program is there, as a path or in the folders of `PATH`. When it is not, or does not start, the system opens the file with the program that it has for such files, and the console warns once.
- An error of the game shows as one entry, with its stack. It names the component that raised it and the component's node, which the engine knows, as it notes the component whose function it calls. When a node file wrote the node, the name is a link, and a click opens the file and chooses the node. A hint follows, when the error is one that the editor knows: what such an error often means in a game, in plain words, and what to try. The hints are a list of patterns in `hints.lua`, matched against the error's text, and know Lua's errors, LÖVE's and the engine's.
- `project.lua` tells of changes with events, such as `onlr.chosen`: a project opened or closed, files changed, saved or renamed, the chosen nodes, the tool, the types, and a file that changed on disk. Its functions and events are documented in its code.
- A change costs what its files hold, not what the project holds. The changed event names the files, and only they are written again: each file keeps its text, as the editor writes it now, made once at each change. The trees of nodes are kept until a file that they are made of changes, so only those are made again; an edit of nodes' places, turns, scales or z changes the file's own tree in place, and it is not made again, since nothing else in a tree holds those fields, though a change of a name or of active makes it again, as the lists keep their rows while the tree is the same; the preview is sent only the changed node files, with those texts, in the message's block; the list of node files is kept until the folder's watch sees one come or go; and the search makes its index again only when a search with a query shows.
- Each panel type draws its panels again only at the events that change what they show, which it names in OpenECS's `redrawOn` (OpenECS DESIGN 4.3), so the plugin keeps no list of panels for it. What the running game sends is an event for each kind, `onlr.runningTree`, `onlr.runningStats` for the frames a second and `onlr.runningValues` for the watched nodes' values, so the values, ten times a second, draw the inspector again, and not the node hierarchy or the bars. `onlr.shown` says that what the node hierarchy and the inspector show changed: the running game or the node file, the chosen running node, or the file chosen in the files panel; `onlr.exported`, what the Export panel says. A setting's event, `onlr.settings`, draws every panel that shows any setting, since settings change only when the user changes one. A panel in a hidden tab draws when it is next shown. The node view draws again at the tool and the settings this way, and at other events only the views of their file.
- The editor's speed, measured on 2026-12-06 with OpenECS's Release build, offscreen, on the gallery, as the measure skill says: a click that chooses a node, which draws the node hierarchy, the inspector, the Action bar and the node view again, takes about 13 ms, and a step of a divider's drag beside the node view 10 to 15 ms offscreen, mostly the offscreen present, of which the preview's LÖVE takes about 1.5 ms of CPU. Two changes took the click from 25 ms: LuaJIT keeps the traces of every plugin of the tool, so it no longer throws them away every few clicks and compiles them again (OpenECS DESIGN 9.6), and the files panel does not draw again when the editor reveals the file that it shows already, at each choice (OpenECS-std DESIGN 29). On one core, as a weak computer has, the first change alone took the click from 20 to 13 ms. The limits, as they are now: ui's Lua is about a quarter of a frame, a show of the node hierarchy's eight rows takes 0.5 to 1 ms and the inspector's of a sprite about 1.6 ms, and LuaJIT makes it no faster, as ui's closures stop its traces (OpenECS TODO, the hot standard plugins in C); the rest of a frame offscreen is OpenECS's present and its copies of the GPU panels, offscreen's own path: on the owner's computer, in a window, the profiler showed present at 0.06 ms and frames of 1.05 ms on average while a divider was dragged, as only popups fall back to copies there. A step of a divider's drag also made the preview's shared memory again, until it was kept while frames fit (12.4).
- A long list builds only the rows in view (OpenECS-std DESIGN 5): the search's results with ui's `ui.range`, the History panel as OpenECS-std builds it, and the node hierarchy's tree by itself, as every tree of ui does. So a file of thousands of nodes, or a long history, costs a panel what it shows.

### 13.2 Projects

- ONLR's preset gives OpenECS an `open` function (OpenECS DESIGN 13.6), so a project's folder named on the command line opens.
- The title bar's menus are the tool's menu (OpenECS DESIGN 6.8, 6.11), and hold what concerns the whole project, as Unity's do. The preset names them in its `menus`, File, Edit, Game, Panel and Window, and the plugin registers its entries into them in `menus.lua`, by group and order (OpenECS DESIGN 4.7): File has New project, which closes the open project, after asking about unsaved work, and shows the Start panel's form (below), Open project, which asks for a folder, each dialog starting in the folder that holds the open project, or the one opened last, Open recent, a submenu of the projects opened last, by their folders' names, with the folder above when two share a name, as it is when the menu opens, Save, and the core's Quit; Edit has OpenECS-std's Undo and Redo, which name the change they undo, then Copy, Paste, Duplicate and Delete, then Select all and Select children, then Search, which opens the search's palette (13.8), each with a short label in sentence case, since an entry without one shows its function's description; Game has Play, Play this node, Pause, Step and Stop, then Restart LÖVE link; Panel is the core's (OpenECS DESIGN 6.8): a submenu for each plugin, by its name, of its panel types by their titles, so `onlr` holds Node view, Node hierarchy, Inspector, Transform, Game, Overlays, Action, Preview, Search, Project settings and Export, and OpenECS-std's plugins their own, such as Files, Console, Viewer and History; Window holds OpenECS's entries for the layout, then one entry that puts ONLR in the system's application menu, Add to launcher, or takes it out, Remove from launcher, as it is there or not (OpenECS DESIGN 13.9). An entry of Panel runs its type's `open` function, and each of ONLR's types names one, such as `onlr.showInspector`: it acts in the shown workspace, giving the focus to the open panel of its type there, which OpenECS's `ecs.layout.findByType` finds and its `panel.workspace` places (OpenECS DESIGN 8.4), or opening one there as a tab beside the workspace's inspector, or beside the focused panel when it has none, and leaves a panel of another workspace where it is, as the owner asked on 2026-12-03. A type without one, as OpenECS-std's, gets the core's: the focus to its open panel, or a new one where the core puts it. The preset's layout holds neither Project settings nor Export, and the editor that starts with no project opens the Project settings panel, for its list of the projects opened last. The title bar's one button of ONLR's is the search's box at its right (13.8): Play, Pause and Step are in the Game bar (13.1). The editor sets the settings `onlr.playing` and `onlr.paused` for the run only, and the Game menu's Play and Pause read them, so they show on while a game plays and while it is paused. The history is in the Action bar, Pause and Step in the Game bar, and all are on keys, and export in its panel.
- The Project settings panel shows the manifest's fields (3.2) as `ui.property` rows in folding sections: Game, its name, id and version; Nodes, Start node and Top node, each a reference to a node file (13.4), whose target lists the node files of `nodes/` by folder, Start node without None, as a game needs one; Window, its size, title, icon and the rest, the icon a reference to an image, which copies an image from outside the project in first, after asking, as the inspector's fields do (13.4), and a notice of whether the top node's screen scales the game to the window, with a button that adds one where it does not; Phone, Phone faces, a dropdown of Landscape, Portrait and Follow the phone, which sets the manifest's `orientation` (14.3), and Microphone, a switch, LÖVE's `t.audio.mic`, the manifest's `audio.mic` (14.3); Graphics, the default filter; Logic; and Editor, the editor's own settings of the project, kept in `.onlr/editor.lua`: Snap, the grid's size in px and its X and Y multipliers, the turn's step in degrees and the scale's step (13.3). They are not the game's, and no export holds them. A value that differs from its default shows its name in the accent and a reset, as the inspector's do (13.4): the reset takes the field out of the manifest, so the default holds again, LÖVE's 800 by 600 for the window, no top node, no icon, Landscape, the linear filter, a fixed rate of 50, and the switches off; the editor's settings go back to their defaults. The name, the id, the version and the start node have none, as a game needs them. The window's icon shows in the Windows build's executable too (14.2), and the Android build's icons (14.3). A manifest that does not load shows as an error notice. Making and opening a project are the menu File's alone, not the panel's. Agreed with the owner on 2026-12-05; the fixed share, the text at the left and the reset's icon chosen by the owner on 2026-12-06, after seeing names of one width push the controls of each card to its own place.
- ONLR's preset turns on OpenECS's `ecs.keepSession` (OpenECS DESIGN 13.4), so the editor starts as it was closed: with its project, which the session names, its panels where the user put them, the files each node view shows, and the locks. A project named on the command line opens in place of the kept one. The menus, the keys and the settings are the preset's at every start, so a new version of ONLR's preset brings its new menus to a kept session (OpenECS DESIGN 13.4). A new version of the editor starts its layout from the preset, and asks once whether to keep the user's settings of ONLR, as OpenECS does for every tool (OpenECS DESIGN 13.4); so the preset's `version` changes with each release of ONLR whose layout changes. A kept layout of the same version, the editor's last session and each project's, takes the panels and workspaces that the preset added since it was saved, each beside its neighbour in the preset, as the owner chose on 2026-12-05 (OpenECS DESIGN 13.5): so a new bar, such as Overlays, shows in a layout that the user arranged, and a panel that the user closed stays closed.
- The editor holds one project at a time. Opening another closes the one that is open, after asking about unsaved work.
- Each project keeps its own session in `.onlr/session.lua`, as Godot and Unity keep theirs in the project: its layout, the files each node view shows, the open graphs and what the panels remember of it. Opening another project first writes the session of the one that is open there, while it is still open, so the session names it. Then a project that has a session opens in it: the editor starts again from that session, with OpenECS's `ecs.session.open` (OpenECS DESIGN 13.5), which takes about a second, as Godot's does, and the session opens its project. A project without a session opens in the layout that is shown, and gets its session when the user leaves it for another; so does a project whose session does not open, as in a test, which cannot start again, which the log says. The editor's own last session, which OpenECS writes when it quits, names the project that was open, and opens it again in that layout; quitting does not write the project's own session, but the next start shows that layout again, and leaving the project writes it then. The limits: a project's session of an older version of ONLR opens as it was saved, with the preset's menus, keys and settings and the panels that the preset added since, as any session does; the version mark is checked only for the editor's own last session.
- A fresh run of OpenECS, `--fresh`, runs as on a new computer and keeps nothing (OpenECS DESIGN 13.6): ONLR asks `ecs.app.isFresh()`, and then neither opens a project's `.onlr/session.lua` nor writes it, so the run starts in the preset's layout and leaves the project's session as it was. The project's `.onlr/editor.lua`, its editor settings, is used as usual.
- The projects opened last, up to eight, newest first, are ONLR's own, not a project's: `recent.lua` in ONLR's data folder (OpenECS DESIGN 16), which every version shares. So a restart in a project's session keeps them. The Start panel and Open recent show only those whose folder still holds its manifest.
- When the open project's folder is gone, moved or deleted outside the editor, the editor writes nothing more into it, which would make its folders again, or fail where the folder above cannot be written, and closes the project, with one warning in the console that names the folder, and says when changes that were not saved are lost.
- The Start panel (`startpanel.lua`) shows while no project is open, where the node view is, as the owner chose on 2026-12-09: a panel as any other, not a window of its own, which goes when a project opens. It holds New project, a form, then Open, with Open project… and the projects opened last, each a button that opens it. The form: the game's name; its location, the folder that the project's folder goes in, which the project opened last's folder fills first, and Choose folder…; the project's folder that they make, the name in small letters with dashes, such as `new-game-2/`, which must be empty; the window's width and height, 1280 by 720 at first, which fits every screen; and the packages of ONLR's, in a wrapping layout by kind (LÖVE's built-in packages, third-party packages, and any of the project's own), with only LÖVE's built-in packages (`audio`, `particles` and `physics`) ticked at first, with All and None, and a notice that each adds to the exported game, so a game adds only what it uses. Create makes the project and opens it. While no project is open, the Project settings panel says so. An empty project only, with no templates, as the owner chose.
- A new project holds the files that section 3.1 says the editor writes, the engine in `packages/onlr/`, the packages that the form ticked, empty `components/`, `shared/`, `ira-scripts/` and `ira-shaders/` folders, and `nodes/start.lua`, an empty node. Its manifest names that file as the start node, the form's name as the game's `name`, and as its `id` in small letters and digits, the form's window, and the `nearest` default filter (3.2), which Project settings changes.

### 13.3 The node view

- Many node files can be open at once, each in a node view of its own. One preview draws them all, since each is a view (12.3). Play this node and the panels follow the node view that has the focus.
- The Script workspace's node view has a dropdown in a bar at its top, which chooses what it shows: Follow Scene or a node file of its own (13.9). The preset gives it the state `follow`, and the view keeps its choice in the session. A choice of another file frames its nodes when they come from the preview, as F does (13.3), so a node file whose nodes are far from where the view looked shows at once; the owner found it unframed on 2026-12-03. A file that opens from the files panel, the search or a link opens in a node view without the dropdown, so the Scene's views stay where files open, and that view's workspace shows, the Scene's (13.1): a node file opened while the Script workspace shows, whose view follows its dropdown, shows in the Scene, as Unity opens a scene in its Scene view, and the Script workspace stays as it was. When no view without the dropdown is open, one opens in the workspace named Scene. Decided with the owner on 2026-12-04; before, such a file opened in a tab of the Scene that did not show.
- The node view has four tools: move, turn, scale and Shape, chosen by W, E, R and T, as Unity's keys are, T being Unity's Rect Tool. The first three draw one gizmo for all the chosen nodes, and a drag on the gizmo or on a chosen node changes the places of them all. The node view draws them over the frame (12.3). The tools are the Transform bar (13.1), and every node view follows the tool chosen there. The tile tools, which paint the chosen grid, are tools of the node view too, chosen by B and I, and while one is chosen E, R and F are its own (13.10).
- The chosen nodes turn and scale by one amount, around a pivot that the Transform bar chooses, as Unity's Pivot and Center do:

  | Pivot      | Each node turns and scales around                                                                   | The gizmo is at                         |
  | ---------- | --------------------------------------------------------------------------------------------------- | --------------------------------------- |
  | Own place  | Its own place, so it stays where it is.                                                              | The place of the node chosen last.      |
  | Own middle | The middle of its own bounds (12.3), so a node whose place is a corner turns about its middle. The default. | The middle of the last chosen one's bounds. |
  | Selection  | The middle of the rectangle in the world that holds every chosen node's bounds, so they move as one. | That middle.                            |

  The amount is how far the pointer turns around the gizmo, or how much nearer or farther it goes, so every node turns and scales by the same. A node without bounds counts as its place. The pivot is a setting of the project, `pivot`, `own`, `bounds` or `selection`, kept with snapping, and the functions `onlr.pivotOwn`, `onlr.pivotBounds` and `onlr.pivotSelection` choose it. With Selection, a turn or a scale goes around the middle where it started, and the gizmo stays there while it goes, though the rectangle around the turned bounds changes. After it, the middle is kept while the chosen nodes stay as the turn left them, so turning in several drags goes around one point, as one drag would. A change of the choice, a move, an edit in the inspector or an undo measures the middle again.
- A click chooses the node that draws last under the pointer, and another click at the same place chooses the one under it. A click on empty space clears the choice, with every tool, as the owner chose on 2026-12-04. Shift adds to the choice, and a drag from empty space chooses every node whose middle is in the rectangle.
- The move tool's gizmo is two arrows, along the world's x in red and its y in green, which points down, as y grows down in LÖVE. A drag that starts on an arrow moves the chosen nodes along its axis alone, as Unity's arrows do, and only that axis snaps: that arrow lights, and a line of its colour crosses the view through the gizmo, as Blender's does. A square between the arrows moves them on both axes. Shift held during a move that started on the square or on a node keeps it to the world's axis that the pointer went farther along from the press, as Unity's and Godot's do, as the owner chose on 2026-12-04 over Blender's X and Y keys: that arrow lights, its line crosses the view, and only that axis snaps. The axis stays while Shift is held, whatever way the pointer goes after, as Blender's does (the owner's report of 2026-12-05); letting Shift go frees the move, and pressing it again chooses anew. Shift may be held from the press on a chosen node, which then drags it so; on a node that is not chosen, or on empty space, a Shift drag adds a rectangle to the choice. The arrows and the square are above the nodes, so they take the press before a node under them, such as a camera's big frame.
- A drag that starts on a node, or on the gizmo, drags the chosen nodes with the tool: move by the pointer's way, turn by its angle around the gizmo, and scale by its distance from it. The turn tool's gizmo is a ring with a line along the leading node's x; a press within 16 pixels of it starts a drag, also beside the nodes. The scale tool's gizmo is a square, which scales both axes, and two grips, lines with a box at their ends along the leading node's own x in red and its own y in green, as Unity's are. A drag on a grip scales that axis alone, by how far the pointer goes along the grip from the gizmo: each chosen node's own Scale X or Scale Y changes by that amount, and its place moves along the grip from its pivot. A press within 12 pixels of the square, or on a grip, starts a drag, above the nodes, as the move tool's arrows do. With chosen nodes turned apart, a grip follows the leading node, and scales the others along their own axes, which may not be along it. The preview draws each step (12.2), and the release is one change of the history.
- The Shape tool sizes and shapes the one chosen node with handles, small squares above the nodes, as Unity's Rect Tool and Edit Collider do; it took the place of a Rectangle tool on 2026-12-01, whose uses were near:
  - `onlr.shape`'s rectangle has one at each corner and at each edge's middle. A drag of one moves that edge, or those two, while the edges across stay: the right edge changes `width`, and the left edge `width` and `origin`, so the node's place stays where it is in the shape. An edge stops just before the one across from it. The shape's size is a property, as a sliced sprite's or an interface's rectangle is in Unity, so what it holds, such as a physics fixture made from the shape (11.4), takes the new size, and the node's children are not stretched.
  - Its circle has one on its edge, to the right of its middle, whose drag sets `radius`.
  - A node without `onlr.shape` has handles at its bounds' corners and edges' middles (12.3), and a drag changes its Scale X and Scale Y, and its place, so the edges across stay where they are. So a sprite, a text and every component of a package scale as one, with the node's children. The release is one change of the history, Size.
  - Each property that its type marks with `handles` (6.2) has one at its point, or at each of a list's points, as a polygon's corners, a line's points and a script's patrol path have, drawn over the bounds' handles. A list's points are joined by a thin line in their order. A double click adds a point: between the two neighbouring points whose line is under the pointer, or after the last, which closes a polygon between its last corner and its first. Delete removes the point clicked last.
  - A handle is placed in its node's space, so it follows the node's place, angle and scale. A point and an edge snap to the grid in that space, and a radius in the grid's steps. The preview draws each step (12.2), and the release is one change of the history.
  - A drag inside the node moves the chosen nodes, as the move tool does. A click chooses as with the other tools, so a click on empty space clears the choice; with this tool the choice clears once half a second, SDL's double click time, passes without a second press, so a double click beside the shape adds a point there and keeps the choice.
  - The limits, as they are now: with more than one node chosen, the tool shows no handles, where Unity's Rect Tool sizes the rectangle around all of them; Shift does not keep the node's proportions; a circle without `onlr.shape`, as a sprite's, is scaled, so it may draw as an ellipse, and a text is scaled too, not given a `width` to wrap at; a node without bounds, such as an empty one, has no handles but its points.
- The wheel zooms around the pointer. A drag with the middle button, or with Alt, moves the view. F fits the view to the chosen nodes, or to every node when none is chosen, as Unity's F does; F in the node hierarchy fits the view of the file that the hierarchy shows, and so do a double click on a node there and Return (13.4). The view glides there in a quarter of a second, easing out, so the user sees where the nodes lie from where the view was: its middle moves in a straight line and its zoom by the same factor at each step. A press, a drag or the wheel in the view stops the glide where it is.
- The overlays, as Blender's, decided with the owner on 2026-12-04: what a node view shows over its nodes, or of them, which the Overlays bar turns (13.1), an icon for each, lit in the theme's accent while it shows and dimmed while it does not, whose tooltip names it and says which. Each node view keeps its own in the session, all shown at first, and the bar acts on the node view that had the focus last, so the Script workspace's small view can leave out the grid while the Scene's shows it; the bar shows that view's as the focus moves (`onlr.overlays`).
  | Overlay  | Icon      | Leaves out, when off |
  | -------- | --------- | -------------------- |
  | Grid     | `grid`    | The grid's lines. Snapping keeps to the grid still (Transform bar). |
  | Frame    | `window`  | The window's frame and its name, or the game's screen. |
  | Gizmos   | `axes`    | The tool's gizmo and handles, and the chosen nodes' outlines and markers; a drag on them still works, and a node that failed keeps its red outline. |
  | Marks    | `target`  | The components' `drawMarks`, such as a camera's frame or a light's reach (6.5), which the preview does not call. |
  | Shaders  | `sparkle` | The groups' `drawTreeEditor`, such as `onlr.shader`'s, whose nodes draw as if there were no group (6.5). |
  | Motion   | `motion`  | The chosen nodes' `updateEditor`, so animations, particles and moving shaders stand still (6.5). |

  The first three are the panel's own drawing; the editor gives the last three to the preview with the view (12.3), and to the running game for a view of it (12.6), which leaves out the marks and the shaders there too, while the game moves as it plays. The functions `onlr.toggleOverlay(id)` and `onlr.showOverlays` turn one and show the bar. The icons are OpenECS-std's `ui.icon`, which got `grid`, `window`, `axes`, `target`, `sparkle` and `motion` for them. The Scene workspace holds the bar; the Script workspace's view keeps its own overlays, which the bar turns when the Panel menu shows it there.
- The eye and the lock, as Unity's: each row of the node hierarchy ends with an eye and a lock, which a click turns for that node alone, and chooses nothing (OpenECS-std's tree marks, drawn as its icons: a closed eye for a hidden node and a shut lock for a locked one, in the accent colour, and an open eye and lock, dimmed, otherwise); H hides the chosen nodes in the node view, and L locks them there, and the keys again take the marks off; with many chosen, a key marks them all unless each has the mark already. A hidden node draws nothing in the view, nor its outline, and the nodes under it are hidden too; a locked node, and those under it, draw as always. Neither is chosen by a click or a rectangle in the view, so a background can be left alone while the user works on what is in front of it; the node hierarchy still chooses them. The marks are the editor's, not the game's: they are settings of the project, kept in `.onlr/editor.lua` by the node file and the node's path, as the inspector's locks of values are (13.4), so a node file stays as it was, and the game runs and exports every node. The limits, as they are now:
  - A node file renamed in the editor, or a node moved to another parent, loses its marks, which name the old path. A deleted node's mark stays in the settings, and names nothing.
- A right click opens a menu, as in the node hierarchy: on a node, which it chooses when it is not chosen, Duplicate, Delete, Copy, Paste, Frame Chosen, Hide in the View and Lock in the View; in empty space, Add Node Here, at the pointer, Paste and Frame All.
- Snapping is one toggle for every tool, Snap on the Transform bar, a magnet's icon lit in the accent while it is on and dimmed while off, as the Overlays bar's are, as the owner chose on 2026-12-05, and Ctrl held in a drag flips it, as in Unity. Its tooltip says whether it is on. ONLR's icons, the magnet, Turn's phone and Touch's fingertip, are grids of characters in `plugins/onlr/icons.lua`, each cell covered or empty, which OpenECS-std's ui draws as its own, sharp and in one colour, at a whole multiple of the grid, as the owner chose on 2026-12-05, named after the plugin, such as `onlr.snap` (OpenECS-std DESIGN 5). Beside it, one number holds the chosen tool's step, so the user changes the step of what they are doing: the grid's size for Move and Shape, the angle for Turn and the scale's step for Scale. While Snap is off, the number and its unit are dimmed and take no typing, OpenECS-std ui's `disabled`, as the owner chose on 2026-12-04; the project settings' fields of the steps stay open. With Snap on:
- ONLR's own icons, Snap's magnet, Turn's phone and Touch's fingertip, are SVG on a square of 16, as OpenECS-std's ui's own are (OpenECS-std DESIGN 5), in `plugins/onlr/icons.lua`, named after the plugin, such as `onlr.snap`: ui draws them smooth at the whole pixels of their square, so they grow with the text at a scale of 1.25 or 1.5 and stay sharp along their straight lines at 1 and 2. Chosen by the owner on 2026-12-06, over grids, which stayed 16 pixels at those scales.
  - Move keeps each node's place on the grid, and Shape its points and edges in the node's space (above). The grid's cell is its size times a multiplier for each axis, so a grid of 32 with a Y multiplier of 0.5 has cells of 32 by 16, for bricks or an isometric game; the node view draws its lines at that cell, so what the user sees is where nodes land. A radius goes in steps of the cell's width.
  - Turn puts the leading node's angle on a step of the turn's step, 15 degrees at first, such as 0, 15 and 30 from a node at 0, and turns the others by the same amount.
  - Scale puts the leading node's Scale X on a step of the scale's step, 0.1 at first, such as 1.0, 1.1 and 1.2, or with a grip that axis's scale, and scales the others by the same factor, so the chosen nodes keep their places to each other. With the square, Scale Y lands on a step only when it equals Scale X, since both change by one factor. A snapped scale is never 0: it stops one step away.
  - These are settings of the project, kept in `.onlr/editor.lua`, a data file: `snap`, `grid`, `gridX` and `gridY`, the multipliers, 1 at first, `turnStep`, in degrees, and `scaleStep`. The Project settings panel shows them all under Editor (13.2), and the bar its toggle and the chosen tool's step, with its unit after it: px, ° or ×.
- Whether the grid shows is to be an overlay of the node view, with the preview's shaders, animations and particles (TODO). The node view draws it while its lines are 8 pixels or more apart.
- The node view draws with OpenECS-std's gpu, on a panel's GPU surface (OpenECS-std DESIGN 15). The frame is a texture on the graphics card, which each new frame replaces, and the grid, the outlines, the handles and the messages are gpu's rectangles, lines and text. So drawing the panel copies no pixels, and costs the same at any size. Without a graphics card that gpu can use, the view shows why in place of the nodes.
- The node view draws the window's frame: a rectangle from 0, 0, of the size of the manifest's `window`. With a `push.screen` on the project's top node, every node view draws the game's screen in its place, named "Screen 640 × 360", at the size that the screen gives the game for the manifest's window (11.10), as the owner asked on 2026-12-06, since with a screen the game's nodes are placed in the screen's pixels, not the window's. The editor runs no game code, so it finds that size again from the top node's values and the type's defaults, with the same rules as `Screen.sizeFor`, which the `screen` sample checks; a change of those rules changes both. So the user sees where the nodes that no camera holds show, such as a score. It is grey, and named above its top left with its size, such as "Window 1920 × 1080", so it is told from a camera's frame. A camera's frame shows what the camera shows of the world under its node when the game runs; the window's frame shows where nodes outside any camera draw on the screen.
- Dragging an image from the files panel into the node view makes a node with a sprite of it, and dragging a node file makes an instance of it (9). An image from another application is copied into the project first, as a file's row does (13.4).
- While files are dragged over the node view, it shows what their drop makes, half seen, where it lands, snapped as the drop is: the sprite of each image and the nodes of each node file's instance, under the file's first node. The editor makes a node file of those nodes, as the drop would add them, and the preview draws it on a canvas of its own over the view's nodes at half alpha, with no marks (12.3); the view's `dragLeave`, before the drop, takes it away. A file from outside the project, which the drop would first copy in, shows nothing, nor does a drag from another application, whose files the system gives only at the drop. Chosen by the owner on 2026-12-05, over an outline and a label.
- The editor does not tell a level from a coin. Any node file can be the start node and can be held in another (5, 9), so the manifest's start node is chosen from every node file.

### 13.4 The node hierarchy and the inspector

- The node hierarchy shows the tree of the node file whose view has the focus, from its first node. It keeps its rows until the tree, the open nodes, the marks or the search change, makes them only for open nodes, and builds those in view (13.1). An instance's node shows its base's name after its own, and it and every node of its base are in the accent colour; a node turned off is dimmed, and one with an error is in the theme's `error` colour (OpenECS DESIGN 12.4), which the node view's outlines and the inspector's messages share, so they read in the dark theme and the light one alike. Only the move tool's red and green arrows stay the same in every theme, as Unity's do. A node hidden in the node view is dimmed too, and the row's Hide and Lock at its end show its marks in the accent colour while on (13.3). A search above the tree, OpenECS-std's `ui.search`, shows only the nodes whose name holds each word of its text, as every search of the tool matches (`ui.matches`), and those above them, opened; `t:` and words shows those with a component whose type's name holds them, as Unity's search does. Ctrl+F gives it the keys.
- A right click on a node opens its menu, about the chosen nodes, and chooses the node first when it is not chosen, as a file manager does: Add Child, Add Grid, a child named Grid with `onlr.grid` of the project's first tileset (13.10), Rename, Duplicate, Delete, Hide in the View and Lock in the View (13.3), Move, a submenu of the moves of one node, Up, Down, Out of its Parent and Into the Node Above, Save as Node File, and on an instance Open Base, as the inspector's button does. Beside the nodes, the menu adds a node, and makes a new variant of the file. A new node file is named after the node or the file, in `nodes/`, with a number when the name is taken; the user renames it in the files panel. The menu takes the place of the panel's rows of buttons. Rename, and F2 as in Unity, asks for the chosen node's new name in a field above the tree.
- The inspector shows the chosen node's own fields (5): whether it is active, its name, and its numbers as vectors, each a row of a name and its fields side by side, as Unity's Transform: Position, `posX`, `posY` and `z`, Rotation, `rot`, and Scale, `sclX` and `sclY`, as the owner chose on 2026-12-08, `z` with the place as a 3D engine's. A row has one lock, one reset, which gives every field of it its default as one change, and one instance's mark, which puts back each of its fields. Then it shows each of its components as ui's section (13.1), a box under its type's name, which a click on the heading folds, so a component's rows do not run into the next one's, with a gap between boxes. A component's heading is its fold arrow, a picture of where its type comes from and its name. The picture is that of its file in the files panel (13.7): a page of code in green for a script of the project's `components/`, in cyan for an ira-script, and dimmed for the engine's, and a folder with a box in it, in the accent, for a package's; the heading's tooltip gives the type's description, its `---` comment (6.2, `shared.typeDocs`), then names the file, such as From `components/thing.lua`, and `shared.typeSource` gives both. Decided with the owner on 2026-12-04. The running game's node (12.6) shows the same sections, each with its switch on and off in its heading. A property that is a group or a list, such as a polygon's points or an emitter's Particle lifetime, is a section of its own inside it, which folds the same way, and starts folded, so a card shows its plain values first, as the owner asked on 2026-12-08. A `heading` of a type (6.2) starts a section that holds its properties up to the next heading, such as the emitter's Emission, Motion, Look and Frames, which starts open. Each item of a list has a small square × at its row's end, after its fields, which takes it out, and a + of the same size and look ends the list and adds an item; an item that is a group or a list has its × beside its heading. An item's elements are named by the list's and `#` and its number, such as `aaaaaa:thing:tags#1`, since ui names an element without a name by its parent's, a dot and its place. What is folded or opened is kept in the session, by the type and the property, such as `onlr.shape:points`, or the type and its heading, `particles.emitter#Motion`, so it stays so for every node. A right click on a component opens its menu: Open Script, first, Open Graph for an ira-script, as the owner asked on 2026-12-09, opens its type's file as a double click in the files panel does (13.7, `shared.openFile`): a script in the code editor that OpenECS-std's setting `console.editor` names, as the console's links do, also for a package's type, and an ira-script as its blocks in a graph panel (13.9); Copy Values keeps the chosen node's values of it, Paste Values gives them to the chosen nodes' component of the same type as one change, and Remove Component removes it, as Unity's menu does. Move Up and Move Down, below Open Script, move it in the nodes' order (5), each as one change that writes each node's whole `componentOrder`, or none when the order is what it would be without one; on an instance, Put Back the Base's Order drops the change of it. The sections show in the first chosen node's order. Components are not dragged yet. Below the components, the button Add Component opens one of the core's menus (OpenECS DESIGN 6.8) of the project's types that the chosen nodes lack, by where each comes from, as Unity's Add Component does: My components, the project's own of `components/` and `ira-scripts/`, Engine, the engine's, and Packages, with a submenu for each package, `bump`, and for each further part of a type's name, `camera` for `onlr.camera.view`; each entry is the last part, `view`, with the whole name and its file as its tooltip, and at its end, dimmed where a menu shows keys, where it comes from: `script`, `ira-script`, the package's name, such as `bump`, or `engine`, as a core menu's entry is a text and holds no picture (OpenECS DESIGN 4.7, OpenECS-std DESIGN 5); and a menu's submenus come before its types, each in the order of their names. Typing searches every submenu, as every core menu does, and Return adds the first match; Escape clears the search, then closes the menu. `shared.componentMenu` builds it, and the same menu chooses a type for Give values to (below) and for a graph's Get Component (13.9). Decided with the owner on 2026-12-03, in place of a search and a list at the inspector's end. A component that its type `needs` (6.6) shows a dim line under its first row, Needs `onlr.camera.view`, and one that another of the node's components needs shows Needed by `onlr.camera.follow`, each name a link that opens and shows that card; a need of one of many shows its names with or, Needs `onlr.shape` or `onlr.grid`, and is met by either (6.6), as the preview answered the types' needs (12.5); its Remove Component is dimmed, its tooltip naming those that need it, and the editor refuses to remove it, naming them in the console. Add Component adds the types that the new one needs too, as one change. A needed type that a chosen node lacks shows in the warning colour in Needs, as `view (missing)`, and a line under it, in the warning colour, says that the game adds it with its defaults when it loads, with an Add button that adds it to the chosen nodes that lack it, each type as its own change (6.6). Decided with the owner on 2026-12-03. A component's first row turns it on and off, and it has one row for each property after that, apart from each other by the gap between the node's own rows: its lock (below), its `label`, or else its name in words, `cellSize` as "Cell size", whose tooltip is its description, its `description` or else its `---` comment (6.2), and the control of its kind (6.2). A number with both `min` and `max` shows a slider beside its field, as Unity's Range does. A drag of a number, sideways on its field or along its slider, shows each value at once, as the node view's drags do: OpenECS-std's `ui.number` and `ui.slider` give `onChange` a second argument, true while a drag gives the value, and the inspector sends such a value to the preview with `runners.change`, for each chosen node, which writes neither the file nor the history; the release's value goes into the file as one change, as before. The node view's handles of the chosen node, such as a shape's, show a dragged value of their component too, through `nodeview.showValues`, until the release. A typed number waits for Return, so a half-typed `0.` or `-` never moves a node; Up and Down are each a change. Escape during a drag ends it where it started, as the owner asked on 2026-12-05: OpenECS-std's number and slider give `onSubmit` the value that the drag started from, so the preview shows it again and the file and the history get nothing new. The limits, as they are now: text fields, choices and the colour picker change at their end, not live; and the running game's inspector (12.6) takes a value at the release or Return, as before, though nothing there goes into the history. A colour shows its four numbers and a swatch, whose click opens a picker, OpenECS-std's, whose field takes a colour typed as `#FF8800`, `#FF8800CC` or `F80` at Return.
- A number field fills the controls' part of its row, as every field does (13.1), and a vector's numbers share it; beside a slider it keeps a width of 64, so the slider takes the room. It shows at most 3 digits after the point, at its left, without the zeros at the end, so 120.0004 shows 120; typing in one shows the whole number, so nothing is lost by the rounding. OpenECS-std's `ui.number` gives `digits`. Chosen by the owner on 2026-12-06, as Unity's fields share the row's width, over fields of one width at the right.
- A colour is OpenECS-std's `ui.color` alone, a swatch that fills the controls' part of its row, as Unity's colour field does: a click opens its picker, which has the numbers, the alpha and the hex text, so the row shows no numbers of its own. With many nodes chosen whose colours differ, the swatch shows empty, as a number field shows empty, and its tooltip says that they differ; a pick gives each of them the colour. Chosen by the owner on 2026-12-06, over four numbers beside the swatch, which a reset left room only for an ellipsis.
- A property whose value differs from its type's default, the `default` that its type declares (6.2), shows its name in the accent and a reset after its control, ui's icon `reset`, as OpenECS-std's Settings window shows a changed setting: a click gives it the default again, as one change. The row of a value that an instance changes shows the instance's reset in its place, which puts back the base's value (13.5); a locked value, the chosen nodes' differing values and a list's item show none. A node's own fields do the same against the node's defaults, Active on, a position, a rotation and a Z of 0 and a scale of 1, and its name has none, as a node needs no name; and the Project settings panel does it too (13.2). Chosen by the owner on 2026-12-06, over Unity's bold name and a reset on every row; the node's fields and the project's settings, which showed none, asked for by the owner that day.
- Each property's row, and each of the node's own fields', starts with a small lock, as the node hierarchy's: open and dimmed, and shut in the accent colour while the value is locked. A click locks the value on the chosen nodes, or unlocks it on all of them while one has it locked. A locked value's control is dimmed, in its own place, so locking moves nothing, and takes neither the pointer nor the keys (OpenECS-std's `disabled`), nor a drop; a group's or a list's lock, beside its heading, locks all of it, and the lock of a node's row, as Position's, each of its fields. A lock keeps the inspector alone from changing the value, so a value that is right is not changed by a slip: a script, the game, the node view's tools and a paste of values still change it. The locks are the editor's, not the game's: a setting of the project, `lockedValues`, kept in `.onlr/editor.lua` with the eye and the lock of the node hierarchy, by node file, node path and the property's key, such as `onlr.sprite.color`, or `posX` for a node's own field (13.3). Chosen by the owner on 2026-12-05, over keeping them in the node file. The limits, as they are now: a value of a group's field or of a list's item is locked with its whole property, not alone; a node renamed or moved in another file keeps its path's locks only while its path stays.
- A reference's row has a target button, as Unity's object picker: it opens one of the core's menus (OpenECS DESIGN 6.8) of what the property takes, which typing searches, as every core menu does: None, then a node's or a component's nodes of the inspector's node file, by their places in the tree, those without the component's type dimmed, its tooltip saying why; a file's, the project's files of the endings that its kind takes, an image's, a sound's or a font's, a GLSL file or an ira-shader for a shader, a node file of `nodes/`, or the property's `extensions`, in submenus by folder; the chosen one is checked. The packages' and the build's files are not offered (`project.filesEnding`). Chosen by the owner on 2026-12-05, over a window with a grid of pictures, as Unity's. A file's reference is `fields.reference` (13.1): its path in a field, which takes a typed path at Return, the system's dialog behind its button, starting at the file it holds or in its kind's folder, such as `images/`, then the target; a drop on the row stays too. The Project settings panel's Start node, Top node and Icon are the same rows.
- A `curve` (6.2) is OpenECS-std's `ui.curve`, smooth by default: a press on a point drags it, a press on the empty part adds a point there and drags it, and a double click on a point, or Delete after a press on it, takes it away; the first and the last stay at x 0 and 1. A right click on a point opens a menu: **Smooth**, **Straight** and **Steps**, the way from the point to the next, **Auto slope**, which gives back the automatic slope, **Flat**, a slope of 0, and **Delete**. A point that a press chose shows a handle on each side whose way is smooth, a line along its slope, and a drag of a handle's end gives the point a slope of its own, as Unity's and Godot's curves bend one. A drag shows each change in the preview at once, as a number's does, and its release, a point taken away or a choice of the menu, is one change; Escape ends a drag where it started. With many nodes chosen whose curves differ, it shows the default, and a change gives each of them the same points. Its grid's lines cut it into four parts each way, or across into the property's `columns` (6.2). Asked by the owner on 2026-12-05; the ways and the handles built in OpenECS-std on 2026-12-08, from C and from Lua alike, and the grid's `columns` and `rows` the same day.
- A `gradient` (6.2) is OpenECS-std's `ui.gradient`, a bar of its colours with a marker under it for each stop, ONLR's `fields.gradient`, which the graph panel shows too (13.9): a press on a marker chooses its stop and drags it along the bar, a press on the bar adds a stop there, in the colour shown there, chosen and dragged, and a drag down off the bar, or Delete after a choice, takes the chosen stop away, keeping two; Escape ends a drag where it started. Under the bar, the chosen stop's colour, a swatch whose click opens the picker, and its place, a number from 0 to 1, or Choose a stop while none is chosen; then Smooth and Steps, the blend. A drag shows each change in the preview at once, as a curve's does, and its release is one change. The chosen stop is the editor's, by the control's id, so it stays while the inspector draws again. A shader's gradient value (6.7) shows the same control. Decided with the owner on 2026-12-07, as Unity's and Godot's gradient editors are: the bar with markers below; built that day.
- The inspector's Lock, beside the node's name, keeps the nodes that it shows while other nodes are chosen, as Unity's lock does: so a node's reference is set by dragging another node from the node hierarchy, which would otherwise choose it. A locked inspector shows its nodes also while a file is chosen in the files panel and while the game plays, and names their node file when another node view has the focus. Each inspector panel has its own lock, kept in the session, so a second inspector, opened from the panels list, can stay on one node beside one that follows the choice. The limits, as they are now: a locked node file that is renamed in the editor, or a deleted node, shows that it is gone, and the user turns the lock off.
- A typed value is taken at Return, and when the field is left, by Tab, a click elsewhere or another panel's focus (OpenECS-std DESIGN 5); Escape drops it. The inspector shows a node's angle in degrees, and every property that its type marks as an `angle` (6.2), with its `min` and `max`; the file keeps radians, as LÖVE does, and the field's tooltip says so.
- A node dragged in the node hierarchy moves before, into or after the node that it lands on, by where on that node's row: its upper quarter, its middle or its lower quarter, as ui's tree tells (OpenECS-std DESIGN 5). The chosen nodes move together when the dragged node is one of them, and the move is one change of the history. While a node is dragged, the tree marks where it lands, and its `onDragOver` refuses a landing on the moving nodes or inside them, or a node of another node file, so no mark shows there and a drop there does nothing. A node file or an image dropped from the files panel on a node becomes its child, as a drop in the node view makes it (13.3). A node dragged onto the files panel is saved there as a node file (13.5).
- The node hierarchy follows every tree's rule (OpenECS-std DESIGN 5): a click chooses a node, a double click or Return frames the chosen nodes in the node view, as F does (13.3), and a node's arrow, or Right and Left, opens or closes it. So does the running game's tree (12.6).
- In the node hierarchy, a click chooses a node alone. A click with Ctrl adds a node to the chosen ones, or takes it out, and a click with Shift chooses every shown node from the last node clicked alone or with Ctrl to the clicked one, as a system's file manager does. The node view and the inspector follow the same choice. Ctrl+A chooses every node of the file, and Shift+A adds every node under the chosen ones, so a group moves, hides or is deleted as one; both are in the right-click menus of the node hierarchy and the node view, and work in both. In the node hierarchy, a field being edited, the search or a rename, takes Ctrl+A to select its text first, so the panel handles the key itself after its fields rather than with a binding, which would win over them. Shift+A does not open the tree's nodes that it chooses: a chosen node under a closed one shows in the node view and the inspector, not in the tree.
- With many nodes chosen, the inspector shows the fields and the components that all of them have. A value that differs among them shows empty, and a change sets it on all of them, as one change of the history.
- A reference (6.2) is set by dragging onto its row what it names: a file from the files panel, or a node from the node hierarchy or the node view. A node must be one of the node file of the inspector's nodes, also while the inspector is locked on them and another file has the focus; a node file, one of the project's `nodes/`; and a file, one of the endings that the row takes. The console says why a drop is refused. A value is typed or chosen with its control, and is not dragged in the node view.
- A reference's row has Open after its target button, as the owner asked on 2026-12-09, so a file is edited from where it is named, and a map's Edit is no special case (TODO, Libraries): a file's opens it where a double click in the files panel opens it (13.7), `shared.openFile`, a node file in Scene, an ira-script in Script, an ira-shader in Shader, a tileset in Tile (13.10), a Lua script or a GLSL file in the user's code editor, and an image, a sound, a font or any other file in the asset viewer; its icon is the file's kind's, as the files panel shows it, as the owner chose, and its tooltip names where it opens. A node's or a component's Open chooses the node that it names, in the inspector's node file, a choice of the history (13.6). Open is dimmed while the reference holds nothing, or a file or a node that is missing, and the tooltip says so. It is `fields.openButton`, so the inspector, the Project settings panel, Export and the graph panel's image show it alike. The limit: a reference inside a list or a group opens as any other.
- A node's or a component's row also has Pick, as Unity's round button: after it, the next click on a node, in a node view or in the node hierarchy, sets the reference, and does not choose the node, so the inspector keeps showing what it showed. The node view says that it waits, in a line at its bottom, and the row says so in place of its value; the row's Cancel, Escape in any panel of ONLR's, or a click beside the nodes in the view ends the pick, setting nothing. Escape is bound for the plugin's panels together, `onlr` as the scope (OpenECS DESIGN 7.8), so it ends the pick wherever the focus went while it waits; a field that takes typing keeps its own Escape. A node of another node file, or for a component's reference a node without the type, sets nothing, and the console says why.
- A file's row is also a field of its path, from the project's folder, with a button that chooses the file in the system's dialog, which shows the endings that LÖVE reads for its kind, or the property's `extensions`. The dialog starts in the folder of the file that the row holds, as the systems' open dialogs start only in a folder, which OpenECS gives for a file (OpenECS DESIGN 7.7), else in the folder of its kind, `images/`, `sounds/`, `fonts/`, `nodes/` or `shaders/`, when the project has it, else in the project's folder. A game reads only its own folder (3.1), so a file from outside the project, chosen in the dialog, typed, or dropped on a row, the node view or the node hierarchy, is copied into it first. The editor asks, naming where it goes: into a folder by its kind, `images/` for an image, `sounds/` for a sound and `fonts/` for a font, made when it is missing, and the project's top folder for any other. When a file of that name is there with the same bytes, it is used and nothing is copied; with other bytes, the copy gets a number before its ending, `gem 2.png`. A user who declines keeps the value as it was. The copy is not in the history: the user deletes it in the files panel.
- A type or a property that the editor does not find, such as after a script was renamed outside the editor, shows in the inspector as the node file writes it. The user can give its values to another type, which Give values to… chooses from a menu of the types, as Add Component's, or to another property. Until then they are kept (4.2).
- The types that adding a component offers are the files of the project's `components/` and `ira-scripts/` (3.1), and of the `components/` of the engine and of each package (11.2). A script and a graph show alike.
- Duplicating or pasting nodes gives the copies new ids. A property of a copy that names another node of the copies names that node's copy; one that names a node outside them is kept.
- A new script starts from ONLR's template: the type's table, empty functions for `load`, `update` and `draw`, and `return`.

### 13.5 Instances

- The node hierarchy shows an instance's nodes, from its base, marked as an instance's. A change to one of them, from any panel, is written as a change of the instance (9).
- The inspector marks every value that an instance's change sets with a reset button, ui's icon `reset` in the accent, after the value's control (13.1). A click on it puts back the base's value, and takes it out of the change.
- Open Base opens the base's node file in a node view.
- An instance whose base does not load, such as after its node file was deleted, is a node with an error, in the `error` colour in the node hierarchy, without children; the rest of the file still works. Its own values cannot be changed, since its changes are keyed by the base's ids. The user deletes it, or gives its base back, which gives the instance back.
- A node that comes from the base cannot be deleted or moved in the instance, since an instance removes nothing (9). The editor offers to turn it off instead.
- Save as Node File writes the chosen node, with all under it, to a new node file, and puts an instance of it in its place, as one change of the history. A property of the old file that named one of those nodes names it through the instance (9). A property among them that named a node outside them is left out of the new file, and set by a change of the instance, which names the old file's node. Undoing it puts the nodes back, and deletes the new file, which the record holds, so a redo writes it again; as the owner asked on 2026-12-10, when an undo that left the file surprised them.
- A node dragged from the node hierarchy onto a folder of the files panel is saved as a node file there, as Save as node file saves it, and an instance takes its place, as one change: onto a folder of the tree, a folder's tile or a folder of the grid's path, into that folder, onto a file's tile, into its folder, and beside the tiles, into the grid's folder, as OpenECS-std's files panel places a dropped file (OpenECS-std DESIGN 29). A node file is in `nodes/` (3.1), so a folder outside it gives the node to `nodes/`, as the files panel's New › Node does. The file is named after the node, in lower case, with a number after it when that name is taken, as the menu's is, `shared.freeNodeFile`; the files panel then shows it. ONLR gives the panel its handler of `onlr.node`, the node hierarchy's drag, through its `drops` (OpenECS-std DESIGN 29). The owner's wish of 2026-12-06. When the dragged node is one of the chosen ones, each chosen node that is not inside another chosen one is saved so, each into that folder under its own free name, as a drag in the tree moves all the chosen nodes, and all of them are one change of the history; `project.saveAsNodeFile` takes the nodes' paths and the new files' paths as two lists. The owner's wish of 2026-12-06. The menu's Save as Node File saves one node.
- New Variant makes a node file whose first node is an instance of the chosen node file (9).

### 13.6 Changes and saving

- Each change of a node file or of the manifest is a record that can be undone. The project has one history, OpenECS-std's history named `onlr` (OpenECS-std DESIGN 34), which `project.lua` opens with the project and closes with it. One history, not one for each file, as one record can change many files, and Ctrl+Z takes back the last thing that the user did, whichever file it changed. `project.lua` pushes each record with its undo and its redo, and the paths of the files that it changed as its tags. A record holds each file's text before and after, as the editor writes it, which the change wrote already, and undo reads the text back and keeps it as the file's text, since it is what the editor writes for that table: Lua keeps one copy of a text, however many records hold it. The editor writes a file's text into one `string.buffer`, with the keys' order and the indents kept, so `samples/speed`'s 5000 nodes are written in about 17 ms. One record can change many files, such as a deleted node and the properties that named it.
- Changes of the same field or property of the same nodes, or of the same field of the manifest, that come within `history.mergeTime` of each other, 1 second by default, are one record, with the key of the file, the nodes and the field: so names typed one after another in the inspector are undone at once. Changes that end the same as they began stay a record, which changes nothing.
- The project's history is the tool's default (OpenECS-std DESIGN 34), so Ctrl+Z, Ctrl+Y and Ctrl+Shift+Z, which OpenECS-std's `history` binds, act on it in every panel, OpenECS-std's console, files and viewer too, and so do Undo and Redo in the Edit menu and the Action bar. A record pushed while an undo runs is refused, so an undo makes no record, also when it chooses nodes or opens a view.
- The history keeps at most `history.limit` records, 1000 by default, the choices among them; a push past it drops the oldest. An undo or a redo that fails clears the history, as its records may no longer match the files (OpenECS-std DESIGN 34).
- Choosing nodes is a record of the same history, between the records of changes, as in Unity. So one key walks back through everything that the user did, and undo gives the nodes that were chosen before back. A record of choosing never marks a file as unsaved. Nodes that the editor chooses right after a change, such as the copy that Duplicate makes, belong to the change's record, so one undo takes back both. A view that gets the focus chooses its own nodes again, which is no record.
- Deleting a node, with all under it, also clears every property that names one of those nodes or one of their components, and drops every change of an instance that names one of them, in every node file of the project, in the same record. Removing a component clears the properties that name it in the same way. So no file names a node that is gone.
- When the editor reads a file that names a node that does not exist, such as after a merge in git, the inspector marks the property or the change, and offers to clear it (9).
- Undoing or redoing a change made in a file that no node view shows opens a view of it, and a change of a graph that no graph panel shows opens the graph. The file that a change is made in is the first that it touches, which its record keeps; the other files that it changes only to keep what they name right, such as a node file with an instance of the file that Save as Node File made, or whose properties named a deleted node, are not opened. So an undo shows the file that the user changed, and opens no others. Decided with the owner on 2026-12-06.
- OpenECS-std's History panel, `history.list`, a tab beside the inspector in the preset, lists every record, the changes and the choices, as Unity's Undo History does: each by its label, such as Move or Choose, and its tags, the files that it changed. The newest record is its first row, and its last row is the state before every record; the records after the last one done are dimmed. A click on a row undoes or redoes until that record is the last one done, as many undos or redos would. The history lasts until the project closes.
- A node file with changes marks its panel as unsaved, so OpenECS asks before it closes (OpenECS DESIGN 4.5). The marks are ONLR's, as OpenECS-std's history keeps no point of a save: a file is unsaved while its text differs from what the editor last wrote or read on disk, so an undo past a save marks it again, and an undo or a redo back to the saved text takes the mark away. A file that no view shows keeps its changes until the next save, and the editor asks about them before it closes the project.
- A panel's Discard puts its file back as it is on disk: OpenECS asks Save, Discard or Cancel before a panel with unsaved work closes, as Reset layout or a close does, and tells the panel nothing of the answer, so a node view or a graph panel that closes while its file is still unsaved was discarded, and the editor reads the file again, `onlr.discard`, unless another panel that marks it still shows it. Without it, the editor kept the change, and the next panel of the file showed it.
- When a file goes back to what is on disk, because the user does not save its changes, or keeps a change made outside the editor, every record that changed it is taken out of the history, by its tag, with `history.drop`. So is every record of a file that a rename or a move changes, the files that name the renamed one too (13.7), since the rename writes them on disk and is a record of its own, which renames back.
- Play saves every node file with changes, and the manifest, before it starts the game (12.1). So the game that plays is the project's files, and the game is sent none. One game plays at a time: Play while a game plays stops it first.
- A file of the project that changes on disk is read again. When the editor's copy has unsaved changes too, the editor asks which to keep. So it does when such a file is deleted on disk: the editor's changes, which the next save writes as a new file, or none. Kept changes are unsaved against the new text, and when a person wrote that text, the save asks first (4.2).
- The editor watches the project's folder and the folders in it with OpenECS-std's `fs`, with one recursive watch (OpenECS-std DESIGN 10). It follows a folder that is made, moved in, or removed and made again, as git does when it changes branches, and the files that such a folder holds already come as added, so they are read. What starts with a dot is not watched: `.onlr/` is the editor's own, and `.git/` is git's. The editor reads the changes 0.05 seconds after the first that the watch gives, so the changes of one write, or of a branch that git changes, are read together; fs reads them ten times a second, so a change on disk shows in the editor within about a fifth of a second. A watch that lost changes, an overflow, reads the files of its folder and of the folders in it again. A change of a script, in `components/` or a package, reads the project's types again (12.5), and so does an ira-script that comes or goes, such as a new one, or one that git brings, while a change inside one that is already a type does not, as its fields are the graph's. A folder that cannot be watched, such as when the system's limit of watches is reached, is said in the console, and the editor does not see its changes.
- **Crash recovery.** While any project file holds unsaved edits (node files, graphs, tilesets or `manifest.lua`), the editor writes periodic shadow copies into `.onlr/recovery/` (every 20 seconds while dirty), leaving real project files untouched until an explicit Save. Clean Save and clean Close remove the recovery copies. When the editor opens a project that still has files in `.onlr/recovery/`, it lists them and asks whether to **Restore** (loading them into the editor as unsaved edits for the author to inspect and save with Ctrl+S) or **Discard** (deleting the recovery copies and loading from disk). Because `.onlr/` is gitignored and excluded from export, recovery never pollutes version control or exported games.
- A node view of a file that is renamed follows it, and one of a file that is gone shows no file.

### 13.7 Files

- The files panel shows the project's folder, apart from what starts with a dot, as Unity's Project window does: a tree of its folders on the left, and on the right a grid of icons of the folder chosen in the tree, its folders and files, in which an image shows as a small picture, and every other file and folder as a picture of its kind, which OpenECS-std's ui draws from shapes, in the theme's colours: the panel asks OpenECS-std's fs for each path's kind of file, which the plugins that read the files register, such as image, audio and syntax, and a file of no kind is a page with its ending on it, such as `ZIP` (OpenECS-std DESIGN 10, 29). ONLR registers its own kinds in `panels.lua`, each with its folder, which fs matches wherever it is in a path, so a `.lua` file is told by where it is, in the project's top or in a package: a node file in `nodes/` is a page of linked nodes in the accent, a component's script in `components/` a page of code in green, an ira-script in `ira-scripts/` one in cyan, an ira-shader in `ira-shaders/` a page with a star in violet, a `.glsl` file OpenECS-std syntax's GLSL source, a page of code, which the viewer highlights (OpenECS-std DESIGN 27), a tileset in `tilesets/` a grid in yellow (13.10), a folder of `packages/` a folder with a box in it, in the accent, and `manifest.lua`, the project's and each package's, a page with a gear, by its name in any folder, which wins over its folder and its ending. Each kind gives its opener and, but for packages and manifests, how a new file is made, so the panel's New menu lists Node, which makes a node file, Script, Ira-Script, Ira-Shader and Tileset, and puts each in its folder: the project's, or a package's own `components/`, `ira-scripts/`, `ira-shaders/` or `tilesets/` when it was chosen there. The panels then show the new file where it was put, as `files.reveal` shows one, so a script made in another folder shows in `components/`, unless the files panel is locked. A manifest opens where it is edited, as the owner chose on 2026-12-10: the project's in the Project settings panel, a package's in the Packages panel with its package chosen (11.2). Decided with the owner on 2026-12-07: a kind may name its files, and its folder matches at any depth (OpenECS-std DESIGN 10). The limits, as they are now: the tree's folders show no pictures, which the owner set aside for later; and the panel shows a `.lua` file under a folder of these names deeper than the top or a package, such as `levels/nodes/a.lua`, as that kind's, though the game and the editor read such files only at the top and in a package. A drag of the divider between them sets the tree's width, and the Folders toggle hides the tree, for a narrow panel. The tree follows every tree's rule (OpenECS-std DESIGN 5, 29): a click on a folder chooses it, for its menu and keys, a double click or Return shows it in the grid, as one on a folder's tile does, and its arrow, or Right and Left, opens or closes it. Its right click's menu makes folders, scripts and node files, renames and moves them, and deletes them after asking (OpenECS-std DESIGN 29). Files dropped on it go into the folder under the pointer: a file of the project moves there, as a rename does, and a file from another application is copied there, without asking, since the user chose the folder. The question names the node files that name the file. A deleted file goes to the system's trash, through OpenECS-std's `fs.trash`, and, on a drive that has none, to fs's trash folder, the setting `fs.trashFolder`, which is in ONLR's own data folder unless the user names another (OpenECS-std DESIGN 10). The editor does nothing of its own for a delete: its watch of the project's folder (13.6) sees the file go, and drops it and its history, as when a file is deleted outside the editor; the files panel's own record of the delete brings it back (below).
- A click on a file chooses it and shows it without opening it: in the asset viewer, when one is open, and in the inspector, which shows its name, its kind, its size and a node file's count of nodes, until nodes are chosen. A double click, a second click that the system counts as one (OpenECS DESIGN 8), opens it: a node file in a node view, an ira-script or an ira-shader in a graph panel (13.9), a tileset in the Tile workspace (13.10), a script or a GLSL file in the user's code editor, and any other file in the asset viewer. The right click's New makes each of ONLR's kinds of file in its folder: a node file in `nodes/`, a script in `components/`, an ira-script in `ira-scripts/`, an ira-shader in `ira-shaders/` and a tileset in `tilesets/`, whatever folder it was chosen in.
- The files panel follows what is chosen, as Unity's Project window does: when nodes are chosen, it shows their node file's folder in the grid and chooses the file there, or the base of a chosen instance, and opens the tree to that folder; and what the search opens (13.8) it chooses too. It does not follow the node that a graph chooses as its holder (13.9), so after an ira-script or an ira-shader opens from the files panel, the panel stays at its file. It does so with OpenECS-std's `files.reveal`, which does not run the editor's `choose`, so the inspector keeps the nodes. Its Lock keeps it where it is, so the user can keep a folder open while choosing nodes, and drag its files onto them. Each files panel has its own lock, kept in the session.
- The files panel's New, Rename, a move by a drag, a file dropped in from another application, and Delete are records of the project's history, `onlr`, which OpenECS-std's files panel pushes into the default history that ONLR names (OpenECS-std DESIGN 29, 34), as the owner chose on 2026-12-10, so Ctrl+Z takes them back too. Before a rename or a move, the editor saves every file with changes. Then it renames the file, changes every path and type name that names it, in every node file and in the manifest, and saves them; an undo renames it back through the same handler, which changes the names back. A delete still sends the file to the system's trash, and the files panel keeps a copy, which an undo brings back. The limits, as OpenECS-std DESIGN 29 gives them: the copies last while the editor runs, an undo of New takes away what was written in the new file since, and a rename drops the records of the files that it renamed and of those that name them (above), so the edits before it are not undone past it. The files panel's menu ends with Show trash, which opens the system's trash.

### 13.8 Search

- The search shows in two places, which find the same results. The **palette** is a box at the right of the title bar, before the window's buttons, that looks like a field: "Search everything", with its keys, Ctrl+K, Unity's key for its search. A click on it, Ctrl+K from any panel, or Edit › Search opens the palette below it: a popup with the search's field, which has the keys at once, and the results below it, as VS Code's and JetBrains' search do, so the search never takes a place in the layout. Return or a click opens a result and closes the palette; Escape or a click outside it closes it too. It is a `ui.popup` (OpenECS-std DESIGN 5) opened below the box, which `panel:findTitleButton` finds, and at the middle of the window's top when the title bar does not show the box, as in a narrow window, where the box is left out first (OpenECS DESIGN 6.11). The plugin registers the box as a button of `ecs.titleBar` (OpenECS DESIGN 4.7), with `side = "right"`, `look = "field"` and `width = 260`, wider than its label and keys, as a search box is, and binds Ctrl+K for the whole tool to `onlr.palette`.
- The **Search panel**, which Panel › onlr › Search opens, or gives the focus to, with the keys in its field (`onlr.search`), holds the same search and stays open, for an author who searches often.
- Before anything is typed, both show what was opened last from either, newest first, under "Recently opened": up to ten results, which `.onlr/editor.lua` keeps as `recentSearch`, each by its kind, name and place (13.3), so each project has its own. A result that the project no longer holds is left out.
- It finds, by `ui.matches` of each item's name, place and kind:

  | Kind     | What                                                                 | Return                                                       |
  | -------- | -------------------------------------------------------------------- | ------------------------------------------------------------ |
  | Node     | Each node that a node file writes itself, by its name, with its file. A node of an instance is found in its base's file. | Opens the file in a node view, and chooses the node. |
  | Function | Each function that the project's own scripts define, `function Player:jump(` and `local function step(`, with its file and line; not a graph's, whose code is built from its blocks (6.8). | Opens the file at the line in the code editor. |
  | File     | Each file of the project, apart from what starts with a dot.          | Opens it as a double click in the files panel does (13.7).   |
  | Type     | Each component type of the project, of the engine and of the packages. | Opens its file as the File kind does: a script in the code editor, an ira-script in a graph panel. |
  | Command  | Each function of the editor that a key can run, by its description, as Unity's search finds its menus' items. | Runs it, on the panel that had the focus before the search. |

- Up and Down choose a result, and Return or a click opens it: the results are a list of choices that do one thing, as OpenECS-std's launcher is (OpenECS-std DESIGN 5). It shows the first 200 results. It reads the project again when the project changes, opens or closes.
- The limits, as they are now: the palette is as wide as 640 layout units, and the window keeps it inside, so in a narrow window it moves left from the box; a function written another way, such as `Player.jump = function(`, is not found; the engine's and the packages' functions are not searched, as the project holds copies of them; and nothing is found inside a file's text, as a code editor finds it.

### 13.9 The graph panel

``` text
┌ Graph: ira-shaders/water.lua ─────────────────────┐┌ Preview ──────┐
│ Properties  ┌ uv ────┐   ┌ sin ────┐   ┌ output ┐ ││ ░▒▓▒░▒▓▒░▒▓▒ │
│  speed 2.0  │      ● │───│ ●     ● │───│ ● color│ ││ ▒▓▒░▒▓▒░▒▓▒░ │
│  [+]        │ ▄▄▄▄▄▄ │   │ ░▒▓█▓▒░ │   │ ░▒▓▒░▒ │ ││ On [Image ▾] │
│             │   ▾    │   │    ▾    │   │   ▾    │ │└───────────────┘
│             └────────┘   └─────────┘   └────────┘ │
└───────────────────────────────────────────────────┘
```

- A graph panel shows one graph (6.8), as a node view shows one node file. Many can be open, each a panel of its own. The graph's folder says its kind, so one panel type serves both: an ira-script's blocks in `ira-scripts/`, and an ira-shader's in `ira-shaders/`, whose preview is a panel of its own (below).
- It draws on a GPU surface, with ui's board (OpenECS-std DESIGN 5, Boards), so moving the view and zooming stay smooth: the panel keeps the blocks' places, the wires and the chosen blocks, and ui gives it the moves, the choices and the dropped wires. A block is ui's elements: its title, its pins, and a field of ui for each input that no wire feeds, such as a number field, a toggle or a colour.
- A block's title has its family's colour, so a graph reads at a glance, where a flow starts and what is maths: `event` red, `flow` grey, `property` blue, `node` teal, `math` green, `input` orange, `output` purple and `debug` yellow.
- A pin shows its kind: a flow pin is a triangle, white, and a value pin a dot, in its kind's colour: `bool` red, `integer` teal, `number` green, `string` pink, `vector` yellow, `vector3` amber, `color` purple, `image` orange, `gradient` lilac, `curve` light blue, `node` blue, a component's, or another object's such as a LÖVE `Source`, indigo, and `any` grey, which no other kind has. A wire has its output's colour. An `any` pin shows the kind that its block's wires gave it (6.8).
- An input that no wire feeds shows a field of its kind, whose value the block's `values` keeps: a toggle for `bool`, a number field for `integer`, `number` and `any`, a text field for `string`, two and three number fields for `vector` and `vector3`, a colour for `color`, a gradient's bar for `gradient` and a curve for `curve`, as the inspector's (13.4), whose drag is one change at its release. An `image` or a `node` input has no field: a wire gives it, and a `node` input without one says "its own", the component's node (6.8). An input whose type gives it when no wire feeds it says, dimmed, what it is then, its `givenLabel`, as a pattern's `uv`, "the drawn place", and Sample Image's `image`, "the drawn one" (6.8). An option that a block's `values` lacks shows its default, which the engine builds with.
- A type's `options`, values that no pin carries, show on the block under its flow pins, each by its name, and the block's `values` keeps them: one with `choices` as a dropdown, as Get Place's `name` and a call's `form` (6.8), one with `types` as a button that opens a menu of the project's component types by where each comes from, as Add Component's (13.4), Get Component's `type`, and another as a field of its kind, as Message's and Send's `name` and `arguments`.
- A Get or a Set whose `component` a wire gives names, in its dropdown, a property of that component's type, as the preview answered its properties (12.5), and keeps its kind; without the wire, a property of the graph's own. A `component` without a wire, as a `node`, says "its own".
- A call's block follows its function's annotations: when its graph opens, and when a file is saved or code changes on disk, it takes its function's new pins, as one change that Undo takes back, and the console names it; a block whose function is gone is red (6.8). A new block takes their defaults, as it takes its inputs'.
- A flow output leads on to one block, and a flow pin joins only a flow pin. An ira-script's event block has no flow into it; a flow block, such as Branch or Print, has one, at its top left, and its flow outputs under it, each named.
- A graph panel opens with a double click on a graph in the files panel, in the workspace of its kind, which it shows: Script for an ira-script, Shader for an ira-shader (13.1). Each workspace's preset holds an empty graph panel of its kind, which shows the first graph opened; another opens as a tab beside the graph panel of its kind that had the focus last, wherever the user put it, and else in the focused group of its kind's workspace. A graph panel shows the graph's file in its title, and while it shows none, its kind, as Script Graph.
- The Script and Shader workspaces, as the owner drew them on 2026-12-03: the graph panel at the left, over the files panel and the console as tabs, three to one, the files panel with its tree of folders off and its folder the workspace's, locked there, as the owner chose on 2026-12-05, so opening a file elsewhere does not move it (OpenECS-std's Lock), `ira-scripts/` or `ira-shaders/`, and the console where a graph's errors show; a right column holds the Action bar at its top, the inspector under it, and under that, in Script, the node view over its Game bar, each half of the rest, or in Shader the Preview panel. The column is 440 of 2000 in Shader, as the Scene's, and 600 in Script, about 380 pixels at 1280 across, so the Game bar holds its five buttons and its Window on one line; at 440 the Window wrapped onto a second line, which the bar's 40 pixels cut off. Chosen by the owner on 2026-12-04, over a Game bar of two lines or one without its Window there. The inspector shows the chosen nodes, as everywhere, so a click in the Script workspace's node view shows the node's ira-script and its values beside the graph. A block's values are edited on the block, not in the inspector, so they show beside the wires that they stand in for. The Shader workspace holds the Preview panel at the graph's right (below). The Script workspace holds a node view, with the Game bar under it, at the graph's right, so a change of a block is played and watched beside the graph, as in the Scene. Decided with the owner on 2026-12-03: its title's dropdown chooses what it shows, Follow Scene, the node file that the Scene workspace's node view shows, at first, or a node file of its own, such as a small test of a door, of those whose nodes use the ira-script of the graph panel that had the focus last, as a component, also through an instance, as the owner asked so that the view does not offer files that cannot try the graph; with none, the dropdown says so, dimmed, and with no ira-script open, that one is needed; and that Game bar's Play follows it: the whole game from its start while it follows the Scene, and the chosen node file alone, as the game's only root, while it shows one. The Preview panel came with milestone 7, the node view with milestone 8. The files panel's New menu makes an Ira-Script in `ira-scripts/` and an Ira-Shader in `ira-shaders/`, empty but for an ira-shader's `output` block, and opens it.
- A right click on empty space opens the list of blocks, one of the core's menus (OpenECS DESIGN 4.7), as a panel tab's is: a submenu for each family, a family's groups as submenus of their own, as Event › Keyboard, before its types of no group, and **Calls**, whose submenus are where each call comes from (6.8), each submenu's own submenus before its calls, in the order of their names; an ira-shader's Calls holds the GLSL functions of `shared/`. The chosen one is added at the pointer. Typing while the list is open searches it, as every core menu does (OpenECS DESIGN 6.8): one list of the matches of all its submenus, the calls too, those whose label starts with the search first, each with its place, `noise   Calls › LÖVE › math`. Shift+A over the board, as Blender's Add, opens the same list, whose block goes to the middle of the view. A wire dragged from a pin and dropped on empty space opens it with only the blocks that it can join, and joins the new one: a type is tried on a copy of the graph, and a call, of which there are hundreds, by its pins' kinds (`wires.meet`), the join itself checking the rest; a family or a submenu with none is left out. A wire from an input opens it with the graph's properties first, above a line: Get <name> for each property that the input takes, and New <kind> property when a property of the input's kind can be made, which adds the property, named by its kind and a number, as `image1`, with its kind's default, and its Get, as one change. So an `image` or a `gradient` input, which only a Get gives (6.8), takes a wire dropped on empty space. Found by the owner on 2026-12-08, as such a drop said that no block could join it. A right click on empty space has **New property** first, a submenu of the graph's kinds of property, each of which adds a property of its kind and its Get at the pointer, as one change, as the owner asked on 2026-12-08. Decided with the owner on 2026-12-03: the core's menu, with its search, in place of the graph's own search and list, and of a Search… entry. A call's block is in the `call` family's colour, blue; the `text` family's is pink, as a text's pins. A block that the graph cannot take, as a second block of an event, is refused, and the console says why, as `wires.canAdd` gives it: `an ira-script has one Update block: a Sequence after it runs two jobs`. Paste and Duplicate leave such a block out, and say so.
- A right click on a block opens its menu, about the chosen blocks, choosing the block first when it is not chosen, as the node hierarchy's: Duplicate, Copy, Delete and Disconnect, which takes every wire off them, value and flow, that reach them and that leave them; in an ira-shader, Fold Picture or Show Picture; and on a call, Go to Function: a function of the project's or a package's opens in the code editor at its line, as the console's links do (`console.open`), and LÖVE's on its page of LÖVE's wiki, `https://love2d.org/wiki/love.graphics.draw` or `Source:play`, in the system's browser. A call keeps its file's path, `source`, and its line, which `calls.lua` and `annotations.lua` give.
- A block's tooltip and its entry's in the list of blocks say what it does: each type's `doc`, which the engine's block files give (6.8), or a call's, its doc comment's text before its tags.
- A drag from a pin to a pin joins them, when `wires.canJoin` says they can: while a wire is dragged, the pins that take it show a ring, and the others are dimmed. A wire dropped on a pin that refuses it joins nothing, and the console says why, as it does for a refused drop in the inspector (13.4): `The wire is refused: key is given by Key Pressed, and Update runs apart from it`. A wire to an input that has one replaces it, as a flow output's does. A right click on a pin, or Alt with a click on it, takes its wires off.
- Choosing and moving are the node view's (13.3): a click chooses a block, Shift adds to the choice, a drag from empty space chooses every block in its rectangle, and a drag on a block moves the chosen ones. The wheel zooms around the pointer, a drag with the middle button, or with Alt, moves the view, and F fits it to the chosen blocks. Delete, Copy, Paste, Duplicate and Select all are the node view's too, on their keys and from the title bar's menu Edit, so its entries act on the focused panel, a node view or a graph, alike; Select children keeps a graph's choice, as blocks have no children, and Shift+A stays the graph's list of blocks. A block's field that is being edited keeps Ctrl+A, Ctrl+C, Ctrl+V and Ctrl+D for its text: the graph panel reads them after ui, as the node hierarchy reads Ctrl+A, since a binding of a key with Ctrl would win over the field (OpenECS DESIGN 7.4); Delete is a binding, which typing skips, and so is Backspace, which deletes as Delete does in the node view, the node hierarchy and the graph panel, for a keyboard without Delete, as on a Mac. Asked by the owner on 2026-12-06. Tab goes from a block's field to the next field of the chosen blocks, past the pins, and gives what was typed as Return does (OpenECS-std DESIGN 5). Copies get new ids, and wires between copies join the copies. Found by the owner on 2026-12-04. When a graph opens, or its panel gets the focus while another graph's had it, the editor goes to a node that holds it (`project.holderOf`): one of the chosen nodes that does, else the first of the chosen file, else of the first node file that does; it chooses that node, so the inspector shows its values beside the graph, and the Script workspace's node view shows its file, following the Scene when the Scene shows it, and frames the node. A graph that no node holds leaves them as they are. Asked by the owner on 2026-12-04.
- A list at the panel's left holds the graph's properties (6.8): each one's name, kind and default, and its options in a row that opens below it. Its button adds one. A property dragged into the panel makes a block that gets it, and in an ira-script, with Alt held at the drop, one that sets it, `property.set`, as Unreal's variables do. An ira-script's list holds its `needs` below them, the types that its component needs on its node (6.6), as a script's: Add need offers the project's types, as Add Component's menu does, and × takes one off; the inspector adds them with the component and keeps them while it is there, as a script's.
- Every change is a record of the project's history (13.6). A graph with changes marks its panel as unsaved, and Play saves it with the node files. The editor sends the graph as it holds it to the preview (12.2), so the node views show an ira-shader's changes before it is saved.
- The properties' list and an ira-script's needs are each a folding section (13.1). A property's row holds its name, its kind and its default; an ira-script's kinds are `bool`, `integer`, `number`, `string`, `vector`, `color` and `curve`, and an ira-shader's are `bool`, `integer`, `number`, `vector`, `vector3`, `color`, `image`, `gradient` and `curve`, whose default is a gradient's bar, or a curve, on a row of its own, as wide as the list. A curve's default has, under it, two numbers, the y at its bottom and at its top, which the property keeps as its options `min` and `max`, as a component type's curve has them (6.2), so its points reach past 0 and 1; a change of them keeps each point between the new two. A Curve block's own curve has the same, kept in its values as `curveRange`. A Get Property block of the graph's own property shows, under the dropdown that names it, the same field of its default as the list, so either edits it, as the owner chose on 2026-12-08; one of another component's property shows none, as its default is its type's. Copy as Lua script, on an ira-script, and Copy as GLSL, on an ira-shader, each a button under the properties' list, ask for a new file's name in the system's save dialog: a script in `components/`, where the dialog starts at `<the graph's name>_generated.lua`, or a `.glsl` file beside the graph. They write the graph's built code there, which the preview builds from the graph as the editor holds it (12.5), and which the user then owns: Copy as Lua script the whole component type that `graph.lua` gives, with its properties and its functions, named as the game names the type (6.8); Copy as GLSL the whole shader, with its `extern`s and its `effect`. A comment at the file's top names the graph, and a copied script's warns that it must not take the graph's name. The graph stays as it was, and the two are not kept in step. Copy as Lua script refuses `components/` and the graph's own name, as a script and an ira-script of one name stop the project loading (6.1), and says so in the console. Decided with the owner on 2026-12-03.
- Convert to script, on an ira-script, a button under Copy as Lua script, replaces the graph with a script: after the user agrees in a message dialog, it writes the built code into `components/<the graph's name>.lua`, so the type keeps its name and the nodes that use it use the script, then saves the graph and moves it to the system's trash, where a mistake can be undone, and the graph panels that showed it show none. It refuses when that script is there already. Decided with the owner on 2026-12-03.
- A saved ira-script is a component type that changed, as a saved script is (12.5): the editor forgets what the preview answered of it, and starts the preview again, since the preview keeps the types that it loaded. So the inspector and the node views take its new properties. Play saves first, so the game always runs the graph as it is.
- An ira-shader's preview is a panel of its own, Preview, beside the graph in the Shader workspace (13.1): the shader on a picture, which is a checker until the user chooses an image of the project with its button, in the system's dialog, and it follows the graph panel of an ira-shader that had the focus last. It can be moved, enlarged or popped out as any panel. The preview draws it, as the game would (12.2), and the panel shows its frames as a node view does (12.4). While the panel shows and the shader uses `time`, the preview draws it 30 times a second, as it does for `updateEditor` (6.5). Its foot holds the picture's button, Checker, which goes back to the checker, and the graph's time: a button that pauses and plays it, so a moving shader can be held on a frame; Reset, which sets it back to 0; its seconds, a field in which a typed time goes to that time; and its loop, the seconds after which it starts again at 0, 10 at first and none for 0, so it never grows without end. The time is the graph's, one for all its pictures, the Preview panel's and the blocks', so they all show the same moment; the panel sends it to the preview, which keeps it (below). Decided with the owner on 2026-12-08, who wanted a way to set time back and not have it run to infinity. The loop is the editor's only: a game's `time` runs on, its seconds since the game started (6.8). The picture fits the panel and keeps its shape. Decided with the owner on 2026-12-03.
- The preview draws an ira-shader's pictures in `runner/shaderview.lua`, from the graph as the editor holds it, which the editor sends as it sends a node file (12.2): the Preview panel's at the panel's pixels, and a graph panel's blocks' at 96 layout units each, the least a block's picture is, which a wider block scales to its width, in one frame, asked again only when the blocks in view, their folding or their size change. Each picture is drawn over a dark checker, so a frame is opaque and a colour's alpha shows. The preview keeps one clock for each graph, by its path, which the Preview panel sets with a `shaderClock` message, whether it is paused, its loop and, when the user set them, its seconds, and which the editor sends again when the preview starts again. A clock moves while a picture of its graph that uses `time` shows and it is not paused, and wraps at its loop, and a picture that moves with time is drawn 30 times a second for the Preview panel, and 10 for the blocks. The editor shows the frames with ui's images of draw (OpenECS-std DESIGN 5).
- A graph that cannot be built, as one whose block names a missing property, keeps the last picture that built in the Preview panel, dimmed, with the error under it; the block that the error names is red (below), and the node views draw its nodes without the shader, as for a GLSL file's error (6.7).
- Each block of an ira-shader that gives a value shows a picture of it, a square as wide as the block, under its pins, as Unity's Shader Graph and Blender's nodes do (OpenECS-std's image `fill`): an eye at the end of its title hides it, closed while it is hidden, and the board's menu hides every one. Asked by the owner on 2026-12-08, as a small picture beside a wide block's edge, and an arrow under it, looked out of place. A block starts folded when its value is one for every pixel, so its picture would be one colour: one that no wire from Drawn Pixel, UV or Screen reaches, as Time, Tint, a property or a constant, by the blocks it reads; the arrow's choice, folded or not, is kept with the panel, as `folded` and `unfolded`. The preview draws each as a small shader of the blocks that feed it, only for the blocks in view. A value shows as Unity's Shader Graph shows it: a `number` grey, from black at 0 to white at 1; a `vector` its x in red and its y in green; a `vector3` red, green and blue; and a `color` itself, over a checker where it is clear.
- A block that an error names (6.8), when the graph is built or while the game runs, shows red, with the error as its tooltip, in each graph panel that shows its graph. An ira-shader's is red until the preview builds it again; an ira-script's until its graph changes or the game plays again. The console's entry of such an error has a link, Block c4k8wd of ira-scripts/door.lua, which opens the graph in its workspace, chooses the block and fits the view to it (12.2).
- The Script workspace's node view (above) shows its dropdown in a bar at its top, which a click opens as a menu of OpenECS's: Follow Scene, checked while it follows, then the project's node files under the heading Node files. Following the Scene, it shows the node file of the node view without a dropdown that had the focus last, and follows it as it changes; its title is Follow Scene: start.lua, and it marks no unsaved file, which the Scene's view marks. A file chosen in the dropdown is the view's own, kept in the session, and it shows nodes, choices and edits as any node view does.
- The limits, as they are now: Alt with a click on a pin does not take its wires off, since ui gives a click no modifiers, and a right click does; a property's options are not edited; a refused wire says why only when it is dropped, in the console, since ui asks each pin once at the drag's start and shows no text by the pointer; an ira-script changed on disk by another program reaches the preview at its next start; and the node view's dropdown's bar covers the top of the view, so a node under it is chosen there only after the view moves.

### 13.10 The Tile workspace

Tiles are painted where every other node is placed: in the node view, on the grid of the chosen node (11.7), as Godot paints a TileMapLayer. The owner chose this on 2026-12-09, in place of a map of its own with a view of its own (TODO, Libraries), so one view shows a level, its grids, its coins and its camera, and the move tool moves a coin where the Brush paints. The Tile workspace is a layout of the Scene's panels with the palette (below), and nothing in it is the Tile workspace's alone but the palette and its bars: every edit is of a node file or of a tileset, which the history keeps as any other (13.6).

- **Tilesets.** A tileset is a data file of `tilesets/`, the project's or a package's (11.7): the editor tells it by its folder, as it tells a node file or a graph (13.7), reads it as a kind of its own, `tileset`, and writes it with ONLR's format under `---@type onlr.TilesetFile` (`format.lua`), so a change of a tile's property is one record of the history, which Undo, Redo and Save act on, and the runners send its unsaved text to the preview, which draws every view again (12.2). A double click on a tileset in the files panel shows the Tile workspace with it in the palette, whose inspector edits it.
- **Import.** File's Import map… takes a map that Tiled saved, a `.tmx` or a `.tmj`, or one that it exported as `.lua`, and writes it as a node file, `nodes/<name>.lua`, a free name beside one that is there, which it opens in Scene (`tileimport.lua`). Built on 2026-12-09, as the owner chose that day (11.7, TODO, Libraries). It reads XML and JSON with OpenECS-std's parse (OpenECS-std DESIGN 17), and all three into the table that Tiled's Lua export writes: custom properties a table by name, a class's members a table of their own; a tileset in a file of its own, `.tsx` or `.tsj`, read with the map; a layer's data in CSV, in XML's tiles or in Base64 without compression. Then:
  - The map is the node file's first node, named by the file, and each layer a node under it, by its name, each a `z` above the one before, so they draw in Tiled's order; a layer's offset is its node's place, and a hidden layer a node that is off.
  - A layer of tiles is a node with `onlr.grid` of the map's size, its tiles in `cells` with their flips (11.7), and its opacity the grid's colour. A layer that paints with two tilesets is a node of two grids, one for each, as a grid has one tileset; so is a tileset with an offset, which its grid's node has.
  - A tileset becomes a tileset of `tilesets/`, named by its name: its image, its tiles' size, margin and spacing, and each tile's properties and animation, its frames' milliseconds in seconds. A tileset with the same bytes as one there is that one, so two maps of one tileset share it.
  - An object layer is a node of its objects, and a group a node of its layers. An object is a node at its place, turned as it is, by its name, else its class, else Object: one whose property `node` names a node file of the project is an instance of it, which its rectangle's size sizes when its file's first node has a rectangle `onlr.shape`, and whose other properties, named as `coin.worth` or a class `coin` of members, set its components' properties, as an instance's change does (9); a tile is a node with `onlr.sprite` of its tile's part of the image, or of its image in a collection, put by its bottom left corner and flipped as Tiled does; a rectangle, an ellipse, a polygon and a line are a node with `onlr.shape`, an ellipse that is not round a polygon of 32 corners; a point an empty node; a text a node with `onlr.text`. An image layer is a node with `onlr.sprite`.
  - Each image is copied into `images/`, or named where it is when it is in the project already; an image with the same bytes as one there is that one. A property of the kind file, which Tiled writes from the file that holds it, becomes a path of the project; a map exported as Lua keeps no property's kind, so only its objects' `node` is taken for a file.
  - What a node file does not hold is told in the console, each as a warning that names it: the map's properties, a layer's properties and its parallax, a tileset's own properties, the shapes that its tiles hold in Tiled's collision editor, a template's object, an object's properties without a node file, and a tile object's diagonal flip.
  - Refused, with the reason and what in Tiled makes it right: a map that is not orthogonal, an infinite map, a layer's data that is compressed, a tileset whose tiles' size is not the map's cells', and a collection of images that a layer of tiles paints (11.7).
  - It brings no package: a game adds `bump.body` or `physics.fixture` to a grid's node for its walls (11.7).
- **New tilesets and grids.** The Tileset bar's New tileset opens a dialog: an image of the project, the tiles' width and height, which the chosen grid's tileset's fill first, the margin, the spacing and a name, which the image's gives when it is left empty; the tileset is made in `tilesets/`, a free name beside one that is there, and shown in the palette. The files panel's New menu makes a tileset of tiles of 16 pixels with an empty `image`, which its inspector names. The node hierarchy's menu has Add grid beside Add node and Add child: a node named Grid with `onlr.grid` of the palette's tileset, else the project's first (13.4). A grid node is a node, not a kind of file, so it is not in the files panel's New menu, whose entries are the kinds of files (OpenECS-std DESIGN 10).
- **The panels.** The preset's Tile workspace, as the owner drew it on 2026-12-10: the node hierarchy at the left; the Tiles bar and the Game bar over the node view; the files panel, the console and Git as tabs under both; at the right, the Action bar, the node's inspector with the tileset's inspector as a tab beside it, the palette, and the Tileset bar under it. Its node view has a dropdown, as the Script workspace's (13.9), with the preset's `kind = "tile"`: Follow Scene, then the node files that hold a grid, an instance's among them. Its files panel shows `tilesets/`, locked there, as the Script workspace's shows `ira-scripts/`. When the Tile workspace shows and no grid is chosen, it goes to one, as the Script workspace goes to a node that uses its ira-script: the first grid node of the chosen node file, else of the first node file that has one, is chosen, and the node view shows its file, framed; a project without a grid stays as it is. Decided by the owner on 2026-12-10, after the Scene's layout of 2026-12-09, whose node view showed the Script workspace's ira-scripts and went to no grid. The panel types of its own (`tilepanels.lua`, `palette.lua`):

  | Panel type        | Title    | Holds |
  | ----------------- | -------- | ----- |
  | `onlr.tiletools`  | Tiles    | The tile tools, as icons with their keys, none chosen while the Scene's tools are; Flip X, Flip Y and the turn of the stamp; and a line that names the stamp's size and the grid that the tools paint. |
  | `onlr.tilesets`   | Tileset  | The tileset that the palette shows, one list of the project's tilesets by their names in `tilesets/` and the packages' by their paths, without a submenu, and New tileset. |
  | `onlr.palette`    | Palette  | The tileset's image, as large as whole steps fit the panel; a click chooses a tile as the stamp, a drag a rectangle of them, Shift and a click the rectangle from the last click's tile, and Ctrl with a click or a drag adds tiles to the stamp, or takes them when they all are in it, as a list's items are chosen (OpenECS-std DESIGN 5): the stamp is then the rectangle around them, its other cells empty. The stamp's tiles are marked, and the inspector shows them, so the palette, the inspector and the tools show one choice; a stamp that Pick takes from a grid of the palette's tileset is shown the same way. The middle button, or Alt with the first, pans, and Ctrl with the wheel zooms by whole steps, and the image's texture has OpenECS-std gpu's `nearest` filter, so the pixels stay sharp. Choosing a grid in the node view shows its tileset. |

  The inspector that the preset names with `kind = "tile"` shows the palette's tileset and the tiles chosen in it (below).
- **The tools.** Brush (B) puts the stamp with its top left at the cell under the pointer, along a drag; Erase (E) takes the tile under the pointer, along a drag; Fill (F) fills the tiles alike that touch the cell, across edges, with the stamp's pattern, or takes them without a stamp; Rectangle (R) fills a dragged rectangle with the stamp's pattern; and Pick (I) takes a dragged rectangle of the grid's tiles as the stamp. A right click, or a right drag, picks with every tool, as the owner chose. The stamp is what the palette or Pick chose, and choosing one after Pick or Erase puts Brush back, as Tiled does. X flips the stamp across, Y down, and Z turns it a quarter clockwise, Tiled's keys, as `h`, `v` and `d` on each cell (11.7). The tools paint the one chosen node with `onlr.grid` of the node view's file; without one, the node view acts as it does with the move tool. The middle button, or Alt with the first, pans, and the wheel zooms, as with every tool (13.3). Under the pointer the view outlines the cells that a click changes, and draws the Brush's stamp there where the grid is neither turned nor flipped.
- **The keys.** B and I start painting, from any tool. While a tile tool is chosen, E, R and F are Erase, Rectangle and Fill; else they are the Scene's Turn, Scale and Frame (13.3), so the keys of both stay those that their users know, Unity's and Tiled's. W, T and Escape leave painting for the Scene's tools. The keys work in the node view and in the Tiles bar, and X, Y and Z in the palette too.
- **The tileset's inspector.** It shows the palette's tileset, by its name: its image, a list of the project's images, its tiles' width and height, its margin and its spacing, and its count of tiles and columns. Under it, the tiles chosen in the palette, by their number, with their properties: a list of rows of a name, a value of its kind, a text, a number or on and off, and a button that takes it away; Add property offers first `collidable` and `cost`, which `bump`, `physics` and `astar` read (11.3, 11.4, 11.18), then a property of each kind, named `property` until it is renamed. A change sets it on every chosen tile; when they differ, the inspector shows the first's and says so. A tile's animation is named by its count of frames.
- **Changes.** A stroke of the Brush or Erase is one record of the history, by a key of the stroke; a Fill and a Rectangle are one each. A grid's change rewrites its `cells` whole and drops empty rows at its foot, through the project's `setValues` as the inspector's (13.4), so the preview draws it at once and Save writes the node file.
- The limits, as they are now:
  - Orthogonal grids only (11.7). Painting acts on one grid, the chosen; with two chosen, the tools do nothing.
  - The stamp's tiles show under the pointer only where the grid's node is neither turned nor flipped; elsewhere the cells' outline alone shows.
  - A tile's animation and a tileset's properties of its own are edited in its file; the inspector names an animation's frames but does not change them.
  - A tileset's image is read once, and again when it changes on disk. Removing a tileset that grids name leaves them drawing nothing, and the editor does not warn.
  - Each change sends the whole node file to the preview, which draws every view again (12.2), and the grid makes its batch again; a drag of the Brush on a large grid sends it at each cell.
  - The palette's choice is a rectangle of one tileset; a stamp painted on a grid of another tileset paints its numbers in that one.

### 13.11 Packages

The Packages panel (`packagepanel.lua`), Panel › Packages, adds, updates and removes the project's packages (11.2), as Unity's Package Manager does; planned with the owner on 2026-12-09.

- A count of the project's packages and Remove unused; a notice that every package adds to the exported game; then a list of ONLR's packages and the project's, but the engine, each a row of its name, dimmed when the project lacks it, its version and Add; Update in place of its version when the project's is older than ONLR's, read as numbers, `0.1.0 → 0.2.0`; and "the project's own" for a package that ONLR does not ship.
- The chosen package's description, version, licence, library and its version and licence, its component types, which its `components/` names, and Used by, a button for each file that uses it, which opens it.
- A use is a node of a node file with one of the package's component types, an instance's nodes too; or a `.lua` file of the project's own, outside `packages/` and `build/`, that requires it, a graph that names one of its types, or one that names one of its files. The packages' files, the engine's too, name one another in their comments and definitions, so they are not counted. What uses a package is found when the panel shows it, and again after a save or a change on disk.
- Add copies ONLR's folder into `packages/`, as Scale to the window does for `push` (11.10). Update asks first, as it replaces the folder and an edit made in it is lost. Remove is refused while anything uses the package, its button dimmed and its tooltip saying so, as the owner chose; Remove unused names the packages that nothing uses, asks, and removes them. After each, the project's types are read again and the preview starts again, as it loads the packages' types when it starts, and the event `onlr.packages` tells the panels.
- The limits, as they are now: a use is found by names in the text, so a script that requires a package by a name that it builds, `require(name)`, is not seen, and a comment that names one is; a package of the user's is not checked for a newer version.

### 13.12 Version control

The Git panel, `git.view`, is OpenECS-std's `git` plugin, which runs the git program and shows a folder's changes, commits, pulls, pushes, history, branches and conflicts, as Unity Version Control does; its design, keys and limits are in OpenECS-std DESIGN 35. Planned with the owner on 2026-12-09 and 10. ONLR's part, in `panels.lua`:

- When a project opens, the editor names its folder to the plugin, as to the files panel (13.7), and an empty text when it closes. The files panel then marks each changed file with its letter, through `files.setMarks` (OpenECS-std DESIGN 29).
- Its handlers: the unsaved files are the project's files with changes not saved, `project.unsavedFiles`, which Save and commit and Save and switch save with `saveAll` (13.6); a double click opens a file of no kind of ONLR's as the files panel does, with `shared.openFile` (13.7).
- The preset puts the Git panel as a tab beside the files panel and the console, where it has their width for the history, in every workspace that has them; Panel › Git opens it anywhere.
- The limits, as they are now: a merge driver for node files is not there, so a conflict in a node file is resolved by keeping one side, or by mending its text; the editor reads a file that a pull, a switch or a discard changed as any change on disk (13.6).

## 14. Export

### 14.1 The `.love` file

- A `.love` file is a zip archive of the project's folder, with `main.lua` at its root.
- The user chooses the folder that an export is written to, and the editor keeps it for the project in `.onlr/editor.lua`. A path that starts at no root is in the project's folder, and `./out`, `out` and `out/` name one folder. A folder inside the project is left out of every export, as `exclude`'s files are. The project's own folder is refused, since each export would hold the ones before it.
- The file is named after the game: `My game.love`. A pattern of `exclude` names a path from the project's folder (3.2).
- It leaves out every file and folder whose name starts with a dot, such as `.onlr/` and `.luarc.json`, what `exclude` in the project's manifest names, and the graph compiler (`packages/onlr/library/graph.lua`, `wires.lua` and `blocks/`) when the project holds no `ira-scripts/` or `ira-shaders/`. A new project's `manifest.exclude` starts with ONLR's non-runtime files (`packages/*/library/ONLR.md`, `packages/onlr/library/formats.lua`, and package `---@meta` stubs) so every exported game stays lean and the author can see and change the list. Editor-only files such as `annotations.lua` stay in the editor plugin and never enter a project.
- It holds every other file, as it is. The editor does not leave out a file that no node file names, since a script may name it in a text. Scripts stay source: LuaJIT's bytecode is tied to its version.
- The licences travel with their parts: the engine's is in `packages/onlr/`, and a library's is in the library's folder.

### 14.2 Builds

A build is made from the `.love` file and LÖVE's runtime for the platform (15.2), by copying and joining files. It runs no tool of the target's platform. The build writes the `.love` file, reads it, and removes it, so it leaves only its own file: the `.apk`, the `.aab`, the `.tar.gz` or the `.zip`, which holds the game; the `.love` file is its own export.

| Target        | The build                                                                                                         |
| ------------- | ----------------------------------------------------------------------------------------------------------------- |
| Linux x86_64  | LÖVE's files, with the `.love` file joined to the end of LÖVE's executable, in a `.tar.gz` archive that keeps the files' permissions. A launcher named after the game starts it: the launcher of LÖVE's AppImage, which tells LÖVE where its libraries are. |
| Windows x86_64 | `love.exe` with the game's icon and details, and the `.love` file joined to its end, named after the game, beside LÖVE's libraries, in a zip archive. |

- LÖVE runs a `.love` file that is joined to the end of its executable.
- A Windows build's executable shows the game's icon and details, which the editor writes into `love.exe`'s resources with `plugins/onlr/exe.lua`, in Lua, so it runs on every system and needs no tool of Windows:
  - The icon is the window's, the manifest's `window.icon`, which LÖVE shows on the window and the taskbar while the game runs, so a game has one icon. The editor reads it with OpenECS-std's image, and writes it at 16, 24, 32, 48, 64 and 256 pixels, the sizes that Windows shows an executable at, each stretched to fit and centred on a clear square, as uncompressed 32-bit images. A small icon, such as pixel art of 16 pixels, is stretched to the larger sizes, which blurs it. With no `window.icon`, the executable keeps LÖVE's icon. An icon that cannot be read stops the export, and says so, as LÖVE would refuse it when the game starts.
  - The details, which Windows shows in a file's properties and the Task Manager, are the manifest's `name`, as the product and the description, and its `gameVersion`, as the file's and the product's version: up to four numbers, read from the digits in it, so `1.2.0-beta` is 1.2.0.0. LÖVE's other details, its company and copyright, are left out, since they are not the game's.
  - The writer reads `love.exe`'s tree of resources, replaces its icons and its version information, keeps the rest, such as its manifest, and writes the new tree into a section of its own after the last one, so nothing else in the file moves; the old section stays, unread, renamed `.old`. A signature of the executable, which LÖVE 11.5's has not, is left out, since it would no longer match. An executable with no room for another section header is refused, and the export says so.
- A build holds LÖVE's `license.txt`, which lists the licences of LÖVE and of the libraries inside it.
- A build's archive holds one folder, named after the game, and is named after the game and the target: `My game-linux-x86_64.tar.gz` and `My game-windows-x86_64.zip`.
- A build writes the `.love` file first, into the same folder.

### 14.3 Android

Planned with the owner on 2026-12-04, and built that day: the `.apk` to try, the Game bar's Touch and Turn, and the builds for the stores, Google Play's `.aab` and a release `.apk`, signed with the author's key.

- An Android build is made as LÖVE's own Android project, love-android, makes a game's package, so ONLR invents nothing of its own here (0.1). `plugins/onlr/android.lua` fills the project with the game and runs the project's own Gradle; the author installs Android's tools once, as love-android's README says: JDK 17, the Android SDK, and the NDK 25.2.9519653, or Android Studio, which brings the SDK and the NDK.
- The source is love-android's tag `11.5a`, LÖVE's Android hotfix of 11.5, and its one submodule, LÖVE at the commit that the tag names, in `love/src/jni/love`. The editor downloads both from GitHub as archives at those fixed commits, about 29 MB, each checked against the SHA-256 hash that ONLR ships, so the author needs no git and ONLR's releases host nothing. The download starts from its button in the Export panel (14.4), never by itself, and is unpacked into `unpacking/` and renamed into place whole, as a runtime is (15.2): `android/11.5a/love-android/` in ONLR's data folder. The two links of the archive, in a library's build folder that Android's build does not use, are left out.
- Every project builds in that one folder, so LÖVE's native code, which the first build compiles for many minutes, is compiled once, not for each project, and one Android build runs at a time. The files that an export changes, `gradle.properties` and the icons, are kept as love-android has them in `android/11.5a/original/`, and each export starts from them. An export fills the folder:
  - `app/src/embed/assets/game.love`, the `.love` file (14.1), in place of what the folder held.
  - `gradle.properties`: `app.name_byte_array`, the manifest's `name` as UTF-8 bytes, so any name shows; `app.application_id`, the package id; `app.version_name`, the manifest's `gameVersion`; `app.version_code`, a whole number from `gameVersion`, its first three numbers as major × 10000 + minor × 100 + patch, so `1.2.3` is 10203, which grows as `gameVersion` grows, and at least 1; a `gameVersion` whose minor or patch is 100 or more is refused; `app.orientation`, from the manifest's `orientation` (below); and love-android's own lines after its mark "No need to modify anything past this line!".
  - The icons, from the manifest's `window.icon`, at the sizes of love-android's `drawable` folders, 48, 72, 96, 144 and 192 pixels, each stretched to fit on a clear square as the Windows build's (14.2), and written as PNG with OpenECS-std's image. With no icon, LÖVE's stays.
- Then it runs Gradle's task for the build that the Export panel's Build chooses (14.4), which the editor keeps for the project in `.onlr/editor.lua`, as `androidBuild` (`android.BUILDS`):
  - **Try on a phone**, `try`, the first: `gradlew assembleEmbedNoRecordDebug`. Gradle signs the debug `.apk` with Android's debug key on the author's computer, so it installs on a phone with nothing to manage. It is `My game-android.apk`.
  - **Google Play**, `play`: `gradlew bundleEmbedNoRecordRelease`, an `.aab`, which Google Play takes and turns into each phone's `.apk`. It is `My game-android.aab`.
  - **Other stores**, `store`: `gradlew assembleEmbedNoRecordRelease`, a release `.apk`, for itch.io and other stores, or to hand out. It is `My game-android-release.apk`.

  Gradle runs with `sh` on Linux and `gradlew.bat` on Windows, since the archive keeps no file's executable mark, and with `JAVA_HOME`, `ANDROID_SDK_ROOT` and `ANDROID_HOME` naming what was found. The first build also downloads Gradle and the libraries that love-android names, so it needs the internet. Its tasks and its result go to the console, under **export**, and a failure shows Gradle's last 40 lines. The package goes to the export folder.
- A game that records the microphone, whose manifest's `audio.mic` is true, LÖVE's `t.audio.mic`, which the project settings' Microphone sets (13.2), is built from love-android's variant that records, `EmbedRecord` in place of `EmbedNoRecord`, such as `bundleEmbedRecordRelease`, whose app asks the player to allow the microphone; love-android's README names it for such a game. Every other game is built without, so a phone asks nothing.
- A build for a store is signed with the author's own key, as love-android's release builds are not signed by Gradle. The key is a file, which keeps the author's games theirs: every update of a game on a store is signed with the same key, so it is kept forever, with its password, and a copy of both. The editor keeps its path for the project in `.onlr/editor.lua`, as `androidKey`, which is this computer's and goes into no export or repository; the Export panel's Key chooses it, a `.jks`, `.keystore` or `.p12`, or Make a key makes one (14.4). The key's password is asked in a popup at each export, in a field that shows dots and copies nothing (OpenECS-std's `ui.field`'s `secret`), and kept nowhere, not even until the next export. The JDK's and the SDK's tools get it in the environment's variable `ONLR_KEY_PASSWORD`, never on a command line, which other programs of the computer may read. `plugins/onlr/android.lua` holds the steps, each a program that runs without stopping the editor:
  - Make a key, `android.makeKey`: the JDK's `keytool -genkeypair` writes a PKCS12 file, of one RSA key of 2048 bits named `upload`, as Google Play names the key that an author uploads with, valid for 10000 days, whose certificate names the author, as the popup asks for, `CN=` and the name. The password needs 6 characters or more, as keytool asks, and is typed twice. A file that is there is never written over.
  - Before the build, which takes minutes, `keytool -list -v` reads the key with the password, `android.keyAlias`, so a wrong password is said at once; its first key that signs, a `PrivateKeyEntry`, signs. keytool runs in English, `-J-Duser.language=en`, whatever the system's language, so its list reads the same.
  - After the build, `android.sign`: an `.aab` is signed with the JDK's `jarsigner`, with SHA-256 and RSA, as Google Play asks; an `.apk` is aligned with the SDK's `zipalign -p 4`, then signed with its `apksigner`, as Android installs only an aligned `.apk` signed so, both of the SDK's newest `build-tools/`, which Gradle's build installs. One password opens both the file and its key, as the keys that Make a key makes have.
  - Google Play signs what it sends to phones with its own key, from the author's `.aab` signed with theirs, its upload key; Play's console says how, and an upload key that is lost is reset there. Another store has no such reset.
- What the build needs, each checked before it starts:
  - JDK 17, exactly, since love-android's Gradle 8.1 runs on no later one: the folder that the setting `onlr.jdk` names, else `JAVA_HOME`'s, else one of the system's usual places whose name holds 17, such as `/usr/lib/jvm/java-17-openjdk/` or `C:/Program Files/Eclipse Adoptium/jdk-17…/`, or an Android Studio's `jbr`, each a JDK 17 when its `release` file says `JAVA_VERSION="17` and it has `bin/java`. Android Studio's own JDK is newer than 17 in its recent versions, so it is seldom the one.
  - The Android SDK: the folder that `onlr.androidSdk` names, else `ANDROID_SDK_ROOT`'s or `ANDROID_HOME`'s, else Android Studio's place, `~/Android/Sdk` or `%LOCALAPPDATA%/Android/Sdk`, when it holds `platform-tools/`, `platforms/` or `ndk/`. Gradle installs the SDK's platform that love-android names, once Android Studio has accepted its licences.
  - The NDK 25.2.9519653, in the SDK's `ndk/` folder. Its guide names too the platform that love-android 11.5a builds against, `compileSdk 34`, as `android.PLATFORM`, and the build tools and command-line tools of the SDK Manager, which an SDK installed by hand needs; the guide of the SDK says that its folder must be writable, since Android Studio's SDK Manager calls an SDK that it cannot write to, such as a system package's in `/opt`, missing or out of date. GUIDE 9 lists the systems' packages of JDK 17 and Android Studio.
  - The usual places of a JDK are each looked at with `fs.info` before `fs.list`, as is the SDK's `build-tools/`: the Export panel finds the needs at every redraw, and `fs.list` warns of a folder that it cannot read.
- A phone runs shaders as GLSL ES, so the build first asks the node preview to check every shader of the project, its `.glsl` files and ira-shaders, apart from `shared/`'s, whose calls a shader takes in (6.8), and the packages', and refuses when one fails, naming it (6.7). The packages' own shaders, which their Lua makes with `love.graphics.newShader`, are not asked about: the samples' tests check them instead, as `check.lua` checks every shader that a game makes as GLSL ES too (16). With no preview, it cannot check, and refuses. It waits ten seconds at most for the preview's answers.
- The package id, such as `com.mystudio.coinrun`, is the app's identity on a phone and on Google Play, and never changes once a game is on Play. It is the manifest's `android.packageId`, which the Export panel's field sets. It starts as the manifest's `id`, LÖVE's identity (3.2), when Android takes it, such as `com.mystudio.coinrun`, which the first Android export writes; a plain id, such as `coinrun`, gives none, and the section Needs shows an error, with what to type, until the author types one, as the owner chose on 2026-12-06 over a `com.example.` before it. The Export panel warns that `com.example` is for trying only. It never changes by itself after the first export, even when the game's id changes. An id that Android does not take, which needs two parts or more between dots, each a letter and then letters, digits or `_`, is refused.
- The manifest's `orientation` says how the game faces a phone: `"landscape"`, the default, as LÖVE's own Android app; `"portrait"`; or `"any"`, which follows the phone as the player turns it, so the game gets LÖVE's `resize` and lays itself out again, as a `push.screen` does (11.10). On Android they are `sensorLandscape` and `sensorPortrait`, which take either side, and `fullUser`, which keeps the player's lock of turning. The project settings' Phone faces sets it (13.2). It is no field of `window`, since LÖVE's `t.window` has none, and the engine adds none of its own there (3.2). A computer ignores it.
- The limits, as they are now: the build with Android's real tools, and the signing with the real keytool, jarsigner, zipalign and apksigner, have not been run by ONLR's tests, which have no JDK, SDK or NDK; the editor's test runs a stand-in Gradle and stand-ins of the four tools (16). A key whose file and key have two passwords is not signed with, since the popup asks for one; Make a key makes none such. One Android build, or key's step, runs at a time. A project whose `manifest.lua` holds a comment is asked about at its first Android export, as every save of it is (4.2), since the export writes the package id.
- Trying a phone's game on the computer, built on 2026-12-04: the Game bar has **Turn** and **Touch**, icons lit while on beside its window dropdown (12.1), which the project's editor settings keep, as `playTurned` and `playTouch`, and which act at the next Play, as the size does. Turn swaps the window's width and height, the size's or the manifest's, so the author sees a game whose `orientation` is `"any"` both ways (`--onlr-turn=1`). Touch makes the mouse one finger (`--onlr-touch=1`): `runner/touch.lua` gives the game LÖVE's events as it polls them, `love.event.poll`, with `touchpressed`, `touchmoved` and `touchreleased` before each press, drag and release of the left button, and the mouse's events with `istouch` true, as LÖVE gives them on a phone; `love.touch.getTouches`, `getPosition` and `getPressure` tell of the finger while the button is down. It stands in for LÖVE's functions in the game that the editor plays only, which is the runner's and no package's; an exported game is LÖVE's own. Limits: one finger, so no pinch; the pressure is always 1; a game that reads `love.mouse.isDown` still sees the mouse, as on a phone, where LÖVE gives both.

### 14.4 The Export panel

- The panel holds two `ui.property` rows (13.1), Folder, the export's folder, and Target, a dropdown of the targets, `.love` file, Linux, Windows and Android (14.3), and below them only the chosen target's sections, Needs and Settings, in a column that scrolls; with no project it shows its empty state. The editor keeps the chosen target for the project in `.onlr/editor.lua`, as `exportTarget`.
- The section Needs lists what the target needs, each a notice (13.1): done with where it is below, or an error with a **Download** button and its size at its right, for what ONLR downloads, such as LÖVE's Windows runtime, or a short guide, for what the author installs or names, such as the folder that `onlr.linuxRuntime` names on Windows, whose name is a link that opens the Settings window there, through OpenECS-std's `settings.show`, so ONLR's plugin names `settings` among its dependencies. Nothing downloads without its button, which says Downloading… while it runs; a second click waits for the same download. The `.love` file needs nothing; Android needs love-android, which ONLR downloads, and JDK 17, the Android SDK and the NDK, each with how to install it (14.3).
- The section Settings holds the target's own settings, which matter only for it, as property rows, such as Android's package id, with a warning while it is `com.example` and an error under Needs while there is none, kept in the manifest, so they travel with the game. Android's also has its Build, a dropdown of Try on a phone (.apk), Google Play (.aab) and Other stores (.apk), and for the last two the Key: a path field whose button chooses the key file in the system's dialog, with a Make a key… button at the row's end, which opens a popup below it that asks for the author's name and the password twice, then the system's dialog for where the file goes, and a notice to keep the key and its password (14.3). Export for Android with a store's Build opens a popup below it that asks for the key's password, with Cancel and Sign. What changes the game itself stays in the project's settings (13.2): the window and its icon, which a notice of Windows names, and `orientation`.
- Then one button across the panel, Export for the target. It is dimmed with ui's `disabled` while a target's needs are missing, and its tooltip and Needs notices say what is missing and where to get it.
- While an export for Android runs, or a download, the panel's rows and its button are dimmed with ui's `disabled`, so no other export starts beside it and its settings are not changed under it; as the owner asked on 2026-12-10. Under them, Exporting shows the export's steps: Step 2 of 3 and its name, the time since it started, which a timer of a second goes on with, a bar of a part for each step, those done in the accent, and the last line of Gradle's that the console shows, such as its task. While Gradle builds, Cancel stops it, through process's `kill`, and the panel says the build was cancelled. A download shows a notice that the panel waits. The limits, as they are now: the steps are those of the export, not a share of its work, since Gradle says not how many tasks it will run; a download shows no share either; and the other targets' exports, which take a moment, are not shown so.
- The functions `onlr.downloadLinuxRuntime`, `onlr.downloadWindowsRuntime` and `onlr.downloadAndroid` do what the buttons do, and `onlr.exportAndroid` what Export for Android does, so a test calls them; `onlr.exportAndroidSigned(password)` and `onlr.makeAndroidKey(path, name, password)` take what the popups ask for, which a test cannot type in the system's dialog.

## 15. LÖVE

### 15.1 Version

- ONLR is made for LÖVE 11.5, and a project names the version it is made for (3.2). Each version of ONLR serves one version of LÖVE. When a project names another, the editor offers to move it to ONLR's, as it does for the engine (3.3).
- The engine avoids the functions that LÖVE's development version, 12.0, removes or renames, so the move to it stays small.
- The limit, as it is now: the editor does not offer the move yet. A project that names another version opens and runs on ONLR's LÖVE as it is, and LÖVE warns at its start that the game was made for another version, since the engine gives it `loveVersion` as `t.version`.

### 15.2 Runtimes

- A runtime is LÖVE for one version and one platform, as files in a folder. The runtime of the editor's own platform is also the LÖVE that the runners run.
- Nothing is downloaded by itself, and ONLR's archive ships no LÖVE (15.3). Each download shows where it is needed, with a button and its size: a target's runtime in the Export panel (14.4), and the editor's own LÖVE in the Game bar, which holds only that button, Download LÖVE 11.5, while no LÖVE is there, as nothing can play; the node views say that the nodes show once it is downloaded, and the console says so once. The function `onlr.downloadLove` does what the button does. Once it is unpacked, the preview starts. So a fresh ONLR needs the internet once, before the first Play.
- Each runtime archive is hosted on ONLR's `runtimes-11.5` release as a plain archive checked against the SHA-256 hash that ONLR ships: `love-11.5-linux-x86_64.tar.gz` (the unpacked Linux runtime), `love-11.5-win64.zip`, `love-android-11.5a.tar.gz`, and `love-11.5-android-src.tar.gz`. Using plain `.tar.gz` and `.zip` archives unpacked uniformly by OpenECS-std's `compress` keeps downloads reliable and lets Windows export Linux builds without AppImage extraction. The editor checks each download against its SHA-256 hash before unpacking, and keeps runtimes in ONLR's data folder in OpenECS's folder, which `ecs.path.data` gives (OpenECS DESIGN 16), by version and platform: `runtimes/11.5/windows-x86_64/love/` in `~/.local/share/OpenECS/tools/io.github.omerfuyar.ONLR/data/` on Linux. Every version of the editor shares it, so a new version downloads no runtime that an older one has. On Linux the editor's LÖVE and the Linux build's runtime are one download.
- A download is unpacked by OpenECS-std's `compress` into `unpacking/` beside `love/` and renamed to `love/` when whole: an unpack that was cut short, by a crash or a full disk, leaves only `unpacking/`, which the next download takes away. The downloaded archive is removed once it is unpacked.
- A platform's runtime is downloaded once at a time: a click that asks for it while it downloads waits for the same download.
- The variable `ONLR_RUNTIMES` names a Lua file that returns what ONLR knows of the runtimes in place of what it ships: for each platform, the address, the file's name, its SHA-256 hash, its size and the folder inside it that holds LÖVE, as `runtimes.KNOWN` in `plugins/onlr/runtimes.lua` writes them. The editor reads the file each time it looks for a runtime, so a test can write it after the editor starts. It is for the tests (16), which serve runtimes of their own, and for trying a runtime before ONLR ships its hash; a user never needs it.
- A setting names a folder to use as a build's runtime instead, such as a LÖVE the user built: `onlr.linuxRuntime` and `onlr.windowsRuntime`.
- Each of these settings takes a path as Windows' Copy as path gives it, such as `"C:\Program Files\LOVE\love.exe"` with its double quotes: the editor takes away the spaces around it and one pair of double quotes around it, which would otherwise be part of the path that the system is given. A path whose own name starts and ends with a double quote cannot be named.
- The runners run the LÖVE that the setting `onlr.love` names, or else the one that the variable `LOVE` names, as the tests set it, or else the downloaded runtime of the editor's own platform: its `AppRun` on Linux, which tells LÖVE where its libraries are, and `love.exe` on Windows. A LÖVE that the system finds as `love` is not used, so the editor plays the game with the LÖVE that it exports with.
- When the runners' LÖVE is a runtime of the editor's own platform, as `LOVE` may name, a build for that platform uses it, and downloads nothing.

### 15.3 ONLR's archive

- ONLR ships as one archive for each platform, which the user unpacks anywhere: `onlr-0.1.0-linux-x86_64.tar.gz` and `onlr-0.1.0-windows-x86_64.zip`. Nothing is installed (0.1).
- It holds the repository's own layout, so the plugin finds what it needs where it does in the repository: `plugins/onlr/`, `packages/` with the engine, `preset.lua`, LÖVE's definitions in `dependencies/love2d/library/` (4.3), and `LICENSE.md`. Beside them:
  | Folder or file      | What it holds                                                                                                    |
  | ------------------- | ---------------------------------------------------------------------------------------------------------------- |
  | `OpenECS/`          | OpenECS's release for the platform, unchanged, with its standard plugins.                                        |
  | `gallery/`          | `samples/gallery` with its packages and without its test: a project to open first (16).                          |
  | `ONLR`, `ONLR.cmd`  | The program that starts the editor: OpenECS with `--preset` naming the archive's preset, and what it is given. `ONLR gallery` opens the gallery, and `--install` adds ONLR to the system's launcher (OpenECS DESIGN 13.9), with the preset's `app.icon`, `plugins/onlr/icon.png`, and its categories, Development and IDE. |
  | `README.md`         | The repository's README as it is at the release: what ONLR is and how to start it.                               |
  | `GUIDE.md`          | The user's guide as it is at the release (17).                                                                   |
- It holds no LÖVE: the editor downloads its own at the first Play, from the Game bar's button (15.2).
- On Windows, `ONLR.cmd` is a command file, so a console window shows for a moment when it starts. A shortcut that `--install` makes starts OpenECS without it.
- `.github/scripts/package.sh` makes an archive: it downloads OpenECS's release, checks it against its SHA-256 hash, and lays it out with ONLR's files. It runs on Linux for both platforms.


## 16. Tests

- The samples are the tests. A sample is a small project that shows one part of ONLR. It has a test of the engine, a test of the editor, or both.
- A sample's test of the engine runs the sample in LÖVE with the offscreen driver; the sample checks itself and ends with a status.
- That test is the sample's `test.lua`, a plain module that the sample's `main.lua` loads when LÖVE gets the argument `--test`. It runs beside the game, a frame at a time, checks the game through the engine's functions, and quits with status 0 when every check passed.
- ONLR is built and tested with [shuild](https://github.com/omerfuyar/shuild), as OpenECS is: `shuild.c` is the build script. ONLR has no C code, so the script compiles nothing. It copies the repository's packages into every sample's `packages/`, as a project holds them (3.1), so LÖVE runs a sample as it is: the engine into each, and the packages that a sample uses, which the script's one list, `SAMPLE_PACKAGES`, names for it, such as bump for `samples/coinrun`. With `--test` it runs the samples' tests, one at a time, and prints pass or FAIL for each with the seconds that it took, into `build/tests/tests.log`; the checks list those times, the slowest first, in the run's log and summary. With `--editor` it starts the editor, and with `--install` or `--uninstall` it runs OpenECS's own with the repository's preset, which adds the editor to the system's launcher or removes it (OpenECS DESIGN 13.9); the entry names the repository's `OpenECS/` and `preset.lua` by their full paths, so moving the repository needs it again. The script is laid out as OpenECS's is, so a person who reads one reads the other: its settings in one `CONFIG`, grouped, its flags in one array that shuild reads and prints the help of, in colour, and `main` first. It turns on none of shuild's choices for compiling, such as `SHUC_ENABLE_INCREMENTAL`, since it compiles only itself.
- The tests share one helper, `samples/check.lua`, which the script puts into each sample's `packages/` too. The repository does not keep those copies; it keeps only a sample's own package, as `samples/graphs/packages/demo/`, whose ira-script tests a package's graphs (11.2). Its `whileTopLoads` runs a function as what loads with the top node runs: `onlr.tree.root` is nil and `onlr.tree.findComponent` finds nothing, as in a top node without the component asked for, so a test checks what a package does before the first root (11.3) in a game that has one. Loading it makes `love.graphics.newShader` check each shader as GLSL ES too, after LÖVE compiled it, and fail when a phone could not run it: so a package's shader that only a computer takes, such as Shädows' uniform with a starting value, fails its sample's test on the computer. A test may change LÖVE's functions; a package never does (11.2).
- The editor runs on OpenECS's `dev`, built and laid out as a release in the repository's `OpenECS/`, which git ignores, as the checks lay it out; OpenECS is not a submodule. ONLR uses what OpenECS's and OpenECS-std's `dev` hold as soon as it is merged there, and waits for no release of OpenECS: a release of ONLR names the release of OpenECS that it holds (17).
- The checks build OpenECS's `dev`, or, on a pull request, OpenECS's branch of the same name when there is one, so a change that spans OpenECS and ONLR is checked before OpenECS's pull request merges. A change of documents alone, the `.md` files of the root, `.agents/` and `.github/`, skips them; a run by hand runs them all. They run the tests with LÖVE's AppImage, checked against its SHA-256 hash and unpacked, as the editor downloads it (15.2). They install the libraries that OpenECS and LÖVE draw with, and leave out the runner's list of Microsoft's packages, which the tests need none of and whose server has refused the update.
- The runner and the link have a sample of their own, `samples/link`, which is no project: a plain LÖVE program that listens as the editor does, starts both runners on other samples, and speaks the link with them. It also checks the Game bar's Touch (14.3) on LÖVE's own events: it loads `runner/touch.lua`, pushes the mouse's events, and checks the finger's that the game polls.
- `samples/graphs` tests the engine's builder of graphs (6.8): the kinds of an ira-script's pins and the wires that join or are refused, its built Lua line by line and the values that it gives with `self`, the block of a line, an ira-shader's built GLSL, its whole shader (`graph.glsl`) and its blocks' pictures (`graph.blockGlsl`) with the lines of the new blocks, each compiled also as GLSL ES, an Output block missing or twice, a property that cannot be an `extern`, and the errors that name their blocks. `samples/shaders` draws an ira-shader beside the GLSL file that does the same, `tint.glsl`, and checks that their pixels are the same to a 255th, that a node's values and a script's change it, that a node without values gets its properties' defaults, that its values are its properties with their options, that its `time` is the engine's, and that a graph that cannot be built is an error that names its file and its block. `samples/scripts` loads an ira-script, `door`, and the plain script `watch`, which it needs, on one node, and checks that they reach each other's properties, that its events run, that its `branch`, `sequence` and `forEach` go as they say, that a `property.get` after a `property.set` reads the new value, that `node:send` runs a `message` and `send` reaches the script, that `print` prints, the Lua that `graph.lua` gives line by line with each line's block, an error at run time and a graph that cannot be built, each naming its block, and the refusals of a second event, of a value carried across flows, by a value wire or a flow wire, and of a loop of flow. `samples/link` asks the preview for the types of blocks and for a built graph, and the editor's test makes a graph in the graph panel (13.9), an ira-shader in the Shader workspace with its Preview panel, its blocks' pictures, a red block and Copy as GLSL, and an ira-script in the Script workspace with its flow, its refusals, Copy as Lua script, and Play of the Script node view's own node file and of the Scene's.
- A sample's test of the editor is its `editortest.lua`, an OpenECS test (OpenECS DESIGN 17.5): it opens the sample, acts as a user would, and checks the files that the editor writes. It runs on a copy of the sample, since it writes the sample's files. The copy leaves out the sample's `.onlr/`, which the editor kept for it on this computer, such as snapping.
- `samples/editor` is a project as the editor writes one, so its test checks that a change and its undo give the first text again. Its `tiled/` holds a map of Tiled's as `.tmx` and as `.tmj`, with a tileset of its own file, which the test brings in as the same node file, its layer of tiles a grid, its object an instance, and its tileset one tileset of `tilesets/` (13.10); and it makes a tileset with New tileset. At its end it makes a new project with File's New project, answering the folder's dialog with the test's `fileDialog` (OpenECS DESIGN 7.7), checks the files that 13.2 names, and opens the sample again.
- The editor's test waits for what it checks, not for a fixed time. After a change on disk, or a question to the preview, it looks again every 0.05 seconds until the check holds, up to a limit of seconds (`waitUntil`), so a fast computer goes on at once and a slow one gets longer. A save is done when Ctrl+S is handled, so it needs no wait. A fixed wait stays where nothing shows that the editor has read a change, such as a file put back as the editor holds it, half a second, more than twice what the watch takes (13.6); where the check is that nothing happened, such as a node file that tries to change the editor's strings; and after the clicks and keys that a timer of the editor follows, such as two clicks kept apart so they are no double click. On the owner's computer, with OpenECS's Debug build, it takes about 76 seconds, the middle of three runs, from 107 when it waited fixed times.
- The tests read nothing that this computer keeps, such as ONLR's runtimes or OpenECS's settings, and write nothing there: a game runs with the user's data folder, where LÖVE keeps a game's saves, in `build/tests/home/data/` (`XDG_DATA_HOME`), and the editor's test runs in OpenECS's own test home, whose data folder holds OpenECS's folder and so ONLR's (OpenECS DESIGN 16, 17.5). The editor's test downloads no runtime from LÖVE's releases, so it needs no network: it makes small runtimes that hold files of LÖVE's names, a `.zip` for Windows, whose `love.exe` is the smallest executable of Windows, so the export writes its icon and details (14.2), and for Linux a stand-in for LÖVE's AppImage, a script that unpacks itself with `--appimage-extract`, serves them from this computer with a LÖVE program of no modules that the test writes, which answers each request in turn with LÖVE's LuaSocket, and writes the file that `ONLR_RUNTIMES` names, which shuild sets to `build/tests/home/runtimes.lua` (15.2). So it needs `zip`, `tar` and `sha256sum`, besides LÖVE. It checks that a build whose runtime is missing downloads nothing, that two clicks of Download for Windows download once, that an unpack cut short leaves nothing behind, and that the executable holds the window's icon and the game's name and version. When `LOVE` is LÖVE's unpacked AppImage, as the checks have it, the Linux build takes the runners' LÖVE, and the test runs the build; with another LÖVE, the Linux runtime is downloaded from the test's server and the test checks the build's files. So the checks cover the download of an AppImage only on a computer whose `LOVE` is not an unpacked AppImage. The test does not check the addresses and hashes that ONLR ships, nor the Game bar's download of the editor's own LÖVE, since `LOVE` names one in every test; that download is the Linux runtime's, which it checks.
- The editor's test checks the Android export (14.3) without Java, the Android SDK or the network of Google's Gradle: it serves a stand-in of love-android and of LÖVE's source, whose `gradlew` is a script that writes, into the place of each task's output, the task it was given, `JAVA_HOME`, `ANDROID_SDK_ROOT`, the project's `gradle.properties`, the files of its assets and the checksum of its icon. The JDK and the SDK are folders, named by `onlr.jdk` and `onlr.androidSdk`, which hold only what ONLR looks for, and scripts in place of `keytool` and `jarsigner`, and of `zipalign` and `apksigner` in `build-tools/34.0.0/`, which write what they were given, and the password from `ONLR_KEY_PASSWORD`; the tools of an older `build-tools/9.0.0/` fail. It checks that the export without love-android downloads nothing, that a shader that fails as GLSL ES stops the export and names its file, and then the `.apk`'s name, package id, orientation, version code and icon, and that the package id is kept in the manifest; then that Make a key refuses a password of 5 characters, makes a `.jks` whose certificate names the author, escaped, and never writes over one, that a wrong password builds nothing, that a game that records the microphone makes the `.aab` of the variant that records, signed with jarsigner, and that a release `.apk` is aligned, then signed with the newest build tools. So the checks do not cover a real build: whether love-android's Gradle, with the JDK and the NDK that 14.3 names, builds the game, and whether the real tools sign it, is checked by hand.
- The inspector saves the rectangles of its elements that have ids in its state, as `rects`, such as `aaaaaa:thing:speed` for A's speed, so the editor's test finds a row by its id, not by a place that changes with every new row. ui does not tell how far a panel is scrolled, so the test brings a row up by folding the sections above it.
- `samples/gallery` is the demonstration, not a test of one part: a project of rooms, one node file each in `nodes/rooms/`, named by its number in the bar and its name, as `12_sound.lua`, one number each, so a room's file and its place in the game agree, that shows what the engine, its packages and the editor do. A bar in its top node goes from room to room, by its buttons or Page Up and Page Down; each room's root has a `room` component with the room's title and what it shows. A significant feature that a game shows goes into the gallery in the same piece of work as the feature: into the room of its part, as the tile map room shows sti's collisions and objects, or a room of its own, a node file whose name orders it among the others, with nothing else to change. A feature of the editor alone, such as a key of the node hierarchy, has no room, since the gallery is a game. Its test only keeps it working: it visits every room, runs it, and checks a few things in each. It has no test of the editor, since an editor test cannot read the preview's nodes.
- `samples/save` tests saving (7.3, 11.15): it changes a player's place and coins, takes a coin, closes a door, changes the top node's settings and spawns a saved bullet and an unsaved spark, saves, loads another root, reads the save, and checks that each comes back as `onlr.saved` says, before the nodes start, that a coin taken before a read stays taken in the next save, the errors of what a save cannot keep, and ONLR's binser's files in the save folder.
- `samples/language` tests translation (7.4, 11.16): the top node's and the root's texts, a script's default and a list are translated when they load, follow a change of the language, fall back, keep their marks, leave a text that a script set, translate what `addComponent` and a new root make, and show their ids without a translator; a language that the folder lacks is an error, and the library sets no global.
- `samples/tilemap` tests `onlr.grid` (11.7): its tileset, its bounds, cells and places, flips, drawing, an animated tile, a cell's properties; `bump.body` and `physics.fixture` on a grid's node, a box and a ball that rest on its tiles, a cell that `set` puts or a row that a script writes colliding at once, and its errors; a lift of tiles on a kinematic body; and a flag, a child instance under the ground's Objects.
- `samples/paths` tests pathfinding (11.18) on a level's grids: places and cells; `astar.finder`'s paths round a collidable wall, round a swamp and through it when its tile's cost is changed, the topmost tile's cost over the one under it, a wall that `set` puts and an empty place, without diagonals and never past a corner, the grids that it reads, and grids that do not lie on one another; what cannot be reached; that each of 1,500 paths on random grids costs what a search of every cell finds, which the library's own heap failed (11.18); `astar.mover`'s walk and `arrived`; and the errors.
- `samples/statemachine` tests state machines (11.17): a guard's machine starts in its initial state, fires events from one state, a list of them and `*`, refuses others, tells its node `stateChanged`, takes the library's callbacks that refuse and wait, makes itself again when a script adds an event, refuses a name that the library's machine has, and ONLR's copy of the library's `can` and `todot`.
- One sample has thousands of nodes. It is the measure of speed: its test reports the time of a frame.
- A change that breaks a sample changes the sample in the same piece of work.

## 17. Versions and releases

- ONLR, its editor and its engine share one version, which `preset.lua` and the engine's manifest name (8.3). It is semantic versioning: before 1.0.0, a minor release may break anything, and a patch release only fixes.
- Each release of ONLR holds one release of OpenECS, which the release workflow names, and the version of LÖVE that it serves (15.1). Between releases ONLR works on OpenECS's `dev`, so a release of ONLR waits for a release of OpenECS that holds what `dev` gave it.
- A release is a tag `vMAJOR.MINOR.PATCH`, such as `v0.1.0`, on `main`, which names `preset.lua`'s version. The tag starts `.github/workflows/release.yml`, which makes the archives (15.3) and their checksums, `SHA256SUMS`, and drafts a release whose description is `.github/release-notes/TAG.md`. It drafts it only of a commit whose checks, the samples' tests and the Lua check, passed: a commit that changed documents alone skips them (16), so Checks is run by hand on `main` before such a tag. A version below 1.0.0 is a pre-release. The owner reads the draft, and publishes it.
- The repository's GUIDE.md always describes `dev`. A release ships its own copy, as it is at the release's commit, in its archive (15.3), so the guide that a user of a release reads describes what they have. It ships README.md so too, not a README written for the archive, and no other document: README.md and GUIDE.md link to DESIGN.md and TODO.md on GitHub, on `dev`, so the same files read well in the repository and in an archive.
- A file's `format` is a number that changes when an older engine or editor cannot read the newer file (4.1). Nothing converts a file of an older format: while ONLR has no users, a new format may break projects.
- `dev` is the default branch, where work is merged. `main` holds what is stable: it changes only through a pull request from `dev`, which the owner merges.

## Glossary

**AppImage.** A way to ship a Linux program as one file. LÖVE's Linux release is one.

**Block.** A step of a graph, such as an event, a branch or an addition, with pins.

**Canvas.** A picture in the graphics card's memory that LÖVE draws into instead of the window.

**Component type.** A Lua file that returns a table with a component's properties and functions.

**Definition.** A LuaLS annotation that tells a code editor a type's fields or a function's parameters.

**Entry.** The table that a node file holds for one node, one component or one change of an instance.

**Frame.** One picture that LÖVE draws: of the game, or of a view.

**Game.** The runner that runs the game when the user plays it: LÖVE's own window, as an exported game.

**GLSL.** The language of shaders that LÖVE compiles on a computer.

**GLSL ES.** GLSL's stricter form, which LÖVE compiles on a phone.

**Graph.** Blocks joined by wires, from which the engine builds code: an ira-script or an ira-shader.

**Ira-script.** A graph that is a component type, in `ira-scripts/`, from which the engine builds Lua.

**Ira-shader.** A graph that is a shader, in `ira-shaders/`, from which the engine builds GLSL.

**Group.** A node that draws with all under it as one, through a component's `drawTree`.

**Library.** Lua code that its author wrote for LÖVE games to use.

**Link.** The connection between the editor and a runner.

**LuaJIT.** The implementation of Lua that LÖVE runs. Its language is Lua 5.1 with additions.

**LuaLS.** The Lua language server, which completes and checks Lua code in code editors.

**LuaSocket.** A Lua library for network connections, which LÖVE ships.

**Metatable.** A table that tells Lua where to look when another table lacks a field.

**Offscreen driver.** A video driver of SDL that opens no window.

**Package.** A library made ready for ONLR: a folder of `packages/` with the library, its components and its node files.

**Pin.** An input or an output of a block, which a wire joins to another's.

**Plugin.** A module that gives OpenECS panels and functions.

**Preset.** The file that tells OpenECS which plugins and panels a tool starts with.

**Preview.** The runner that draws views of node files for the editor's node views, with no window that the user sees.

**Quad.** LÖVE's object for a rectangle of an image, with which LÖVE draws only that part of it.

**Root.** The node that the game runs under the top node, with all that is under it, until a script loads another in its place.

**Runner.** LÖVE, started by the editor on the project: the preview or the game.

**Runtime.** LÖVE for one version and one platform, as files in a folder.

**SDL.** The library through which LÖVE and OpenECS use windows, input and graphics.

**Shader.** A small program that the graphics card runs for each pixel that LÖVE draws, to change its colour.

**Transform.** LÖVE's object for a position, a rotation and a scale together.

**Top node.** The node that the game loads once and keeps, above every root.

**Tree.** The nodes that the game runs: the top node and all under it, the root too.

**Variant.** A node file whose first node is an instance of another node file.

**View.** A node file as the preview draws it: seen from a point, at a zoom and a size.

**Wire.** A line in a graph from one block's output to another's input.
