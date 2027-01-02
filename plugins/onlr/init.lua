-- ONLR's editor plugin (DESIGN 13.1). Each part is a file of its own: project.lua holds the open project, nodeview.lua
-- the node view and Play, graph.lua the graph panel, statespanel.lua the States panel, shaderpreview.lua the Preview panel of ira-shaders, runners.lua and link.lua the runners and the link, panels.lua the other
-- panels, and export.lua export. runner/ holds the runner's files, which the engine loads when the editor starts LÖVE (DESIGN 12.1).

local ecs = require("ecs")

-- ONLR's icons, registered first, so every panel finds them (DESIGN 13.3)
require("icons")

-- The plugin's functions, onlr.*, are those of its parts, which each part returns. What is offered outside the tool (DESIGN 13.15) comes last, and
-- stands in for a part's function of the same name, with the project looked at before and saved after.
local functions = {}
for _, part in ipairs({ "project", "nodeview", "export", "search", "settings", "shared", "graph", "hierarchy", "tilepanels", "tileimport", "startpanel", "frametimes", "statespanel", "animationpanels", "soundpanels", "gamepanel" }) do
  for name, entry in pairs(require(part).functions) do
    assert(functions[name] == nil, "two parts have the function " .. name)
    functions[name] = entry
  end
end
for _, part in ipairs({ "offered", "offeredgame" }) do
  for name, entry in pairs(require(part).functions) do
    functions[name] = entry
  end
end
ecs.service.register(functions)

require("panels")
-- the title bar's menus and its search box (DESIGN 13.2)
require("menus")
-- the Preview panel of ira-shaders (DESIGN 13.9)
require("shaderpreview")
-- the Tile workspace's palette (DESIGN 13.10)
require("palette")
-- the Screens and the Parts panels (DESIGN 13.16)
require("screenspanel")
require("partspanel")
-- the Packages panel (DESIGN 11.2, 13.11)
require("packagepanel")
