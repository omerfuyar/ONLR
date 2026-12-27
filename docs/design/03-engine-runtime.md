# ONLR Technical Design: Engine functions, loop, instances, and built-in components

Part of [ONLR Technical Design](../DESIGN.md). Rules and section map are in [DESIGN.md](../DESIGN.md); user guide is in [GUIDE.md](../GUIDE.md).

## 7. The engine's functions

### 7.1 A map

Every function that the engine calls in a component, and what makes it call it. A type defines those that it needs (6.3). A script calls the engine's own functions (7.2), and LÖVE's.

| When                              | The engine calls, in each component that has it                                                                                                                            | Because of                                                                                           |
| --------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------- |
| Its node enters the tree          | `load`, then `enable` if the component runs                                                                                                                                | The top node or a root loading (8.1), `onlr.tree.spawn`, `onlr.tree.newNode` and `node:addComponent` |
| Before its first frame            | `start`                                                                                                                                                                    | The end of the frame in which it started to run                                                      |
| Each frame                        | For each event, LÖVE's callback of it; then `fixedUpdate`, `update`, `lateUpdate`; then `draw`, or `drawTree` for a group                                                  | The loop (8.1)                                                                                       |
| Its node is paused, or resumed    | `nodePaused`, or `nodeResumed`: it keeps drawing, and gets no other call while paused                                                                                      | `node:setPaused`                                                                                     |
| It stops running, or starts again | `disable`, or `enable`                                                                                                                                                     | `node:setActive`, `node:setParent` and `component:setEnabled`                                        |
| It leaves the tree                | `disable` if it runs, then `destroy`, when the frame ends                                                                                                                  | `node:destroy`, `node:removeComponent` and `onlr.tree.loadRoot`                                      |
| Another component asks            | A function of the type's own                                                                                                                                               | `node:send`, or a call such as `body:move(x, y)`                                                     |
| The editor shows a view           | `loadEditor` once its node is made and after a change, `updateEditor` while its node is chosen, `drawEditor`, `drawMarks`, `drawTreeEditor` and `bounds`, and nothing else | The node view (6.5, 12.3)                                                                            |

### 7.2 Functions for scripts

These are the engine's functions for scripts. The rest is LÖVE. The engine's source documents each.

| Function                                                                                                                | Does                                                                                                                                                                                                                   |
| ----------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `onlr.start()`                                                                                                          | Starts the engine, from `main.lua`: makes the engine's loop LÖVE's (8.1).                                                                                                                                              |
| `onlr.conf(t)`                                                                                                          | Sets LÖVE's settings from the project's manifest, from `conf.lua` (3.1).                                                                                                                                               |
| `onlr.loop.load()`, `onlr.loop.event(name, ...)`, `onlr.loop.update(dt)`, `onlr.loop.draw()`, `onlr.loop.endFrame()`    | The steps of the engine's loop, which a game's own `love.run` calls (8.1).                                                                                                                                             |
| `onlr.tree.top`, `onlr.tree.root`                                                                                       | The top node and the root (5).                                                                                                                                                                                         |
| `onlr.tree.rootFile`                                                                                                    | The root's node file, such as `nodes/level1.lua`, by which a script knows which level plays, and starts it again with `loadRoot` (5). `nil` while there is no root yet.                                                |
| `onlr.tree.loadRoot(path)`                                                                                              | Ends the root and loads another node file as the root, when the current frame ends.                                                                                                                                    |
| `onlr.tree.loadAhead(path)`                                                                                             | Loads a node file's files while the game runs, for a `loadRoot` or a `spawn` of it later, and gives the load (7.5).                                                                                                    |
| `onlr.tree.find(name)`                                                                                                  | Gives the tree's first node of that name, in the tree's order (5).                                                                                                                                                     |
| `onlr.tree.findAll(name)`                                                                                               | Gives a list of the tree's nodes of that name, in the tree's order.                                                                                                                                                    |
| `onlr.tree.findByTag(tag)`, `onlr.tree.findAllByTag(tag)`                                                               | The first, and a list of all, of the tree's nodes that have a tag, in the tree's order (5).                                                                                                                            |
| `onlr.tree.findComponent(type)`                                                                                         | Gives the tree's first component of a type, in the tree's order.                                                                                                                                                       |
| `onlr.tree.findAllComponents(type)`                                                                                     | Gives a list of the tree's components of a type, in the tree's order.                                                                                                                                                  |
| `onlr.tree.spawn(path, x, y, parent)`                                                                                   | Makes an instance of a node file at a place in its parent, the file's own when left out, and returns it (9).                                                                                                           |
| `onlr.tree.newNode(name, parent)`                                                                                       | Makes an empty node in its parent, and returns it.                                                                                                                                                                     |
| `node:addComponent(type, values)`                                                                                       | Gives the node a component of a type that it lacks, and returns it.                                                                                                                                                    |
| `node:removeComponent(type)`                                                                                            | Takes the node's component of a type off it when the current frame ends (6.4).                                                                                                                                         |
| `node:send(name, ...)`                                                                                                  | Calls the function of that name in each of the node's components that runs and has it.                                                                                                                                 |
| `node:isActive()`, `node:setActive(active)`                                                                             | Whether the node runs, with all that is under it (6.4), and turns it on or off.                                                                                                                                        |
| `node:isPaused()`, `node:setPaused(paused)`                                                                             | Whether the node, or a node above it, is paused (6.4), and pauses or resumes it with all under it.                                                                                                                     |
| `node:getZ()`, `node:setZ(z)`                                                                                           | The node's `z` (5), and changes it.                                                                                                                                                                                    |
| `node:hasTag(tag)`, `node:addTag(tag)`, `node:removeTag(tag)`, `node:getTags()`                                         | Whether the node has a tag, giving it one and taking one off, and a list of its tags, which is the script's own.                                                                                                       |
| `node:getParent()`, `node:getChildren()`                                                                                | The node's parent, `nil` for the top node, and a list of its children, which is the script's own.                                                                                                                      |
| `node:setParent(parent, index)`                                                                                         | Moves the node, with all that is under it, to the end of another node's children, or to `index` among them. Under the top node, the end is before the root, which stays its last child (5).                            |
| `node:destroy()`, `node:isDestroyed()`                                                                                  | Destroys the node and its children when the current frame ends, and says whether it was destroyed.                                                                                                                     |
| `node:toWorld(x, y)`, `node:toLocal(x, y)`                                                                              | Turn a point of the node's space into the world's, and back.                                                                                                                                                           |
| `node:setWorldPosition(x, y)`                                                                                           | Moves the node to a point of the world, whatever its parents' places are.                                                                                                                                              |
| `component:isEnabled()`, `component:setEnabled(enabled)`                                                                | Whether the component is on (6.4), and turns it on or off.                                                                                                                                                             |
| `onlr.richtext.parse(text)`, `rich:draw(font, limit, align, scale, time, shown, appeared)`, `onlr.richtext.plain(text)`, `onlr.richtext.register(name, effect)`, `onlr.richtext.unregister(name)` | A text's marks, parsed once, and drawing it with them; its text without them; registering and removing custom marks (10.1). |
| `onlr.font.sharp(font)`, `onlr.font.apply(font)`                                                                        | The font at the size that the drawing shows it, and the scale to draw it at; `apply` also sets that scale (10).                                                                                                        |
| `onlr.save.snapshot()`, `onlr.save.restore(snapshot)`                                                                   | What the game's `onlr.saved` components keep now, as a plain table, and putting it back (7.3).                                                                                                                         |
| `onlr.translate(id, ...)`, `onlr.setTranslator(fn)`                                                                     | The text of an id in the game's language; and what a package of translation gives the engine (7.4).                                                                                                                    |
| `onlr.warn(text)`                                                                                                       | Says a warning: something is wrong but the game goes on, such as a misuse that a package works around. In the editor the console shows it as a warning of its source, `game` or `preview`, with a link to the node whose component said it, as an error's (12.1, 12.2); an exported game prints it, after `Warning:` and the component and its node. Each component says each text once, so a warning of every frame is said one time. |
| `onlr.readData(path)`                                                                                                   | The table of a file that holds a Lua table and runs no code, such as a game's own table of levels, read in a node file's sandbox (4.1); in the editor's preview, the file as the editor holds it, saved or not (12.2). |

