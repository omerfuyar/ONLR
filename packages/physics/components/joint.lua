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
-- - gear: couples two existing hinge or prismatic joints with a ratio (negative reverses direction). Its node needs no body.
-- Before each step, a joint whose node moved under its body, or whose kind, bodies or anchors changed, is made again; a value
-- that tunes it, such as a motor's speed, is set (DESIGN 11.4).
local onlr = require("onlr")
local find = require("physics.find")

---Connects two physics.body components (or two hinge/prismatic joints for a gear) with a constraint.
---@class physics.joint : onlr.Component
---@field owner physics.body? the body of its node or above it; none for a mouse or gear joint
---@field private held physics.body? the other body, while it runs
---@field private mouse boolean? it was a mouse joint when it started
---@field private gear boolean? it was a gear joint when it started
---@field private held1 physics.joint? the first geared joint, while it runs
---@field private held2 physics.joint? the second geared joint, while it runs
---@field private world physics.world? the world stepping this gear joint
---@field private gears physics.joint[]? gear joints coupled to this joint
---@field joint love.Joint?
---@field private seen any[]? what it was made from, at the last check
---@field private applied table<string, any> the values that tune it, as they were last set
local Joint = {}

Joint.description = "Connects two physics.body components (or two hinge/prismatic joints for a gear) with a constraint."

Joint.kind = onlr.property.choice("hinge", {
  choices = { "hinge", "weld", "distance", "rope", "prismatic", "wheel", "friction", "motor", "pulley", "mouse", "gear" },
  description = "Type of joint connecting the bodies or joints",
})
Joint.other = onlr.property.component("physics.body", {
  when = { kind = { ["not"] = "gear" } },
  description = "Target physics.body to connect to",
})
Joint.joint1 = onlr.property.component("physics.joint", {
  when = { kind = "gear" },
  description = "First hinge or prismatic joint connected by the gear",
})
Joint.joint2 = onlr.property.component("physics.joint", {
  when = { kind = "gear" },
  description = "Second hinge or prismatic joint connected by the gear",
})
Joint.collide = onlr.property.bool(false, {
  when = { kind = { ["not"] = "mouse" } },
  description = "Allow connected bodies to collide with each other",
})
Joint.otherAnchor = onlr.property.vector(0, 0, {
  when = { kind = { "distance", "rope", "pulley" } },
  description = "Local anchor point on the other body",
})
Joint.axis = onlr.property.vector(1, 0, { when = { kind = { "prismatic", "wheel" } }, description = "Local sliding axis vector" })
Joint.limit = onlr.property.bool(false, { when = { kind = { "hinge", "prismatic" } }, description = "Restrict rotation or slide between lower and upper limits" })
Joint.lower = onlr.property.number(-math.pi / 4, { when = { kind = { "hinge", "prismatic" }, limit = true }, angle = { kind = "hinge" }, description = "Minimum angle or slide distance" })
Joint.upper = onlr.property.number(math.pi / 4, { when = { kind = { "hinge", "prismatic" }, limit = true }, angle = { kind = "hinge" }, description = "Maximum angle or slide distance" })
Joint.motor = onlr.property.bool(false, { when = { kind = { "hinge", "prismatic", "wheel" } }, description = "Drive the joint with a powered motor" })
Joint.motorSpeed = onlr.property.number(0, { when = { kind = { "hinge", "prismatic", "wheel" }, motor = true }, angle = { kind = { "hinge", "wheel" } }, description = "Target motor speed (degrees/s or pixels/s)" })
Joint.motorTorque = onlr.property.number(1000, { min = 0, when = { kind = { "hinge", "wheel" }, motor = true }, description = "Maximum motor torque" })
Joint.motorForce = onlr.property.number(1000, { min = 0, when = { kind = "prismatic", motor = true }, description = "Maximum motor force" })
Joint.frequency = onlr.property.number(0, { min = 0, when = { kind = "distance" }, description = "Spring oscillation frequency in Hz (0 = rigid)" })
Joint.damping = onlr.property.number(0, { min = 0, when = { kind = "distance" }, description = "Spring damping ratio (0..1)" })
Joint.springFrequency = onlr.property.number(2, { min = 0.01, when = { kind = { "wheel", "mouse" } }, description = "Suspension spring frequency in Hz" })
Joint.springDamping = onlr.property.number(0.7, { min = 0, when = { kind = { "wheel", "mouse" } }, description = "Spring damping ratio (0..1)" })
Joint.length = onlr.property.number(0, { min = 0, when = { kind = "rope" }, description = "Maximum rope length in pixels (0 = initial distance)" })
Joint.maxForce = onlr.property.number(100, { min = 0, when = { kind = { "friction", "motor", "mouse" } }, description = "Maximum joint force" })
Joint.maxTorque = onlr.property.number(100, { min = 0, when = { kind = { "friction", "motor" } }, description = "Maximum joint torque" })
Joint.correction = onlr.property.number(0.3, { min = 0, max = 1, when = { kind = "motor" }, description = "Error correction factor (0..1)" })
Joint.groundAnchor = onlr.property.vector(0, -100, { when = { kind = "pulley" }, description = "Local pulley anchor point on this body" })
Joint.otherGroundAnchor = onlr.property.vector(0, -100, { when = { kind = "pulley" }, description = "Local pulley anchor point on the other body" })
Joint.ratio = onlr.property.number(1, { min = 0.01, when = { kind = "pulley" }, description = "Pulley ratio between sides" })
Joint.gearRatio = onlr.property.number(1, { when = { kind = "gear" }, description = "Speed ratio between joint1 and joint2 (negative reverses direction; cannot be 0)" })

