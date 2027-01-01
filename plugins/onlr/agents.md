ONLR is an editor for games made with LÖVE 11.5. These tools do in a project what a person does in ONLR's window. The project is the one that holds the folder that you work in; `onlr_create` makes a new one, and `onlr_open` opens another.

A game is a tree of nodes. A node has a name, a place and components, such as `onlr.sprite`, which draws an image, or one of the project's own scripts. A node file, such as `nodes/player.lua`, holds a node with those under it, and is used in other node files as an instance, which follows it.

- Start with `onlr_describeProject` and `onlr_listNodes`. `onlr_listComponents` and `onlr_describeComponent` tell which components there are and what each takes: look before you add one or set a property.
- Change node files with these tools, not as text. They check every name and value, add what a component needs, and keep the ids right.
- For a menu, start from parts: `onlr_listParts` gives ready buttons, rows and panels, and `onlr_addPart` adds one. What is under a row or a panel lines up by itself; anything else keeps to a side of the screen, or of the box that it is in, by its `onlr.anchor`.
- Write the other files yourself: scripts in `components/`, GLSL shaders, languages and `manifest.lua`. The next call finds what changed. `formats.lua` in the project's `packages/onlr/library/` describes the tables of the manifest and of graphs, in `ira-scripts/` and `ira-shaders/`, `tileset.lua` there those of `tilesets/`, and `onlr_listBlocks` the blocks of graphs.
- The guide, a resource of this server, says how to write a component: `load`, `update(dt)`, `draw`, its properties, and how it finds other nodes. LÖVE's own functions are in the project's `.onlr/`.
- Change nothing in `packages/`: it is ONLR's.
- Name a node by its name, by `Player/Gun` when several have that name, or by its path from `onlr_listNodes`.
- A tool that fails changes nothing and says why. One that succeeds has written the files, and there is no undo: commit to git before a large change.
- After a change, call `onlr_check`. Then play: `onlr_playGame` with steps such as `{ "seconds": 1, "keys": ["right"], "picture": ".onlr/shot.png" }`. Look at the pictures, and read the console that it gives. `.onlr/` is in no export and not in git, so it is the place for them. The game stands still between calls, so `onlr_runGame` goes on where it was, `onlr_listGameNodes` and `onlr_describeGameNode` tell what is in it, and `onlr_setInGame` tries a value.
- `onlr_takePicture` shows a node file without playing it, and with its option `screen`, such as `390x844`, how a menu looks on a phone.
