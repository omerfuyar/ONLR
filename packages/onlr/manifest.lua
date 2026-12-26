-- The engine's manifest. Data only: the editor reads it, and the game never loads it.
-- The engine is in packages/ as a package is, so the editor finds its components in the same way. It wraps no library: its version is ONLR's.
---@type onlr.Package
return {
  format = 1,
  name = "onlr",
  description = "Core node tree and built-in components",
  version = "0.3.0",
  license = "0BSD",
  -- Its component types are the files of components/: components/sprite.lua is onlr.sprite.
  -- the messages that its components send with node:send, which a graph's Event list offers (DESIGN 6.8, 11.3)
  messages = {
    { name = "typed", arguments = "letter: string", doc = "Typing showed a letter" },
    { name = "waiting", arguments = "", doc = "Typing reached a [wait]" },
    { name = "typingEnd", arguments = "", doc = "Typing showed the whole text" },
    { name = "tileChanged", arguments = "column: integer, row: integer", doc = "A tile of the grid changed" },
  },
}