-- the body that it holds, on its node or above it, except for a mouse or gear joint (DESIGN 6.6)
Joint.needs = { { "physics.body", where = "above", when = { kind = { ["not"] = { "mouse", "gear" } } } } }

function Joint:_holdGear(gear)
  self.gears = self.gears or {}
  self.gears[#self.gears + 1] = gear
end

function Joint:_releaseGear(gear)
  for i, other in ipairs(self.gears or {}) do
    if other == gear then
      table.remove(self.gears, i)
      return
    end
  end
end

function Joint:enable()
  self.gear = self.kind == "gear"
  self.mouse = self.kind == "mouse"
  if self.gear then
    if not self.joint1 or not self.joint2 or self.joint1 == self.joint2 or self.joint1 == self or self.joint2 == self then
      error(("physics.joint on %s needs two distinct hinge or prismatic joints for a gear joint"):format(self.node.name), 0)
    end
    local k1, k2 = self.joint1.kind, self.joint2.kind
    if (k1 ~= "hinge" and k1 ~= "prismatic") or (k2 ~= "hinge" and k2 ~= "prismatic") then
      error(("physics.joint on %s: a gear joint connects only hinge or prismatic joints, not %s and %s"):format(
        self.node.name, tostring(k1), tostring(k2)), 0)
    end
    if self.gearRatio == 0 then
      error(("physics.joint on %s: a gear joint's gearRatio cannot be 0"):format(self.node.name), 0)
    end
    self.held1, self.held2 = self.joint1, self.joint2
    self.held1:_holdGear(self)
    self.held2:_holdGear(self)
    self.world = onlr.tree.findComponent("physics.world")
    if self.world then
      self.world:_addGear(self)
    end
    self:_join()
    return
  end
  -- a mouse joint holds one body, the other, and its node needs none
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
  if self.gear then
    if self.world then
      self.world:_removeGear(self)
      self.world = nil
    end
    if self.held1 then
      self.held1:_releaseGear(self)
    end
    if self.held2 then
      self.held2:_releaseGear(self)
    end
    self.held1, self.held2, self.gear = nil, nil, nil
    return
  end
  if self.held then
    if self.owner then
      self.owner:_release(self)
    end
    self.held:_release(self)
    self.owner, self.held = nil, nil
  end
  self.mouse = nil
end

-- Not called by scripts: the body that steps the joint, which calls _sync before each step: its own, or a mouse joint's other.
---@return physics.body?
function Joint:_stepper()
  return self.owner or self.held
end

---Get the active physics joint (nil when not running).
---@return love.Joint?
function Joint:get()
  return self.joint
end

-- Maps a point (lx, ly) of `node` into Box2D's current world space on `bodyComp`'s body,
-- so a moving kinematic body (whose Box2D body lags one step behind its node) gets the exact local anchor.
local function anchorOn(node, bodyComp, lx, ly)
  local wx, wy = node:toWorld(lx, ly)
  local bx, by, angle = find.placeOf(bodyComp.node)
  local dx, dy = wx - bx, wy - by
  local cos, sin = math.cos(-angle), math.sin(-angle)
  return bodyComp.b:getWorldPoint(dx * cos - dy * sin, dx * sin + dy * cos)
end

-- Maps a local axis vector `v` of `node` into Box2D's current world space on `bodyComp`'s body.
local function axisOn(node, bodyComp, v)
  local x0, y0 = node:toWorld(0, 0)
  local x1, y1 = node:toWorld(v.x, v.y)
  local _, _, angle = find.placeOf(bodyComp.node)
  local dx, dy = x1 - x0, y1 - y0
  local cos, sin = math.cos(-angle), math.sin(-angle)
  return bodyComp.b:getWorldVector(dx * cos - dy * sin, dx * sin + dy * cos)
end

-- Box2D's joint of the kind, between the two bodies, anchoring each body in its own node's space.
function Joint:_make(a, b)
  local kind, other = self.kind, self.held.node
  if kind == "mouse" then
    local x, y = self.node:toWorld(0, 0)
    return love.physics.newMouseJoint(b, x, y)
  end
  local x1, y1 = anchorOn(self.node, self.owner, 0, 0)
  if kind == "motor" then
    return love.physics.newMotorJoint(a, b, self.correction, self.collide)
  end
  local _, _, angleA = find.placeOf(self.owner.node)
  local _, _, angleB = find.placeOf(other)
  local refAngle = angleB - angleA
  if kind == "weld" then
    local x2, y2 = anchorOn(self.node, self.held, 0, 0)
    return love.physics.newWeldJoint(a, b, x1, y1, x2, y2, self.collide, refAngle)
  elseif kind == "hinge" then
    local x2, y2 = anchorOn(self.node, self.held, 0, 0)
    return love.physics.newRevoluteJoint(a, b, x1, y1, x2, y2, self.collide, refAngle)
  elseif kind == "prismatic" then
    local x2, y2 = anchorOn(self.node, self.held, 0, 0)
    local ax, ay = axisOn(self.node, self.owner, self.axis)
    return love.physics.newPrismaticJoint(a, b, x1, y1, x2, y2, ax, ay, self.collide, refAngle)
  elseif kind == "wheel" then
    local x2, y2 = anchorOn(self.node, self.held, 0, 0)
    local ax, ay = axisOn(self.node, self.owner, self.axis)
    return love.physics.newWheelJoint(a, b, x1, y1, x2, y2, ax, ay, self.collide)
  elseif kind == "friction" then
    local x2, y2 = anchorOn(self.node, self.held, 0, 0)
    return love.physics.newFrictionJoint(a, b, x1, y1, x2, y2, self.collide)
  end
  local x2, y2 = anchorOn(other, self.held, self.otherAnchor.x, self.otherAnchor.y)
  if kind == "distance" then
    return love.physics.newDistanceJoint(a, b, x1, y1, x2, y2, self.collide)
  elseif kind == "pulley" then
    if self.ratio <= 0 then
      error(("physics.joint on %s: a pulley joint's ratio must be above 0"):format(self.node.name), 0)
    end
    local gx, gy = self.node:toWorld(self.groundAnchor.x, self.groundAnchor.y)
    local hx, hy = other:toWorld(self.otherGroundAnchor.x, self.otherGroundAnchor.y)
    return love.physics.newPulleyJoint(a, b, gx, gy, hx, hy, x1, y1, x2, y2, self.ratio, self.collide)
  end
  local wx1, wy1 = self.node:toWorld(0, 0)
  local wx2, wy2 = other:toWorld(self.otherAnchor.x, self.otherAnchor.y)
  local length = self.length > 0 and self.length or math.sqrt((wx2 - wx1) ^ 2 + (wy2 - wy1) ^ 2)
  return love.physics.newRopeJoint(a, b, x1, y1, x2, y2, length, self.collide)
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
  gear = {
    gearRatio = function(j, v, c)
      if v == 0 then
        error(("physics.joint on %s: a gear joint's gearRatio cannot be 0"):format(c.node.name), 0)
      end
      j:setRatio(v)
    end,
  },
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
  find.note(self.joint1)
  find.note(self.joint2)
  find.note(self.collide)
  find.note(a.x)
  find.note(a.y)
  find.note(x.x)
  find.note(x.y)
  find.note(g.x)
  find.note(g.y)
  find.note(h.x)
  find.note(h.y)
  find.note(self.kind == "pulley" and self.ratio or nil)
  find.note(self.kind == "rope" and self.length > 0)
  if self.owner then
    find.place(self.node, self.owner.node)
  end
  return find.finish()
end

-- Not called by scripts: the body (or target joint, for a gear) calls it before each step. A joint whose key changed is made
-- again, which Box2D needs for its anchors; else what a script changed in the values that tune it is set.
function Joint:_sync()
  if self.gear then
    if self.kind ~= "gear" or self.joint1 ~= self.held1 or self.joint2 ~= self.held2 then
      self:disable()
      self:enable()
    elseif self:_changed() then
      self:_unjoin()
      self:_join()
    elseif self.joint then
      self:_apply()
    end
    return
  end
  if self.kind == "gear" or (self.kind == "mouse") ~= self.mouse or self.other ~= self.held then
    -- a joint that changes between gear/mouse/body modes, or that names another body, holds other targets
    self:disable()
    self:enable()
  elseif self:_changed() then
    self:_unjoin()
    self:_join()
  elseif self.joint then
    self:_apply()
  end
end

-- Not called by scripts: the bodies (or target joints, for a gear) call them when they start and stop.
function Joint:_join()
  if self.gear then
    if self.joint or not (self.held1 and self.held1.joint and self.held2 and self.held2.joint) then
      return
    end
    local k1, k2 = self.held1.kind, self.held2.kind
    if (k1 ~= "hinge" and k1 ~= "prismatic") or (k2 ~= "hinge" and k2 ~= "prismatic") then
      error(("physics.joint on %s: a gear joint connects only hinge or prismatic joints, not %s and %s"):format(
        self.node.name, tostring(k1), tostring(k2)), 0)
    end
    if self.gearRatio == 0 then
      error(("physics.joint on %s: a gear joint's gearRatio cannot be 0"):format(self.node.name), 0)
    end
    self:_changed()
    self.joint = love.physics.newGearJoint(self.held1.joint, self.held2.joint, self.gearRatio, self.collide)
    self.applied = {}
    self:_apply()
    return
  end
  if self.joint or not ((self.owner and self.owner.b or self.mouse) and self.held and self.held.b) then
    return
  end
  self:_changed()
  self.joint = self:_make(self.owner and self.owner.b, self.held.b)
  self.applied = {}
  self:_apply()
  for _, g in ipairs(self.gears or {}) do
    g:_join()
  end
end

function Joint:_unjoin()
  for _, g in ipairs(self.gears or {}) do
    g:_unjoin()
  end
  if self.joint and not self.joint:isDestroyed() then
    self.joint:destroy()
  end
  self.joint = nil
end

-- In the node view: a ring at the joint's place, and a line to the other body's anchor, which is a pulley's rope, or lines to both geared
-- joints.
function Joint:drawMarks(chosen)
  love.graphics.setColor(0.6, 0.8, 1, chosen and 1 or 0.5)
  love.graphics.circle("line", 0, 0, 4)
  if self.kind == "gear" then
    local n1 = self.joint1 and self.joint1.node
    if n1 then
      local x, y = self.node:toLocal(n1:toWorld(0, 0))
      love.graphics.line(0, 0, x, y)
    end
    local n2 = self.joint2 and self.joint2.node
    if n2 then
      local x, y = self.node:toLocal(n2:toWorld(0, 0))
      love.graphics.line(0, 0, x, y)
    end
    return
  end
  local other = self.other and self.other.node
  if other then
    local anchor = (self.kind == "distance" or self.kind == "rope" or self.kind == "pulley") and self.otherAnchor or { x = 0, y = 0 }
    local x, y = self.node:toLocal(other:toWorld(anchor.x, anchor.y))
    if self.kind == "pulley" then
      -- its rope goes up to the point that this body hangs from, across, and down from the other's
      local gx, gy = self.node:toLocal(other:toWorld(self.otherGroundAnchor.x, self.otherGroundAnchor.y))
      love.graphics.line(0, 0, self.groundAnchor.x, self.groundAnchor.y, gx, gy, x, y)
    else
      love.graphics.line(0, 0, x, y)
    end
  end
end

function Joint:bounds()
  return -4, -4, 8, 8
end

return Joint
