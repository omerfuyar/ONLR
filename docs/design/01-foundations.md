# ONLR Technical Design: Conventions, parts, projects, and data files

Part of [ONLR Technical Design](../DESIGN.md). Rules and section map are in [DESIGN.md](../DESIGN.md); user guide is in [GUIDE.md](../GUIDE.md).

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

| Layer              | Is                                                                                                              | Written by                         | Uses                           |
| ------------------ | --------------------------------------------------------------------------------------------------------------- | ---------------------------------- | ------------------------------ |
| 1. LÖVE            | The runtime: the window, drawing, sound, input, physics and files.                                              | LÖVE's authors                     |                                |
| 2. Libraries       | Lua code for LÖVE games, such as a library for collision (11).                                                  | Their authors                      | LÖVE, or nothing               |
| 3. The engine      | Nodes, components, properties and the loop (5 to 9).                                                            | ONLR                               | LÖVE                           |
| 4. Components      | What nodes show and do: the engine's own (10), a package's (11.2), and the user's scripts (6) and graphs (6.8). | ONLR, a package's author, the user | The engine, LÖVE and libraries |
| 5. The game's data | The project's manifest and node files, which name component types and hold their values (3, 4).                 | The user, through the editor       | Component types, by name       |

- The engine and the libraries do not know each other. A component is where they meet: it is called by the engine, and it calls a library.
- All three kinds of component are the same thing to the engine. The engine's own and a package's can do nothing that a script cannot. `onlr.shader` and `onlr.screen` read a module of the engine that scripts do not, for the values that a shader's file declares and for push, and a script does the same with its own properties and LÖVE's `shader:send` (6.2), and with a library. The components of sound share a module of theirs (10.2), as a package's or a project's do.
- The editor is not a layer of the game. It is another program: it reads and writes the game's data, and asks the runner (12) what the components declare and how the nodes look. It has tools for the engine's own components, and knows no package (0.1, 11.2).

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
  templates/                the script templates that a new script can start from (13.7)
    enemy.lua
  images/                   assets, in any folders of any name
    player.png
  .onlr/                    the editor's own files for this project
  .gitignore                keeps .onlr/, out/, and packages/ out of git
  .luarc.json               tells a code editor where the definitions are
