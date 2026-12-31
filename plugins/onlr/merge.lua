-- Merges a data file that two sides changed, such as two people whose work git brings together (DESIGN 4.4): node files, graphs and the
-- manifest. It knows a node and a graph's block by their ids, an item of a list by its name and a value by its field, so changes to different
-- things never conflict, wherever they stand in the text. What both sides changed in different ways is a conflict, which has one of the two
-- values until someone picks. It reads tables and nothing of the editor; mergefiles.lua gives it files.

local merge = {}

---A value that both sides changed, each in its own way.
---@class onlr.editor.MergeConflict
---@field key string names it, for the picks
---@field path string[] the names that lead to it, from the node, the item or the file
---@field items table[] the node, or the items of lists, that hold it, such as a graph's function and its block, the innermost last; empty for
---the file's own values
---@field what "value"|"deleted"|"parent" a value; a node or a block that one side deleted and the other changed; or the place in the tree
---@field mine any nil when this side has none; of a parent, the node that it is under
---@field theirs any

local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then
    return a == b
  end
  for k, v in pairs(a) do
    if not same(v, b[k]) then
      return false
    end
  end
  for k in pairs(b) do
    if a[k] == nil then
      return false
    end
  end
  return true
end

-- Whether a table is a list, which an empty one may be.
local function isList(t)
  return type(t) == "table" and (#t > 0 or next(t) == nil)
end

-- What names an item among the others of its list: its id, or its name, as a graph's property has.
local function idOf(item)
  return type(item) == "table" and (item.id or item.name) or item
end

-- A list whose items each have an id or a name of their own, by those, or nil.
---@return table<string, any>?
local function byIds(list)
  local items = {}
  for _, item in ipairs(list) do
    local id = idOf(item)
    if type(id) ~= "string" or items[id] then
      return nil
    end
    items[id] = item
  end
  return items
end

-- The lists of names, by their fields: what each side added is in the merged one, and what either took out is not. A list of texts that
-- another field holds, such as a component's, is one value, as its texts may mean something by their places.
local NAMES = { tags = true, componentOrder = true, needs = true, exclude = true, layers = true }

-- One order of ids from two that come from a third. The side that moved items gives the order, mine when both did, and what the other
-- side added goes in after the item that it follows there. keep says which ids are in the result.
---@param base string[]
---@param mine string[]
---@param theirs string[]
---@param keep table<string, any>
---@return string[]
local function ordered(base, mine, theirs, keep)
  local function places(list)
    local at = {}
    for i, id in ipairs(list) do
      at[id] = i
    end
    return at
  end
  local inMine, inTheirs = places(mine), places(theirs)
  -- whether the items that all three have stand in mine as they did
  local moved, last = false, 0
  for _, id in ipairs(base) do
    if inMine[id] and inTheirs[id] then
      moved = moved or inMine[id] < last
      last = inMine[id]
    end
  end
  local first, second = mine, theirs
  if not moved then
    first, second = theirs, mine
  end
  local out, placed = {}, {}
  for _, id in ipairs(first) do
    if keep[id] and not placed[id] then
      out[#out + 1], placed[id] = id, true
    end
  end
  local before
  for _, id in ipairs(second) do
    if keep[id] and not placed[id] then
      local at = 1
      for i, other in ipairs(out) do
        if other == before then
          at = i + 1
        end
      end
      table.insert(out, at, id)
      placed[id] = true
    end
    before = placed[id] and id or before
  end
  return out
end

---Merges what two sides made of one table.
---@param base table? what both started from; nil when each made the file
---@param mine table
---@param theirs table
---@param picks table<string, "mine"|"theirs">? the side to take of each conflict, by its key; mine without one, and the side that kept what the
---other deleted
---@return table merged
---@return onlr.editor.MergeConflict[] conflicts in the order of their keys, also those that were picked
function merge.merge(base, mine, theirs, picks)
  picks = picks or {}
  ---@type onlr.editor.MergeConflict[]
  local conflicts = {}
  local value

  -- Notes a conflict, and gives the side that is picked.
  local function conflict(where, path, what, mineValue, theirsValue, usual)
    local key = where.key .. ":" .. table.concat(path, ".") .. (what == "value" and "" or ":" .. what)
    conflicts[#conflicts + 1] = { key = key, path = path, items = where.items, what = what, mine = mineValue, theirs = theirsValue }
    return picks[key] or usual or "mine"
  end

  -- What a conflict in an item says of where it is: the key of what holds the item and its own, and the item after those that hold it.
  local function inside(where, path, item)
    local held = {}
    for i, each in ipairs(where.items) do
      held[i] = each
    end
    held[#held + 1] = item
    local outer = where.key .. (path[1] and ":" .. table.concat(path, ".") or "")
    return { key = outer .. (outer ~= "" and "/" or "") .. idOf(item), items = held }
  end

  local function with(path, part)
    local out = {}
    for i, p in ipairs(path) do
      out[i] = p
    end
    out[#out + 1] = tostring(part)
    return out
  end

  -- Merges two tables name by name.
  local function fields(b, m, t, where, path)
    local out = {}
    for k in pairs(m) do
      out[k] = value(b[k], m[k], t[k], where, with(path, k))
    end
    for k in pairs(t) do
      if m[k] == nil then
        out[k] = value(b[k], nil, t[k], where, with(path, k))
      end
    end
    return out
  end

  -- What stays of the items that either side has, by their ids, each with its fields merged. where and path say what holds them.
  local function items(b, m, t, where, path)
    local out = {}
    local function one(id)
      if out[id] ~= nil then
        return
      end
      local inBase, inMine, inTheirs = b[id], m[id], t[id]
      local within = inside(where, path, inMine or inTheirs)
      if inMine and inTheirs then
        out[id] = fields(inBase or {}, inMine, inTheirs, within, {})
      elseif not inBase then
        out[id] = inMine or inTheirs
      elseif same(inBase, inMine or inTheirs) then
        out[id] = false
      else
        local kept = inMine and "mine" or "theirs"
        local side = conflict(within, {}, "deleted", inMine, inTheirs, kept)
        out[id] = side == kept and (inMine or inTheirs) or false
      end
    end
    for id in pairs(m) do
      one(id)
    end
    for id in pairs(t) do
      one(id)
    end
    for id, item in pairs(out) do
      out[id] = item or nil
    end
    return out
  end

  -- The ids of a list's items, in its order.
  local function ids(list)
    local out = {}
    for i, item in ipairs(list) do
      out[i] = idOf(item)
    end
    return out
  end

  -- Whether a value is where a block stands in its graph, which is nothing to ask about when both sides moved it: the user's place holds.
  local function isPlace(where, path)
    return #path == 1 and (path[1] == "x" or path[1] == "y") and where.key:match(":blocks/[^/:]*$") ~= nil
  end

  function value(b, m, t, where, path)
    if same(m, t) or same(b, t) then
      return m
    elseif same(b, m) then
      return t
    elseif isPlace(where, path) then
      return m
    end
    if type(m) == "table" and type(t) == "table" then
      local from = type(b) == "table" and b or {}
      if #m == 0 and #t == 0 then
        return fields(from, m, t, where, path)
      end
      local mineIds, theirsIds, baseIds = isList(m) and byIds(m), isList(t) and byIds(t), byIds(from)
      if mineIds and theirsIds and baseIds and (next(mineIds) or next(theirsIds)) then
        local kept
        if type(next(mineIds) and m[1] or t[1]) == "table" then
          kept = items(baseIds, mineIds, theirsIds, where, path)
        elseif NAMES[path[#path]] then
          kept = {}
          for id in pairs(mineIds) do
            kept[id] = theirsIds[id] or not baseIds[id] and id or nil
          end
          for id in pairs(theirsIds) do
            kept[id] = mineIds[id] or not baseIds[id] and id or nil
          end
        end
        if kept then
          local out = {}
          for i, id in ipairs(ordered(ids(from), ids(m), ids(t), kept)) do
            out[i] = kept[id]
          end
          return out
        end
      end
    end
    if conflict(where, path, "value", m, t) == "theirs" then
      return t
    end
    return m
  end

  -- A node file's tree as a list of its nodes: each node's fields without its children, and the ids of the children of each parent. A
  -- parent is a node, or a node of an instance's base that the instance adds children to, named with the change's path.
  local function flat(root)
    local nodes, children, parents = {}, { [""] = { root.id } }, {}
    local function walk(node, parent)
      local own = {}
      for k, v in pairs(node) do
        if k ~= "children" then
          own[k] = v
        end
      end
      nodes[node.id], parents[node.id] = own, parent
      local function under(name, list)
        children[name] = {}
        for i, child in ipairs(list or {}) do
          children[name][i] = child.id
          walk(child, name)
        end
      end
      under(node.id, node.children)
      local instance = type(node.instance) == "table" and node.instance or nil
      if instance and type(instance.changes) == "table" then
        own.instance = { base = instance.base, changes = {} }
        for path, change in pairs(instance.changes) do
          local copy = {}
          for k, v in pairs(change) do
            if k ~= "children" then
              copy[k] = v
            end
          end
          own.instance.changes[path] = copy
          if change.children then
            under(node.id .. "\n" .. path, change.children)
          end
        end
      end
    end
    walk(root, "")
    return { nodes = nodes, children = children, parents = parents }
  end

  local function tree(b, m, t)
    b, m, t = b and flat(b) or { nodes = {}, children = {}, parents = {} }, flat(m), flat(t)
    local kept = items(b.nodes, m.nodes, t.nodes, { key = "", items = {} }, {})
    local function nodeOf(parent)
      local id = parent:match("^[^\n]*")
      return m.nodes[id] or t.nodes[id]
    end
    -- where each node hangs: where the side that moved it put it
    local parents = {}
    for id in pairs(kept) do
      local was, inMine, inTheirs = b.parents[id], m.parents[id], t.parents[id]
      if inMine and inTheirs and inMine ~= inTheirs and was ~= inTheirs then
        local side = was == inMine and "theirs"
          or conflict(inside({ key = "", items = {} }, {}, kept[id]), {}, "parent", nodeOf(inMine), nodeOf(inTheirs))
        parents[id] = side == "theirs" and inTheirs or inMine
      else
        parents[id] = inMine or inTheirs
      end
    end
    -- a parent that one side deleted stays for a child that the other put under it, and so on up
    local function hold(id)
      local parent = parents[id]:match("^[^\n]*")
      if parent ~= "" and not kept[parent] then
        kept[parent] = m.nodes[parent] or t.nodes[parent] or b.nodes[parent]
        parents[parent] = m.parents[parent] or t.parents[parent] or b.parents[parent]
        hold(parent)
      end
    end
    local all = {}
    for id in pairs(kept) do
      all[#all + 1] = id
    end
    for _, id in ipairs(all) do
      hold(id)
    end
    -- two nodes that each side put under the other: this side's places hold for them
    for id in pairs(kept) do
      local seen, at = {}, id
      while at ~= "" and not seen[at] do
        seen[at] = true
        at = parents[at]:match("^[^\n]*")
      end
      if at ~= "" then
        for loop in pairs(seen) do
          parents[loop] = m.parents[loop] or parents[loop]
        end
      end
    end
    local under = {}
    for id, parent in pairs(parents) do
      under[parent] = under[parent] or {}
      under[parent][id] = true
    end
    local function listOf(name)
      if not under[name] then
        return nil
      end
      local out = {}
      for i, id in ipairs(ordered(b.children[name] or {}, m.children[name] or {}, t.children[name] or {}, under[name])) do
        local node = {}
        for k, v in pairs(kept[id]) do
          node[k] = v
        end
        node.children = listOf(id)
        if type(node.instance) == "table" and type(node.instance.changes) == "table" then
          local changes = {}
          for path, change in pairs(node.instance.changes) do
            local copy = {}
            for k, v in pairs(change) do
              copy[k] = v
            end
            copy.children = listOf(id .. "\n" .. path)
            if next(copy) ~= nil then
              changes[path] = copy
            end
          end
          node.instance = { base = node.instance.base, changes = next(changes) and changes or nil }
        end
        out[i] = node
      end
      return out
    end
    return assert(listOf("")[1])
  end

  local merged
  if type(mine.id) == "string" and mine.id == theirs.id and (mine.children or theirs.children or mine.components or theirs.components
    or mine.instance or theirs.instance) then
    merged = tree(base, mine, theirs)
  else
    merged = fields(base or {}, mine, theirs, { key = "", items = {} }, {})
  end
  table.sort(conflicts, function(a, b)
    return a.key < b.key
  end)
  return merged, conflicts
end

return merge