- A node's fields are `name`, its place, `posX` to `sclY`, and `components`, which holds the components themselves (6.1). A script reads and sets them as plain fields: `self.node.posX = 10`. No function stands before a component: `self.node.components.onlr.sprite`.
- What the engine must act on when it changes is read and changed through functions, as the values of LÖVE's own objects are: whether a node is active or paused, its `z`, its parent and children, and whether a component is enabled. So a change that does more than set a value is always a call, and never looks like a plain assignment. A node file holds them as plain values (5), apart from whether a node is paused, which only a script sets.
- A node's `id` and `instance` are only the files' (9).
- A `parent` that is left out is the root.
- The list that `node:getChildren()` gives is the script's own, a copy of the node's children at the call, as `getTags()` gives: changing it, or moving children with `setParent` inside a loop over it, passes over none of them.
- `node:setParent` keeps the node's own place, so the node moves with its new parent. To keep it where it is in the world, a script calls `node:setWorldPosition` after. A node cannot be moved under itself or a node under it, and the top node and the root cannot be moved.
- Under a scale of 0, on a node or on one above it, many points of its space are one point of the world, so `toLocal` and `setWorldPosition` cannot undo it. They give the point of its space nearest to its place that the world's point is drawn at, and the node's place itself under a scale of 0 on both axes: always a number, never `NaN` or an endless one, which would spread to every node that it moves.
- A node's tags (5) are words that mark it, for a script to ask about, such as a coin that only a node with the tag `player` takes: `if other:hasTag("player") then`. A tag holds no values and runs nothing; what does is a component, which `onlr.tree.findAllComponents` finds. Decided with the owner on 2026-12-23, in place of an empty script as the tag of a node. Any text but an empty one is a tag, and no list of a project's tags is kept, so a misspelt one finds nothing and gives no error; the inspector offers those that the project uses (13.4). A node has a tag once, however often a script adds it.
  - A component whose user chooses the tag declares a text with `pick = "tag"` (6.2), `Coin.takenBy = onlr.property.string("player", { pick = "tag" })`, and the inspector shows a dropdown of the project's tags. Its value is the tag, as a script takes it, `other:hasTag(self.takenBy)`, and a list of such texts holds several tags. None is an empty text, which no node has, so `hasTag` gives false for it and `findByTag` and `findAllByTag` find nothing, without an error; `addTag` and `removeTag` refuse it. Chosen by the owner on 2026-12-26, over a kind of property of its own, as its value is a text like any other.
  - Finding by a tag walks the tree, as `onlr.tree.find` does.
  - A save keeps them when the node's `onlr.saved` has `tags` (7.3); else a node has the tags of its node file again after a save is loaded.
- When each function takes effect is in section 6.4.
- The functions that declare properties are in `onlr.property` (6.2). The engine's components have functions of their own, such as the camera's (10).
- A function takes a type's name as one text, dots and all: `onlr.tree.findComponent("bump.world")`. `onlr.tree.findComponent` and `onlr.tree.findAllComponents` error on an unknown type name, with "did you mean".
- `onlr.tree.loadRoot` and `onlr.tree.loadAhead` check that the node file exists when called; `onlr.tree.spawn` checks that `x` and `y` are numbers when given; and setting a non-number on `posX` to `sclY` errors when its world transform is computed, naming the node and field.
- `onlr.tree.findComponent` finds what a root has one of. A component that many others need, such as the world that bodies collide in, is a component of the root (5), and the others find it by its type.
- `node:addComponent` checks property names (with "did you mean" and leaving the node untouched on failure) and converts every value and file path, including inside groups and lists, the same way as a node file. Already-made LÖVE objects (`Image`/`Canvas`, `Shader`, `Source`, `Font`), tilesets, curves, gradients, nodes and components pass through too.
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

- `onlr.save.snapshot()` gives what every `onlr.saved` of the tree keeps now, as a plain table of numbers, texts, booleans and tables, which any library can write: the root's node file, and for the top node and the root, each saved node's place, whether it is on, its tags and the properties that it names, the nodes of their files that were destroyed, the spawned nodes that are saved, and the runtime nodes made with `onlr.tree.newNode` that are saved.
- `onlr.save.restore(snapshot)` loads the snapshot's root in place of the root when the frame ends, as `onlr.tree.loadRoot` does (5), then, before any of its components starts: sets each saved node's place, tags and non-reference properties, as a script does after a spawn (6.4), and turns it on or off, the nodes in the tree's order, a parent before its children, and a node's values by their names' order, so each restore calls `enable` and `disable` in the same order; destroys the nodes that were destroyed; spawns the saved spawned nodes again and recreates saved `newNode` nodes (with all of their components, in order, and their saveable and project-file asset properties); resolves every saved `node` and `component` reference across all scopes once all nodes exist; and enters the recreated `newNode` components into the lifecycle. The top node stays, and gets what the snapshot keeps of it: its saved nodes' values, its destroyed nodes, and its saved spawned and `newNode` nodes, in place of those that it holds now. So `start`, and all that comes after, finds the saved values, and `load` the file's (and for recreated `newNode` nodes, `load` and `enable` see every saved value and reference already in place).
- A node is found in a save by its canonical scope address: its path of ids in the top node's file, the root's file, a saved spawned node's file, or a saved `newNode`'s index inside its scope (9). So the ids that the editor gives keep file-node saves right across edits, and references work across `top`, `root`, spawned prefabs, and saved `newNode` trees (including nested and circular references).
- A saved node that is destroyed is noted, when its `onlr.saved` has `exists`, in the file that made it, as soon as `node:destroy` is called, so a taken coin stays taken in every later save, also one of the same frame, as a game that saves at each coin takes, and after a read. The engine notes it, and `onlr.saved` itself only declares its properties. A spawned node or a `newNode` is kept when its own `onlr.saved` has `exists`; the saved nodes under it are kept with it.
- A property is named by its type and its name, `player.coins`, and a save keeps values, paths, curves, gradients, and references: `bool`, `integer`, `number`, `string`, `choice`, `color`, `vector`, `vector3`, `file`, `nodeFile`, `curve`, `gradient`, `node`, `component`, and `group` and `list` of those (6.2). A saved `node` or `component` reference pointing to an unsaved, destroyed, or missing node warns once via `onlr.warn` and saves/restores as `nil` instead of crashing. On recreated `newNode` components, project-file assets (`image`, `sound`, `font`, `shader`, `tileset`, and shader `values`) are also saved by their source path from `data.paths` (runtime-only assets with no file path warn once and stay at default). A property of another kind in `onlr.saved.properties`, a component that the node lacks, or a property that its type does not declare, is an error that names the node and the property, when the snapshot is taken. A value goes back through the same conversion as a node file's.
- The limits, as they are now:
  - A field that a script keeps in `self` and declares no property for, such as a timer's count, is not saved: what must be saved is a property.
  - A spawned node or `newNode` that is not saved (`exists = false` or no `onlr.saved`) takes the saved nodes under it with it: they are not kept.
  - A shader's `values` map on a file node is not saved through `onlr.saved.properties` (only on recreated `newNode` components).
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

### 7.5 Loading ahead

