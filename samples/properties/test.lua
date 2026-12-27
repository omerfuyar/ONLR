-- Checks properties (DESIGN 6.2): every kind, defaults, options, and what a component gets for each.
local check = require("check")
local onlr = require("onlr")
local component = require("onlr.library.component")

check.run(function()
  local first = assert(onlr.tree.find("First")).components.every
  local second = assert(onlr.tree.find("Second")).components.every
  local Every = require("components.every")

  -- The engine put each default in its declaration's place.
  check.equal(Every.speed, 1.5, "a default in the type")
  check.equal(Every.picture, nil, "a reference has no default")
  check.equal({ Every.plainBool, Every.plainNumber, Every.plainString, Every.plainColor }, { false, 0, "", { 1, 1, 1, 1 } },
    "the defaults of kinds that are given none")

  -- The inspector's order is the order of declaration.
  local names = {}
  for i, p in ipairs(component.type("every").properties) do
    names[i] = p.name
  end
  check.equal({ names[1], names[2], names[3], names[#names] }, { "flag", "count", "speed", "plainColor" }, "the order of declaration")
  check.equal(component.type("every").description, "A test component with every property kind.", "component description")
  check.equal(component.type("every").properties[3].decl.options.description, "Pixels a second", "an option")
  check.ok(not pcall(onlr.property.number, 1, { label = "Top speed" }), "label option is removed")
  check.fails(function() component.type("baddesc") end, "description must be a string", "non-string description is refused")
  check.equal(component.type("every").icon, "onlr.place", "the icon that the type names for the node view")
  check.fails(function() component.type("badicon") end, 'editorIcon is an icon\'s name, such as "onlr.sound"', "an icon that is no name is refused")

  -- A component holds the values that its node file gives, and finds the others in its type.
  check.equal({ first.flag, first.count, first.speed, first.title, first.side }, { false, 7, 1.5, "hello", "right" }, "values")
  check.equal(rawget(first, "speed"), nil, "a default is found in the type")
  check.equal(first.tint, { 0, 0, 1, 1 }, "a colour")
  check.equal(second.tint, { 1, 0.5, 0, 1 }, "a colour's default")
  second.tint[1] = 0
  check.equal(Every.tint[1], 1, "a default that is a table is copied into each component")
  check.equal(first.offset, { x = 2, y = 3 }, "a vector")
  check.equal(first.facing, { x = 0, y = 0, z = 1 }, "a vector of three")
  check.equal(first.points, { { x = 1, y = 2 } }, "a list of vectors")
  -- A curve is an onlr.Curve: its points, and at(x), smooth through them and never past them (DESIGN 6.2).
  check.equal({ first.fade[2].x, first.fade[2].y, #first.fade }, { 0.5, 1, 3 }, "a curve's points")
  check.equal({ first.fade:at(0), first.fade:at(0.5), first.fade:at(1), first.fade:at(2) }, { 0, 1, 0, 0 }, "a curve's y at its points, and past its end")
  check.ok(first.fade:at(0.25) > 0 and first.fade:at(0.25) < 1, "a curve between its points")
  check.ok(second.fade:at(0.5) > 0.49 and second.fade:at(0.5) < 0.51 and second.fade[1].y == 1, "a curve's default, a line down")
  check.fails(function() onlr.property.curve({ { x = 0, y = 0 } }) end, "two points or more", "a curve of one point")
  -- A gradient is an onlr.Gradient: its stops in the order of their places, and at(t), blended or held in steps (DESIGN 6.2).
  check.equal({ first.ramp.stops[1].position, first.ramp.blend }, { 0, "steps" }, "a gradient's stops, in order")
  check.equal({ first.ramp:at(0.25) }, { 1, 1, 1, 1 }, "in steps, a stop's colour holds until the next")
  check.equal({ first.ramp:at(0.75) }, { 0, 1, 0, 1 }, "and the last's after it")
  check.equal({ second.ramp:at(0.5) }, { 0.5, 0, 0.5, 1 }, "a gradient's default, blended")
  check.fails(function() onlr.property.gradient({ { position = 0, color = { 0, 0, 0, 1 } } }) end, "two stops or more", "a gradient of one stop")
  check.equal(second.points, {}, "a list's default is empty")
  check.equal(first.gone, nil, "a value that the type no longer declares is not given")

  -- References: the component gets what the value names.
  check.equal(first.picture:typeOf("Image"), true, "an image")
  check.equal(first.picture, first.frames[2], "components that name the same file share it")
  check.equal(first.beep:typeOf("Source"), true, "a sound")
  check.ok(first.beep ~= second.beep, "each component gets a source of its own")
  check.equal(first.font:getHeight() > second.font:getHeight(), true, "a font of the node file's size, and one of the option's")
  check.equal(second.font:typeOf("Font"), true, "without a file, LÖVE's default font")
  check.equal({ first.notes, first.next }, { "notes.txt", "nodes/start.lua" }, "a file and a node file are their paths")
  check.equal(first.target, onlr.tree.find("Second"), "a node, from its id")
  check.equal(first.other, second, "a component, from its node's id")
  check.equal(second.target, nil, "a reference that is not set")

  -- A group is a table with a field for each of its properties; the node file holds those that differ.
  check.equal({ first.box.width, first.box.height }, { 64, 16 }, "a group")
  check.equal(first.box.picture, first.picture, "a reference in a group")
  check.equal(second.box, { width = 32, height = 16 }, "a group's defaults")

  -- A property is a plain field, which other components read and set.
  second.count = 9
  check.equal(assert(onlr.tree.find("Second")).components.every.count, 9, "set as a plain field")

  -- An option that the kind does not take is an error when the type loads.
  check.fails(function() onlr.property.number(1, { choices = {} }) end, "a number takes no option choices", "an option of another kind")
  check.fails(function() onlr.property.string("", { lable = "x" }) end, "takes no option lable", "a misspelt option")
  check.fails(function() onlr.property.list(onlr.property.number(0), { handles = true }) end, "on a list of vectors",
    "handles on a list of numbers")
  local size = onlr.property.number(1, { handles = "width" }) ---@type any
  check.equal(size.options.handles, "width", "a number says which size it is")
  check.fails(function()
    ---@diagnostic disable-next-line: assign-type-mismatch
    onlr.property.number(1, { handles = true })
  end, 'the option handles of a number is "width"', "handles without a size on a number")
  check.fails(function()
    ---@diagnostic disable-next-line: assign-type-mismatch
    onlr.property.vector(0, 0, { handles = "width" })
  end, 'the option handles of a vector is true, "origin" or { on = "..." }', "a number's size on a vector")
  local points = onlr.property.list(onlr.property.vector(), { handles = true }) ---@type any
  check.ok(points.options.handles, "handles on a list of vectors")
  -- a point on another node names the property beside it that names that node
  local tied = onlr.property.vector(0, 0, { handles = { on = "other" } }) ---@type any
  check.equal(tied.options.handles, { on = "other" }, "a point on the node that other names")
  check.fails(function() onlr.property.vector(0, 0, { handles = { on = "other", at = 1 } }) end, 'or { on = "..." }', "handles with another field")
  check.fails(function()
    ---@diagnostic disable-next-line: assign-type-mismatch
    onlr.property.number(0, { handles = { on = "other" } })
  end, "the option handles of a number is", "a number on another node")
  check.fails(function() onlr.property.list(onlr.property.number(0), { handles = { on = "other" } }) end, "on a list of vectors", "numbers on another node")
  check.fails(function()
    onlr.property.group({ far = onlr.property.number(0), tie = onlr.property.vector(0, 0, { handles = { on = "far" } }) })
  end, "the field tie of a group has handles on the node of far, which is no node or component that the group declares", "a group's point on a number")
  check.fails(function() component.type("badhandles") end,
    "the property tie has handles on the node of other, which is no node or component that the type declares", "a type's point on a node that none names")
  check.fails(function() onlr.property.choice("up", { choices = { "left" } }) end, "not one of the choices", "a default that is no choice")
  ---@diagnostic disable-next-line: missing-parameter
  check.fails(function() onlr.property.choice("up") end, "needs its choices", "a choice without choices")
  check.fails(function() onlr.property.integer(1.5) end, "whole number", "an integer's default")
  check.fails(function() onlr.property.list(5) end, "one property", "a list of no property")

  -- A property cannot be named as a function that the engine calls, or as one of LÖVE's callbacks: its default would stand
  -- where the engine looks for the function.
  check.fails(function() component.type("badfocus") end, "a property cannot be named focus: the engine calls a function of that name",
    "a property named as a callback of LÖVE")
  check.fails(function() component.type("badupdate") end, "a property cannot be named update: the engine calls a function of that name",
    "a property named as a function of the engine")

  -- A type whose needs fail is refused whole: its table keeps its declarations, so loading it again fails the same way (DESIGN 6.6).
  check.fails(function() component.type("badneed") end, "nosuchtype", "a type that needs a type that does not exist")
  check.ok(require("onlr.library.property").isDeclaration(package.loaded["components.badneed"].speed), "its table is as it was")
  check.fails(function() component.type("badneed") end, "nosuchtype", "and it fails again the same way")

  -- conflicts metadata accepts arbitrary type names (even from uninstalled packages) and rejects non-string/empty entries cleanly.
  local hasConflict = component.type("hasconflict")
  check.equal(hasConflict.conflicts, { "nosuch.package.comp", "every" }, "conflicts preserves declared names")
  check.fails(function() component.type("badconflict") end, "conflicts is a list of types' names", "empty conflict entry is rejected")
  check.ok(require("onlr.library.property").isDeclaration(package.loaded["components.badconflict"].speed), "badconflict keeps its declaration table")
  check.fails(function() component.type("badconflict") end, "conflicts is a list of types' names", "and fails the same way again")

  -- Unified needs keeps each entry as { types, where, when? }, validates unknown keys (like removed `on`), and rejects undeclared when keys (DESIGN 6.6).
  check.equal(component.type("hasabove").needs, {
    { types = { "nosuch.package.world" }, where = "tree" },
    { types = { "every" }, where = "above", when = { kind = "near" } },
  }, "unified needs normalizes entries")
  check.fails(function() component.type("badabove") end, "does not declare",
    "a condition on a property that the type does not declare")
  check.fails(function() onlr.property.number(1, { heading = "Old" }) end, "no option heading",
    "heading option is removed")
  local req = onlr.property.string("", { required = true }) --[[@as table]]
  check.ok(req.options.required == true, "required option on string")
  check.fails(function() onlr.property.number(1, { required = true }) end, "no option required",
    "required is string-only")

  -- A path or an id that names nothing is an error, which names the node file, the node and the property.
  check.fails(function() onlr.tree.spawn("nodes/missing.lua") end, "nodes/missing.lua, node Mistake, component every, property picture: images/nothing.png: no such file", "a missing file")
  check.fails(function() onlr.tree.spawn("nodes/badid.lua") end, "property target: the id n0such names no node", "an id of no node")
  check.fails(function() onlr.tree.spawn("nodes/badlist.lua") end, "property frames[1]: it names nothing", "an empty item of a list")
  check.fails(function() onlr.tree.spawn("nodes/badtype.lua") end, 'property count: it takes a whole number, not the text "', "a value of another kind")
  check.fails(function() onlr.tree.spawn("nodes/badgroup.lua") end, 'node BadGroup, component every, property box: it takes a table of its fields, not the text "wide"',
    "a group that is no table")
  check.fails(function() onlr.tree.spawn("nodes/badfield.lua") end, "nodes/badfield.lua, node BadField: field posX must be a number", "a node file field of the wrong kind")
  check.fails(function() onlr.tree.spawn("nodes/badfieldname.lua") end, "unknown field posx: did you mean posX?", "a misspelt node file field")
  local build = require("onlr.library.build")
  local badNode = build.file("nodes/badfield.lua", true) --[[@as any]]
  check.equal(badNode.posX, 0, "lenient build leaves invalid posX unset")
  check.ok(badNode._errors and badNode._errors[1]:find("field posX", 1, true) ~= nil, "lenient build notes invalid posX error")
  local badNameNode = build.file("nodes/badfieldname.lua", true) --[[@as any]]
  check.ok(badNameNode._errors and badNameNode._errors[1]:find("did you mean posX?", 1, true) ~= nil, "lenient build notes misspelt field")

  -- addComponent validates keys and values, converts nested paths, accepts live objects, and leaves the node untouched on failure.
  local badNodeObj = onlr.tree.newNode("BadComp")
  check.fails(function() badNodeObj:addComponent("every", { speeed = 5 }) end, "no property speeed: did you mean speed?", "addComponent typo hint")
  check.equal(badNodeObj.components.every, nil, "failed addComponent leaves component off the node")
  check.fails(function() badNodeObj:addComponent("every", { speed = "fast" }) end, "it takes a number", "addComponent wrong number type")
  check.fails(function() badNodeObj:addComponent("every", { count = 1.5 }) end, "it takes a whole number", "addComponent rejects fractional integer")
  check.fails(function() badNodeObj:addComponent("every", { side = "up" }) end, "not one of its choices", "addComponent rejects invalid choice")
  check.fails(function() badNodeObj:addComponent("every", { enabled = "no" }) end, "true or false", "addComponent rejects non-boolean enabled")
  check.fails(function() badNodeObj:addComponent("every", { box = { widht = 10 } }) end, "no field widht: did you mean width?", "addComponent group field typo hint")
  check.fails(function() badNodeObj:addComponent("every", { other = badNodeObj }) end, "it takes a every component", "addComponent rejects wrong component value")

  -- addComponent takes values as the component gets them; paths inside groups and lists convert too.
  local node = onlr.tree.newNode("Made")
  local made = node:addComponent("every", {
    count = 4,
    picture = "images/dot.png",
    tint = { 0, 1, 0, 1 },
    box = { picture = "images/dot.png" },
    frames = { "images/dot.png" },
    target = assert(onlr.tree.find("First")),
    other = first,
  })
  check.equal({ made.count, made.speed, made.tint[2] }, { 4, 1.5, 1 }, "addComponent's values")
  check.equal(made.picture, first.picture, "addComponent loads a path")
  check.equal(made.box.picture, first.picture, "addComponent loads a path inside a group")
  check.equal(made.frames[1], first.picture, "addComponent loads a path inside a list")
  check.equal(made.target, assert(onlr.tree.find("First")), "addComponent accepts a live node")
  check.equal(made.other, first, "addComponent accepts a live component")
  check.equal(made.font:typeOf("Font"), true, "and gives the defaults")

  -- Assigning a non-number to a node's place fails when world transform runs, naming the node and field.
  local badPlace = onlr.tree.newNode("BadPlace")
  ---@diagnostic disable-next-line: assign-type-mismatch
  badPlace.posX = "5"
  check.fails(function() badPlace:toWorld() end, "node BadPlace: posX must be a number", "invalid node.posX reports node and field")

  -- when operator tables and group-level when validation (DESIGN 6.2).
  local d1 = onlr.property.number(1, { when = { kind = { ["not"] = "none" } } })
  local d2 = onlr.property.number(1, { when = { kind = { ["not"] = { "a", "b" } }, image = { set = true }, width = { min = 1, max = 10 } } })
  check.ok(d1 and d2, "valid when operator tables")
  local g1 = onlr.property.group({
    mode = onlr.property.choice("none", { choices = { "none", "box" } }),
    size = onlr.property.number(10, { when = { mode = { ["not"] = "none" } } }),
  })
  check.ok(g1, "valid group field when")
  check.fails(function() onlr.property.number(1, { when = { kind = {} } }) end, "operator table", "empty when operator table")
  check.fails(function() onlr.property.number(1, { when = { kind = { gt = 1 } } }) end, "unknown operator", "unknown when operator")
  check.fails(function() onlr.property.number(1, { when = { kind = { set = "yes" } } }) end, "boolean", "set expects boolean")
  check.fails(function() onlr.property.number(1, { when = { kind = { min = "x" } } }) end, "number", "min expects number")
  check.fails(function() onlr.property.number(1, { when = { kind = { ["not"] = {} } } }) end, "value or a list", "not expects non-empty")
  check.fails(function()
    onlr.property.group({ x = onlr.property.number(0), y = onlr.property.number(0, { when = { missing = 1 } }) })
  end, "does not declare", "group field when names missing sibling")
end)
