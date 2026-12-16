# ONLR Technical Design: Nodes, components, shaders, and graphs

Part of [ONLR Technical Design](../DESIGN.md). Rules and section map are in [DESIGN.md](../DESIGN.md); user guide is in [GUIDE.md](../GUIDE.md).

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
  | `when`        | Every kind                | The conditions that the property is shown under: a table of other properties' names (or, inside a `group`, of its own fields' names) to a value `{ kind = "circle" }`, a list of values `{ kind = { "line", "polygon" } }`, or an operator table `{ ["not"] = valueOrList, set = boolean, min = number, max = number }` (`set` holds when non-nil and non-empty). The inspector hides it otherwise, so a component of one job with variants shows only what its chosen variant uses, while mixed multi-selection shows the field. The component has the property all the same. A name that the type (or group) does not declare is an error when it loads. |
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
| `pick`        | `string`                  | What the inspector offers in a dropdown, in place of a text field: `"property"`, the properties of its node's components that a save keeps, as the preview says (12.5), as `player.coins`, as `onlr.saved`'s list does (7.3, 10); `"name"`, the names of the files of the project's `folder`, without their endings, as `smiti18n.language`'s `language` offers `de` for `languages/de.lua` (11.16). A value that is not offered shows as it is. |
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
- There the engine does not call `drawTree`. It calls `drawTreeEditor(draw)` in its place, when the type has it, and otherwise draws the group's nodes as if there were no group; a node with two such components draws through both, the first in its components' order outermost, as in the game. So a camera, which has none, does not move the view, and `onlr.shader`, which has one, shows its shader there (10).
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
- The engine reads a type's `needs` before it changes anything of its table, such as its declarations, which it replaces with their defaults (6.2). So a type that it refuses, because a need fails to load or makes a circle, keeps its table as its file made it, and fails the same way when it is asked for again.
- A type may also declare `conflicts = { "other.type", ... }` listing component types that clash with it on the same node (such as `bump.body` and `physics.body`). Entries must be non-empty strings and are kept as metadata without loading the listed types (so a package can name types from another package that is not installed). Neither the engine nor Add component blocks adding conflicting components; the inspector shows a warning notice on both component cards and notes clashes in Add component's tooltips (13.4).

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
  - **Built on 2026-12-03.** The editor reads the annotations, with its own `plugins/onlr/annotations.lua`, which no project holds, so no game ships it (14.1), and which requires nothing, so `samples/graphs` tests it in LÖVE (16), and `plugins/onlr/calls.lua` gathers them: LÖVE's definitions (4.3), read once, under `LÖVE › <module>`, a method under its class, `LÖVE › audio › Source`, and of `love.lua` only `getVersion` and its like, the rest being LÖVE's callbacks; the engine's `onlr.tree`, `Node`'s methods and `Component`'s, `isEnabled` and `setEnabled`, which `component.lua` declares as a class's fields of funs, `---@field isEnabled fun(self: onlr.Component): boolean`, and the methods of its own components, as the camera's (10), from the project's own engine, under `Engine`; each package's definitions (11.2), `packages/bump/bump.lua`, whose functions of the table of its name, `---@class bump`, are called as `require("bump").newWorld`, and whose classes' methods are under their class, `Packages › bump › World`, and the methods of its component types, `Packages › bump › body`; and the project's own, read each time the list opens: each module of `shared/`, under `My code › shared/<name>`, called as `require("shared.<name>").<function>`, the methods of its component types in `components/`, under `My code › components/<name>`, and its ira-scripts' Messages, each a method of its type whose arguments are inputs of the kind `value`, under `My code › ira-scripts/<name>`, and a package's ira-scripts' under `Packages › <package>`. A component type's methods are those of the table that its file returns, whatever it names it, each of the type's class, as Get Component gives it; the functions that the engine calls in a component, the event family's and `drawTree`, `drawTreeEditor` and `bounds`, are no calls. A function whose name starts with `_`, or marked `---@deprecated`, is left out; of the project's and the packages', a function that no `---` comment documents too. A call's block, of the type `call.function`, keeps its call in its file, `call = { code, label, method, pure, inputs, outputs, forms, file }`, so the engine builds it, and a game and an export run it, without annotations; `wires.typeOf` gives its pins (`pinsOf = { rule = "call" }`), and a code that is not a function's path, `love.audio.play` or `require("shared.maths").lerp`, is the block's problem (`wires.isCode`), so a graph's file builds no other Lua. A `---@param` is an input, in the function's order, and `name?` or `type?` one that may be left out, which without a wire or a value passes `nil`, nils at the end left out; each value of a `---@return`, `---@return number x, number y`, is an output, named as it, else `result`. A flow call declares its outputs' locals before the values that it takes, so the blocks after it reach them: `local count` then `count = require("shared.maths").remember(lerp)`, a call's local being named as any other's (above); a value call with several outputs is a call for each, `(select(2, love.mouse.getPosition()))`. Kinds: `number`, `integer`, `string`, `boolean` as `bool`, `onlr.Node` as `node`, `love.Image` as `image`; an alias of texts, as `love.FilterMode`, a `string` with a dropdown of its texts; a generic's name in backticks a `string`; a class its own kind, `love.Source`, which takes an object of a class that comes from it, from `wires.CLASSES`, LÖVE's classes and theirs, so an image joins `love.graphics.draw`'s `love.Drawable`, or from the classes that a call's output keeps, its `parents`, which `annotations.scan` reads from `---@class Enemy : Actor` and the engine reads without annotations, so a class of the project's own, or of a package's, takes its subclasses, and a component type's class comes from `onlr.Component`; and any other type, a table, a function or a union, `value`, which joins any pin, as Lua takes it. Only a number's and a text's inputs show a field. Pure, which ONLR decided: LÖVE's functions whose names start with `get`, `is` or `has`, and `love.math`'s that only compute, as `noise`, `random`, `gammaToLinear` and `triangulate`; the engine's readers, marked `---@pure` in its files, `tree.find` and `findComponent`, `Node:getParent`, `toWorld` and the rest; and the user's marked `---@pure`. A function that gives nothing is a flow block however it is marked.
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