The files of a root load when it becomes the root (6.2), and the game stands still meanwhile: ten images of 2048 by 2048 took 1.6 s on the owner's computer, nearly all of it decoding, and sixty small ones 0.04 s. `onlr.tree.loadAhead(path)` loads them before, while the game runs, and the script switches when they are there. Decided with the owner on 2026-12-23, over a `loadRoot` that shows a loading root: any node shows the progress as the game's author likes, and a door loads the next room while the player still walks in this one.

``` lua
-- components/door.lua
function Door:start()
  self.next = onlr.tree.loadAhead("nodes/forest.lua")
end

function Door:update()
  self.bar.sclX = self.next:getProgress()
  if self.next:isReady() then
    onlr.tree.loadRoot("nodes/forest.lua")
  end
end
```

| Function             | Does                                                                                                     |
| -------------------- | -------------------------------------------------------------------------------------------------------- |
| `load:isReady()`     | Whether every file is loaded.                                                                            |
| `load:getProgress()` | How much is loaded, from 0 to 1, by the files' sizes (0 when cancelled with no files).                      |
| `load:cancel()`      | Stops the load, releases its decoded assets and files, when the game does not need them after all; it is never ready. |

- It loads what the node file names, as `preload` does (6.2): its values' files, its instances' node files with theirs, and those of its properties with `preload`.
- A thread decodes the images and the sounds, one at a time. The main thread makes LÖVE's objects of them when a frame ends, and loads the other files, for about 3 ms in each frame, one file at least.
- The files stay loaded until the node file becomes the root or is spawned, whose nodes hold them from then on, or until `cancel`, also when another root loads in between. A second call for a node file that still loads, or waits to be used, gives the same load, so a `cancel` ends it for both.
- A load that was used stays ready. A component that outlives the switch, such as one of the top node, forgets it when it calls `loadRoot`, or it would load the root again in every frame.
- `loadRoot` or `spawn` of a node file whose load is not done waits for nothing: it loads the files that are missing at once, as without `loadAhead`.
- A node file that is not there is an error of the call. A file that does not load, such as a torn image, stops nothing: its error comes when the node file is used, as without `loadAhead`.
- It loads nothing while the runner pauses the game, as no frame ends then (8.1).
- The limits, as they are now:
  - The node files themselves are read at the call, and fonts, shaders, tilesets and an image with a scale in its name, such as `tree@2x.png`, load on the main thread: a large one takes a frame longer.
  - Making the nodes is still the switch's own work, so a root of thousands of nodes takes its time then.
  - A sound that streams is only opened, as it is read while it plays.
  - The files that a script loads itself are not known to the engine.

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
- The engine runs on LÖVE's main thread, as a LÖVE game does, apart from the thread that decodes files for `onlr.tree.loadAhead` (7.5). A script may use `love.thread` as in any game.
- An error is LÖVE's: the game stops and LÖVE's own screen shows it, as in any game. The engine adds what LÖVE cannot know, as the owner chose on 2026-12-23, so a player's picture of the screen leads to the place:
  - LÖVE's message stays first, and under it stand the component and its node: `components/enemy.lua:14: attempt to index field 'target' (a nil value)`, then `(enemy on the node Bat 3)`.
  - An error at a line of an ira-script's built Lua (6.8), which its author never sees, names the block in the line's place, by the name that the graph panel's Find lists (13.9), its id and the node: `ira-scripts/door.lua: Set Property open (block s3tc00), on the node Lonely: attempt to index local 'door' (a nil value)`. An error in a function that a block called keeps its own place, and the block follows under it.
  - The component is read from the stack: the one whose file the message names, else the innermost whose function runs. An error outside the components, as in `main.lua`, stays as LÖVE gives it. The traceback is LÖVE's, with the built Lua's lines.
  - A warning (7.2) reads the stack too, but names the innermost component whose function the engine called, not one whose function that component called: a body that warns is named, and not its world.
  - `onlr.start` sets `love.errorhandler` to `onlr.errors.handler` when nothing set one before. A game may set its own handler, as LÖVE allows, and `onlr.errors.explain(message)`, called in it, gives the same text. Played from the editor, the runner's handler stays, and its screen shows the same text (12.6).
- Played from the editor, the stopped game still shows its nodes there (12.6).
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

| In `packages/onlr/`     | Holds                                                                                                                                                                                                                                                                                 |
| ----------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `manifest.lua`          | The engine's name and its version, as a package's manifest holds them (11.2).                                                                                                                                                                                                         |
| `init.lua`              | What `require("onlr")` gives: `start`, `conf`, and the namespaces of the files below. It joins them, sets where `require` looks (3.1), and does nothing else.                                                                                                                         |
| `library/loop.lua`      | `onlr.loop`: the loop and its steps (8.1).                                                                                                                                                                                                                                            |
| `library/errors.lua`    | `onlr.errors`: what the error screen says of an error, its component, node and block (8.1), and the node of a node file's wrong entry, for the editor (13.1).                                                                                                                                                                                           |
| `library/tree.lua`      | `onlr.tree`: the root, the tree and its lists (8.2).                                                                                                                                                                                                                                  |
| `library/node.lua`      | Nodes and their functions (7).                                                                                                                                                                                                                                                        |
| `library/component.lua` | Component types (6.1): finding and loading a type's file, a script's or an ira-script's, and a node's `components`.                                                                                                                                                                   |
| `library/order.lua`     | The order that a node's components run in (5). It requires nothing, so the editor shows them in it too (13.1).                                                                                                                                                                        |
| `library/life.lua`      | The life of components (6.4), and the lists that a frame walks (8.2).                                                                                                                                                                                                                 |
| `library/build.lua`     | Making nodes from node files: their fields, components and values (9).                                                                                                                                                                                                                |
| `library/instances.lua` | The walk over a node file's nodes and its instances, with their changes and ids (9), which the editor's trees share. It requires nothing.                                                                                                                                             |
| `library/property.lua`  | `onlr.property` (6.2), and turning a node file's values into a component's.                                                                                                                                                                                                           |
| `library/checks.lua`    | What a node's fields and each kind of value may be (5, 6.2), and how an error says what is wrong with one. It requires nothing, so the editor's services check by it (13.1).                                                                                                          |
| `library/curve.lua`     | `onlr.Curve`, what a `curve` property gives a component: its points and `at(x)` (6.2); a curve as a shader's array and as GLSL (6.7, 6.8).                                                                                                                                            |
| `library/gradient.lua`  | `onlr.Gradient`, what a `gradient` property gives a component: its stops, its blend and `at(t)` (6.2); a gradient as a shader's array and as GLSL (6.7, 6.8).                                                                                                                         |
| `library/font.lua`      | `onlr.font`: fonts at the size that the drawing shows them (10).                                                                                                                                                                                                                      |
| `library/richtext.lua`  | `onlr.richtext`: a text's marks, parsed, laid out and drawn (10.1).                                                                                                                                                                                                                   |
| `library/shader.lua`    | Shaders (6.7): loading a GLSL file or an ira-shader, reading its values, checking it as GLSL ES, `time` and `dpiscale`.                                                                                                                                                               |
| `library/graph.lua`     | Graphs (6.8): reading a graph, building its code, loading an ira-script as a component type, and naming the block of a line of it. `onlr` does not join it: a game uses a graph through its component or its shader, never the builder, which the preview runs for the editor (12.5). |
| `library/wires.lua`     | The kinds of a graph's pins, and which wires can join (6.8). It requires nothing, so the editor loads it from the project's engine (13.9).                                                                                                                                            |
| `library/blocks/`       | The types of blocks (6.8), a file for each family: each type's pins and the code that it builds: `event.lua`, `flow.lua`, `input.lua`, `property.lua`, `node.lua`, `math.lua`, `pattern.lua`, `text.lua`, `call.lua`, `debug.lua` and `output.lua`.                                   |
| `library/data.lua`      | Reading data files (4), and loading the files that properties name.                                                                                                                                                                                                                   |
| `library/ahead.lua`     | Loading files while the game runs, for `onlr.tree.loadAhead` (7.5); `library/decoder.lua` is its thread.                                                                                                                                                                              |
| `library/formats.lua`   | The definitions of the data files' formats (4.3). Only a code editor reads it.                                                                                                                                                                                                        |
| `components/`           | The engine's components (10), one in each file: `sprite.lua`, `text.lua`, `typing.lua`, `shape.lua`, `paint.lua`, `grid.lua`, `parallax.lua`, `shader.lua`, `saved.lua`, `screen.lua`, and the camera's in `camera/`: `view.lua`, `follow.lua`, `limits.lua` and `shake.lua`. |
| `license.txt`           | The engine's licence, which an export holds (14.1).                                                                                                                                                                                                                                   |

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

  | Field     | Holds                                                                                        |
  | --------- | -------------------------------------------------------------------------------------------- |
  | `base`    | The node file that the instance is made from.                                                |
  | `changes` | What the instance changes in the base's nodes: for each changed node, an entry under its id. |

