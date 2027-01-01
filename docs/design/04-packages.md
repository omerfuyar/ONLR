# ONLR Technical Design: Libraries and packages

Part of [ONLR Technical Design](../DESIGN.md). Rules and section map are in [DESIGN.md](../DESIGN.md); user guide is in [GUIDE.md](../GUIDE.md).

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

- **Kept:** bump for collision of boxes, beside `physics` for every other shape (11.3, 11.4); anim8 (11.5); flux and tick (11.8); baton (11.9); push (11.10), which the engine wraps since 2026-12-22; SUIT (11.13); Shädows (11.14).
- **Built:** binser, for saving the game (0.2, 7.3, 11.15), smiti18n, for translation (7.4, 11.16), and lua-state-machine, for state machines (11.17), on 2026-12-08.
- **Removed:** STI, for tile maps, on 2026-12-09: the owner chose the engine's `onlr.grid`, a layer of tiles on a node, with Tiled's maps brought in by the editor's Import (11.7, 13.10).
- **Built:** astar, for pathfinding (11.18), on 2026-12-09, in place of Jumper, which the owner approved on 2026-12-08: Jumper costs only the distance, and the owner wanted cells that cost more, such as a swamp.
- Typing and effects of a text are `onlr.text`'s and `onlr.typing`'s own, built on 2026-12-08 (10.1), in place of SYSL-Text, which would be a second system of text beside it (rule 3).
- **Left out**, with the rule each breaks:

  | Library                       | Rule    | Why                                                                                                                                                               |
  | ----------------------------- | ------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- |
  | slick                         | 3       | Collision beside bump and `physics`: bump does boxes, and `physics` every other shape. Its licence is MPL-2.0 too.                                                |
  | LDtk's loaders                | 3, 4, 6 | Levels beside the grids' tiles (11.7). One is archived and sets a global; the other cannot read a file inside a `.love`; LDtk's releases stopped in January 2024. |
  | bitser                        | 2, 3    | Its buffers use LuaJIT's FFI, which its README calls slow where the JIT is off, as on Android and iOS, and not endian-safe. binser does its job.                  |
  | Talkies                       | 1, 4    | Sets the global `msgFifo`; one queue of dialogue for the whole game, laid out in the window's space, which calls `setDefaultFilter` while it draws.               |
  | Love-Dialogue                 | 1, 3, 5 | Its own characters, frames, tweens and transitions, beside anim8 and flux; no licence file.                                                                       |
  | Erogodic                      | 5, 6    | No licence file, only a "public domain" badge; no commit since 2020.                                                                                              |
  | narrator                      | 2       | Parsing Ink's `.ink` files needs lpeg, a compiled module.                                                                                                         |
  | Shöve                         | 4       | Replaces LÖVE's `setCanvas`, and sets the default filter for the whole game. A fork of push by another author, not its successor.                                 |
  | Retained interface libraries  | 1, 3    | Each keeps its own tree of widgets and their layout, beside ONLR's nodes. SUIT's widgets keep their state on their nodes.                                         |
  | Scene managers, such as roomy | 1, 4    | Their own scenes, beside a root (5); roomy's `hook` replaces LÖVE's callbacks.                                                                                    |
  | lovebird                      | 4       | Replaces the global `print`. Its job is the editor's console and inspector while the game plays (12.6).                                                           |
  | lurker                        | 4       | Replaces `love.update`, `love.draw` and `love.keypressed`. Its job is the editor's, which reads a changed file again (12.5).                                      |
  | jprof                         | 4       | Sets the global `_prefix`, and needs the global `PROF_CAPTURE`. Measuring is OpenECS's profiler's, and the measure skill's.                                       |
  | love-loader, lily             | 3       | Loading in a thread is the engine's own: `onlr.tree.loadAhead` (7.5), which knows the files that a node file names.                                               |

| In `packages/bump/`            | Is                                                                                                                                                                                                                      | Read by                                                                           |
| ------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| `manifest.lua`                 | The manifest, which describes the package (4.1).                                                                                                                                                                        | The editor. The game never loads it.                                              |
| `init.lua`                     | Code: one line that returns the library.                                                                                                                                                                                | The game, at `require("bump")`.                                                   |
| `bump.lua`                     | The library's definitions (4.3), named as the package, and written with it, since most libraries ship none.                                                                                                             | A code editor only.                                                               |
| `library/`                     | The library's own files, with its licence, changed by ONLR where a package needs it (below).                                                                                                                            | The game, through `init.lua`.                                                     |
| `components/`                  | Component types, one in each file: `world.lua` is `bump.world`, and `body.lua` is `bump.body`.                                                                                                                          | The game, when a node file names the type.                                        |
| `ira-scripts/`, `ira-shaders/` | Graphs (6.8), beside the scripts: an ira-script of `ira-scripts/door.lua` is the type `bump.door`, as a script of `components/` would be, and an ira-shader is named by its path, `packages/bump/ira-shaders/glow.lua`. | The game, as the project's graphs; the editor, which opens them in a graph panel. |
| `nodes/`                       | Node files that the package ships, which a project holds as instances (9).                                                                                                                                              | The game and the editor, as the project's node files.                             |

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

- The package's `version` is its own, and grows whenever ONLR changes the package, such as a component of it, even with the same library; its `license` is that of ONLR's files in it. The library's own version, where it comes from and its licence are in `library`, so the editor can tell a newer package from a newer library, and offer either (below). A library that names no version gives its last commit. `commit`, the full SHA of the commit of the library's repository whose files ONLR's copy was made from, lets the copy be compared with it, and a change of ONLR's in `library/` be told from the library's own, whatever the version names. Every package wrapping a third-party library records one, and the engine's copy of push names its commit in its `ONLR.md` (11.10), checked against each library's history, where each copy's files are that commit's, apart from the changes that its `library/ONLR.md` lists.

- **ONLR's packages are packages like any other**, as OpenECS's standard plugins are to its core (OpenECS DESIGN 20), and as the owner settled on 2027-01-02. They use what anyone's package can use, the engine's functions, LÖVE and the manifest's fields, and the engine and the editor neither know nor favour them (0.1). So a package reaches the editor in these ways alone, each open to every package with no change in the engine or the editor:
  - the properties of its components, whose kinds give the inspector its controls (6.2, 13.4);
  - the engine's own components that they need, such as `onlr.shape` and `onlr.grid`, whose tools the author then uses for them (6.6, 13.3, 13.10);
  - what its components draw in the node view, and what they say of themselves there (6.5);
  - what its manifest lists: `messages`, `matrices` and `parts`, below.

  A new way is made for what several packages could give. A mark that asks for the very properties and functions of one package's type is no such way, though any package could write it.
- A package whose components send messages with `node:send` (11.3) lists them in its manifest's `messages`, each a `name`, its `arguments`, `"other: node, nx: number, ny: number"`, as a Message block's are, and a `doc` that says when it is sent: `{ name = "contact", arguments = "other: node, nx: number, ny: number", doc = "The body touched another; nx and ny point away from the other" }`. The list of blocks of an ira-script offers each under Event, in a submenu of its package (6.8), so a graph gets a contact without knowing its name. The engine's manifest lists its own, `typed`, `waiting`, `typingEnd` and `tileChanged`. A message that a package sends and does not list still reaches a Message block that names it.
- A package whose components read which layers meet (7.2) declares each such table of the project's manifest in its own manifest's `matrices`, so the editor shows a grid for it in Project settings, and none in a project without such a package (13.2): `{ name = "collisions", symmetric = true, on = "%s and %s collide", off = "%s and %s pass through each other" }`. `name` is the field of the project's manifest, `symmetric` says that two layers meet both ways or not at all, and `on` and `off` are what a box's tooltip says, with the row's layer in place of the first `%s` and the column's in place of the second. Where the two ways differ, `rows` and `columns` say whose layers they are, as `light` and `shape` of `shadows`. bump and physics both read `collisions`, which shows once. So a package of anyone's gets its grid the same way.
- A package that gives ready nodes lists them in its manifest's `parts`, and the editor offers them in its Parts panel and in Add part (13.16): `{ name = "Button", file = "button.lua", doc = "A button with a text" }`. `file` is a node file in the package's `parts/`, and its picture is the file beside it with the ending `.svg`, a square drawn in `currentColor` as ui's icons are; a part without one shows the icon of a node file. An entry without a name, or whose file is not there, is passed over.
  - A part is copied into the game's node file, and is no instance of the package's: its text, its size and its look are the author's to change, and an update of the package changes no menu of a game.
  - Its file is a node file as any other, so the package's author makes it in the editor and copies it there, but it is none of the project's: no list of node files holds it, a click opens it as code, and no export holds it (14.1).
  - As with `matrices`, a package of anyone's gives its parts the same way.
- A user or third-party package's `manifest.lua` may also declare optional remote update fields: `source` (an `https://` URL to a remote `manifest.lua`, or a GitHub repository `https://github.com/<owner>/<repo>`), and in the remote manifest optional `archive` (`.zip` or `.tar.gz` URL, absolute or relative to `source`), `sha256` (expected SHA-256 hex digest verified before unpacking), and `inside` (subfolder prefix inside the archive holding `manifest.lua`). Code comes over `https://` alone, as over `http://` anyone on the way could change it and its checksum; this computer's own server, `localhost`, may serve it, so an author can try an update. A GitHub repository whose manifest names no `archive` offers its latest release: the version is the release's tag, not the head's, which may not be released yet; the archive is the first `.zip` or `.tar.gz` attached to it, else GitHub's own of its files; and the head's `sha256` counts only when both name one version. An archive whose own manifest names another version than was offered is its author's mistake, and is offered again at each check, so the console says so. The Packages panel checks these only when the user clicks **Check updates** (13.11).
- The manifest and `init.lua` stay two files. The editor reads the manifest as any data file (4.1), which cannot load the library. So the manifest describes the package and holds none of its code.
- `library/` holds the library's code. A package adapts its library with the library's public functions and the ways that it offers to be extended, such as SUIT's `draw` of a widget, where they do what the package needs. Where they do not, ONLR changes the library's code itself, in the package's `library/`, rather than working around it in a component or waiting for the library's author: a library that sets a global, a fault, or a function that the package needs and the library lacks, such as flux's `stop` of a group (11.8). ONLR maintains such a copy, and keeps no change for its author; decided by the owner on 2026-12-08. A change keeps every rule of this section, and the library's own documentation true: it adds and fixes, and renames or changes no documented function, so a user who knows the library still knows it (11.1). Each change is marked in its code with `ONLR:`, and a note in `library/`, `ONLR.md`, says what was changed and how to change a newer version the same way, so the copy can still take its author's newer versions. `flux`, `tick`, `moonshine`, `suit`, `shadows`, `binser`, `statemachine` and `astar` are so, and the engine's push (11.8, 11.10, 11.11, 11.13, 11.14, 11.15, 11.17, 11.18). A package never replaces one of LÖVE's functions, nor reads or writes a library's fields that its documentation, or its `ONLR.md`, does not give.
- A component type is one file, since its name is its file's (6.1). The names start with the package's: `bump.body` is `packages/bump/components/body.lua`. A package's ira-script is a type of the same names, read with its scripts into one space, so a script and an ira-script of one name are refused in a package as in the project, and Add component shows it beside the package's scripts, with the package's mark (13.4). Decided with the owner on 2026-12-07, so a package can ship a component as a graph; built that day, tested by `samples/graphs`, whose own package, `packages/demo/`, git keeps. The files panel shows a package's graph and script as the project's, as their kinds' folders match at any depth (13.7). A graph's Calls list a package's ira-scripts' Messages under the package, as `sum:boost` under Packages › demo, as they list the project's under My code (6.8); built on 2026-12-08. The types are written as scripts are (6), and the editor offers every one of them (13.4).
- A node file of a package is named by its path, as the project's are: `packages/bump/nodes/box.lua`.
- A package adds nothing to the engine and changes nothing in it. A game uses a package's library with its components, without them, or both.
- A package may wrap a system of LÖVE's own instead of a library (above), as `physics` wraps `love.physics` (11.4). It has no `library/`, no `init.lua` and no definitions file, since a script calls LÖVE as it always does. A module that its components share is a file of the package's own, which they require by its path: `physics/find.lua` is `require("physics.find")`. Its manifest has no `library`.
- The editor's Packages panel copies a package into a project when the user adds it, and deletes its folder when the user removes it (13.11). In the project, the package is the project's own copy, and an export holds it, so a game removes those that it does not use.
- The editor adds ONLR's own packages only, as the owner chose on 2026-12-09: ONLR's are in its `packages/`, beside the engine (2.2), each as a project holds it. A package of the user's, or of anyone's, is copied into `packages/` by hand, and the panel lists it as the project's own, with no Update.
- The user does not change a package in the project, as they do not change the engine (3.1). To change one of its components, they copy it into `components/` under another name. When ONLR ships a newer version of a package that a project holds, or its files differ from ONLR's (or the user packages folder's) copy, the panel offers **Update**, and updating replaces the package's folder whole and syncs `manifest.packages`.
- The manifest is written as the package's folder comes, goes or changes. One that a person wrote in (4.2) keeps its text: there the package's entry is a change that waits for a save, which asks.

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
  local world = onlr.tree.findComponent("bump.world")
  if not world then
    error(("bump.body on %s finds no bump.world: add one to a node, such as the root node"):format(self.node.name), 0)
  end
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

