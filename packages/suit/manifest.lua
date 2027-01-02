-- The package's manifest. Data only, which the editor reads; a game reads its matrices alone (DESIGN 11.2).
---@type onlr.Package
return {
  format = 1,
  name = "suit",
  description = "In-game UI widgets (buttons, labels, checkboxes, sliders, inputs)",
  -- The package's own version, which grows when ONLR changes the package, and the licence of ONLR's files in it.
  version = "0.6.0",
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
  -- the ready nodes that the editor's Parts panel offers, each a node file of parts/ with its picture beside it (DESIGN 13.16)
  parts = {
    { name = "Button", file = "button.lua", doc = "A button with a text" },
    { name = "Label", file = "label.lua", doc = "A text" },
    { name = "Checkbox", file = "checkbox.lua", doc = "A box to tick, with a text beside it" },
    { name = "Slider", file = "slider.lua", doc = "A number that the player drags, such as the volume" },
    { name = "Text field", file = "input.lua", doc = "A line that the player types in, such as a name" },
    { name = "Picture button", file = "imagebutton.lua", doc = "A button that is a picture" },
    { name = "Row", file = "row.lua", doc = "Arranges what is put into it side by side, and grows with it" },
    { name = "Column", file = "column.lua", doc = "Arranges what is put into it below each other, and grows with it" },
    { name = "Panel", file = "panel.lua", doc = "A filled box that grows with what is put into it, such as a menu" },
    { name = "List", file = "list.lua", doc = "A filled box of one size that scrolls what does not fit, such as an inventory" },
  },
}