- The instance is the base's nodes with the changes laid over them: what a change writes replaces the base's, and what it leaves out is the base's.
- Every node of the base is changed in the same way, the first one and those under it. In the sample, `c0in7x` is the coin itself and `g1nt4k` is its glint.

  | In a change                                                                            | Does                                                                                                                                   |
  | -------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
  | `name`, `posX`, `posY`, `rot`, `sclX`, `sclY`, `z`, `active`, `tags`, `componentOrder` | Replaces the same field of the node. `tags` and `componentOrder` replace the base's whole list, so an empty `tags` takes them all off. |
  | `components`                                                                           | Is laid over the node's components, name by name: each value replaces that property's. A component that the node lacks is added to it. |
  | `children`                                                                             | Adds nodes under the node, after its own children. They are nodes of the file that writes them, with ids of that file.                 |

- A value replaces a property whole. A group is the exception (6.2): it is laid over field by field, and one that is no table is an error, as a value of any other kind that does not fit is.
- An empty text takes away the file, the node or the component that the base names, such as `picture = ""`, since what a change leaves out is the base's (6.2). A variant that takes one away gives none to its own instances, which may name one again.
- So an instance changes values, and adds components and children. It removes no node and no component: what it does not want of its base, it turns off, with `active = false` for a node and `enabled = false` for a component, as the sample does with the glint. What is off still loads, and stays in the tree.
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

The engine has thirteen component types: `onlr.shape`, a node's outline, `onlr.grid`, a layer of tiles (11.7), three that draw, one that types a text, one that draws through a shader, `onlr.screen`, which scales the game to the window (11.10), `onlr.saved`, which says what a save keeps (7.3), and the camera's four in the folder `camera/`: the view, and three that help it. A folder of types (6.1) keeps a family together, so `onlr.camera.follow` is found beside `onlr.camera.view`. They are written as scripts are, with the functions of section 7 and LÖVE alone, but `onlr.screen`, which wraps push (11.10).

| Type                 | Is                                                                                                                                                                  |
| -------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `onlr.sprite`        | An image, or a part of one.                                                                                                                                         |
| `onlr.text`          | A text in a font, with marks that colour and move parts of it (10.1).                                                                                               |
| `onlr.typing`        | Types its node's text letter by letter, with a sound, and tells its node (10.1).                                                                                    |
| `onlr.shape`         | A node's outline: a rectangle, a circle, a polygon or a line. It draws nothing in the game.                                                                         |
| `onlr.paint`         | Draws its node's `onlr.shape`, filled or as an outline, in a colour.                                                                                                |
| `onlr.grid`          | A layer of tiles: cells that name the tiles of a tileset, which it draws, and which bodies and paths read (11.7).                                                   |
| `onlr.shader`        | Draws its node and all under it through shaders, in passes (6.7): the first on each draw alone or on all of them as one picture, and each later one on the picture. |
| `onlr.screen`        | Draws the game at its own size, such as 320 by 180, and scales it to the window, with bars where the shapes differ (11.10).                                         |
| `onlr.saved`         | What a save keeps of its node: its place, whether it is on, its tags, whether it exists, and properties of its components (7.3).                                    |
| `onlr.camera.view`   | A view: it draws its node and all under it as a group (5), moved, turned and zoomed so that the middle of its screen shows its point.                               |
| `onlr.camera.follow` | Moves its node's camera to follow a node, smoothly, with a deadzone.                                                                                                |
| `onlr.camera.limits` | Keeps what its node's camera shows inside a rectangle, such as a level's edges.                                                                                     |
| `onlr.camera.shake`  | Shakes its node's camera when a script asks, and the shake fades.                                                                                                   |

- A camera shows only what is under its node. So a level puts its world under a node with the camera, and what stays on the screen, such as a score, beside that node. The score draws at the window's pixels, and the camera does not move it.
- What no camera holds draws as plain LÖVE does, with 0, 0 at the window's top left.
- A camera's screen is what it draws into, of the size of its `width` and `height`: when they are 0, as they are by default, the game's screen, `onlr.getScreenSize()`, which is the window's unless a component that scales the game set its own with `onlr.setScreenSize(width, height)`, as `onlr.screen` does (11.10). So a camera under a screen follows a game whose size changes with the window, and a camera's own `width` and `height` still win. The engine knows nothing of push: any component that scales the game calls the same function, and `nil, nil` when it stops. Things that read `love.graphics.getWidth()` themselves still get the window's.
- A camera's properties move it, not its node's place, which moves the world under it. A script follows the player by setting them in `lateUpdate`: `camera.posX, camera.posY = player.posX, player.posY`.
- `camera:toWorld(x, y)` turns a point of the camera's screen into the point of the world that the camera shows there, in the space of `node:toWorld` (7). `camera:toScreen(x, y)` turns it back. So a click finds its place in the level: `camera:toWorld(love.mouse.getPosition())`. In a game that a library scales, the library first turns the pointer's place into the game's, such as with push's `toGame`.
- A package of a camera library gives a component that draws a group in the same way (11).

Their properties use LÖVE's names wherever LÖVE has one:

| Type                 | Property                    | Kind                                              | Default            | Is                                                                                                                                                                                                                                                                                                                             |
| -------------------- | --------------------------- | ------------------------------------------------- | ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `onlr.sprite`        | `image`                     | `image`                                           |                    | The image.                                                                                                                                                                                                                                                                                                                     |
|                      | `quad`                      | `group` of `x`, `y`, `width` and `height`         | 0                  | The part of the image to draw, as a LÖVE quad. A `width` or a `height` of 0 draws the whole image.                                                                                                                                                                                                                             |
|                      | `origin`                    | `vector`                                          | 0, 0               | The point of the image, in its pixels, that is at the node's place. The node turns and scales around it.                                                                                                                                                                                                                       |
|                      | `color`                     | `color`                                           | white              | What the image is multiplied by, as `love.graphics.setColor` does.                                                                                                                                                                                                                                                             |
| `onlr.text`          | `text`                      | `string`, translated                              | `"Text"`           | The text: an id, which shows in the game's language (7.4), or a text that no language knows, which shows as it is.                                                                                                                                                                                                             |
|                      | `font`                      | `font`                                            | LÖVE's default, 12 | The font.                                                                                                                                                                                                                                                                                                                      |
|                      | `color`                     | `color`                                           | white              | The text's colour.                                                                                                                                                                                                                                                                                                             |
|                      | `width`                     | `number`                                          | 0                  | Where lines wrap, as the limit of `love.graphics.printf`. 0 wraps nothing.                                                                                                                                                                                                                                                     |
|                      | `align`                     | `choice` of left, center, right and justify       | left               | How the lines lie within `width`.                                                                                                                                                                                                                                                                                              |
| `onlr.typing`        | `speed`                     | `number`                                          | 30                 | Letters a second. 0 shows the text at once.                                                                                                                                                                                                                                                                                    |
|                      | `sound`                     | `sound`                                           |                    | Played for each letter that is not a space or a sign.                                                                                                                                                                                                                                                                          |
|                      | `soundEvery`                | `integer`                                         | 2                  | Letters for each sound: 1 plays it for every letter.                                                                                                                                                                                                                                                                           |
|                      | `pitch`                     | `group` of `min` and `max`                        | 0.9, 1.1           | Each sound's pitch is chosen between them, so it does not drone.                                                                                                                                                                                                                                                               |
|                      | `autoPlay`                  | `bool`                                            | true               | Types the text when the component starts. Otherwise the text shows whole until a script calls `play`.                                                                                                                                                                                                                          |
| `onlr.shape`         | `kind`                      | `choice` of rectangle, circle, polygon and line   | rectangle          | The shape. The inspector shows only the properties of the chosen kind (6.2).                                                                                                                                                                                                                                                   |
|                      | `width`, `height`           | `number`                                          | 32                 | A rectangle's size.                                                                                                                                                                                                                                                                                                            |
|                      | `radius`                    | `number`                                          | 16                 | A circle's.                                                                                                                                                                                                                                                                                                                    |
|                      | `points`                    | `list` of `vector`                                |                    | A polygon's corners, or a line's points, in the node's space.                                                                                                                                                                                                                                                                  |
|                      | `origin`                    | `vector`                                          | 0, 0               | A rectangle's and a circle's: the point of the shape that is at the node's place, as a sprite's (above), a rectangle's from its top left and a circle's from its middle. The node turns and scales around it. A polygon's and a line's points are in the node's space already, so they have none, and one value has one owner. |
| `onlr.grid`          | `tileset`                   | `tileset`                                         |                    | The tileset whose tiles the cells name (11.7). Its tiles' size is the cells'.                                                                                                                                                                                                                                                  |
|                      | `columns`, `rows`           | `integer`                                         | 20, 15             | The grid's size in cells.                                                                                                                                                                                                                                                                                                      |
|                      | `cells`                     | `list` of `string`                                | empty              | Each row from the top, its tiles from the left parted by spaces, 0 for none, with `h`, `v` and `d` after a flipped tile (11.7).                                                                                                                                                                                                |
|                      | `color`                     | `color`                                           | white              | What the tiles are multiplied by, as `love.graphics.setColor` does.                                                                                                                                                                                                                                                            |
| `onlr.parallax`      | `factor`                    | `vector`                                          | 0.5, 0.5           | Scroll speed relative to the active camera (`0` fixed on screen, `1` normal world speed; 11.7).                                                                                                                                                                                                                                |
|                      | `origin`                    | `vector`                                          | 0, 0               | World point where the parallax offset is zero.                                                                                                                                                                                                                                                                                 |
| `onlr.paint`         | `mode`                      | `choice` of fill and line                         | fill               | Filled, or as an outline. A line shape is a line in either.                                                                                                                                                                                                                                                                    |
|                      | `lineWidth`                 | `number`                                          | 1                  | The width of a line and of an outline, as `love.graphics.setLineWidth`.                                                                                                                                                                                                                                                        |
|                      | `color`                     | `color`                                           | white              | The shape's colour.                                                                                                                                                                                                                                                                                                            |
| `onlr.shader`        | `covers`                    | `choice` of draws and picture                     | draws              | How the first pass shades. `draws`: each draw of its nodes goes through the shader alone, as a hit's flash or an outline needs. `picture`: its nodes draw into one picture, which then draws through the shader, as a blur or a ripple over a whole level needs.                                                               |
|                      | `passes`                    | `list` of a `group`: `shader`, `blend`, and `values` (6.2) | empty     | The shaders, in the order that they shade, each with its values: a GLSL file or an ira-shader; and its `blend`, a `choice` of `normal`, which shows its result as it is, or one of LÖVE's blend modes, `add`, `subtract`, `multiply`, `screen`, `lighten` and `darken`, which mixes it with what is under it (below).   |
| `onlr.saved`         | `place`                     | `bool`                                            | true               | The node's place, turn, scale and `z`.                                                                                                                                                                                                                                                                                         |
|                      | `active`                    | `bool`                                            | false              | Whether the node is on, as `node:setActive` sets it.                                                                                                                                                                                                                                         |
|                      | `tags`                      | `bool`                                            | false              | The node's tags, as `node:addTag` and `node:removeTag` left them (5).                                                                                                                                                                                                                        |
|                      | `exists`                    | `bool`                                            | true               | A node of a file that is destroyed stays destroyed, as a taken coin; a spawned node is spawned again (7.3).                                                                                                                                                                                                                    |
|                      | `properties`                | `list` of `string`, with `pick`                   | empty              | The properties that the save keeps, each its type and its name, such as `player.coins`: the inspector offers those of the node's components that a save keeps (6.2).                                                                                                                                                           |
| `onlr.screen`        | `size`                      | `choice` of five                                  | fixed              | How the game's size is found: fixed, window, expand, keepWidth or keepHeight (11.10).                                                                                                                                                                                                                                          |
|                      | `width`, `height`           | `number`                                          | 320, 180           | The game's size in pixels, but with `window`.                                                                                                                                                                                                                                                                                  |
|                      | `divide`                    | `integer`                                         | 1                  | With `window`: the window's size is divided by it, so 2 makes each pixel of the game 2 by 2.                                                                                                                                                                                                                                   |
|                      | `pixelPerfect`              | `bool`                                            | false              | Scales by whole numbers only, as pixel art needs.                                                                                                                                                                                                                                                                              |
|                      | `stretched`                 | `bool`                                            | false              | Fills the window, with no bars.                                                                                                                                                                                                                                                                                                |
|                      | `borderColor`               | `color`                                           | black              | The bars' colour.                                                                                                                                                                                                                                                                                                              |
|                      | `scaling`                   | `choice` of draw and canvas                       | draw               | `draw` scales the drawing, so text stays sharp; `canvas` draws into a canvas of the game's size, which is scaled.                                                                                                                                                                                                              |
| `onlr.camera.view`   | `posX`, `posY`              | `number`                                          | 0                  | The point, in its node's space, that the middle of its screen shows.                                                                                                                                                                                                                                                           |
|                      | `rot`                       | `number`                                          | 0                  | Its angle, clockwise. What it shows turns the other way.                                                                                                                                                                                                                                                                       |
|                      | `zoom`                      | `number`                                          | 1                  | How large the camera shows its nodes: 2 is twice as large.                                                                                                                                                                                                                                                                     |
|                      | `width`, `height`           | `number`                                          | 0                  | The size of its screen, in pixels. 0 is the game's screen, `onlr.getScreenSize()`.                                                                                                                                                                                                                                             |
| `onlr.camera.follow` | `target`                    | `node`                                            |                    | The node that the camera follows. A script may set it.                                                                                                                                                                                                                                                                         |
|                      | `offset`                    | `vector`                                          | 0, 0               | Added to the target's place: the camera shows a point ahead of it or above it.                                                                                                                                                                                                                                                 |
|                      | `smoothing`                 | `number`                                          | 0.1                | About the seconds that the camera takes to catch up. 0 keeps it on the target.                                                                                                                                                                                                                                                 |
|                      | `deadzone`                  | `vector`                                          | 0, 0               | A rectangle around the camera's point in which the target moves and the camera does not.                                                                                                                                                                                                                                       |
| `onlr.camera.limits` | `x`, `y`, `width`, `height` | `number`                                          | 0, 0, 640, 360     | The rectangle, in the camera's node's space, that all the camera shows stays in.                                                                                                                                                                                                                                               |
| `onlr.camera.shake`  | `amplitude`                 | `vector`                                          | 8, 8               | The farthest it moves, across and down.                                                                                                                                                                                                                                                                                        |
|                      | `angle`                     | `number`                                          | 0.05               | The farthest it turns, an angle (6.2).                                                                                                                                                                                                                                                                                         |
|                      | `frequency`                 | `number`                                          | 15                 | How fast it shakes.                                                                                                                                                                                                                                                                                                            |
|                      | `decay`                     | `number`                                          | 1.5                | How much of a shake of 1 fades in a second.                                                                                                                                                                                                                                                                                    |