- **What a root has one of** is a component of the root (5): here `bump.world`. It is made with the root and ends with it, so each root has its own, and its node file keeps its settings. It is not a module that lives through the whole game. A component that needs it finds it with `onlr.tree.findComponent`, and a tree without one is an error that names the component, its node and the world, as a missing need is (6.6); the type names it in `needs` with `where = "tree"`, so the inspector says so before the game runs (13.4). A second world, of a node file that is held in another, is not used.
- **The top node** loads before the root (5), so a game whose top node holds a body, such as a player who outlives the levels, puts the world on the top node too. `onlr.tree.findComponent` finds the top node's world first, so every root's bodies collide in it, and a world in a root's file is not used. The physics and shadows packages do the same (11.4, 11.14).
- **What the library must be told** is told by the component, in its `enable` and `disable` (6.4), and in its `nodePaused` and `nodeResumed` when its node is paused.
- **A value has one owner** (0.1): the box is the node's `onlr.shape`, which the body needs and reads each time it uses it, so a paint draws the same box that collides, and a script that resizes the shape resizes the box. The node's scale sizes the box. bump's boxes do not turn, so a turned node's box is the straight rectangle around its turned shape, which collides where its corners are not, and the body says so once with `onlr.warn` (7.2), which names its node; a shape of another kind is an error that names the node. bump asks for each box to be added to its world; the body does that while it runs, so the user does not, and a node that is turned off collides with nothing. On a node with `onlr.grid` in place of a shape, the body is the grid's collidable cells, a box for each, which the grid owns as the shape owns its outline (11.7): the body needs one of the two (6.6).
- **Where a node is** has one truth: the node's own place (5). A library that keeps a place of its own, as bump does for each box, holds a copy, and the package's component keeps the copy in step. After `move`, the node takes the library's answer. When a script sets the node's place itself, the component tells the library, in its `update`. The body compares the box, read from the shape's values, with its copy at each frame, and makes no garbage when they are the same. A `bump.body` with `static = true` registers its box in the world when enabled, skips checking or updating node transforms on `update`, and raises an error on `move()` (leaving `packages/bump/library/bump.lua` unmodified). Matching `physics.collider` (11.4), `bump.body` has `sensor` (`false` by default; when either overlapping body has `sensor = true`, bump responds with `"cross"` instead of `"slide"`) and `layer` (`"default"`, `pick = "layer"`): non-colliding pairs in `manifest.collisions` return `nil` from bump's filter so they pass through with no blocking and no `contact` message, and unknown layer names error naming the component and node. Both `bump.body` and `bump.world` declare `conflicts` with their `physics` counterparts (`physics.body`/`physics.collider` and `physics.world`).
- **What a script asks of the library** is a function of the component: `body:move(x, y)`. Each public function, of a component and of the definitions (11.2), has a `---` comment, with its `---@param` and `---@return` lines, so a graph's Calls list it (6.8), and a helper of the file, without one, stays its own. The script names the body in `needs` (6.6), so its node always has one.
- **What the library reports** reaches scripts with `node:send`, as a function that the script defines: `contact(other)`. Both nodes of a contact are told.
- **What the editor shows** is `bounds`, for choosing the node, and `drawMarks`, for the outline. Here the shape gives both (10). A component that draws in the game draws in the node view as the game would at its start, through `drawEditor` or, for a group, `drawTreeEditor` (6.5); what moves with time plays there while its node is chosen, through `updateEditor`.

What every package does beyond the sample:

- **A script's change applies by itself.** A script or a tween changes a component's property as a field, and the component takes it in the next frame, or when a script next calls it: it compares the values that it gave the library with its properties, without making garbage, and gives the library what differs. No component asks a script to call a function to apply a change. Only a property that says what happens when the component starts, such as `autoPlay` or `anim8.animation`'s `first`, is read then alone.
- **Who moves a node.** A component whose library keeps a place moves the node by the library's rule, by the kind of its body: a body that the library moves, such as a dynamic body of Box2D or a bump body after `move`, owns its node's place, and a script or a tween that sets it moves the body there at once. A body that the library does not move, a kinematic or static one, follows its node, so a tween or an animation moves a platform, and the body carries what stands on it. A component that sets another's property each frame, as `anim8.animation` sets its sprite's `quad`, owns that property, and says so.
- **Time.** A component moves on in `update` by the time of each frame, as animations, tweens, timers and particles do; one that steps a simulation steps in `fixedUpdate` (8.1), as physics does; one that follows what moved, as a sound's listener and a camera's follow do, moves in `lateUpdate`.
- **Pause and turning off.** A node that is turned off stops all that its components do in their library: its bodies leave their world, its sounds pause, its widgets and particles neither draw nor take the pointer, and turning it on goes on from where they were. A node that `setPaused` pauses (6.4) is frozen in time: its sounds pause, its particles, animations, tweens and timers hold, its bodies stop and keep their speed, and its widgets draw but take no pointer; resuming goes on from there. What moves on in `update` holds by itself, as a paused node gets none; `audio.source` pauses its sounds in `nodePaused`, and `physics.body` makes its body inactive, LÖVE's `Body:setActive(false)`, so Box2D leaves it out of its steps and contacts and it keeps its speed, while its world neither moves it nor follows its node.
- **Groups.** A component that draws its node and all under it, a group (5), changes only those nodes, and never what drew before its node: what a group darkens, blurs or shades is its own nodes, so a group does what its place in the tree says. It draws where the drawing is, so a camera above it moves, turns and zooms it as it does any node (10), measures with the size of what it draws into, the window or an `onlr.screen`'s canvas (11.10), and nests in any other group.
- **An area.** A component that covers an area of its node takes it from the node's `onlr.shape`, as a body, a caster, an emitter and a widget do, so the user sizes each with the Shape tool (13.3), which knows the engine's own components alone. A package marks nothing for the editor to drag, as the owner decided on 2026-12-28. What is no outline of the node, as a light's radius, a sound's distances and a joint's anchors, is a number of the inspector, and `drawMarks` shows it.
- **Events** reach scripts with `node:send` (11.3), named for what happened, in the past or as a thing: `contact`, `clicked`, `changed`, `animationEnd`, `animationMark`, `soundEnd`, `particlesEnd`, `tileChanged`. The first argument is the other node, when there is one, and each package says what follows.
- **Errors** name the component, its node and what is wrong, and say what to do when it is not plain, as the world that a top node lacks does.

### 11.4 Packages of LÖVE's systems

A package of LÖVE's own system follows 11.3 too. The first is `physics`, which wraps `love.physics`, LÖVE's Box2D. LÖVE asks the game to make a world, bodies, shapes and fixtures, to keep them in step with what it draws, and to route Box2D's callbacks; the package's components do that, so a node gets physics by its components alone:

| Type               | On                                  | Does                                                                                                                                                                                                                         |
| ------------------ | ----------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `physics.world`    | The root                            | The root's one world, with its gravity, as `bump.world` is (11.3). Each root has its own; a body of the top node needs one on the top node (11.3).                                                                           |
| `physics.body`     | A node                              | A body: static, dynamic or kinematic. While the game runs, a dynamic body moves its node, and a kinematic one follows it.                                                                                                    |
| `physics.collider` | The body's node, or a node under it | Its node's `onlr.shape` (10), or each collidable cell of its `onlr.grid` (11.7), fixed to the nearest body above it, with its `friction`, `restitution`, `density`, `sensor`, and `layer` (`manifest.collisions`, 3.2, 7.2), applied to LÖVE's fixture. |
| `physics.joint`    | The body's node, or a node under it | A joint of its `kind`, hinge, weld, distance, rope, prismatic, wheel, friction, motor, pulley, mouse or gear, that connects two bodies (or two hinge/prismatic joints for a gear). |

