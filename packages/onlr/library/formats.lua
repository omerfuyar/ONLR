---@meta onlr.formats

-- The formats of the files that the editor writes. The first line of each such file
-- names one of these types, so a code editor completes and checks its fields.

---@class onlr.Project
---@field format integer
---@field name string
---@field id string
---@field gameVersion string
---@field loveVersion string
---@field startNode string the node file that the game starts with, as its root
---@field topNode? string the node file of the top node, which the game keeps above every root; an empty node when left out
---@field window {width: integer, height: integer, [string]: any} as LÖVE's t.window, with any other field of it, such as resizable
---@field modules? table<string, boolean> as LÖVE's t.modules
---@field audio? table as LÖVE's t.audio
---@field console? boolean as LÖVE's t.console
---@field gammacorrect? boolean as LÖVE's t.gammacorrect
---@field defaultFilter? "linear"|"nearest" as love.graphics.setDefaultFilter; linear when left out
---@field fixedRate? number how many times a second fixedUpdate is called; 50 when left out
---@field packages? table<string, { version?: string, source?: string }> packages used by the project, by name, with version and source (restored when missing from packages/)
---@field layers? string[] up to 16 named layers, which say what meets what; defaults to { "default" }
---@field matrices? table<string, table<string, table<string, boolean>>> which layers do not meet, in each matrix by its name, such as
---collisions = { player = { ghost = false } }; layers that a matrix leaves out meet
---@field exclude? string[]

---A component's entry: its properties' values.
---@class onlr.ComponentData
---@field enabled? boolean true when left out
---@field [string] any the properties' values

---A node's components, by their types' names. A dot in a name is a table in a table:
---bump.body is bump = { body = { ... } }.
---@alias onlr.ComponentsData table<string, onlr.ComponentData | table<string, onlr.ComponentData>>

---What an instance changes in one node of its base.
---@class onlr.Change
---@field name? string
---@field posX? number
---@field posY? number
---@field rot? number
---@field sclX? number
---@field sclY? number
---@field z? number
---@field active? boolean
---@field tags? string[] its tags, which replace the base's
---@field componentOrder? string[] the order of the node's components, which replaces the base's
---@field components? onlr.ComponentsData laid over the node's components, name by name; one that the node lacks is added
---@field children? onlr.NodeData[] nodes of the instance's own, added under this node

---All that an instance is: its base, and what it changes in the base's nodes.
---@class onlr.InstanceData
---@field base string a node file
---@field changes? table<string, onlr.Change> by a path of ids, in brackets: the changed node's id in the base's file, ["c0in7x"], or a path into an instance inside the base, ["ch3st9/g1nt4k"]

---A node's entry. An instance has id and instance, and no other field.
---@class onlr.NodeData
---@field id string unique in its file
---@field instance? onlr.InstanceData
---@field name? string
---@field posX? number
---@field posY? number
---@field rot? number
---@field sclX? number
---@field sclY? number
---@field z? number
---@field active? boolean
---@field tags? string[] words that mark it, such as "enemy"
---@field componentOrder? string[] the types of its components in the order they run and show in, the rest after by their names
---@field components? onlr.ComponentsData
---@field children? onlr.NodeData[]

---A node file: one node, and the format's number beside its fields.
---Its node may be an instance, which makes the file a variant of the instance's base.
---The colon only tells a code editor that the file has a node's fields too.
---@class onlr.NodeFile : onlr.NodeData
---@field format integer