- A text draws at the size that the drawing shows it. LÖVE makes a font's letters at the font's size, so a node's scale, a camera's zoom or the node view's zoom would stretch those pixels and blur them. `onlr.text` measures how much the drawing scales, the larger of its two axes, takes the same font at that size, and draws it at the inverse scale; when the drawing neither turns nor stretches, it also puts the text's place on a whole pixel of the screen. These are `onlr.font.sharp` and `onlr.font.apply`, which a script that draws text uses the same way, and SUIT's widgets use too (11.13). A font of a size is loaded once, and asking for it again, as each draw does, finds it with no new key or table, so a scaled text makes no garbage. The limits:
  - A font that the engine did not load, such as one that a script made with `love.graphics.newFont`, draws as LÖVE draws it, stretched.
  - A size is made at most 512, and each size that a scale gives is a font of its own: a text whose scale a tween moves makes many. The 16 drawn last stay loaded, of all the game's fonts, and the one drawn the longest ago goes when another is made, unless a component holds it, so a smooth zoom keeps no texture for each size that it passed; the rest go when the root changes (6.2). `font.apply` works out the drawing's scale once for the size and the pixel.
  - A text that a node stretches more on one axis is sharp along the larger one only.
  - Lines that wrap, of a `width`, are measured with the sharp font, so they may break a little apart from where `bounds` says.
  - Under push's canvas (11.10), the scale of the canvas is not in the drawing, so the text is as sharp as the game's own size.
- One value has one owner (0.1): `onlr.shape` holds a node's outline, and what uses an outline reads it there, each time it uses it. `onlr.paint` draws it, `physics.collider` collides with it (11.4), a shadow caster casts a shadow of it (11.14), and `bump.body` takes its rectangle (11.3). So the user sizes a wall once, and its look, its collision and its shadow follow. Each needs `onlr.shape` (6.6). A level's tiles have one owner in the same way, `onlr.grid`: `bump.body` and `physics.collider` on its node, which need `onlr.shape` or `onlr.grid`, make its collidable cells collide, and `astar.finder` reads its cells and their costs (11.7, 11.18).
- `shape:outline()` gives the shape in its node's space, the origin taken off a rectangle and a circle, as LÖVE's functions take it: a rectangle's `x`, `y`, `width` and `height`, a circle's `x`, `y` and `radius`, or the `points` as one list, x, y, x, y. `shape:drawShape(mode)` draws it with LÖVE in the colour that is set; a polygon of fewer than 3 corners, or a line of fewer than 2 points, draws nothing. `outline` makes a new table at each call, for what reads the shape now and then, such as a body when it starts; `drawShape`, which draws at each frame, makes none: a rectangle and a circle draw from the shape's values, and a polygon's or a line's points go into one list that the shape keeps and fills again.
- While a shader is set, as an `onlr.shader` of the node or a node above it sets it (6.7), a filled shape draws as a mesh, a fan as `love.graphics.polygon` fills, whose UV goes from 0 to 1 across the shape's bounds, so a shader's `uv` goes across a shape as across a sprite's image, and a graph by `uv` looks the same on both. A circle has LÖVE's count of corners for its radius at a scale of 1. The shape keeps its mesh, and makes it again only when its values change. Without a shader the UV shows nowhere, and LÖVE's own `rectangle`, `circle` and `polygon` draw it, which LÖVE batches into few draws. The limit: a mesh is a draw of its own, so 5000 shapes under one shader take about 12 ms a frame to draw, against about 7 ms with LÖVE's batched shapes, measured offscreen on the owner's computer; shapes without a shader keep their speed. An outline has no UV, as a line has no inside.
- In the node view, an outline that no `onlr.paint` draws shows as a thin green line of one pixel at any zoom, as a collider's does in Unity, so a node of a shape alone is seen and chosen; on a node that paints it, the line shows when the node is chosen.
- Each pass holds its shader's values (6.7) in `values`, a table with a field for each. The inspector shows them under the pass's shader, one row each, as the file and its notes declare them, and a node file keeps those that the user set, as `passes = { { shader = "effects/flash.glsl", values = { amount = 0.5 } } }`. A script sets one as a field, `shader.passes[1].values.amount = 1`, and the shader gets it before the next draw. Components that name one file share its shader, so each pass sends all of its file's values before it draws (6.7).
- `onlr.shader` is a group (5). With `draws`, it sets its shader, sends its values, draws its nodes, and sets back the shader that was set before it. LÖVE has one shader at a time, so a shader under it replaces it for the nodes under that one: a player's flash and its level's tint do not add up. Shaders add up in passes, which shade one after another, or under a `picture`, which shades what the shaders under it drew. With `picture`, it draws its nodes into a canvas of the size of what it draws into, the window or push's canvas (11.10), at the screen's pixel density, so it stays sharp on a phone. It clears the canvas to transparent, draws its nodes with the drawing's place, then draws the canvas through the shader with none, so they are not moved twice. So what drew before its node shows where its nodes draw nothing, and a `picture` above other shaders takes in what they drew.
- With more than one pass, the nodes draw into a picture: through the first pass's shader with `draws`, or as they are with `picture`, when the first pass shades the picture too. Each later pass draws the picture before it through its shader into another picture, and the last into what the drawing goes into. So a flash on each sprite and a ripple over the group are one component of two passes, and the passes draw into two canvases, which they take in turn. A pass without a shader is passed over, and with no pass the nodes draw as if there were no component.
- A shader reads a picture's colours as the nodes drew them, as it reads an image's, so one shader looks right with `draws` and with `picture`. A canvas holds colours multiplied by their alpha, and LÖVE's blending multiplies what a shader gives, so before each pass the engine draws the picture into another with its colours divided by their alpha. Before, each shader had to divide by itself, and one that did not gave soft edges a grey ring; the owner chose on 2026-12-23 that the engine does it. A transparent pixel takes the colour of those around it, with an alpha of 0, so a shader that reads between two pixels, as a ripple does, darkens no edge.
- The result is drawn with LÖVE's own blending: a shader that gives a colour to a transparent pixel, as a tint does, leaves it transparent. A shader that mixes several pixels, as a blur does, multiplies each by its alpha and divides the mean, as `blur.glsl` does (11.11), so transparent ones do not count.
- A pass's `blend`, as the owner chose on 2026-12-22, mixes its result with what is under it: for a later pass, or the first under `picture`, the picture before it, which the pass's picture starts as, and its result then draws onto it by LÖVE's blend mode of that name; for a first pass under `draws`, what each draw lands on. `normal` is as it was: the result alone, or each draw by LÖVE's `alpha`. A last pass that mixes does so in another picture, which then draws onto what the drawing goes into. LÖVE's blends want colours multiplied by their alpha, so a pass that mixes draws into a picture first, which then mixes. LÖVE's `add` keeps the alpha of what is under it, so what a pass adds where the picture is empty would only brighten the ground, and vanish on a light one; so the added picture's alpha goes over the other's too, and a glow keeps its nodes' colours on any ground. Under `draws`, `multiply`, `lighten` and `darken` take each draw's colours as they are.
- `nodes` is the engine's, as `time` is (6.7), and the owner chose it on 2026-12-22: a pass's shader that declares `extern Image nodes` gets the picture of the component's nodes as they drew, before any pass, so a glow's last pass adds its blur onto them. Whenever any pass reads `nodes`, `onlr.shader` draws the nodes into a picture first automatically, even if `covers` is `draws`, and keeps `nodes` in a canvas of its own.
- In the node view, `onlr.shader` draws as in the game, through `drawTreeEditor` (6.5), with `time` at 0. While its node is chosen, its `updateEditor` moves `time`, so a shader that moves with it plays, as an animation does.
- The limits of `onlr.shader`, as they are now:
  - Each `draws` sets its shader twice, and each set ends a batch of LÖVE's draws. So many nodes with a shader each cost many draws; one shader on their parent shades them all at the cost of one.
  - Shaders under a `draws` do not add up, as above; passes do.
  - A `picture`, and each pass after the first, costs canvases of the screen's size: two for one pass over a picture, the nodes' and the one that its shader reads; three for more passes; and one more each for `nodes` and for a pass that mixes. Dividing the colours costs a drawing of the screen's size at each pass, 0.025 ms at 1920 by 1080 on the owner's computer, measured on 2026-12-23; on a phone it is not measured. The component keeps them while the size stays, releases one that a new size replaces, and releases them all when it is destroyed, so they do not wait for the garbage collector. Its sends make nothing new at a frame: the values that a node does not set are worked out once for each shader's file, with a gradient's and a curve's arrays, and the passes that draw are listed in one kept list; a node's own gradient or curve is turned into its array at each send, since a script may change it in place.
  - An instance's change to one pass's value is a change of the whole list of passes, as a `list`'s change is (9): the instance keeps every pass as it was then, and a later change of its base's passes does not reach it.