- A collider creates the Box2D fixture from the node's own outline, which `onlr.paint` draws and a shadow caster casts (10), so the user sizes it once. On a grid's node it builds fixtures from the grid's collision shapes (`grid:getCollisionShapes()`, 11.7): adjacent aligned boxes (full cells or half-tiles) merge horizontally and vertically into single fixtures so sliding bodies do not catch on seams, and per-tile slopes, circles, polygons, and lines become their matching Box2D shapes; a changed cell makes again only the fixtures that it touches. A fixture stands where its node is in its body's node, not where the body is: a moving kinematic body is a step behind its node, so what changes while it moves would else stay beside its place. A rectangle is Box2D's box, a circle its circle, a polygon its polygon, and a line its edge, or its chain of more than two points, which the collider's `loop` closes from its last point to its first. A body turns around its node's place, so a box centred on it has the shape's `origin` at its middle. `physics.body` and `physics.collider` declare `conflicts = { "bump.body" }` and `physics.world` declares `conflicts = { "bump.world" }`.
- A collider's `layer` (`"default"`, `pick = "layer"`) maps 1-to-1 to Box2D's native 16-bit `fixture:setFilterData(categoryBit, maskBits, 0)` using `onlr.layers.bit(layer)` and `onlr.layers.mask("collisions", layer)` (3.2, 7.2), on both shape fixtures and grid fixtures. Changing `collider.layer` or calling `onlr.layers.set("collisions", ...)` updates the fixture's filter data before the next step with zero allocations; an unknown layer name errors naming the component and node.
- A collider and a joint, except a mouse or gear joint, name `physics.body` in `needs` with `where = "above"` (6.6), so a collider or a joint without a body on its node or above it is an error when it loads, and the inspector warns of it, with Add here, which puts the body on its own node, and Add on root.
- A node has one component of each type (5), so a body of many colliders holds them on nodes under its own, each with its shape. The user builds a body's outline by placing nodes in the editor. A collider takes its node's place, angle and scale in the body when the body starts. (`body.colliders` lists all attached `physics.collider` components.)
- The world steps in its `fixedUpdate` (6.3). Before each step, a body follows its node by its `type` (11.3): a kinematic body takes the speed that brings it to its node's place and angle in the step, so a script, a tween or an animation that moves a platform's node moves the platform, and it carries what stands on it; a static or a dynamic body whose node a script moved or turned goes there at once. After the step, each dynamic body sets its node's place and `rot`. So a kinematic body is moved by moving its node: a speed that a script sets on it with LÖVE's `setLinearVelocity` is replaced at the next step. `meter` is how many pixels are a meter, which love.physics is told when the world is made, and `gravity` is in pixels a second, each second, which a script changes as a field: the world sets it before its next step.
- `body:get()` and a collider's `get()` give the `love.Body` and `love.Fixture` of love.physics, for all of LÖVE's own functions on them, such as `applyLinearImpulse`: the package wraps LÖVE and hides nothing of it.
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
  - a gear joint couples two existing `hinge` or `prismatic` joints named by `joint1` and `joint2` with a non-zero `gearRatio` (negative reverses direction, tuned live via `setRatio`, separate from pulley's `ratio` which enforces `min = 0.01`) and `collide`. Its node needs no body of its own; it joins once both target joints are active and cleanly unjoins and rejoins whenever either target joint stops or recreates.
  In the node view, a ring marks a joint's place, with a line to its `otherAnchor` or to the other body, for a pulley along its rope, and for a gear to both joints. The anchors are numbers of the inspector, and the line shows where they lie.
  `other` is for all but the gear joint, and `collide` for all but the mouse joint. A joint is made when its targets run, and ends when either stops, as Box2D ends a joint whose body or target joint is destroyed; it is made again when that target starts again. `get()` gives the joint of love.physics.
- Before each step, each body sets what a script changed since the last one, so a script changes physics as it changes any other field:
  - a body's properties, such as `type` or `gravityScale`, and a fixture's, such as `friction`, with LÖVE's setters;
  - a fixture whose node moved, turned or scaled under its body, as an animation might move it, or whose shape changed, such as a resized box, is made again, since Box2D's shapes do not change;
  - a joint whose node moved under its body, or whose `kind`, bodies, `collide`, anchors, `axis` or `ratio` changed, is made again, since Box2D takes them only when it makes a joint; the values that tune it, such as a motor's speed, a limit or a spring, are set on it without making it again.
  A fixture or a joint made again starts afresh: Box2D's contacts with it begin again, and a distance or a rope that was as far as they were when joined takes the distance that they are now.
- The limits, as they are now:
  - A body checks each fixture and joint before each step, also when nothing changed: it compares the values that they are made from with those of the last check, kept in a list, and sets only the properties that differ, with setters that each type makes once. So a step makes almost no garbage, and costs a little for each body.
  - A joint's `otherAnchor` and `otherGroundAnchor` are taken in the other body's node's space when the joint is made. A node under the other body that moves does not move them.
  - `meter` is LÖVE's one setting for every world, set when a world is made. A script that changes it afterwards changes nothing, as Box2D's bodies were sized by the old one.

### 11.5 Animations of a sprite sheet

`anim8` wraps kikito's anim8, which cuts an image into a grid of frames and tells which frame shows at each moment. Its one type, `anim8.animation`, needs `onlr.sprite` on its node (6.6) and draws nothing: each frame it copies the rectangle of anim8's frame into the sprite's `quad` (10), and the sprite draws it. So the sprite's colour and origin, and the node's place, turn and scale, hold for every frame, and a scale of -1 on x flips the animation.

| Property                    | Is                                                                                                                                                                                                                    |
| --------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `grid`                      | A group: `frameWidth` and `frameHeight`, a frame's size in the image's pixels, and `left`, `top` and `border`, where the first frame starts and the space between frames, as `anim8.newGrid` takes them.              |
| `animations`                | A list of animations, each a `name`, whether it `loop`s, and its `frames`: a list of runs of the grid, each its `columns` and `rows`, such as `"1-4"` and `"1"`, and the `duration` of each of its frames in seconds, with a `mark` for its first frame when it has one. The name, the columns and the rows are `required` (6.2): a new run starts empty, and one left empty is an error that names its animation and its run. |
| `first`                     | The animation that plays first. Empty, the first of the list plays.                                                                                                                                                   |
| `followStates`              | Whether the animation named as each state that the node's state machine enters plays (below). Off by default.                                                                                                          |

``` lua
-- components/player.lua: chooses the animation by what the player does
function Player:update()
  local animation = self.node.components.anim8.animation
  animation:play(love.keyboard.isDown("right") and "walk" or "idle")
end

function Player:animationEnd(name)
  print(name .. " ended")
end

-- a frame of the punch is marked hit, in the Animation workspace (13.14)
function Player:animationMark(name, mark)
  if mark == "hit" then
    self:hurtWhatIsNear()
  end
end
```

- `play(name)` plays an animation from its first frame. The one that plays already goes on, so a script may call `play` each frame; `play(name, true)` starts it again. A name that is not in the list is an error.
- An animation that does not loop stops on its last frame, and its node is told `animationEnd(name)` (11.3). `isPlaying()` says whether one plays; `pause()` and `resume()` hold its frame and go on.
- A frame may have a mark, a name such as `hit` or `step`: when the animation comes to the frame, its node is told `animationMark(name, mark)`, once each time. A run's `mark` is its first frame's, so a marked frame starts a run, and the mark goes with its frame when the frames are put in another order. The marks are told when the component updates, not inside `play`: the first frame's at the next update, those of the frames that a long update went past each in turn, and the last ones before `animationEnd`. When the answer to a mark plays another animation, the rest of the first one's marks and its end are not told.
- `followStates`, off by default, plays the animation named as each state that the node's state machine enters, from `stateChanged` (11.17), also the state that the machine starts in; a state without an animation of its name changes nothing. The owner chose the switch on 2026-12-31 over a field for the animation in each state's box: the names are enough, and the two packages need not know each other.
- An animation plays its runs one after another. So a frame that shows longer, such as a punch's hit, is a run of its own with its own `duration`, and an animation that goes on in the next row of the sheet is two runs: `"7-8"` of row `"1"`, then `"1-4"` of row `"2"`.
- A range read backwards plays backwards: `"4-1"`. A run's frames are taken row by row, as anim8 takes them.
- A script that changes the sprite's image or a property, a run's `duration` too, changes what plays: the component compares them with what it made the animations from, each frame and when a script calls it, without making garbage, and makes them again when one differs. The animation that plays goes on at its frame, or, when it is gone, the first plays. A change of `first` alone makes nothing again.
- Two animations of one name are an error. One with no runs, as the editor makes a new one, stops no other, and `play` refuses it.
- `get(name)` gives anim8's animation, the current one without a name, for all of anim8's own functions on it, such as `gotoFrame`.
- The limits, as they are now:
  - The node view shows the first frame of the animation that plays first, through `loadEditor` (6.5), and plays it while its node is chosen, through `updateEditor`; one that does not loop starts again at its end there, and tells no node. A sprite without an image shows nothing, and a range that the grid lacks marks the node.
  - The animation moves on in `update`, by the time of each frame of the game.

### 11.6 Particles

`particles` wraps LÖVE's particle systems, as `physics` wraps `love.physics` (11.4): it holds no library. Its one type, `particles.emitter`, is a system at its node. Its properties are the system's settings, named as LÖVE's setters name them, so `emission.rate` is `setEmissionRate` and LÖVE's wiki explains each: the `image` of a particle (a small white circle without one), `bufferSize` and `insertMode`; `area` and `directionRelativeToCenter` (below); `emission`, a group of `rate`, `lifetime` (LÖVE's emitter lifetime) and `particleLifetime`; `motion`, a group of `direction`, `spread`, `speed`, the accelerations and `linearDamping`; `look`, a group of `size` and `sizes`, `sizeVariation`, `colors`, `rotation`, `spin`, `spinVariation`, `relativeRotation`, `customOffset`, and `offset` (rotation pivot in image/frame pixels from top-left when `customOffset` is on; defaults to the image or frame center when off); and `frames` (below). A setting that LÖVE takes as two numbers, a least and a most, is a group of `min` and `max`. The groups part the settings in the inspector, which folds each (13.4), in place of headings.

- A particle's size and colour over its life are a curve and a gradient (6.2) (similar to Unity and Godot), from its birth at the left to its end at the right: `sizes`, a `curve` from 0 to 1, times `size`, the most, so making every particle larger is one number and the curve keeps its shape; and `colors`, a `gradient` whose stops' alpha fades it. LÖVE's `setSizes` and `setColors` take up to eight values, which it spreads evenly over a particle's life and blends straight between, and a script cannot reach one particle. So the emitter reads the curve and the ramp at those eight places, 0, 1/7 and so on to 1, and gives them to LÖVE. A smooth curve and a smooth ramp look as they are drawn; a sharper shape is coarser, as below. `sizeVariation` is LÖVE's: each particle goes through a random part of `sizes`, up to all of it at 1. Chosen by the owner on 2026-12-08, in place of lists of up to eight sizes and colours: one way to shape them, and a list of evenly spaced values is a curve whose points are evenly spaced.

- A particle may go through the frames of a sprite sheet over its life, from the first at its birth to the last at its end, as LÖVE's `setQuads` does. The image is cut by a grid as `anim8.animation`'s is (11.5), in the group `frames`: `width` and `height`, 0 for the whole image, and the `columns` and `rows` that it takes, such as `"1-4"`, `"4-1"` backwards, or empty for all, row by row. Each frame shows for an equal part of the particle's life, so there is no duration. A range that the image lacks is an error.
- `area` says where the particles start: at the node, `none`, or in its `onlr.shape`, a rectangle or a circle: everywhere in it, `uniform`, mostly in its middle, `normal`, or on its edge, `border`. The emitter needs the shape while it has an area (6.6), and gives LÖVE's `setEmissionArea` what the shape says: LÖVE's distribution for its kind, half its width and half its height, and its middle, which the shape's `origin` moves. LÖVE's `normal` takes a deviation, which gets half of those halves, so 19 of 20 particles start inside the shape along each axis. A polygon or a line is an error that names the node, as LÖVE has no such area. A script that sizes the shape sizes the area from the next frame. With `directionRelativeToCenter`, a particle flies away from the middle, turned by the `direction`. The outline is the shape's since 2026-12-28, as the owner decided (13.3), in place of LÖVE's `dx`, `dy` and angle as numbers of the emitter's own. For an ellipse, a circle's node is scaled more along one axis.
- `space` says where the particles live. In `world`, a particle stays where it was emitted, as smoke does: the system follows its node, turns its `direction` and its area with the node, and sizes the area by the node's scale. In `local`, the particles move, turn and scale with their node, as a ring around a player does.
- With `autoPlay` it emits from its start, as a sound plays with its own (11.12). A script calls `play()`, `stop()`, `emit(count)` and `reset()`; `emit` works also on a stopped emitter, as an explosion needs. The function is `play`, not LÖVE's `start`, which the engine calls at a component's start (6.4).
- When it stops emitting, at the end of its `emission.lifetime` or at `stop`, and its last particle dies, its node is told `particlesEnd()` (11.3), once until it emits again. A node that plays an explosion destroys itself there.
- `getCount()` gives the particles that live, and `get()` LÖVE's system, for all of LÖVE's own functions on it, such as `setQuads`.
- A script that changes a property, such as `emitter.emission.rate = 50`, a group's field or a list's colour, changes the system: the emitter compares its properties with what it set the system from, each frame and at `play` and `emit`, without making garbage, and sets them all again when one differs. The particles that live keep what they had. `autoPlay` is read only when the emitter loads.
- The node view shows the system after it has run for a particle's lifetime, at most 5 seconds, made once and kept until a value changes (6.5). While its node is chosen, the picture goes on emitting, through `updateEditor` (6.5). The view of the running game (12.6) shows the game's own particles. It also draws a cross at the node; its area is the outline that the shape draws, which the Shape tool drags (13.3).
- The limits, as they are now:
  - In `world`, the node's scale sizes the area and not the particles; and a node that a parent's uneven scale skews has an area turned by its x axis, as LÖVE cannot skew one.
  - The emitter sets its system's place and area at each frame, so what a script sets of them through `get()` does not stay: it moves the node, or sizes the shape.
  - A node that is turned off draws nothing, and its particles stand still until it is on again.
  - The node view's picture moves only while its node is chosen, and is drawn at the node also for a `world` emitter, so moving the node moves the particles that it emitted.
  - LÖVE reads `sizes` and `colors` at eight even places of a particle's life and blends straight between them: a step of the curve or of a ramp in steps blends over a seventh of the life, and a bump of the curve narrower than that may be lost. The curve's grid has a line at each of the eight places, its option `columns` of 7, as the owner asked on 2026-12-08; the ramp marks none, as OpenECS-std's `ui.gradient` has no grid.

### 11.7 Tiles

A layer of tiles is a node with the engine's `onlr.grid` (10) (similar to Godot 4's TileMapLayer): its cells are a value of the node file, and its tiles come from a tileset, a data file of `tilesets/`. A level of a ground, walls and treetops is three such nodes, drawn by their `z` as every node is (5), so a player walks between the ground and the treetops by its own `z`, and a coin, a door or an enemy is a node of the level, an instance of its node file (9), which the node view shows, chooses and moves as any node. The grid is the one owner of its tiles (0.1): it draws them, a script reads and sets them, and `bump.body`, `physics.collider` and `astar.finder` read them (11.3, 11.4, 11.18), as they read `onlr.shape`. Chosen by the owner on 2026-12-09, in place of STI, whose maps a package drew and whose objects a package made, so the editor would have had to know a package's rules to show them (TODO, Libraries). Tiled's maps come in through the editor's Import, which makes a node file and tilesets of them (13.10).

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
    physics = { body = { type = "static" }, collider = {} },
  },
},
```

- **A tileset** is a data file in `tilesets/`, the project's or a package's: one image, cut into tiles of `tileWidth` by `tileHeight`, with `margin` pixels at its edges and `spacing` between tiles, numbered from 1 at its top left along its rows. `tiles` lists the tiles that have something of their own: `properties`, the game's values by their names; `animation`, frames of a tile and its seconds, which play in turn; and optional `shapes`, a list of collision shapes in tile-local pixels using `onlr.shape`'s vocabulary (`kind = "rectangle"|"circle"|"polygon"|"line"`, with `x`/`y`/`width`/`height`, `x`/`y`/`radius`, or `points` and optional `loop`). Entries or animation frames whose tile number is above the tileset's count (for instance after enlarging its tiles) are skipped cleanly when loaded, and grids skip cells whose tile number is above the tileset's count without crashing. A tile collides (`tileset:isCollidable(tile)`) when it has `shapes` (which replace the full-tile box) or `properties.collidable == true` (full-tile box). `cost` sets what a step into a walkable tile costs a path (11.18); a game reads any other property with `grid:getTileProperties(column, row)`. Its name is its file's. A tileset is one image: a collection of images (similar to Tiled's collections), is not one, and Import makes its tiles that are placed as objects nodes with `onlr.sprite` (13.10). A property of the kind `tileset` names one, which the component gets loaded, an `onlr.Tileset` of its image cut into LÖVE quads and its tiles, with `getProperties(tile)`, `getShapes(tile)`, and `isCollidable(tile)` (6.2); components that name one file share it.
- **The cells** are `cells`, a `list` of texts, a row on a line from the top, each the row's cells from the left, parted by spaces: a tile's number, 0 for none. A row that `cells` lacks, or that ends early, is empty there. So a changed tile is a changed line in git, and Undo, Save, instances and variants work for cells as for any value (9). A cell keeps Tiled's flips after its number: `h` flips the tile across, `v` down, and `d` along its diagonal, Tiled's way of turning a tile, which with `h` or `v` turns it by a quarter, so `12hd` is the tile 12 turned clockwise. `columns` and `rows` are the grid's size; a cell's size is its tileset's tiles', so one value has one owner (0.1). The grid's top left corner is at its node's place, the node's turn and scale turn and scale it, and a camera above it moves it, as every node.
- **Drawing.** The grid draws its cells with one of LÖVE's sprite batches, as `onlr.sprite` draws an image, multiplied by its `color`. Each filled cell keeps its `SpriteBatch` slot index (`_slots`) and cleared cells push their slots onto a free list (`_free`) with zero scale (`batch:set(slot, 0, 0, 0, 0, 0)`), so changing individual cells via `grid:set` or row edits updates only the changed cells in O(1) instead of rebuilding the whole batch (measured offscreen on a 200×200 grid: 6.83 ms → 0.042 ms per single-cell edit). A full rebuild runs only when the tileset, grid dimensions, or `cells` table identity changes. Animated tiles move on in `update`, and in the node view while the node is chosen (6.5). The node view draws it as the game does (6.5), and its edge while it is chosen.
- **Grid properties.** `properties` is a `list` of custom properties on the whole grid, each a `name`, `kind` (`"string"`, `"number"`, or `"bool"`), and its value (`text`, `number`, or `flag`), edited in the inspector and imported straight from Tiled tile-layer properties (13.10).
- **Scripts.** `grid:get(column, row)` gives a cell's tile and its flips, `"hv"`, from 1; `grid:set(column, row, tile, flips)` sets one, which writes its row's text again, so a save keeps it; `grid:getProperties()` gives the whole grid's custom properties as a table, `grid:getProperty(name)` gives one (or `nil`), and `grid:setProperty(name, value)` sets or removes one; `grid:getTileProperties(column, row)` gives a cell's tile's properties from its tileset; `grid:getShapes(column, row)` gives the cell's collision shapes in grid-local pixels transformed by its flips; `grid:getCollisionShapes()` gives all collision shapes across the grid with adjacent aligned rectangles merged horizontally then vertically, a list that no one else changes; `grid:followCollision()` gives what follows them, whose `changes()` gives the shapes that went and those that came since it was last asked, all of them at first; `grid:toTile(x, y)` gives the cell at a place of the world, and `grid:toWorld(column, row)` a cell's top left corner in the world; `grid:getCellSize()`, `grid:contains(column, row)`, `grid:getVersion()` (a revision counter bumped whenever cells or grid dimensions change), and `grid:getTiles()`, every cell's tile as rows of numbers, for what reads many at once, as `astar.finder` does.
- **A changed cell** tells the grid's node `tileChanged(column, row)` (11.3): at once for `set`, and at the grid's next `update` for a row of `cells` that a script wrote itself, of each cell that differs, gathered in a list that the grid keeps and empties, so a frame makes no garbage. `bump.body` and `physics.collider` on the node make again the shapes that the cell touches, so a wall that a script puts stops a body in the same frame, and `astar.finder`'s next path goes round it (11.18). The gallery's Paths room puts and takes walls so, and the `tilemap` sample's test checks it (16).
- **Collision.** `bump.body` and `physics.collider` need `onlr.shape` or `onlr.grid` (6.6). On a grid's node they build collision from `grid:getCollisionShapes()` (merging adjacent aligned full-tile and half-tile boxes automatically, and transforming per-tile `shapes` by each cell's `h`, `v`, `d` flips):
  - The grid keeps its shapes between changes. A row's rectangles join to runs, and the runs of rows below each other to shapes. A changed cell reads its row's runs again and changes only the shapes of the runs that differ, which are the same that a whole reading makes; a shape that no change touches stays the same table, and so its box and its fixture stay, and a body that rests there is told of no new contact. Measured offscreen on a checkerboard of 100 × 100 cells, one `set` takes 0.08 ms with `physics.collider` and 0.05 ms with `bump.body`, where building all again took 47.6 ms and 10 ms. Another tileset, size or `cells` table reads the whole grid.
  - `bump.body` adds a box in bump's world for each merged rectangle (including aligned half-tiles), transformed into world space. For non-rectangle tile shapes (slopes, polygons, circles, lines), `bump.body` uses each shape's axis-aligned bounding box and logs one `onlr.warn` naming the node and tile (matching rotated nodes, 11.3). Each box carries `node`, top-left `column` and `row`, and span `columns` and `rows`, and inherits the body's `sensor` and `layer`. Its node does not move by `move`, which is an error: a script moves the node, and the boxes follow it, put again when it moved. `getBoxes()` gives a list of its boxes.
  - `physics.collider` builds a Box2D fixture on the nearest body above for each merged rectangle and each circle, polygon, or edge/chain tile shape (11.4): a static body makes a level's walls and slopes without internal box seams, and a kinematic one a moving tile platform. `get(column, row)` returns the fixture covering that cell.
- **Parallax.** Any layer or node group under an `onlr.camera.view` — a tile grid, a background sprite, or a subtree of props — gets parallax by adding `onlr.parallax` (`factor`, `origin`; section 10). Tiled Import attaches `onlr.parallax` to layers whose `parallaxx` or `parallaxy` differs from 1 (13.10).
- The limits, as they are now:
  - Orthogonal grids only.
  - An instance's change of `cells` replaces the whole list, as a `list`'s does (9): a variant of a level that changes a tile keeps every row, and a later change of its base's tiles does not reach it. A variant that adds tiles adds a grid's node of its own over the base's, which keeps them apart.
  - A tileset's image is read once while it is loaded, and again when any file changes on disk in the editor's preview, as its image may be the one.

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
- `tweens` is a `list` of named tweens editable in the inspector: each has a unique non-empty `name`, `property` (`"position"`, `"rotation"`, `"scale"`, or `"alpha"` on sibling `onlr.sprite`/`onlr.paint`/`onlr.text`/`onlr.grid` colors), `relative` (offset vs absolute for position, rotation and scale), target (`to`, `angle`, or `alpha`), `duration`, `delay`, `ease` (any flux easing name or `"curve"` with a `curve` property), `loop` (`"none"`, `"repeat"`, or `"pingpong"`), and `autoplay`. Empty or duplicate tween names error on load and `play` (matching `anim8.animation`), and are skipped by the node view preview and marks. Entries with `autoplay` on start in `start()`, `tweens:play(name)` starts one by name and returns its `flux.Tween` (so `:oncomplete` chains), and `tweens:stop(name)` stops one named tween cleanly.
- In the node view, while a node with `flux.tweens` entries is chosen, `drawMarks` draws anchored dashed motion paths, rotation arcs and scale outlines in parent space at the node's saved pose, and `updateEditor` previews the valid tweens live (different properties simultaneously, same-property entries sequentially). Deselecting the node, toggling Motion off, editing the node, or sending bounds calls `resetEditor` (6.5), so the node snaps back to its exact saved transform and alpha without mutating saved data. While it moves the node there, its `movesNode()` gives true (6.5), so a `suit.layout` above leaves the node to it.
- `tweens:to(obj, time, vars)` is flux's own: it moves any table's numbers, the node's `posX` as a sprite's `color[4]`, and returns flux's tween, whose functions chain: `ease`, `delay`, `onstart`, `onupdate`, `oncomplete` and `after`. A tween of a value that another tween moves takes it over.
- `ease` takes one of flux's eases by its name, such as `"quadout"`, or a `curve` property (6.2), `:ease(self.swing)`, whose y at each part of the time is the part of the way: a curve from 0 to 1 eases as a name does, one with a step holds, and one whose handle takes it past 1 overshoots and comes back, as `backout` does. It also takes a function of the part of the time, `function(p) return p * p end`. At its end the tween is at its value, whatever the curve's last y. ONLR's copy of flux takes them, as its `library/ONLR.md` says. The gallery's Tweens room slides a box by a curve. Built on 2026-12-08, as the owner chose that day.
- `timers:delay(fn, seconds)` and `timers:recur(fn, seconds)` are tick's own, and return tick's event: `:stop()` on it ends one timer, and `:after(fn, seconds)` chains another.
- `stop()` ends every tween or timer of the node; `tweens:stop(obj)` ends those of one table or one named declarative tween (`tweens:stop("open")`). A stopped tween stays where it is, and calls no `oncomplete`. It is safe to call in a tween's or a timer's own function, as is flux's `stop` of one tween and tick's of one event: the packages ship ONLR's copies of flux and tick (11.2), which, while a group updates, only mark what stops and take it out after the walk, where the libraries took it out at once by moving another into its place, which updated one twice or broke the walk. `library/ONLR.md` of each says how to change a newer version the same way.
- `count()` gives the tweens or the timers that wait or run.
- The limits, as they are now:
  - A tween or a timer moves on in `update`, by the time of each frame, never in `fixedUpdate`. A tween of a physics body's node fights the body's own motion (11.4).
  - A tween ends with the node of its component, not with the table that it moves. A tween of another node that is destroyed goes on moving numbers that nothing reads, until it ends.
  - Scripted `tweens:to(...)` calls and `tick.timers` do not preview in the node view, as it runs no `update` (6.5); declarative entries in `flux.tweens`'s `tweens` list preview live there while chosen.

### 11.9 Input actions

`baton` wraps tesselode's baton, which reads keys, mouse buttons and joysticks as a game's own controls. Its one type, `baton.input`, is a player's controls. A script asks for a control by its name, such as `jump`, and never for a key, so the game's keys are set in one place, in the inspector, and a gamepad works as the keyboard does.

| Property                    | Is                                                                                                                                                    |
| --------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| `controls`                  | A list of controls, each a `name` and its `sources`, as baton writes them, apart by commas: `key:left, key:a, axis:leftx-, button:dpleft`.            |
| `pairs`                     | A list of pairs, each a `name` and the four controls that are its `left`, `right`, `up` and `down`, read as one stick. Each is `required` (6.2).      |
| `deadzone`, `deadzoneShape` | How far a stick moves before it counts, and whether a pair's deadzone is a `"circle"` or `"square"`.                                                  |
| `joystick`                  | Which joystick is this player's, by the order they were connected: 1 is the first, and 0 reads none. Two players are two nodes, of joysticks 1 and 2. |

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
- A source of no kind, and a pair that names no control or leaves one empty, are errors that name them when the input loads, as baton itself does not check them. A control that is not there is baton's error when a script asks for it.
- `getJoystick()` gives the joystick that is the player's, or nil, and `getPlayer()` baton's player.
- An ira-script reads the input as a script does, by its calls (6.8): Get Component of `baton.input`, then its `get` of a pair, whose `x` and `y` Combine makes a vector, of length 1 at most, as baton keeps a pair, so movement by four keys is Get Component, Get, Combine and Multiply by the speed, and a gamepad's stick works too, slower when tilted a little. Decided with the owner on 2026-12-22: baton is how a graph reads input, as it is a script's, and the engine has no blocks of keys of its own.
- The limits, as they are now:
  - `pressed` and `released` are true for one frame. A script that reads them in `fixedUpdate` misses them in a frame with no fixed step, and sees them twice in a frame of two (3.2).
  - A script on a node that updates before the input's node reads the controls of the frame before.
  - The mouse's place and its wheel, and touches, are not sources: baton reads the mouse's buttons only. A script reads them with LÖVE's own functions.
  - A joystick is chosen by the order of connecting, not by its name or its id.
  - The inspector takes the sources as text. It does not listen for a key to bind.

### 11.10 Scaling to the window

The engine's `onlr.screen` wraps Ulydev's push, which draws a game at a fixed size, such as 320 by 180, and scales it to the window, with bars where the window's shape differs. Scaling to the window is what nearly every game needs, so it is the engine's, as sprites and cameras are (11.2), and no package to add: push was a package until 2026-12-22, when the owner made it the engine's, so its library is in every project and every export, about 10 KB. ONLR's copy of push is in the engine's `library/push/`, with its licence, its `ONLR.md` and `definitions.lua`, its definitions for a code editor, which an export leaves out (14.1); the game reaches it only through the screen. The screen is a group (5): on the top node, it holds the whole game, so every root draws at the game's size. The manifest's `window` stays the window's size, and the screen's `width` and `height` are the game's.

- `mode` says how the game's size is found, so a game picks the way that suits it (similar to Godot's stretch aspects and Unity's Canvas Scaler), asked for by the owner on 2026-12-06: `fixed`, the default, is `width` by `height`, scaled to the window with bars where the shapes differ; `window` is the window's size divided by `divide`, a whole number, so 1 draws at the window's pixels and 2 makes each pixel of the game a square of 2 by 2, and a larger window shows more of the game, as many pixel-art games do; `expand` keeps at least `width` by `height` and adds to the side where the window's shape is longer, so no bars show and nothing stretches, as phones of many shapes need; `keepWidth` and `keepHeight` keep that side and give the other as the window's shape does, as a side-scroller keeps its height. Every mode but `fixed` follows the window: a resize sets push up again for the game's new size. `Screen.sizeFor(mode, width, height, divide, windowWidth, windowHeight)` gives the size, rounded to whole pixels, and `screen:getGameSize()` the size now; the screen sets the engine's screen to it, `onlr.setScreenSize` (10), so a camera and an `onlr.anchor` under it take it. `stretched` matters to `fixed` alone, as the others take the window's shape.
- `pixelPerfect` scales by whole numbers only, so each pixel of the game is a square of the window's, as pixel art needs; `stretched` fills the window with no bars; `borderColor` is the bars' colour, which ONLR's copy of push draws around the game, so the game where nothing draws shows LÖVE's background, not the bars'. ONLR's copy also leaves the window's mode as the manifest made it, with its setting `keepwindow`; push set the mode at each setup, where LÖVE may make the window anew (11.2). `scaling` chooses how the game is scaled. With `"draw"`, the default, push scales the drawing itself and cuts it to the game's rectangle with a scissor, so what the game draws is drawn at the window's pixels: text (10) and large images stay sharp. With `"canvas"`, the game draws into a canvas of the game's size, and push scales the canvas, as pixel art needs, so each pixel of the game is a block of the window's. A canvas of the window's size would make the screen do nothing but draw the bars, so it is not offered. A game of pixel art sets `scaling` to `"canvas"` and turns `pixelPerfect` on, and sets the manifest's default filter to `nearest` (3.2), so the scaled canvas is not blurred. `screen:hasCanvas()` says whether `scaling == "canvas"`.
- A place in the window, such as the mouse's, is not a place in the game: `screen:toGame(x, y)` turns it into one, or nil on a bar, and `toReal` turns it back. So a click under a camera is `camera:toWorld(screen:toGame(love.mouse.getPosition()))`.
- `Screen.placeFor(width, height, pixelPerfect, stretched, windowWidth, windowHeight)` gives where the window shows the game, as push places it, and `screen:getSafeArea()` the part of the game that a phone's notch and rounded corners leave free, in the game's pixels (10): what the window hides, less the bars beside the game, which may hold all of a notch.
- A camera under the screen takes the game's size, unless its own `width` and `height` are set (10).
- The window's new size reaches the component as LÖVE's event `resize` (6.3).
- push is one table for the whole game, so a game has one screen: a second that starts to run while one runs is an error that names the first one's node.
- In the node view, the screen draws its frame, green, as a camera draws its own (10), at the game's size for the manifest's window. The grey frame of every node view is the game's screen too, with its name and size (13.3). So the screen names its own frame only where the two differ, as for a screen on another node than the top node, and while its node is chosen.
- `get()` gives push, for its own functions, such as `setShader`, which draws the scaled game through a shader at the window's size.
- The project settings set it up in one click, Scale to the window, under the window's Resizable and Fullscreen, which say what they do without it. The click names `nodes/top.lua` the top node when the manifest names none, the file that is there, as a reset of Top node leaves it, or a new one, and gives the top node an `onlr.screen` of the manifest's window size, so the game keeps the size it was made at and is scaled from it. Once the top node has a screen, the settings say so in place of the button. The node file and the manifest change as one, which Ctrl+Z takes back; a new top node's file stays, as files that the user makes do.
- The limits, as they are now:
  - What `love.draw` draws, after the nodes (8.1), is at the window's pixels and is not scaled.
  - With `scaling == "canvas"`, everything under the screen draws at the game's size, text too. A game that wants text at the window's size there draws it outside the screen, or in `love.draw`.
  - A script changes `width`, `height`, `pixelPerfect`, `stretched` and `scaling` as fields: the screen sets push up again before it next draws, or turns a place with `toGame` or `toReal`. Setting it up makes push's canvas anew, so a script does not change them each frame. `borderColor` is set at each draw.
  - With `scaling == "draw"`, the game's place in the window may fall between two pixels when the scale is not whole, which `linear` blurs a little; `pixelPerfect` keeps it whole.

### 11.11 Screen effects

`moonshine` holds vrld's moonshine's effects as shader files, which `onlr.shader`'s passes name (10): blur, glow, a vignette, a CRT's glass and others, in `packages/moonshine/effects/`. The owner chose on 2026-12-02 one way to shade a group, and on 2026-12-22 how: `moonshine.chain` and its effect components are gone, and each effect is a GLSL file whose values are its parameters, with moonshine's defaults in their notes (6.7): `blur.glsl`, `boxblur.glsl`, `chromasep.glsl`, `colorgrade.glsl`, `crt.glsl`, `desaturate.glsl`, `dmg.glsl`, `filmgrain.glsl`, `godsray.glsl`, `pixelate.glsl`, `posterize.glsl`, `scanlines.glsl`, `sketch.glsl` and `vignette.glsl`, and a glow's `glow-bright.glsl` and `nodes.glsl`. So the package has no component and no code of its own, and a game shades a group with moonshine's effects, its own shaders and ira-shaders alike, in one list of passes, which a script changes as any other.

- Single-pass effects are plain `.glsl` files in `packages/moonshine/effects/`, chosen directly on a pass of `onlr.shader`. Effects that need several passes — `blur.lua` (two passes of `blur.glsl`, across and down), `boxblur.lua` (two passes of `boxblur.glsl`) and `glow.lua` (`glow-bright.glsl`, two passes of `blur.glsl`, and `nodes.glsl` with blend `add`) — also ship as ready-made node files in `packages/moonshine/nodes/` with `covers = "picture"` and their passes configured, using ONLR's regular node/instance system (9, 11.2).
- A screen effect wants `covers = "picture"`, so its pass shades the picture of the nodes, not each draw. When any pass declares `extern Image nodes` (such as a glow), `onlr.shader` draws the nodes into a picture automatically even if `covers` is `draws` (10).
- The effects measure with `love_ScreenSize`, the size of the picture that the pass draws into: the window, or the screen's canvas under an `onlr.screen` with `canvas` (11.10), and with the engine's `dpiscale` (6.7), how many of the screen's pixels each of the game's is, so a blur's reach, a pixelate's squares and the grain are in the game's pixels at any size of the window and on any screen, and nothing of LÖVE's is replaced. At a density of 2 or 3, a blur takes as many steps as at 1, each of 2 or 3 of the screen's pixels, so it costs no more on a phone.
- An effect reads the colours as the nodes drew them (10), so what a desaturate greys stays as bright as it is, and what is transparent stays so. Those that mix pixels, `blur.glsl`, `boxblur.glsl`, `chromasep.glsl`, `godsray.glsl` and `pixelate.glsl`, count each by its alpha, so a blur's soft edge does not darken. moonshine's desaturate mixed the alpha with its grey, and its chain cleared to the background colour, so a desaturated box let what drew before it show through; the port keeps the alpha.
- `library/ONLR.md` says how the files were made from moonshine's code, for a newer version: the blurs loop up to a fixed size, `sigma` 10 and `radius` 20, as GLSL ES needs; film grain and sketch read noise from a function of the pixel in place of moonshine's random texture, and film grain moves with `time`; `fastgaussianblur` is left out, as `blur.glsl` does what it did; and `dmg`'s four colours are values, the first Game Boy's by default, in place of its named palettes. moonshine's `fog` effect is not shipped: its file names no licence, and it was translated from another's code. The rest are MIT, or in the public domain, as moonshine's files said.
- `samples/effects` checks that every file makes a shader on the computer and in GLSL ES, and what desaturate, colorgrade, a blur, a glow and a vignette do; the gallery's room Effects draws through four of them, which its checkboxes turn on and off.
- The limits, as they are now:
  - A glow adds onto its nodes as they drew, so the passes before it are not in what it adds back, as they were in moonshine's chain.
  - Each pass of a blur samples up to 61 pixels, and a glow is four passes: a large group on a weak phone pays for each.

### 11.12 Sound

`audio` wraps LÖVE's own sound, `love.audio`, as `physics` and `particles` wrap theirs (11.4): it holds no library. LÖVE plays a file through a source, which a game makes, plays, loops and stops by hand; the package's components do that at a node, so a sound is placed and set in the editor.

| Type             | Is                                                                                                                                                                                                                       |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `audio.source`   | A sound at its node. LÖVE decodes it whole when it loads, its `static` source, for short sounds such as a jump or a coin; or, with Stream, streams it as it plays, its `stream` source, for music and other long sounds. |
| `audio.listener` | Where the game hears from: LÖVE's one listener, at its node.                                                                                                                                                             |
| `audio.mixer`    | The game's volumes: every sound's, and that of each kind of sound, such as music and effects.                                                                                                                            |

- Streaming is part of the `sound` property's value (6.2): the inspector shows a Stream toggle beside the file. Music is a source with Stream, `autoPlay` and `looping` on, not a type of its own (0.1), as the owner chose again on 2027-01-01 when songs that fade over were added: what a song needs is what any sound may use. By default a source waits for a script.
- Its properties are LÖVE's setters' names: `sound`, `autoPlay`, `looping`, `volume` and `pitch`, its `kind` (below), `fade`, `part` and `variation` (below), and `place`, a group for a sound with a place: `positional`, `attenuation`, a group of `reference` and `max` as `setAttenuationDistances` takes them, `falloff`, `rolloff` and `fade`. A value that a script or a tween changes, such as music's `volume` that flux fades out (11.8), reaches LÖVE in the next frame.
- A script calls `play()`, `pause()`, `stop()`, `isPlaying()`, `seek(seconds)`, `tell()` and `getDuration()`, which are LÖVE's, and `get()` for LÖVE's source itself, such as for `setFilter`. `play` plays on a sound that is paused or fades out, as LÖVE does; `playNew()` plays a new copy over those that play, as shots and footsteps need, and gives its source. `stop` stops the copies too.
- **A part of a file.** The group `part` holds, in seconds, where the sound starts, `from`, where it ends, `to`, 0 for the file's end, and where a loop goes back to, `loopFrom`, so a song's intro plays once. They are the source's, not the file's, as the owner chose on 2027-01-01, so two nodes may play different parts of one file, as two sprites show different parts of a sheet. `seek`, `tell` and `getDuration` count in the part.
  - A whole file plays as LÖVE plays it. A part of a short sound is cut out of the decoded file once, for every node that plays it. A part that streams, and a loop that goes back to another place than its start, is decoded piece by piece into one of LÖVE's queueable sources (`voice.lua`), about three seconds ahead, so it goes round without a gap, also over a frame that takes long.
- **Fades.** `fade` is the seconds in which a sound fades in at `play` and out at `stop`; 0, the default, is at once. `play(seconds)` and `stop(seconds)` take another time for once. A sound that fades out has stopped: `isPlaying` says no, and a `play` meanwhile fades it in again from where it is.
- **Variation.** The group `variation` makes a sound different each time that it plays. Its list `more` holds other sounds that may play in place of the main one, each with a `chance`. The chances add up to 1, as the owner chose on 2027-01-01: the main sound has what the others leave of it, and when they are more than 1, each has its share of their sum. With `order` `in turn` they play one after another, the main one first, and the chances count for nothing. `pitch` is how far the pitch may go up or down, 0.05 for 5 %, and `volume` how much quieter it may be. A sound of `more` plays whole, as `part` is the main sound's.
  - The chances are drawn from the package's own numbers, so a game that seeds `love.math` has the same ones with sound as without.
- When a sound plays to its end, its node is told `soundEnd()` (11.3), and not at `stop`. A node that plays a last sound and goes destroys itself there.
- A node that is turned off pauses its sounds and its copies, and turning it on plays them on (6.4). Its destroy stops them, so a level's sounds end with the level, and music on the top node plays on through every level (5).
- A sound with a place, `positional`, plays from its node's place in the world, and follows it: louder near the listener, and from its left or its right. Nearer than `reference` it plays at its volume, and it fades until `max`, by the listener's `distanceModel`. Without a place, a sound plays at the listener, wherever that is.
- With `falloff` `curve`, it fades by `fade`, a `curve` (6.2) of its volume over the distance, from `reference` at its left to `max` at its right, in place of the distance model: each frame the source works out its distance to LÖVE's listener, sets its volume to `volume` times the curve's y there, and gives OpenAL a `rolloff` of 0, so OpenAL fades it no more and only turns it to its side. Nearer than `reference` it is the curve's first y, and farther than `max` its last, so a sound that is silent far away ends at 0. `rolloff` is shown only with `falloff` `model`, the default. Built on 2026-12-08, as the owner chose that day.
- The listener sets LÖVE's listener in `lateUpdate`, after what it follows moved: at its node's place, or, on a camera's node, at the camera's point (10), so the game hears what the screen shows. Its `distanceModel` is `love.audio.setDistanceModel`'s. A game has one listener at a time, as LÖVE has; a second that runs is an error. Without one, LÖVE's listener stays at 0, 0.
- The mixer holds the game's volumes, so an options menu sets them in one place. Its `master` is every sound's, `love.audio.setVolume`. Its `kinds` list the kinds of sound, each a `name` and a `volume`, and a source whose `kind` names one plays at its own volume times its kind's: a slider of the music's volume calls `onlr.tree.findComponent("audio.mixer"):setVolume("music", value)`, or a script sets the list, and every sound of the kind, its copies too, takes it in the next frame. `getVolume(name)` gives one. A source of no kind, an empty `kind`, plays at its own volume.
  - A game has one mixer, on its top node, so the volumes outlive the levels (5); a second that runs is an error, and so are two kinds of one name, and a source or a script that names a kind that the mixer lacks.
  - A kind with `single` on plays one sound at a time, as the owner chose on 2027-01-01, over a component for music: a sound of the kind that plays stops the one before, each with its own `fade`. So the boss's song plays over the calm one, and a new line of speech stops the last. `playNew` is such a sound too, and stops what its own source played.
  - Without a mixer, every sound plays at its own volume, and LÖVE's master volume is whole: a mixer turned off sets it back to 1.
- In the node view a source's node shows the icon of a speaker, and a listener's one of headphones, unless something else of the node is seen there, such as a sprite (6.5, 13.3). A chosen sound with a place shows its `reference` and `max` as circles. The node view plays nothing (12.1); the Sound workspace plays a sound as loud as the game would, and its faders set the mixer's volumes (13.17).
- The limits, as they are now:
  - A sound with a place must be mono, as OpenAL, under LÖVE, places only mono sounds. A stereo file with `positional` is an error that names its node.
  - `playNew`'s copies take a later `volume`, `pitch` and place as the sound does, and not `looping`, as each plays once.
  - LÖVE's source that `get()` gives is the one that plays now: with `variation` or a `part`, the next play may have another, without the filters that a script set on it.
  - A part needs the file itself, so a source that a script made cannot have one; that is an error that says so.
  - The listener and a camera's follow both move in `lateUpdate`, in their node's `componentOrder` (5). A listener above the follow in the inspector hears from where the camera was a frame before; the user moves it below.
  - LÖVE's effects, such as reverb, and its filters have no property: a script sets them on `get()`.
  - A sound has one kind. ripple's tags, several for one sound, whose volumes multiply, are not offered.
  - A fade curve's volume follows the listener as it was set in the frame before, as the listener moves in `lateUpdate`, after the sources' `update`.

### 11.13 An interface inside the game

`suit` wraps vrld's SUIT, a small library of buttons, labels, checkboxes, sliders and text fields, for a game's menus and its screens of settings. SUIT is immediate: a game asks for each widget every frame, with its place and its size, and SUIT answers whether it was clicked; nothing is kept between frames for an editor to place. So the package gives a component for each widget, which asks SUIT for itself each frame. The user places widgets on nodes in the editor, and sees them in the node view.

| Type               | Is                                                                                        | Tells its node                                  |
| ------------------ | ----------------------------------------------------------------------------------------- | ----------------------------------------------- |
| `suit.button`      | A box with a text.                                                                        | `clicked()`                                     |
| `suit.label`       | A text.                                                                                   | `clicked()`                                     |
| `suit.checkbox`    | A box that a click checks, with a text beside it: `checked`.                              | `changed(checked)`                              |
| `suit.slider`      | A bar that the pointer drags from `min` to `max`: `value`.                                | `changed(value)`                                |
| `suit.input`       | A field that the keyboard types into after a click on it: `text`.                         | `changed(text)`, and at Enter `submitted(text)` |
| `suit.imagebutton` | A button that is an image, with others while hovered and held.                            | `clicked()`                                     |
| `suit.layout`      | Arranges direct child nodes in a `column` or `row` with `gap`, `padding`, `align`, `justify`; fits its node's shape to them, and scrolls them. | —                                               |
| `suit.theme`       | Colours, pictures and `cornerRadius` of the widgets on its node and under it.             | —                                               |
| `suit.focus`       | Lets the arrow keys and a gamepad go through the widgets on its node and under it.        | `focused(node)`                                 |

- A widget fills its node's `onlr.shape` (10), or the rectangle around one that is no rectangle, so the Shape tool sizes a menu's button as it sizes a wall (13.3), and the shape's `origin` says which point of the widget lies at the node. Without a shape, its top left corner is at the node, and it fits what it holds: a button, a label and a checkbox their text, an image button its image, and a text field its font in height; a field is 100 pixels wide, and a slider 100 by 16, or 16 by 100 when it stands, as they hold nothing to fit. A width or a height of 0 in the shape fits too, so a label may be as wide as its column and as high as its text. SUIT's image button is always as large as its image, so the component asks SUIT in the image's own space, where it turns the pointer, and draws the image as large as the shape. The size is the shape's since 2026-12-28, as the owner decided, in place of a `width` and a `height` of each widget's own.
- A text's widget has a `font`, and its text's `align` and `valign`, as SUIT names them; `suit.slider` takes `direction` (`"horizontal"` or `"vertical"`).
- The texts of a button, a label and a checkbox are translated (7.4) and parsed with `onlr.richtext` (10.1): each holds an id or plain/marked text (`[color=...]`, `[wave]`, `[shake]`, `[rainbow]`, and custom registered marks), auto-sizes to its plain text without tags, keeps unknown brackets literal and escapes `[` as `[[`, and animates moving marks in `update` and in the node view while chosen (`updateEditor`). Each has a function `rich()`, which gives the parsed text, also in a graph's Calls. A text field's `text` is what the player types, so it is neither translated nor parsed for marks.
- `suit.layout` arranges direct active child nodes along `direction` (`"column"` or `"row"`) with `gap` and `padding`, cross-axis `align` (`"stretch"`, `"start"`, `"center"`, `"end"`), and main-axis `justify` (`"start"`, `"center"`, `"end"`) inside its node's `onlr.shape` (or auto-sized to its children when an axis is unset or 0). Inactive children collapse out of the layout with no leftover gap, and a child with an `onlr.anchor` (10) is left where that puts it, such as the × in the corner of a dialog. When `align == "stretch"`, child SUIT widgets and nested `suit.layout` containers stretch across the cross axis via transient overrides without mutating saved `onlr.shape` dimensions, and disabling the layout clears those overrides. It arranges its children when it starts and in each `update`, and in the node view in `loadEditor` and before each drawing, so menus preview there as they run in the game; `arrange()` does it at once, for a script that changed something and reads a place in the same frame.
  - A layout under another is arranged by that one, once in a frame, and not by itself, and the tables that a frame needs are kept: a menu of 15 layouts, each in another, took 0.77 ms and 555 KB of garbage a frame before 2027-01-01, and takes 0.28 ms and 13 KB since, measured on the owner's computer. A layout whose size is not known from its `onlr.shape` or from the one above measures its children twice, first by themselves, which says how wide the others stretch. It keeps the first for the frame, so layouts deep in each other are quick too: a frame with 8 in a chain takes 0.25 ms, where it took 0.62 ms before 2027-01-01, twice as much with each more.
  - With `fit`, the layout makes its node's `onlr.shape` as large as what it holds, always, so it also shrinks around a few small things, as the owner chose on 2027-01-01 over a smallest size that only grows (similar to Unity's Content Size Fitter). What uses the shape follows: a paint behind a menu, and an anchor that keeps its bottom at the bottom of the screen. The shape's own size is kept for when `fit` is off (`holdSize`, 10), and an empty layout has that size, so a new panel can be seen and filled. A side that the node's `onlr.anchor` stretches stays the anchor's, a shape that is no rectangle is left as it is, and a layout above with `align = "stretch"` says the size across.
  - `largest` is the largest width and height that `fit` gives, 0 for no limit. Texts go on to the next line at the largest width, and what does not fit along the layout scrolls. A layout of a fixed size scrolls when `scroll` is on. Both are the owner's choice of 2027-01-01; without them, what does not fit stands over the edge, as before.
  - What scrolls is cut at the layout's edge, and a thin bar at its side shows where it is, in the theme's colours. The wheel moves it by 48 pixels a step, a drag of the mouse or a finger moves it from 8 pixels on and lets it glide on, and the bar can be dragged or pressed beside its mark. A drag that began on a button does not click it, and one on a slider along the slider is the slider's. Where one layout is in another, the inner one moves until it is at its end, then the outer. `suit.focus` scrolls to the widget that it chooses.
  - `getScroll()` gives how far it is scrolled and how far it goes, `setScroll(pixels)` puts it somewhere, and `scrollTo(node)` goes to a node in it. A widget that is out of sight takes no pointer.
  - While something does not fit, the layout's node is a group (5), as it cuts what it draws, so a child's `z` counts in the layout alone; while all fits, it is none (`node:setGroup`).
  - The node view shows it cut too, as the game does, so a list covers nothing that stands under it, and scrolls to the node that is chosen, such as in the node hierarchy or as a part is added (`cutsTree` and `revealEditor`, 6.5).
  - The limits: it scrolls along its direction alone; a turned list is cut at the upright rectangle around it; and a list makes a node for each row and works out all of them at each frame, so one of thousands of rows is for a script that reuses its rows.
  - In the node view, its `drawEditor` says when a child moved (6.5), so the outlines of the others follow while one is dragged; and a child that a chosen `flux.tweens` moves there is left to it (`movesNode`, 6.5).
- `suit.focus` lets a menu be used without a pointer, by the keys or a gamepad, as the owner chose on 2027-01-01: on the node of a menu, it holds for the widgets on it and under it, so a pause button beside a running game takes no key from the player. The arrow keys, the D-pad and the left stick go to the nearest widget in their direction, and Enter, Space or A does what a click does: a button tells `clicked`, a checkbox is checked, and a field gets the keyboard. The chosen widget shows as hovered, with no look of its own to make. Its node is told `focused(node)` when the keys went to another, as for a sound.
  - The widget on `first`, or else the first one in the tree's order, is chosen when the menu opens, also when it opens again. `getFocused()` gives the node of the chosen one, `setFocused(node)` chooses one, and `move(direction)` and `press()` do what the keys do, for a game that turns its keys into actions itself (11.9).
  - A label is passed over, as it does nothing. A slider takes the arrows along it, each a `step` of it, and the others leave it. A field that the keyboard types into keeps the left and right arrows, Space and Enter; up and down leave it.
  - A held direction goes on after 0.4 s, every 0.12 s. With `wrap`, a new press past the last widget goes to the first; a held one stops there.
  - The pointer and the keys take turns: while the keys choose, the widget that the pointer rests on does not show as hovered, and once the pointer moves by more than 5 pixels or presses, the chosen one shows no more. The first key after that only shows what is chosen, or goes on from the widget under the pointer. On a phone nothing shows as chosen until a key or a gamepad is used.
  - Of several menus, the one that started last has the keys, so a dialog over a menu takes them and gives them back when it closes. A menu that is paused or turned off has none, and widgets under another `suit.focus` are that one's.
  - The limits: of several gamepads, each moves the one menu, as no player has a menu of their own; and keys that a game reads for itself reach it too, so a game whose menu does not pause it checks that none is open.
- The package gives ten parts (11.2), from which the editor builds a menu (13.16): Button, Label, Checkbox, Slider, Text field, Picture button, Row, Column, Panel, a column on a box that `onlr.paint` fills, and List, a panel of one size that scrolls. Row, Column and Panel have `fit` on, as the owner chose on 2027-01-01, so they are as large as what is put into them; those that a project made before stay as they are. Each has an `onlr.shape`, and an `onlr.anchor` in the middle, so it stands in the middle of the screen or of the box that it goes into. Empty, a row is as large as two buttons, and a column, a panel and a list as four. The picture button has the package's own picture until its author picks one, as one without an image shows nothing.
- A script reads and sets the values, such as `checkbox.checked` or `input.text`, which the widget shows from the next frame. A change by the pointer or the keyboard sets the value, then tells the node (11.3). A script that wants a menu's button calls nothing: its node's script has `clicked`.
- `getState()` gives SUIT's state, `normal`, `hovered`, `active` while the pointer holds it, or `hit` in the frame of a click; `isHovered()` whether the pointer is over it. A text field's `grabFocus()` gives it the keyboard, and `hasFocus()` says whether it has it. `get()` gives the game's SUIT, for what the widgets do not do.
- The game has one SUIT, which every widget asks, in the tree's order. SUIT ends its frame once a frame, after every widget asked: it reads the mouse's button then, and forgets the keys.
- A widget draws in its node's `draw`, where SUIT would have drawn it from `love.draw`: ONLR's SUITs draw what a widget gives SUIT's `registerDraw` at once, into the widget's own drawing, in place of keeping it until SUIT's `draw`. So it draws in the node's order of drawing, with its node's place, and a camera above it moves and zooms it as it does any node (10). A menu is drawn at the window's pixels by putting it where no camera holds it. A widget's text draws at the size that the drawing shows it, as `onlr.text`'s does (10): the widget draws through SUIT's theme at the inverse of the drawing's scale, with the font at that size.
- The pointer is taken in the widget's own space: when it draws, the widget keeps how its node's space lies in the drawing, and turns the pointer into it in the next update. Under an `onlr.screen` with a canvas (11.10), the pointer is first turned into the game's, by the screen's `toGame`; without one, the drawing that the widget kept holds push's scale already. So a widget under a camera, a turned node or a scaled game is clicked where it shows.
- The look is SUIT's theme, which every widget shares: a script sets its colours, `require("suit").theme.color.hovered.bg = { 1, 0.5, 0 }`, or its `cornerRadius`. A `suit.theme` component gives the widgets on its node and every node under it colours of their own: `normal`, `hovered` and `active`, each a `bg` and an `fg`, and a `cornerRadius`, with SUIT's theme's as defaults. Each state may have an `image` too, a picture behind the widget in place of its `bg`, as the owner chose on 2027-01-01: `edge` of its pixels at each side keep their size, and its middle grows with the widget, as `onlr.paint`'s does (10). A state without a picture has the one of the state before, so one picture is enough, and a picture is drawn as it is, without `bg`. A widget takes the nearest theme above it that runs, its own node's first. So a red Quit button has a theme on its node, and a whole pause menu shares one on its parent.
- SUIT draws each widget by a function of its theme, `theme.Button` and the others, and a game that gives the theme one of its own draws every widget by it, as SUIT's documentation says. The widgets whose texts have marks (10.1) draw by these functions too: the package puts its own in the theme, which draws them, and leaves to SUIT's what a script asks of SUIT itself.
- Of two widgets under the pointer, the one drawn on top, the later in the order of drawing (5), takes it, and those under it see no pointer: so a popup over a menu is clicked, and not the menu's button under it. A label is a widget too, so a label drawn over a button takes its clicks.
- The node view draws a widget as it is with no pointer over it, by a SUIT of its own. Its `bounds` are the rectangle that it draws, or none while its node's shape says both sizes, as the shape's are the same, so the Shape tool's box grows it by its shape (13.3).
- The package ships ONLR's copy of SUIT (11.2), changed in six places, which `library/ONLR.md` names, with how to change a newer version the same way: a text field's scissor is turned into the pixels of what it draws into, so a field on a moved or scaled node cuts its text to its box where it shows; all the texts of a frame are typed, and not the last alone; a field shows no line after its text when nobody types into it, which looked like a cursor; `setHovered` sets the hovered widget, where it set nothing; `releaseKeyboardFocus` takes the keyboard from a field; and `setActive` sets the widget that the pointer holds, where it set nothing. `suit.focus` uses the fourth and the fifth, and a layout that scrolls the last.
- The limits, as they are now:
  - The pointer is turned with what the widget drew in the frame before: a node that moved this frame is clicked where it was, and the widget on top is the one that was on top in the frame before.
  - A text field cuts its text to its box with a scissor, which LÖVE keeps straight: in a turned node it cuts to the box's straight bounds.
  - A widget that its node's `setPaused` pauses still draws, as it was, and takes no pointer.
  - SUIT's keyboard reads one key a frame, and all the text typed in it, which ONLR's copy of SUIT adds together (11.2): two keys pressed in one frame, such as two Backspaces, act once. A held Backspace repeats only when the game turns LÖVE's key repeat on, `love.keyboard.setKeyRepeat(true)`.
  - `suit.layout` arranges direct children using their axis-aligned local bounds (scaled by `sclX`/`sclY`); rotated children are not rotated around their slot bounds.

### 11.14 Light and shadows

`shadows` wraps Matías Hermosilla's Shädows, which darkens what is drawn but where lights reach it, and casts shadows from shapes in a light's way. Its world draws the light into a canvas: dark, of its `color`, where no light reaches, and each light's colour, fading with distance, where one does. The canvas is multiplied over what is drawn, so a white ground under a white light shows as it is, and in the dark it is black.

| Type                | Is                                                                                                                                                                                                                                                                   |
| ------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `shadows.world`     | A group (5): it draws its node and all under it, darkened but where the lights reach. Its `color` is that of the dark, and its `quality`, `low`, `medium` or `high`, how sharp its shadows are.                                                                      |
| `shadows.light`     | A light at its node: `radius`, `color`, `height` (elevation in pixels for normal maps), the `arc` that it lights around its node's way, an angle (6.2), soft edges, `blur` and `sizeRadius`, a `cookie` that it shines through, and its `layer` (`manifest.shadows`, 3.2, 7.2). |
| `shadows.particles` | Illuminates the world above using its node's `particles.emitter` (Shädows' `ParticleLight`), in `world` or `local` space: `radius`, `color`, `height`, `blur`, `sizeRadius`, and `layer`.                                                                            |
| `shadows.caster`    | Its node's `onlr.shape` blocks light and casts shadows (10): a rectangle, a circle or a convex polygon. A line casts nothing. Its `transmission` is the colour of the light that passes through it, and its `layer` (`manifest.shadows`, 3.2, 7.2).                  |
| `shadows.normal`    | Shades its node's `onlr.sprite` with a tangent-space normal map (`image`, `strength`, `flipY`, `layer`) per light in the world above, following the sprite's `quad`, `origin`, rotation, scale, and flips.                                                           |

- A light and a caster belong to the nearest `shadows.world` on their node or above it, as a physics collider belongs to the nearest body (11.4). Without one, that is an error, as a body of physics or of bump without its world is (11.3); a world on the root node darkens all of the game. The types name it in `needs` with `where = "above"` (6.6), so the inspector says so before the game runs, and a world on a node beside them does not count. So a level puts the world on the node of all that it lights, and a world's lights light only its own casters. The package's own `shadows/find.lua`, `require("shadows.find")`, finds it for both, as `physics/find.lua` finds a collider's body, so no component requires another's file past the component loader (6.1).
- Lights and casters follow their nodes: a light takes its node's place and its angle, which turns a beam, and a caster its node's place, angle and scale. Before the world draws, each is given its node's place in the world, and a caster's shadow is moved only when its outline moved in the world, since Shädows makes the shadows of the lights that reach a moved shape again. The caster reads the outline's points from the shape's values and compares them in the world with those that it gave last, in one list that it keeps, so a caster that did not move makes no garbage.
- A value that a script or a tween changes, such as a light's `color` that flickers or its `radius`, shows in the same frame. Each component compares what it gave Shädows last with its properties, and gives it only what differs (11.3).
- `quality` is Shädows' preset of the world's settings: `low` draws the shadows at half the size, without smoothing their edges, `medium` at three quarters with twice the samples, and `high`, the default, at full size with four times. Drawn in software, as on a weak GPU, the gallery's room of lights took 84 ms a frame at `high` and 23 at `low` on 2026-12-08; on a desktop GPU both take about 2. A change makes Shädows' canvases again, so a game sets it once, as from a menu of settings, not at each frame.
- A caster's `transmission` is Shädows' `SetTransmission`: black, the default, blocks all light, white lets all through, and a colour tints the shadow, as glass does. Its alpha is not used. The glass itself is the node's paint or sprite, as any shape's is.
- A light's `cookie` is a group, whose `image` masks the light, Shädows' `SetCookie`: white lets the light through, black and transparent block it, and a colour tints it. The image is centred on the light, and its longest side spans the light's reach. Its other fields, shown once it has an image, move it along its node's axes, by `offset` in pixels, turns it from the node's way by `angle`, and stretches it by `scale`, above 0. Shädows turns a cookie with its light, whose angle is a quarter turn more than the node's way (above), and moves it along the light's axes: so the component gives Shädows the offset's y as its x, the offset's -x as its y, and the angle less a quarter turn, and the image shows as it would drawn at the node. A cookie costs no shadows made again, so a tween may turn it at each frame.
- Layers: `shadows.caster`, `shadows.light`, `shadows.normal` and `shadows.particles` declare `layer` (`"default"`, `pick = "layer"`), sharing the project's 1..16 named layers in `manifest.layers` and the directed `manifest.shadows` matrix (`shadows[lightLayer][casterLayer]`, 3.2, 7.2). Each caster sets `SetShadowMask(Mask.group(onlr.layers.index(layer) - 1))`, a normal map compares the same mask of its layer itself, and each light sets `SetShadowMask(onlr.layers.mask("shadows", layer))`, updating live before the next draw whenever `layer` or `onlr.layers.set("shadows", ...)` changes. An unknown layer name is an error naming the component and node. Shädows' other masks, of which lights a camera shows, have no property, as the world has one camera (below).
- The light follows a camera above the world fully, its angle too (11.3). Shädows draws the light of a square of the world, unturned, around the middle of what the world draws into, into its world's camera's canvas, `GetCamera().Canvas`; its side is that rectangle's diagonal, so the square covers it at any angle, and Shädows makes its canvas again only when the rectangle's size changes. The world then multiplies the light into its nodes turned and scaled as the drawing is. So the light's canvas is about twice the rectangle's area. The scale is the drawing's along its x axis: a camera above that stretches one axis more than the other is not followed. Shädows draws into its canvases with no scissor, since a scissor of what the world draws into, such as `onlr.screen`'s, means nothing there, and LÖVE would put it on other rows of a canvas of another size.
- The world darkens its own nodes only, and not what drew before its node (11.3): its nodes draw into a picture of their own, cleared to transparent, the light is multiplied into the picture, and the picture draws where the nodes would have. So a sky drawn before the level's world stays bright, and a score drawn after it is not darkened. The picture costs one canvas of the size of what the world draws into, and one more drawing of it each frame.
- The world draws the light where the drawing is, as `onlr.shader`'s picture does (10): a camera above it moves and zooms the light with the world (10). Its canvas is of the size of what it draws into, the window or push's canvas under an `onlr.screen` that has one (11.10).
- A caster reads its node's `onlr.shape` before each draw, so a shape that a script resizes casts its new shadow, and one whose `kind` changes casts a shadow of the new kind.
- A node that is turned off takes its light or its caster out of the world, and turning it on puts it back (6.4).
- `get()` gives Shädows' own object, for what the components do not do: the world's `LightWorld`, with its rooms, stars and cameras, a light's `Light`, with `SetImage`, and a caster's shadow shape, which is made again when the shape's kind changes.
- Shädows sets a global, `shadows`, through Lua's `module`. So the package ships ONLR's copy of it, changed so that it sets none, and the `lights` sample checks so (11.2). The copy also renames a uniform of its drop shadows, `textureSize`, which GLSL 1.30 and later have as a function, so Windows drivers' stricter compilers refused the shader. `library/ONLR.md` lists the changes.
- A light follows its node's place, angle and scale: a node scaled by 2 lights twice as far, with its `sizeRadius` and its cookie's place and size, as its mark in the node view shows; Shädows' light is round, so a stretched node's reaches as far as its longer side. Built on 2026-12-22.
- Normal maps (`shadows.normal`): needs `onlr.sprite` on the node and `shadows.world` above. Its `image` is a tangent-space normal map (OpenGL `+Y` up by default; `flipY` inverts green for DirectX maps), `strength` scales relief from 0 to 1, and `layer` matches each light's `manifest.shadows` mask. Each light's `height` (default 40 pixels, scaled with the light node, kept in a weak table on `shadows.world`) sets its elevation above the 2D plane without altering caster shadow heights. `Light.lua` invokes a `LightWorld:DrawNormals(Light)` hook on each light's final `Canvas` right after penumbra-filtered shadows are multiplied in, so surface bump detail stays sharp even when `blur` is enabled, transparent pixels (`alpha == 0`) leave the background untouched, and multiple coloured lights combine per-light. Moving or editing a normal-mapped sprite calls `light:InvalidateAppearance()` on overlapping lights only (re-compositing without rebuilding shadow geometry or penumbras).
- Particle lights (`shadows.particles`): needs `particles.emitter` on the node and `shadows.world` above. Wraps Shädows' `ParticleLight` without double-stepping the particle system (`Update(nil)`), registering a `SetDrawTransform` callback (`library/ONLR.md`) so `space = "world"` emitters draw at `(Radius - lx, Radius - ly)` and `space = "local"` emitters (plus node-view previews via `_previewSystem()`) draw with the node's world rotation and scale.
- The node view shows a light's reach or beam, a particle light's reach, and a caster's shape outline (10). The world darkens its nodes there as the game does at its start, through `drawTreeEditor` (6.5): it gathers active `light`, `particles`, `caster`, and `normal` components under it up to any nested world, enables new ones, disables gone ones, and renders lights, shadows, normal shading, and particle light previews. `samples/lights` and `samples/gallery` check it.
- The limits, as they are now:
  - Soft edges, `blur`, which is on by default, cost each frame in proportion to the light's area. On a weak GPU they are what costs: drawn in software, as the checks draw, the gallery's room of two lights of radius 260 and 420 took 90 ms a frame with them and 9 without, where every other room takes about 1.5. A game for phones sets its world's `quality` to `low`, or turns `blur` off on its large lights.
  - Each caster is a body of Shädows' own. Shädows' bodies of many shapes, its heights, height maps, rooms, stars, extra cameras (for split screen), light-camera layers, and debug overlay have no component: a script makes them on `get()`.
  - A polygon is meant to be convex, as a physics collider's is (11.4); a concave one is not tested.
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

| Function            | Does                                                                                                                  |
| ------------------- | --------------------------------------------------------------------------------------------------------------------- |
| `save.write(slot)`  | Keeps `onlr.save.snapshot()` as `<slot>.sav` in LÖVE's save folder, in place of a save of that name.                  |
| `save.read(slot)`   | Puts the save back with `onlr.save.restore` (7.3), and returns true; false, with nothing changed, when there is none. |
| `save.exists(slot)` | Whether there is a save of that name.                                                                                 |
| `save.info(slot)`   | Info for one save, `{ slot, time }` (`time` in Unix seconds from file `modtime`), or `nil` when absent.               |
| `save.list()`       | Lists every `.sav` file in the save folder, newest first, each `{ slot, time }` (reading file info only).             |
| `save.remove(slot)` | Deletes it, when it is there.                                                                                         |

- A save's name is a text without slashes, such as `slot1` or `auto`, so every save is a file of the save folder, which LÖVE keeps for each game by its `identity`, the manifest's `id` (3.2). A file of another game, or one that is no save, is an error that names it.
- A script calls the library itself for what it keeps apart from the nodes, such as the settings of the game: `love.filesystem.write("settings.bin", binser.serialize(settings))`. binser keeps numbers, texts, booleans, `nil`, tables, and the classes and resources that a script registers.
- `library/` is ONLR's own copy of binser (11.2): its `writeFile`, `appendFile` and `readFile` opened their files with Lua's `io.open`, which cannot write inside a `.love`, and read from the folder that LÖVE started in; in LÖVE they go through `love.filesystem`, in the save folder. `packages/binser/library/ONLR.md` says how to change a newer version the same way, and the `save` sample's test checks them (16).
- The limits, as they are now:
  - binser keeps a function as its bytecode, which a read loads and runs. A snapshot holds none, but a save file that someone else made is code: a game reads only its own saves.
  - A save is written synchronously on the frame that calls `save.write`, so an immediate `save.read` or quit sees the file and custom `binser.register` types work without copying snapshots across threads.

### 11.16 Translation

`smiti18n` wraps Oval-Tutu's smiti18n, a fork of kikito's i18n.lua, which keeps a game's texts by dotted ids in each language, with plural forms, values filled into a text and a fallback language. Its one type, `smiti18n.language`, is the game's language, on the top node, so it outlives the levels (5): it loads every Lua file of the project's `languages/`, each the texts of one language, as the owner chose on 2026-12-08, and gives the engine its translator, so every translated property shows that language's text (7.4).

| Property   | Is                                                                                                                                                                                         |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `language` | The language that the game shows: the name of a file of `languages/`, such as `de` for `languages/de.lua`, which the inspector offers in a dropdown (6.2). A script changes it as a field. |
| `fallback` | The language whose text shows where `language` has none, `en` by default.                                                                                                                  |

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
- `getLanguages()` gives the names of the folder's files, such as `{ "de", "en", "tr" }`, for a menu of languages. `reload()` re-reads every `.lua` file in `languages/`, refreshes translated properties, and sends `languageChanged(language)` to its node.
- Live reloading: in unpacked runs (`not love.filesystem.isFused()`), `smiti18n.language` checks `languages/*.lua` metadata every 0.5 seconds in `update` (and when switching `language`/`fallback` to a newly added file). When any file is added, removed, or changed, all language files are parsed first and loaded atomically; if any file has a syntax error, invalid table, or missing active language, `smiti18n.language` keeps the previous working translations and logs `onlr.warn` naming the broken file until it is fixed. On success it updates every translated property and sends `languageChanged(language)` so dynamic `onlr.translate(...)` scripts refresh too.
- In the editor's preview, `loadEditor()` loads `languages/` and sets the translator from `manifest.topNode` (12.3), so node views show translated text and refresh immediately whenever a file in `languages/` is saved on disk (12.5). Disabling `smiti18n.language` clears the translator.
- It tells the engine the ids of every file, with the text that the language shows, or its fallback (7.4), which the inspector offers (13.4). A plural's text there is its `other` form, and an id that neither language has gets an empty one.
- Turned off, the component takes the translator back, and the texts show their ids.
- smiti18n's own functions are the script's, through `require("smiti18n")`: a plural by `count`, a list of languages in their order of preference, numbers, money and dates written as a language writes them. `onlr.translate(id, values)` gives its text with values (7.4).
- `library/` holds the files of smiti18n's folder `smiti18n/`, as its author ships them: it keeps every rule of 11.2, and reads its files with `love.filesystem`, inside a `.love` too, so ONLR changes nothing in it. Its repository's `locales/`, a phrase book of 650 phrases of games in 53 languages, is not shipped: a game's texts are its own.
- The limits, as they are now:
  - smiti18n reads a list of a language's file by its keys, not by numbers: `hud.tips.jump`, not `hud.tips.1`.
  - Live reload in the running game detects changes by file names, sizes, and modification times (`modtime`, 1-second resolution in LÖVE); a script can call `reload()` directly to force an immediate reload.

### 11.17 State machines

`statemachine` wraps kyleconroy's lua-state-machine, which keeps a state and the events that move it, after Jake Gordon's javascript-state-machine. Its one type, `statemachine.machine`, is a node's state machine: the states that a guard, a door or a menu goes through, such as idle, chase and hurt, whose events the inspector lists as data, and a script fires. The owner chose on 2026-12-08 to leave it all to the package: the engine holds no state of a node, and what follows a state is a script.

| Property  | Is                                                                                                                                                                                                                                                             |
| --------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `initial` | The state that the machine starts in. Read when it loads (11.3).                                                                                                                                                                                               |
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

- `fire(event, ...)` fires an event: the machine goes to its state, and its node is told `stateChanged(event, from, to)` (11.3). It returns false, and changes nothing, when the event is not fired from the state that the machine is in, or a callback of the library refused it; an event that the machine lacks is an error that names it. `getState()`, `is(state)` and `can(event)` read it, and `getLastChange()` gives the event that changed the state last, with the states that it left and entered.
- The type says `editorStates` (6.5), so the States workspace draws the machine as a diagram, in which it is built, and which shows the running one's state (13.13). An `anim8.animation` on the node follows its states by their names, with its `followStates` (11.5). A state is a name that an event or `initial` holds, and nothing more: the package keeps no list of states, so one that no event names is not there for the game.
- `get()` gives lua-state-machine's machine, for all of its own functions and callbacks: an event's method, `fsm:see()`, `onbefore<event>` that returns false to refuse, `onleave<state>` that returns the library's `ASYNC` and waits for `transition(event)`, as a door that waits for its animation to end.
- The machine is made when the component loads, so another component's `start` may fire its events. When `initial` is non-empty and no event has fired yet, `start()` tells its node `stateChanged(nil, nil, initial)`, so scripts handle initial state setup in one callback without duplicating it in `start()`. A script that changes `events` makes the machine again, in the state that it is in, with the callbacks that a script gave it, in the next frame or when it next calls the component (11.3).
- An event cannot be named as a function or a field of the library's machine, such as `is` or `current`, which it would hide: that is an error that names it.
- `library/` is ONLR's own copy of lua-state-machine (11.2): its `can` failed for an event that the machine lacks, and its `todot`, which writes the machine as a Graphviz graph, wrote with `io.open`; in LÖVE it writes into the save folder. `packages/statemachine/library/ONLR.md` lists the changes, and the `statemachine` sample's test checks them (16).
- The limits, as they are now:
  - A machine has no time of its own: a state that ends after a while is a timer's, such as `tick.timers` (11.8), that fires an event.

### 11.18 Pathfinding

`astar` wraps xiejiangzhi's astar, which finds the cheapest path through any map whose neighbours and costs a function gives. Its two types find a path through the cells of grids (11.7), and walk it: a guard that walks to the player round walls, or a unit that a click sends across a level. Planned with the owner on 2026-12-08 and 2026-12-09:

- The grid is the one owner of tiles (0.1): a tile is set in its node file, by a script with `grid:set`, or by Import from Tiled (13.10), and read by the finder and by the bodies (11.7) in one place. Weighed on 2026-12-09: STI's maps as the owner, which the finder read through `sti.map`; the owner chose the engine's `onlr.grid` that day, so the finder needs no package beside its own.
- What a tile is, its properties in its tileset say, as `collidable` says what collides (11.7): a tile that collides is blocked for paths too, so one wall stops a body and a path; and `cost` is what a step into it costs, such as 4 for mud and 0.5 for a road, more than 0, and 1 when it has none. A cell that holds no tile is open, and costs 1.
- The finder reads the grids that its `grids` names, or every grid of its node and under it, so it goes on the level's node, whose children are its layers of tiles. A cell is blocked when a tile of any of them collides there; else its cost is that of the topmost tile, by the `z` that they draw at, that names one, so a road on the walls' grid over a swamp costs the road's. The grids lie on one another: one cell's size, and their cells at the same places; grids of other sizes or places are an error that names them. Its area is the largest grid's.
- astar lets grids carry per-tile `cost` weights. When `diagonal` is on and every tile in the read tilesets has uniform cost (`1` or unset), `astar.finder` automatically runs strict no-corner-cutting Jump Point Search (including multi-tile footprints), expanding jump-point segments back into step-by-step cells so `find` and `findCells` return the same format and optimal cost. Weighted tilesets or 4-way searches (`diagonal = false`) use weighted A*.

| Type           | Property          | Is                                                                                                                                                                              |
| -------------- | ----------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `astar.finder` | `diagonal`        | Steps go to the 8 tiles around, not only the 4 beside. A diagonal step costs its tile's cost times the square root of 2, and never cuts a blocked tile's corner. On by default. |
|                | `grids`           | The nodes whose `onlr.grid` it reads, which lie on one another. Empty reads every grid of its node and under it.                                                                |
| `astar.mover`  | `finder`          | The finder whose grids it walks on, a component of the same file. Empty: the game's first `astar.finder`.                                                                       |
|                | `speed`           | How far it walks in a second, in the world. 80 by default.                                                                                                                      |
|                | `width`, `height` | The unit's footprint in tiles (whole numbers, 1 by default), shown on one **Size** row in the inspector. Larger units only pass where their full rectangle fits.                |
|                | `repath`          | Automatically recalculate the active path whenever any tile changes on the finder's grids. On by default.                                                                       |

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

- `finder:find(fromX, fromY, toX, toY, width, height)` gives the cheapest path between two places in the world: the middles of the tiles (or unit footprints) that it steps into, x, y, x, y, as `love.graphics.line` takes them, without the first step's, and its cost; nil when an end is outside the grids, its footprint overlaps a blocked tile, or no way leads there. `finder:findCells(fromColumn, fromRow, toColumn, toRow, width, height)` gives the same by top-left anchor cells, columns and rows from 1, as a grid's `get` and `set` take them. `finder:isOpen(column, row, width, height)` says whether a cell or footprint can be stepped into, `finder:toTile(x, y, width, height)` gives the top-left anchor cell for a unit centered at `(x, y)`, and `finder:toWorld(column, row, width, height)` gives the world centre of that footprint. `width` and `height` are optional (1 by default): a larger footprint requires every cell in `[column .. column + width - 1, row .. row + height - 1]` to be open, pays the highest tile cost across those cells, and checks both adjacent cardinal placements on diagonal steps so corners are never clipped.
- It reads the grids each time that it finds a path, so a cell that a script sets, or a cost that it changes in a tile's properties, `grid.tileset:getProperties(tile).cost`, is in the next path.
- A `cost` that is not a number more than 0 is an error that names the tile and its tileset; so is a node of `grids` without `onlr.grid` or a non-positive footprint size.
- While its node is chosen, the node view marks what the finder reads (6.5): a blocked tile red, and a tile whose cost is not 1 its cost, written small in it, so the author sees what the tiles mean without running the game.
- `astar.mover:moveTo(x, y)` finds a path from where its node is, in the world, using its `width` and `height`, and walks it from footprint centre to footprint centre at its `speed`, moving its node with `setWorldPosition` (7); it returns false, and stops, when there is no path. When it reaches the end it stops, and its node is told `arrived()` (11.3). With `repath` on (the default), any tile change on the finder's grids (tracked via `grid:getVersion()`) triggers an automatic repath to the same destination so walking units route around new walls and take newly opened shortcuts; if no path remains, the mover stops and sends `pathBlocked()` to its node. `stop()`, `isMoving()` and `getPath()`, the points that are left, read and stop it.
- `library/` is ONLR's own copy of astar (11.2): it required its heap at the top of Lua's path, which a package's `library/` is not, and its heap of open cells read an order that changed under it and held a cell twice, so 2 searches of 3,000 on random grids of 12 by 12 gave a path that cost more than the cheapest, measured on 2026-12-09. `packages/astar/library/ONLR.md` lists the changes, and the `paths` sample's test checks every path's cost against a search of every tile (16).
- The limits, as they are now:
  - The walker goes from where it is to the middle of the next tile, so a walker that stands off its tile's middle may cross a corner of a blocked tile on its first step.
  - Orthogonal grids only (11.7): the finder steps through columns and rows of the grids' cell size. A node's turn and scale turn and scale the grids, and the path with them.
  - A cell is open or blocked, never half, as pathfinding reads whole cells (`tileset:isCollidable`).
  - The finder searches the whole path in one call: uniform-cost diagonal grids use Jump Point Search to skip open spans, while weighted or 4-way searches visit each reached cell through every read grid.
