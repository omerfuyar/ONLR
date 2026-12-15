-- The component type physics.joint: one of Box2D's joints, by its kind (DESIGN 11.4). It is on its body's node or on a node
-- under it, and holds that body to the body that other names; the joint's node is where it holds them, such as a hinge's pin.
-- It is made when both bodies run, and ends when either stops, as Box2D ends it.
-- - hinge, the revolute joint: the bodies turn around one pin, as a door, a wheel or a pendulum; it may limit the angle and
--   turn by a motor.
-- - weld: the bodies hold together as one, such as a part that breaks off later when a script ends the weld.
-- - distance: its node's place and a point of the other body stay as far apart as they were, as a stick; with a frequency,
--   they spring towards that distance.
-- - rope: its node's place and a point of the other body come no further apart than its length, and may come closer.
-- - prismatic: the bodies slide along an axis and do not turn, as a lift or a piston; it may limit the slide and move by a motor.
-- - wheel: the other body turns freely on its node's place, which slides along an axis on a spring, as a car's wheel.
-- - friction: the bodies slow each other's sliding and turning, as a top-down game's floor slows what is on it.
-- - motor: the other body is pushed towards where it was when joined, by a force and a torque, as a platform that a script
--   moves with setLinearOffset.
-- - pulley: its node's place and a point of the other body hang from two points of the world, by one rope, as a lift and its
--   weight.
-- - mouse: the other body is pulled, by the point where the joint's node was when joined, towards where its node is now, on a
--   spring, as a hand that drags it. Its node needs no body: a script moves the node, such as to the mouse.
-- Before each step, a joint whose node moved under its body, or whose kind, bodies or anchors changed, is made again; a value
-- that tunes it, such as a motor's speed, is set (DESIGN 11.4).
local onlr = require("onlr")
local find = require("physics.find")

---One of Box2D's joints, by its kind.
---@class physics.joint : onlr.Component
---@field owner physics.body? the body of its node or above it; none for a mouse joint
---@field private held physics.body? the other body, while it runs
---@field private mouse boolean? it was a mouse joint when it started
---@field joint love.Joint?
---@field private seen any[]? what it was made from, at the last check
---@field private applied table<string, any> the values that tune it, as they were last set
local Joint = {}

Joint.kind = onlr.property.choice("hinge", { choices = { "hinge", "weld", "distance", "rope", "prismatic", "wheel", "friction", "motor", "pulley", "mouse" } })
Joint.other = onlr.property.component("physics.body", { description = "The body that it joins to its own, or that a mouse joint drags" })
Joint.collide = onlr.property.bool(false, { description = "Its two bodies still collide with each other" })
Joint.otherAnchor = onlr.property.vector(0, 0, {
  when = { kind = { "distance", "rope", "pulley" } },
  description = "The point of the other body that it holds, in the other body's node's space",
})
Joint.axis = onlr.property.vector(1, 0, { when = { kind = { "prismatic", "wheel" } }, description = "The way that it slides, in its node's space" })
Joint.limit = onlr.property.bool(false, { when = { kind = { "hinge", "prismatic" } }, description = "The angle between the bodies, or the slide, stays between lower and upper" })
Joint.lower = onlr.property.number(-math.pi / 4, { when = { kind = { "hinge", "prismatic" }, limit = true }, angle = { kind = "hinge" }, description = "The least angle, or slide, in pixels, from where they were when joined" })
Joint.upper = onlr.property.number(math.pi / 4, { when = { kind = { "hinge", "prismatic" }, limit = true }, angle = { kind = "hinge" }, description = "The greatest angle, or slide, in pixels" })
Joint.motor = onlr.property.bool(false, { when = { kind = { "hinge", "prismatic", "wheel" } }, description = "A motor turns or slides the bodies" })
Joint.motorSpeed = onlr.property.number(0, { when = { kind = { "hinge", "prismatic", "wheel" }, motor = true }, angle = { kind = { "hinge", "wheel" } }, description = "Degrees a second, or pixels a second for a prismatic joint" })
Joint.motorTorque = onlr.property.number(1000, { min = 0, when = { kind = { "hinge", "wheel" }, motor = true }, description = "How hard the motor turns" })
Joint.motorForce = onlr.property.number(1000, { min = 0, when = { kind = "prismatic", motor = true }, description = "How hard the motor slides" })
Joint.frequency = onlr.property.number(0, { min = 0, when = { kind = "distance" }, description = "How fast it springs, in times a second: 0 is a stick" })
Joint.damping = onlr.property.number(0, { min = 0, when = { kind = "distance" }, description = "How fast the spring calms down: 1 does not swing past" })
Joint.springFrequency = onlr.property.number(2, { min = 0.01, when = { kind = { "wheel", "mouse" } }, description = "How fast the spring springs, in times a second: more is stiffer" })
Joint.springDamping = onlr.property.number(0.7, { min = 0, when = { kind = { "wheel", "mouse" } }, description = "How fast the spring calms down: 1 does not swing past" })
Joint.length = onlr.property.number(0, { min = 0, when = { kind = "rope" }, description = "The longest it gets, in pixels: 0 is as far as they were when joined" })
Joint.maxForce = onlr.property.number(100, { min = 0, when = { kind = { "friction", "motor", "mouse" } }, description = "The most force with which it slows, pushes or pulls" })
Joint.maxTorque = onlr.property.number(100, { min = 0, when = { kind = { "friction", "motor" } }, description = "The most torque with which it slows or turns" })
Joint.correction = onlr.property.number(0.3, { min = 0, max = 1, when = { kind = "motor" }, description = "How much of the way back it pushes in each step" })
Joint.groundAnchor = onlr.property.vector(0, -100, { when = { kind = "pulley" }, description = "Where its own side of the rope hangs from, in its node's space" })
Joint.otherGroundAnchor = onlr.property.vector(0, -100, { when = { kind = "pulley" }, description = "Where the other side hangs from, in the other body's node's space" })
Joint.ratio = onlr.property.number(1, { min = 0.01, when = { kind = "pulley" }, description = "How much more its own side moves than the other: 2 is a block and tackle" })