- A sprite, a grid, a text and a paint have `drawEditor` (6.3), as they look, a grid's `updateEditor` plays its animated tiles while its node is chosen, and its `drawMarks` its edge, and a text's `updateEditor` moves its effects while its node is chosen (10.1); a typing has none, as typing is seen in the game; a shape, a camera's view and its limits have `drawMarks`, as only the editor shows them; and all but the paint have `bounds`. `onlr.paint`'s node is chosen by its shape's bounds; the camera's follow draws its deadzone as a mark and has no `bounds`, and its shake shows nothing. A camera's `drawMarks` draws the frame of what it shows, in blue and 3 pixels wide, named "Camera" inside its top left, at the same size at any zoom.
- `onlr.parallax` is a group (`drawTree`) that shifts its node and children by `(camera - origin) * (1 - factor)` in world space inside the active `onlr.camera.view` (nested parallax nodes multiply their factors). It needs `onlr.camera.view` with `where = "above"` (warning in Inspector if missing; draws without offset when no camera is active or in the node view, so layers stay at their authored places for editing).
- The camera's helpers are components beside `onlr.camera.view` on its node, which need it (6.6), and a game takes those that it wants. They change the camera's own properties, so a script can do all that they do, and they leave it to one when it sets the camera itself.
  - `onlr.camera.follow` moves the camera's `posX` and `posY` in `lateUpdate` (6.4), after the scripts and the physics moved its target. Its smoothing is the same at any frame rate. `snap()` puts the camera on its target at once, as when the follow starts, a level begins, or the player is put elsewhere.
  - `onlr.camera.limits` moves the camera's point so that all it shows, at its zoom and its angle, is inside its rectangle; a view larger than the rectangle is centred on it. It does so in `lateUpdate`, and `clamp()` does it at once: the follow calls it after each move, so the two agree whichever updates first. In the node view it draws its rectangle, orange.
  - `onlr.camera.shake` shakes when a script calls `shake(amount)`: 0.3 is a bump, and 1, the most, an explosion. Shakes add up and fade. The shake grows as the square of the amount, and moves by LÖVE's noise, smooth from frame to frame. It sets the camera's `shakeX`, `shakeY` and `shakeRot`, which are not properties: the camera adds them to its point and its angle when it draws, and nowhere else, so a shake does not move the camera's point that the follow and the limits set.
  - A script reaches them by the folder: `self.node.components.onlr.camera.follow`, and the view as `components.onlr.camera.view`.
  - `camera:getSize()` gives the size of its screen, which the limits use; divided by its zoom, it is the size of what it shows.
  - A zoom below its least, 0.01, which a script may set, is taken as 0.01, so the camera's functions and its drawing always give numbers. A camera whose node has a scale of 0, or one above it, draws nothing, as all that it shows is then drawn at no size (7).
- The limits of the camera's helpers, as they are now:
  - A target is a node of the same node file, as every node property is (6.2). A target of another file, such as a player that the level spawns, is set by a script.
  - A shake can show past the limits by its amplitude.
  - `camera:toWorld` and `toScreen` take no shake, so a click during a shake is off by it.
  - The follow and the limits run in `lateUpdate`; a script that sets the camera in its own `lateUpdate` after them is not limited until the next frame.

### 10.1 Marks and typing

A text holds marks: tags in square brackets that colour and move parts of it, and tell typing where to pause and wait. `onlr.text` draws them, and `onlr.typing`, beside it, types the text letter by letter, as a game's dialogue needs. Planned with the owner and built on 2026-12-08, in place of the SYSL-Text package (11.2), whose marks they follow: square tags, as SYSL-Text and Godot write them, with named values (similar to Godot's).

``` text
Welcome, [color=#ffd040]traveller[/color]![pause=0.4] The door is [shake]locked[/shake].[wait] [speed=0.3]...[/speed]
```

- A tag opens with `[name]` and closes with `[/name]`, which ends the last open tag of that name; a tag that is never closed goes to the text's end. A tag takes a main value after `=`, and named values after a space, each optional: `[wave]`, `[wave=4]`, `[wave amplitude=4 frequency=2]`. A value left out is the default below; one that is not a number where a number is wanted is the default too.
- `[[` is a plain `[`. A tag of a name that is none of these and no effect of the game's own (below), such as `[1]`, or that is written wrong, such as `[wave spread]`, is plain text (similar to Godot), so a text that holds brackets shows them.
- Spans of letters nest, and add up: a `[wave]` inside a `[shake]` moves its letters by both. Of two colours, speeds or voices, the inner one wins.

| Tag       | Main value  | Named values, and their defaults                           | Does                                                                                             |
| --------- | ----------- | ---------------------------------------------------------- | ------------------------------------------------------------------------------------------------ |
| `color`   | `color`     |                                                            | Colours its letters: `#rgb`, `#rrggbb` or `#rrggbbaa`, multiplied by the text's `color`.         |
| `shake`   | `amplitude` | `amplitude` 1.5 pixels, `frequency` 15                     | Each letter jitters, smoothly, by LÖVE's noise, as `onlr.camera.shake` moves (10).               |
| `wave`    | `amplitude` | `amplitude` 3 pixels, `frequency` 1 a second, `spread` 0.5 | The letters bob on a wave, each `spread` radians behind the one before.                          |
| `rainbow` | `frequency` | `frequency` 0.5 a second, `spread` 0.08                    | The letters' colours go round the rainbow, each `spread` of a turn behind the one before.        |
| `fade`    | `time`      | `time` 0.25 seconds                                        | Each letter fades in over its time from when it shows: as it is typed, or when the text appears. |
| `pause`   | `seconds`   | 0.5                                                        | Typing stops for that long.                                                                      |
| `wait`    |             |                                                            | Typing stops until a script calls `advance`.                                                     |
| `speed`   | `speed`     | 1                                                          | Its letters type that many times as fast.                                                        |
| `voice`   | `sound`     |                                                            | Its letters play that sound file, such as `sounds/king.wav`, in place of the typing's `sound`.   |