```

- LÖVE's file functions and its `require` read a game's files only from the game's own folder. So the engine and the files that start it are in the project, and `love mygame` runs it.
- The editor writes `main.lua` and `conf.lua` once, when it makes the project, and again when the user asks for one that is missing (12.1). They are the user's afterwards:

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

- `onlr.conf` gives LÖVE the settings that the project's manifest holds (3.2), those that LÖVE has: a matrix of layers stays the game's. So LÖVE's settings are changed in the manifest, by the project settings panel or by hand, and neither the user nor the editor changes `conf.lua`.
- Both files load the engine as `packages.onlr`, which LÖVE finds in the project's folder as it is. When the engine loads, it adds `packages/` to the places where `require` looks, and answers to the name `onlr` too. LÖVE reads `conf.lua` before any other file of the game, so from then on a script writes `require("onlr")`, and a library is loaded by the name its author gives (11.1).
- `components/` holds the scripts. The editor offers them when the user adds a component, and makes new scripts there. Inside it:
  - A Lua file is a component type: `components/coin.lua` is `coin`.
  - A folder with an `init.lua` is one component type, and the other files in it are that component's own modules, which the editor does not offer: `components/player/init.lua` is `player`, and it loads `components.player.states` with `require`.
  - A folder without an `init.lua` only groups what is in it: `components/enemies/bat.lua` is `enemies.bat`.
  - A file and a folder of one name cannot be side by side, such as `enemies.lua` and `enemies/`, since the name would be a type and a group at once (6.1). The editor says so, and the engine refuses both.
- `nodes/` holds the node files (5). Every Lua file in it, in any folder of it, is one: `nodes/level.lua`.
- `ira-scripts/` holds the ira-scripts, each a component type named by its path, as a script is in `components/`: `ira-scripts/door.lua` is `door` (6.8). `ira-shaders/` holds the ira-shaders, each a Lua file. A GLSL file is in any folder, as an image is (6.7).
- `shared/` holds the user's Lua code that is not a component and that components share: what keeps a value when the root changes, such as a score, and functions that many scripts use. The engine does not read it: scripts load it with `require`, as in any LÖVE game. Its `.glsl` files hold GLSL functions, which an ira-shader calls (6.8). Its name is not taken; a new project has it.
- `templates/` holds the project's script templates: ordinary scripts, which the editor offers for a new one (13.7). No game loads them, so an export leaves them out (14.1). A project starts without the folder.
- `packages/` holds what the game uses and was not made for this game alone, each in a folder of its own: the engine in `packages/onlr/`, packages, and libraries. The user adds to it, by hand or in the editor.
- `packages/onlr/` is the engine's. The editor replaces it when it updates the engine (3.3), so the user does not edit it. Each project holds its own copy, so `love mygame` runs it and an export holds it.
- `.onlr/` holds what the editor keeps for this project on this computer, such as LÖVE's definitions (4.3) and the copies of changes that are not saved (13.6). It is not exported, and not in git: when the editor makes a project, it writes a `.gitignore` ignoring `.onlr/`, `out/`, and `packages/` (while non-engine packages remain declared in `manifest.packages` so opening a fresh clone offers to restore them, 13.2).
- `.mcp.json` and `AGENTS.md` are there once the author made the project ready for AI agents (13.15). ONLR writes only its own part of each, and an export leaves them out (14.1).
- The names `main.lua`, `conf.lua`, `manifest.lua`, `components/`, `ira-scripts/`, `nodes/`, `packages/`, `ira-shaders/`, `templates/` and `.onlr/` are taken. Every other name is the user's.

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

| Field                                                   | Holds                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| ------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `format`                                                | The version of this file's format.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| `name`                                                  | The game's name: its window's title, the name of its exports, and the Windows build's product name (14.2).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| `id`                                                    | The name of the game to the system, such as its saved files' folder: a reversed domain, such as `com.example.coinrun`, or a plain name. New project writes the project's name in lowercase letters and digits.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| `gameVersion`                                           | The game's own version, which the Windows build's executable shows (14.2).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| `loveVersion`                                           | The version of LÖVE the game is made for.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| `startNode`                                             | The node file that the game starts with, as its root (5).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| `topNode`                                               | The node file of the top node, which the game loads once and keeps, and under which each root runs (5). An empty node when left out.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| `window`                                                | The game's window, as LÖVE's `t.window`, with its names: `width` and `height` in pixels, and any other field of it, such as `resizable`, `fullscreen` or `highdpi`. The engine adds none of its own. On a display scaled above 100%, `highdpi` draws at the display's real pixels where LÖVE can: always on Android, and on Linux under Wayland when SDL gives the window its size in units; on Windows it does nothing, and the system enlarges the game's picture. The game's units, its layout and the pointer's place stay the same, as the gallery's 24 rooms and a click showed at a scale of 2 on 2026-12-26. LÖVE draws a game at its own pixels from the window's top left, so a window that the user makes larger, or a full screen, shows empty space around the game; an `onlr.screen` on the top node scales the game to the window (11.10), which the project settings set up in one click.                                                                                                                                                                                                                     |
| `modules`, `audio`, `console` and LÖVE's other settings | As in LÖVE's `t`, under LÖVE's names. LÖVE's `identity` is `id`, and its `version` is `loveVersion`.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| `defaultFilter`                                         | How images are scaled, as `love.graphics.setDefaultFilter` takes it: `linear`, LÖVE's default, or `nearest`, which keeps pixel art sharp. The engine sets it in both players, before anything loads (12.1). With `linear`, an image that is scaled by a number that is not whole, or drawn between two pixels, blends its neighbouring pixels, which blurs small pictures; a game of pixel art names `nearest`. A new project names `nearest` (13.2), since a game of small pictures is the common case for LÖVE, and pixel art blurred by `linear` looks broken, while a large image scaled down with `nearest` only looks rough; a game of large or smooth pictures sets `linear` in the project settings. |
| `fixedRate`                                             | How many times a second `fixedUpdate` is called (6.3). 50 when left out.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| `exclude`                                               | Patterns of files that an export leaves out. A pattern names a path from the project's folder, part by part: in a part, `*` stands for any part of a name; a part `**` stands for any folders, or none, so `**/notes.txt` names `notes.txt` in every folder; and a pattern that ends with `/` names a folder, with all that it holds. A new project starts with ONLR's non-runtime files listed here so the author sees and controls them (14.1).                                                                                                                                                                                                                                                            |
| `packages`                                              | Optional map of package names (excluding `"onlr"`) to `{ version, source }` (`source` is `"onlr"`, `"user"`, or a local label). Kept in sync when packages are added, updated, or removed in the editor, and checked when opening a project so missing packages in `packages/` can be restored with version mismatches and unavailable packages clearly reported (13.2).                                                                                                                                                                                                                                                                                                                                                     |
| `layers`                                                | Optional list of 1 to 16 unique non-empty layer names, such as `{ "default", "player", "enemy", "bullet" }`; defaults to `{ "default" }` when left out. Shared by `physics.collider`, `bump.body`, `shadows.caster`, and `shadows.light` through `onlr.layers` (7.2, 11.3, 11.4, 11.14). Project settings holds the names, and a grid of each of the two below (13.2).                                                                                                                                                                                                                                                                                                                                                                                                   |
| `collisions`                                            | Optional symmetric layer matrix `{ [layerA] = { [layerB] = false } }` controlling which layers collide in `physics.collider` and `bump.body`; omitted pairs collide (`true`). Contradicting explicit values for `(a, b)` and `(b, a)` or unknown layer names fail on load (7.2, 11.3, 11.4).                                                                                                                                                                                                                                                                                                                                                                                               |
| `shadows`                                               | Optional directed layer matrix `{ [lightLayer] = { [casterLayer] = false } }` controlling which caster layers block each light layer in `shadows.light` and `shadows.caster`; omitted pairs cast shadows (`true`). Unknown layer names fail on load (7.2, 11.14).                                                                                                                                                                                                                                                                                                                                                                                                                            |
| `orientation`                                           | How a phone shows the game: `landscape`, the default, `portrait`, or `any`, which turns with the phone (14.3). Only a phone's build reads it.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| `android`                                               | The Android build's own settings: `packageId`, the app's identity, such as `com.mystudio.coinrun`, which the first Android export fills (14.3).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |

- LÖVE's settings are here, and not in `conf.lua`, since two things need them: LÖVE, before it opens the window, and the project settings panel, to show and change them. The editor does not run `conf.lua`, which is the game's code.

### 3.3 Updating the engine

- The editor ships one version of the engine, and works on a project that holds that version. The engine's manifest in `packages/onlr/` names its version (8.3).
- When the editor opens a project that holds another version, differing files in `packages/onlr/`, or no engine, it asks the user, then replaces `packages/onlr/` and logs the update. If the user declines, the project stays closed.
- The editor replaces the folder whole or not at all: it copies its engine into a hidden folder beside it, `packages/.onlr.new/`, and only once the copy is whole does it move the old folder aside, put the new one in its place and remove the old. So a copy that fails, such as on a full disk, leaves the project's engine as it was, says why, and the project stays closed. A package's Update is made the same way (13.11).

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
- So the editor asks before it replaces such a file, with Replace and Keep the file. When it saves several of them, as after a rename of a file that many name (13.7), it asks once, naming ten of them at most: Replace all, Ask for each, or Keep the files. A file that is kept stays as it is on disk, and its changes stay unsaved in the editor, which says so in the console; Play then starts no game, as it plays the files on disk (12.1), nor does an export (14.1). The editor knows such a file when it reads it, by what a save would lose (`format.handwritten`): a comment, besides the first line's, which names the file's type, or an expression in place of a value. A text that differs only in its layout, its line ends or the order of its fields, as an agent or git may write it, loses nothing, so it is saved without a question. In a run without a window nobody is there to ask, so a change of such a file fails, and says why (13.15).
- A file is written with OpenECS-std's `fs.write`, beside the old one as a hidden file of a name of its own that ends with `.new`, which waits until the system has its bytes on the disk and is then renamed over it, so it is never left half-written, also when the computer loses power (OpenECS-std DESIGN 10).
- A file is written in one way only, so the same table always gives the same text, and changes to different nodes, or to fields on lines apart, merge in git:
  - One field on each line, indented by two spaces, and each item of a list on its own line. Lines end with LF.
  - A node's fields in the order of section 5's table, after `format`, and so are the fields of an instance's change (9). A manifest's fields are in the order of section 3.2's table, with LÖVE's other settings in the order of their names. The fields of every other table, such as a node's components and a component's values, are in the order of their names.
  - A key that is a name in Lua is written as it is, and any other in brackets. The keys of an instance's `changes` are paths of ids (9), and are always in brackets: `["c0in7x"] = {` and `["ch3st9/g1nt4k"] = {`.
  - A whole number from -2^53 to 2^53 without a point, such as `250`. Any other number with the fewest digits that read back as the same number, such as `0.1`, and an endless one as `math.huge`, and one that is no number as `0/0`. So the game and the editor read the same value.
  - A text in double quotes, with `\\`, `\"` and `\n`, and every other byte below 32 as three digits, such as `\009`. So the game and the editor read the same text.
- A value that equals its default is left out, and so is each field of a group (6.2) that does, so a file holds only what the user set. In an instance, the value in its base is the default (9).
- A node's `id` is six random characters, lowercase letters and digits, such as `c0in7x`. The editor gives it once, at random, and each start of the editor gives others, so two people who add nodes on two branches do not get the same ones. Nodes are named by id wherever one refers to another, never by their place in a list.
- An id is unique in its file, and no further. When a file holds an id twice, such as after a merge in git, the editor gives one of the two nodes a new id, and warns so in the console, with a link to that node (13.1).
- Two changes on neighbouring lines, such as a node's `name` and its `posX`, and two nodes added at the end of one list of children conflict in git, as in any text. The editor puts such files together by itself (4.4). A node file with git's marks of a conflict does not load: the node view says so, and names the Git panel.
- A field or a component type that the editor does not know is kept as it is, and written back. A node's field that section 5 does not name is written after those it names, in the order of the names.
- LuaJIT cannot read a node file of much more than 30,000 nodes. The editor warns well before a file gets there. A tile map is one component, not a node for each tile.

### 4.3 Definitions

- The first line of each file names its type, such as `---@type onlr.NodeFile`, so a code editor with the Lua language server completes and checks its fields.
- The types are in the engine's source, in the project's `packages/onlr/` (1). LÖVE's own definitions, from [LuaCATS/love2d](https://github.com/LuaCATS/love2d), are a submodule of ONLR's repository, in `dependencies/love2d/`. The editor copies them into `.onlr/love2d/` when it makes a project, and when it opens one whose `.onlr/` lacks them, as a cloned project's does, since git ignores `.onlr/`. So a code editor completes and checks LÖVE's functions in a project's scripts.
- The editor writes `.luarc.json` once, when it makes the project. It names LuaJIT as the Lua version, `.onlr/` as a library, and `packages/` as a place where `require` looks (11.1). It leaves out `templates/` (13.7), so the class of a script template does not join that of a component of the same name, beside `.vscode`, the server's own default. It turns off the warning of a file that is loaded by two names, since `conf.lua` and `main.lua` load the engine as `packages.onlr` and scripts as `onlr` (3.1):

  ``` json
  {
    "runtime.version": "LuaJIT",
    "runtime.path": ["?.lua", "?/init.lua", "packages/?.lua", "packages/?/init.lua"],
    "workspace.library": [".onlr"],
    "workspace.ignoreDir": [".vscode", "templates"],
    "diagnostics.disable": ["different-requires"]
  }
  ```

- A script names its type with an annotation, under the type's name: `---@class player : onlr.Component`.
- The editor writes a definition of `node.components` (6.1) into `.onlr/components.lua`, with a field for each component type of the project, and writes it again when a type is added or removed. So a code editor knows what `self.node.components.player` is.

### 4.4 Merging two people's changes

When git stops because both sides changed a file, the Git panel (13.12) asks the editor to put it together, `mergefiles.merge`, over a merge driver of git's, which every clone would have to switch on; the owner's choice of 2026-12-31. `merge.merge` works on the tables of the three sides, the file before both changes, the user's and the others', so where a line stands in the text does not matter:

- A node is known by its id, wherever it hangs, a graph's block by its id, and a graph's property or function, or a component's item that has one, by its name. A value is known by its field. So two changes of different values never conflict, though they are on neighbouring lines, and neither do two added nodes: the user's comes first.
- A value that one side changed is that side's. A node that one side deleted and the other left as it was goes. A node that one side moved to another parent goes there, with what the other changed in it. A parent that one side deleted stays when the other put a node under it.
- In the lists of names, `tags`, `componentOrder`, `needs`, `exclude` and `layers`, what each side added is there, and what either took out is not. Any other list whose items have no names, such as a component's list of numbers, is one value, as its items mean something by their places.
- Where a graph's block stands is nothing to ask about: when both sides moved it, the user's place holds.
- What both sides changed in different ways is a conflict: a value; a node that one side deleted and the other changed; or a node that each moved to another parent. The Git panel lists each in words, such as `Door › Position X`, with both values as the inspector shows them, and the user clicks one.
- A file that a person wrote in (4.2) is not merged, as its code and comments would be lost: it stays as git left it, with Keep mine, Take theirs and Mark resolved. Nor is a script, which git merges by its lines.
