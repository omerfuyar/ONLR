---@meta astar

-- The library's definitions, named as the package. A code editor reads them, and the game never does.
-- They are written with the package, since astar ships none.

---What the library asks of a map: a node is any table, the same table for the same place.
---@class astar.Map
---@field get_neighbors fun(self: astar.Map, node: table, from: table?, add: fun(neighbor: table, cost: number?), userdata: any)
---@field get_cost fun(self: astar.Map, from: table, to: table, userdata: any): number
---@field estimate_cost fun(self: astar.Map, from: table, goal: table, userdata: any): number

---A search of a map.
---@class astar.AStar
local AStar = {}

---The cheapest path from start to goal, a list of nodes from start, or nil; and the cost of the way to each node it reached.
---@param start table
---@param goal table
---@param userdata any what the map's functions get
---@return table[]? path, table<table, number> g, table<table, number> h, table<table, number> f, table<table, table> cameFrom
function AStar:find(start, goal, userdata) end

---@class astar
local M = {}

---A search of a map.
---@param map astar.Map
---@return astar.AStar
function M.new(map) end

return M