function Joint:enable()
  -- a mouse joint holds one body, the other, and its node needs none
  self.mouse = self.kind == "mouse"
  self.owner = not self.mouse and find.bodyOf(self.node) or nil
  if not self.owner and not self.mouse then
    error(("physics.joint on %s has no physics.body on its node or above it"):format(self.node.name), 0)
  end
  if not self.other or self.other == self.owner then
    error(("physics.joint on %s names no other body to join"):format(self.node.name), 0)
  end
  self.held = self.other
  if self.owner then
    self.owner:_hold(self)
  end
  self.other:_hold(self)
  self:_join()
end

function Joint:disable()
  self:_unjoin()
  if self.held then
    if self.owner then
      self.owner:_release(self)
    end
    self.held:_release(self)
    self.owner, self.held = nil, nil
  end
end

-- Not called by scripts: the body that steps the joint, which calls _sync before each step: its own, or a mouse joint's other.
---@return physics.body?
function Joint:_stepper()
  return self.owner or self.held
end

---The joint of love.physics, for all that LÖVE's own functions do; nil while either body does not run.
---@return love.Joint?
function Joint:get()
  return self.joint
end

-- A direction of its node's space, in the world.
local function direction(node, v)
  local x0, y0 = node:toWorld(0, 0)
  local x1, y1 = node:toWorld(v.x, v.y)
  return x1 - x0, y1 - y0
end

-- Box2D's joint of the kind, between the two bodies, held at x, y in the world.
function Joint:_make(a, b, x, y)
  local kind, other = self.kind, self.other.node
  if kind == "weld" then
    return love.physics.newWeldJoint(a, b, x, y, self.collide)
  elseif kind == "hinge" then
    return love.physics.newRevoluteJoint(a, b, x, y, self.collide)
  elseif kind == "prismatic" then
    local ax, ay = direction(self.node, self.axis)
    return love.physics.newPrismaticJoint(a, b, x, y, ax, ay, self.collide)
  elseif kind == "wheel" then
    local ax, ay = direction(self.node, self.axis)
    return love.physics.newWheelJoint(a, b, x, y, ax, ay, self.collide)
  elseif kind == "friction" then
    return love.physics.newFrictionJoint(a, b, x, y, self.collide)
  elseif kind == "motor" then
    return love.physics.newMotorJoint(a, b, self.correction, self.collide)
  elseif kind == "mouse" then
    return love.physics.newMouseJoint(b, x, y)
  end
  local bx, by = other:toWorld(self.otherAnchor.x, self.otherAnchor.y)
  if kind == "distance" then
    return love.physics.newDistanceJoint(a, b, x, y, bx, by, self.collide)
  elseif kind == "pulley" then
    local gx, gy = self.node:toWorld(self.groundAnchor.x, self.groundAnchor.y)
    local hx, hy = other:toWorld(self.otherGroundAnchor.x, self.otherGroundAnchor.y)
    return love.physics.newPulleyJoint(a, b, gx, gy, hx, hy, x, y, bx, by, self.ratio, self.collide)
  end
  local length = self.length > 0 and self.length or math.sqrt((bx - x) ^ 2 + (by - y) ^ 2)
  return love.physics.newRopeJoint(a, b, x, y, bx, by, length, self.collide)
end