---The manifest of the engine and of a package. The project's manifest is onlr.Project.
---A package's component types are the files of its components/, so the manifest does not name them.
---@class (exact) onlr.Package
---@field format integer
---@field name string
---@field description string
---@field version string the package's own version, which grows when ONLR changes the package, as its components, even with the same library
---@field license string the licence of ONLR's files in the package, such as its components
---@field source string? optional http(s) URL to a remote manifest.lua or GitHub repository (https://github.com/owner/repo) for update checks
---@field archive string? optional .zip or .tar.gz download URL (or path relative to source) offered by a remote manifest
---@field sha256 string? optional SHA-256 hex digest verified before unpacking archive
---@field inside string? optional subfolder prefix inside archive holding manifest.lua
---@field library onlr.PackageLibrary? the library that the package wraps; a package of a system of LÖVE's own has none
---@field messages onlr.PackageMessage[]? the messages that its components send with node:send, which a graph's Event list offers
---@field matrices onlr.PackageMatrix[]? the project's tables of which layers meet that its components read, which Project settings shows as grids
---@field tileProperties onlr.PackageTileProperty[]? the properties of a tile that its components read, which a tileset's Add property offers
---@field parts onlr.PackagePart[]? the ready nodes that the editor's Parts panel offers, such as a button (DESIGN 11.2, 13.16)

---A message that a package's components send to their node (DESIGN 6.8, 11.3).
---@class (exact) onlr.PackageMessage
---@field name string such as "contact", the function that node:send names
---@field arguments string its arguments, as a Message block's are: "other: node, nx: number, ny: number"
---@field doc string? when it is sent, which the block's tooltip shows

---A matrix of the project's manifest, which says for two layers whether they meet, and which a package's components read with onlr.layers (DESIGN 7.2).
---@class (exact) onlr.PackageMatrix
---@field name string its name under matrices in the project's manifest, such as "collisions"
---@field symmetric boolean? whether two layers meet both ways or not at all, as in collisions
---@field rows string? whose layer a row's is, such as "light", when the two ways differ
---@field columns string? whose layer a column's is, such as "shape"
---@field on string? what a pair that meets does, with %s for the row's layer and then for the column's: "%s and %s collide"
---@field off string? what a pair that does not meet does

---A property that a tileset gives its tiles and a package's components read, such as what a step onto one costs (DESIGN 11.2, 11.7).
---@class (exact) onlr.PackageTileProperty
---@field name string such as "cost"
---@field value string|number|boolean what a tile gets that is given it, which says its kind too
---@field doc string? what it says of the tile, which the tooltip shows

---A ready node that the editor adds to a node file, as its own, such as a button: the Parts panel and Add part offer it (DESIGN 13.16).
---@class (exact) onlr.PackagePart
---@field name string such as "Button"
---@field file string its node file in the package's parts/, such as "button.lua"; its picture is the SVG file beside it, button.svg
---@field doc string? what it is, which its tooltip shows

---The library of a package, as its author ships it in the package's library/.
---@class (exact) onlr.PackageLibrary
---@field version string the library's own version, or its last commit when it names none
---@field commit string? the full SHA of the commit of the library's repository that ONLR's copy in library/ was made from
---@field source string where it comes from
---@field license string its licence

---A graph's file: an ira-script in ira-scripts/, or an ira-shader in ira-shaders/ (DESIGN 6.8).
---@class onlr.Graph
---@field format integer
---@field description? string an ira-script's short summary shown in the inspector heading tooltip (DESIGN 6.2, 6.8)
---@field properties? onlr.GraphProperty[] in the order that the inspector shows them
---@field needs? string[] an ira-script's: the types that its components need on their node
---@field blocks onlr.GraphBlock[] in the order of their ids
---@field functions? onlr.GraphFunction[] blocks that a block of the graph stands for (DESIGN 6.8)
---@field frames? onlr.GraphFrame[] titled boxes behind the blocks, which the editor draws and the engine never reads (DESIGN 13.9)

---A property of a graph: one of an ira-script's type, or a value of an ira-shader (DESIGN 6.2, 6.7).
---@class onlr.GraphProperty
---@field name string
---@field kind string a kind of DESIGN 6.2, such as "number"; an ira-shader's are bool, integer, number, vector, color and image
---@field default? any
---@field item? string a list's: the kind of its rows, a number when left out; an ira-script's only
---@field options? table the property's options, such as min and max

---A function of a graph (DESIGN 6.8): blocks that a block of the graph stands for, which the build puts in each block that uses
---it, so each use runs its own blocks, its own Delays among them. Its blocks hold one Inputs block, function.in, which gives its
---inputs and its flow in, and one Outputs block, function.out, which takes its outputs and its flow out.
---@class onlr.GraphFunction
---@field id string unique in its file, among its blocks' ids too; a block that uses it is of the type function.<id>
---@field name string what its block's title shows, such as "Move"
---@field inputs onlr.GraphFunctionPin[]?
---@field outputs onlr.GraphFunctionPin[]?
---@field flow boolean? an ira-script's function that runs in a flow, with a flow in and out; else it only gives values
---@field blocks onlr.GraphBlock[] in the order of their ids
---@field frames onlr.GraphFrame[]?

---A function's input or output (DESIGN 6.8).
---@class onlr.GraphFunctionPin
---@field name string a name in Lua
---@field kind string one of a graph's kinds of pin, such as "number"
---@field default any? an input's value when its block's pin has no wire and no value; the kind's zero when nil

---A frame of a graph: a titled box behind its blocks, which moves the blocks inside it with it in the editor, and changes no code (DESIGN 13.9).
---@class onlr.GraphFrame
---@field id string unique in its file, among its blocks' ids too
---@field x number its place in the graph panel
---@field y number
---@field width number
---@field height number
---@field title string
---@field color string? its colour, #RRGGBB; the theme's when it has none

---A block of a graph (DESIGN 6.8).
---@class onlr.GraphBlock
---@field id string unique in its file
---@field type string its type's full name, such as "math.add"
---@field x number its place in the graph panel
---@field y number
---@field inputs? table<string, string> its inputs that a wire feeds: by the input's name, the block and the output that feeds it, "c4k8wd.result"
---@field flow? table<string, string> its flow outputs that a wire leads on: by the output's name, the block that runs next
---@field values? table<string, any> the values of its inputs that no wire feeds, and what the block names, such as a property's name
