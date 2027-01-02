-- A wrong type, which the test loads: a property has a name that the editor's marks are to have (DESIGN 6.2).
local onlr = require("onlr")
local BadEditor = {}
BadEditor.editorTitle = onlr.property.string("")
return BadEditor