- A game or a package registers custom marks with `onlr.richtext.register(name, effect)` and removes them with `onlr.richtext.unregister(name)` (similar to `onlr.setTranslator`, 7.4). To show them in the editor's node view too, register them in a component's `load` and `loadEditor` callbacks (6.5) on the top node (12.3) or on the text's node:

  ``` lua
  -- components/text_effects.lua
  local onlr = require("onlr")
  ---@class text_effects : onlr.Component
  local Effects = {}

  local function register()
    onlr.richtext.register("ghost", {
      values = { height = 5, speed = 1.5 },
      main = "height",
      apply = function(letter, values, time)
        local t = time * values.speed - letter.index * 0.4
        letter.y = letter.y + math.sin(t) * values.height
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

  | Field                         | Holds                                                                                                                                        |
  | ----------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
  | `apply(letter, values, time)` | Called for each letter of the mark at each draw: it changes the letter, by the mark's values and the seconds that the text has run.          |
  | `values`                      | What a mark can set, `[ghost height=8]`, each a number or a text with its default. A value of another kind is passed over, as the engine's.  |
  | `main`                        | The value that `[ghost=8]` sets. Without one, such a tag is plain text.                                                                      |

  | Field of `letter`       | Is                                                                                                                          |
  | ----------------------- | --------------------------------------------------------------------------------------------------------------------------- |
  | `text`, `index`, `age`  | The letter, its number in the text from 1, and the seconds since it was shown: read, not changed.                           |
  | `x`, `y`                | Its place, in the node's pixels.                                                                                            |
  | `r`, `g`, `b`, `a`      | Its colour, which the text's `color` multiplies.                                                                            |
  | `rot`, `sclX`, `sclY`   | Its turn, in radians, and its size, both around its middle, named as a node's (5). The letters beside it keep their places. |

  - Marks add up in the order they opened, so an effect changes what it finds, `letter.y = letter.y + 2`, and does not set it, or it undoes the marks around it.
  - The tag's name is a Lua identifier, read in any letters, large or small, as the engine's marks are. A name of the engine's marks, such as `"wave"`, or an effect without `apply`, or a `main` that `values` does not hold, is an error at `register`.
  - Calling `register` or `unregister` clears the parse cache and bumps `onlr.richtext.version`, so every `onlr.text` re-parses right away. In the editor, the preview loads `manifest.topNode` and runs its components' `loadEditor` callbacks (12.3), and starts again when a script changes (12.5).
  - An error in `apply` is the text's: it names the effect's file and line, then `onlr.text` and the node (8.1).
- The names of the values are the camera's shake's, `amplitude` and `frequency` (0.1, principle 13), and offsets are in the node's pixels, so a text's shake and a camera's are set alike.
- `onlr.richtext` is the shared part, so whatever draws a text reads its marks in one way: `onlr.text`, a script's own dialogue box, and a translated text, whose translations keep their marks. `onlr.richtext.parse(text)` gives an `onlr.RichText`: the text's letters as UTF-8 characters, its `plain` text, each letter's colour and effects, and what typing does before each letter, its `stops`, `speeds` and `voices`. A text is parsed once, and the same text gives the same table while something holds it, so a text that is drawn at each frame makes no garbage. `rich:draw(font, limit, align, scale, time, shown, appeared)` sets the font and draws it as `love.graphics.printf` would, in the colour that is set. `onlr.richtext.plain(text)` gives the text without its marks, which `onlr.text`'s `bounds` measures.
- A text whose letters neither move nor fade, and that shows whole, draws with one `love.graphics.printf` of LÖVE's coloured text, as fast as a text without marks. Otherwise each letter draws on its own, where `printf` would have put it: the lines that LÖVE's `getWrap` gives, each letter at the width of what comes before it on its line, aligned as `printf` aligns, a line by its width without the spaces at its end, and a justified line with each space's share of the room floored, as LÖVE 11 does. `samples/text` checks that both ways give the same pixels in every align. A text's letters are laid out once for each font, and again when its `width` or `align` changes.
- The font is the sharp one (10, `onlr.font`), so marks and typing keep a text sharp under a scale, a camera's zoom and the node view's.
- `onlr.text` keeps its own clock, `time`, which its `update` moves, and notes when each letter is first shown, for `fade` and the `age` of the game's own effects. Its field `shown`, which is no property, is how many letters show, from the first, and all of them when it is `nil`: `onlr.typing` sets it, as `onlr.camera.shake` sets the camera's `shakeX`.
- `onlr.typing` needs `onlr.text` (6.6). It types at `speed` letters a second, each letter after the one before by `1 / (speed × the [speed] of the letter)`, waits at each `[pause]`, and stops at each `[wait]`. It plays `sound` for each letter that is not a space or a sign, `%s` or `%p`, every `soundEvery` of them, from the first: it stops the sound and plays it again, so a blip is cut by the next one, at a pitch chosen between `pitch.min` and `pitch.max`. A `[voice]`'s sound is loaded once for each typing, with `love.audio.newSource`, as a script loads one.
- It tells its node with `node:send` (7.2): `typed(letter)` for each letter shown, `waiting()` at a `[wait]`, and `typingEnd()` when the whole text shows. So a script beside it shows a hint while it waits, or opens the next line when it finishes.
- It reads no keys: the game's script moves it on, from a key, a baton action (11.9), a touch or a SUIT button, as the owner chose on 2026-12-08, as a game's keys are its own (0.2).

  | Function of `onlr.typing`     | Does                                                                                                                                               |
  | ----------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- |
  | `play(text)`                  | Types a text from its start: sets `onlr.text`'s `text` to it, or, without one, types the text that it has again.                                   |
  | `advance()`                   | At a `[wait]`, types on. While typing, shows at once the rest up to the next `[wait]`, where it waits, or to the end. When finished, does nothing. |
  | `skip()`                      | Shows the whole text at once, past every `[wait]`, and finishes; no `waiting` is told.                                                             |
  | `isWaiting()`, `isFinished()` | Whether it stopped at a `[wait]`, and whether the whole text shows.                                                                                |

- A script that sets `onlr.text`'s `text` itself, without `play`, shows it at once, and the typing is finished, without `typingEnd()`. With `autoPlay` off, the text shows whole until a script calls `play`. Turned off, a typing shows its text whole. A `speed` of 0 shows the text at once at `play`.
- In the node view a text shows every letter whole, still, as one shown long ago, until its node is chosen; its effects then play, by its `updateEditor` (6.5), as a chosen animation does. Typing is not shown there: it is seen in the game.
- `samples/text` tests the marks, their drawing by pixels, and typing; the gallery's room Text shows them, with a dialogue box whose script moves its lines on with Space.
- The limits, as they are now:
  - A mark that changes the font or its size, or makes it bold or italic, and an image inside a text are not built (TODO, Engine).
  - A text with an effect of the game's own draws letter by letter at every frame, also when the effect has ended, as the engine does not know that it has.
  - A letter that turns or grows shows rough edges under the filter `nearest`, as a turned sprite does (3.2).
  - A named value that a tag does not take, such as a misspelt one, is passed over (similar to Godot), and the default stands.
  - An offset of an effect is not put on a whole pixel, so a waving letter of a pixel font is drawn between pixels.
  - Each moving letter is a draw of LÖVE's own, which LÖVE batches when they share a font; a text of thousands of moving letters costs as many.
  - SUIT's label and button draw their text through SUIT, so a mark shows there as it is written (11.13; TODO, Libraries).
  - A sound that `[voice]` names that is no file is an error when its first letter is typed.