-- The values that tune a joint of each kind, each with its setter: a script changes them as fields, and they are set before the
-- next step, without making the joint again.
local TUNING = {
  hinge = {
    limit = function(j, v) j:setLimitsEnabled(v) end,
    lower = function(j, _, c) j:setLimits(c.lower, c.upper) end,
    upper = function(j, _, c) j:setLimits(c.lower, c.upper) end,
    motor = function(j, v) j:setMotorEnabled(v) end,
    motorSpeed = function(j, v) j:setMotorSpeed(v) end,
    motorTorque = function(j, v) j:setMaxMotorTorque(v) end,
  },
  prismatic = {
    limit = function(j, v) j:setLimitsEnabled(v) end,
    lower = function(j, _, c) j:setLimits(c.lower, c.upper) end,
    upper = function(j, _, c) j:setLimits(c.lower, c.upper) end,
    motor = function(j, v) j:setMotorEnabled(v) end,
    motorSpeed = function(j, v) j:setMotorSpeed(v) end,
    motorForce = function(j, v) j:setMaxMotorForce(v) end,
  },
  wheel = {
    springFrequency = function(j, v) j:setSpringFrequency(math.max(v, 0.01)) end,
    springDamping = function(j, v) j:setSpringDampingRatio(v) end,
    motor = function(j, v) j:setMotorEnabled(v) end,
    motorSpeed = function(j, v) j:setMotorSpeed(v) end,
    motorTorque = function(j, v) j:setMaxMotorTorque(v) end,
  },
  distance = {
    frequency = function(j, v) j:setFrequency(v) end,
    damping = function(j, v) j:setDampingRatio(v) end,
  },
  rope = {
    length = function(j, v)
      if v > 0 then
        j:setMaxLength(v)
      end
    end,
  },
  friction = {
    maxForce = function(j, v) j:setMaxForce(v) end,
    maxTorque = function(j, v) j:setMaxTorque(v) end,
  },
  motor = {
    maxForce = function(j, v) j:setMaxForce(v) end,
    maxTorque = function(j, v) j:setMaxTorque(v) end,
    correction = function(j, v) j:setCorrectionFactor(v) end,
  },
  mouse = {
    maxForce = function(j, v) j:setMaxForce(v) end,
    springFrequency = function(j, v) j:setFrequency(math.max(v, 0.01)) end,
    springDamping = function(j, v) j:setDampingRatio(v) end,
  },
  weld = {},
  pulley = {},
}

-- Sets the values that tune the joint and differ from those set last.
function Joint:_apply()
  local joint = assert(self.joint)
  find.apply(self.applied, self, TUNING[self.kind], joint)
  if self.kind == "mouse" then
    -- a mouse joint pulls towards where its node is, which a script moves
    (joint --[[@as love.MouseJoint]]):setTarget(self.node:toWorld(0, 0))
  end
end

-- Whether what the joint is made from changed since the last check, which then keeps it (find.start): its kind, its bodies, its
-- place in its body, and the anchors that Box2D takes only when it makes a joint.
function Joint:_changed()
  local a, g, h, x = self.otherAnchor, self.groundAnchor, self.otherGroundAnchor, self.axis
  self.seen = self.seen or {}
  find.start(self.seen)
  find.note(self.kind)
  find.note(self.other)
  find.note(self.collide)
  find.note(a.x)
  find.note(a.y)
  find.note(x.x)
  find.note(x.y)
  find.note(g.x)
  find.note(g.y)
  find.note(h.x)
  find.note(h.y)
  find.note(self.ratio)
  find.note(self.kind == "rope" and self.length > 0)
  if self.owner then
    find.place(self.node, self.owner.node)
  end
  return find.finish()
end

-- Not called by scripts: the body calls it before each step. A joint whose key changed is made again, which Box2D needs for
-- its anchors; else what a script changed in the values that tune it is set.
function Joint:_sync()
  if (self.kind == "mouse") ~= self.mouse or self.other ~= self.held then
    -- a joint that becomes a mouse joint, or stops being one, or that names another body, holds other bodies
    self:disable()
    self:enable()
  elseif self:_changed() then
    self:_unjoin()
    self:_join()
  elseif self.joint then
    self:_apply()
  end
end

-- Not called by scripts: the bodies call them when they start and stop.
function Joint:_join()
  if self.joint or not ((self.owner and self.owner.b or self.mouse) and self.held and self.held.b) then
    return
  end
  local ax, ay = self.node:toWorld(0, 0)
  self:_changed()
  self.joint = self:_make(self.owner and self.owner.b, self.held.b, ax, ay)
  self.applied = {}
  self:_apply()
end

function Joint:_unjoin()
  if self.joint and not self.joint:isDestroyed() then
    self.joint:destroy()
  end
  self.joint = nil
end

-- In the node view: a ring at the joint's place, and a line to the other body's node, or to its anchor.
function Joint:drawMarks(chosen)
  love.graphics.setColor(0.6, 0.8, 1, chosen and 1 or 0.5)
  love.graphics.circle("line", 0, 0, 4)
  local other = self.other and self.other.node
  if other then
    local anchor = (self.kind == "distance" or self.kind == "rope" or self.kind == "pulley") and self.otherAnchor or { x = 0, y = 0 }
    local x, y = self.node:toLocal(other:toWorld(anchor.x, anchor.y))
    love.graphics.line(0, 0, x, y)
  end
end

function Joint:bounds()
  return -4, -4, 8, 8
end

return Joint
