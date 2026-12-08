---@meta binser

-- The library's definitions, named as the package. A code editor reads them, and the game never does.
-- They are written with the package, since binser ships none.

---@class binser
---@field VERSION string
local binser = {}

---Turns values into a string of bytes: numbers, texts, booleans, nil, tables, and the classes and resources registered.
---@param ... any
---@return string
function binser.serialize(...) end

---Turns a string of bytes back into its values, as a list and their count.
---@param str string
---@param index? integer where to start, 1 when left out
---@return any[] values
---@return integer count
function binser.deserialize(str, index) end

---Turns the first n values of a string of bytes back, and gives them, then the index after them.
---@param str string
---@param n? integer 1 when left out
---@param index? integer
---@return any ...
function binser.deserializeN(str, n, index) end

---Reads the values of a file. ONLR's binser: in LÖVE through love.filesystem, the save folder, then the game's own files.
---@param path string
---@return any[] values
---@return integer count
function binser.readFile(path) end

---Writes values to a file in place of what it held. ONLR's binser: in LÖVE through love.filesystem, in the save folder.
---@param path string
---@param ... any
function binser.writeFile(path, ...) end

---Adds values to the end of a file. ONLR's binser: in LÖVE through love.filesystem, in the save folder.
---@param path string
---@param ... any
function binser.appendFile(path, ...) end

---Registers a metatable as a class of that name, so its tables keep it.
---@param metatable table
---@param name? string
---@param serialize? fun(value: table): ...
---@param deserialize? fun(...): table
---@return table metatable
function binser.register(metatable, name, serialize, deserialize) end

---Takes a registered class away.
---@param item string|table its name or its metatable
---@return table metatable
function binser.unregister(item) end

---Registers a class of middleclass, or of 30log and the like.
---@param class table
---@param name? string
---@return table class
function binser.registerClass(class, name) end

---Registers a value that is kept by its name, not by its contents, such as an image, which must be registered again with the
---same name before it is read.
---@param resource any
---@param name string
---@return any resource
function binser.registerResource(resource, name) end

---Takes a registered resource away.
---@param name string
---@return any resource
function binser.unregisterResource(name) end

---Another binser, with classes and resources of its own.
---@return binser
function binser.newbinser() end

return binser
