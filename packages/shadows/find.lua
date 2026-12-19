-- What the shadows package's components share: finding the shadows.world that a light or a caster belongs to (DESIGN 11.14),
-- as physics.find finds a collider's body. A module of the package, not a component type, so no component requires another's
-- file past the component loader (DESIGN 6.1, 11.2).
local find = {}

---The shadows.world on a component's node or the nearest above it, for a light or a caster. When there is none, that is an
---error, as a body of physics or of bump without its world is (DESIGN 11.3).
---@param component onlr.Component
---@param type string the component's type, for the error
---@return shadows.world
function find.world(component, type)
  local node = component.node ---@type onlr.Node?
  while node do
    local world = node.components.shadows.world
    if world then
      return world
    end
    node = node:getParent()
  end
  error(("%s on %s finds no shadows.world on its node or above it: add one to a node above it, such as the root node")
    :format(type, component.node.name), 0)
end

return find
