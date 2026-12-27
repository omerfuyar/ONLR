-- The order that a node's components run in (DESIGN 5). It requires nothing, so the editor shows them in it too (DESIGN 13.1).

local order = {}

---The types of a node's components in the order that they run in: those that its componentOrder names in that order, the rest after them
---by their names, and each after those that it needs on its node (DESIGN 6.6).
---@param names string[]
---@param first string[]? the node's componentOrder
---@param needsOf fun(name: string): onlr.Need[]? a type's needs
---@return string[]
function order.of(names, first, needsOf)
  local rank, left, sorted = {}, {}, {}
  for i, name in ipairs(first or {}) do
    rank[name] = rank[name] or i
  end
  for i, name in ipairs(names) do
    sorted[i], left[name] = name, true
  end
  table.sort(sorted, function(a, b)
    local ra, rb = rank[a] or math.huge, rank[b] or math.huge
    if ra ~= rb then
      return ra < rb
    end
    return a < b
  end)
  local out = {}
  local function add(name)
    if not left[name] then
      return
    end
    left[name] = nil
    for _, need in ipairs(needsOf(name) or {}) do
      for _, needed in ipairs(need.where == "node" and need.types or {}) do
        add(needed)
      end
    end
    out[#out + 1] = name
  end
  for _, name in ipairs(sorted) do
    add(name)
  end
  return out
end

return order
