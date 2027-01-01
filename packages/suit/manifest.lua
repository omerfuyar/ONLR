-- The package's manifest. Data only: the editor reads it, and the game never loads it.
---@type onlr.Package
return {
  format = 1,
  name = "suit",
  description = "In-game UI widgets (buttons, labels, checkboxes, sliders, inputs)",
  -- The package's own version, which grows when ONLR changes the package, and the licence of ONLR's files in it.
  version = "0.4.0",
  license = "0BSD",
  -- The library that it wraps, as its author ships it in library/: its version, where it comes from, and its licence.
  -- SUIT names no version: this is its last commit.
  library = {
    version = "1767782",
    commit = "17677826030a7270b474c5717af43834d583094c",
    source = "https://github.com/vrld/suit",
    license = "MIT",
  },
  -- Its component types are the files of components/: components/button.lua is suit.button.
  -- the messages that its components send with node:send, which a graph's Event list offers (DESIGN 6.8, 11.3)
  messages = {
    { name = "clicked", arguments = "", doc = "A button was clicked" },
    { name = "changed", arguments = "value", doc = "A widget's value changed: a checkbox's toggle, a slider's number or a field's text" },
    { name = "submitted", arguments = "text: string", doc = "Enter was pressed in a field" },
    { name = "focused", arguments = "node: onlr.Node", doc = "The keys or a gamepad went to another button of the menu, on this node" },
  },
}
