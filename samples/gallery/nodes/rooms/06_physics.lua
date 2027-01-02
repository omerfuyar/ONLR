-- love.physics: crates that fall and bounce, a click drops another, a pendulum on a hinge, and a cart whose wheels' joints
-- spring and drive it. A tween moves a kinematic lift, which carries a box. The right button drags a body: the room's drag turns on its hand, whose mouse joint pulls the body.
---@type onlr.NodeFile
return {
  format = 1,
  id = "r00m06",
  name = "Physics",
  components = {
    physics = {
      world = {},
    },
    drag = {
      hand = "h4nd06",
    },
    room = {
      about = "physics.world, bodies, a hinge, a cart driving through a ghost-layer gate, and a kinematic lift. Click drops a crate; right-drag pulls with a mouse joint.",
      title = "Physics (love.physics)",
    },
    spawner = {
      file = "nodes/parts/crate.lua",
    },
  },
  children = {
    {
      id = "l1ft06",
      name = "Lift",
      posX = 500,
      posY = 300,
      components = {
        bouncer = { ease = "sineinout", time = 2, to = { x = 0, y = -110 } },
        flux = { tweens = {} },
        onlr = {
          paint = { color = { 0.5, 0.7, 0.9, 1 } },
          shape = { height = 8, width = 80 },
        },
        physics = {
          body = { type = "kinematic" },
          collider = { friction = 0.8 },
        },
        tick = { timers = {} },
      },
    },
    {
      id = "r1d3r6",
      name = "Rider",
      posX = 530,
      posY = 280,
      components = {
        onlr = {
          paint = { color = { 0.9, 0.75, 0.3, 1 } },
          shape = { height = 18, width = 18 },
        },
        physics = {
          body = {},
          collider = { friction = 0.8 },
        },
      },
    },
    {
      id = "h4nd06",
      name = "Hand",
      active = false,
      components = {
        physics = {
          joint = { kind = "mouse", maxForce = 20000 },
        },
      },
    },
    {
      id = "gr0nd6",
      name = "Ground",
      posX = 40,
      posY = 320,
      components = {
        onlr = {
          paint = {
            color = {
              0.4,
              0.45,
              0.5,
              1,
            },
          },
          shape = {
            height = 20,
            width = 560,
          },
        },
        physics = {
          body = {
            type = "static",
          },
          collider = {},
        },
      },
    },
    -- A gate on the ghost layer: default-layer bodies such as the cart pass right through it (manifest.matrices.collisions).
    {
      id = "g4t306",
      name = "Ghost gate",
      posX = 360,
      posY = 270,
      components = {
        onlr = {
          paint = {
            color = { 0.65, 0.45, 0.95, 0.45 },
          },
          shape = {
            height = 50,
            width = 12,
          },
        },
        physics = {
          body = {
            type = "static",
          },
          collider = {
            layer = "ghost",
          },
        },
      },
    },
    {
      id = "r4mp06",
      name = "Ramp",
      posX = 120,
      posY = 220,
      rot = 0.4,
      components = {
        onlr = {
          paint = {
            color = {
              0.4,
              0.45,
              0.5,
              1,
            },
          },
          shape = {
            height = 12,
            width = 180,
          },
        },
        physics = {
          body = {
            type = "static",
          },
          collider = {},
        },
      },
    },
    {
      id = "cr4t61",
      instance = {
        base = "nodes/parts/crate.lua",
        changes = {
          ["cr4t00"] = {
            posX = 150,
            posY = 80,
          },
        },
      },
    },
    {
      id = "cr4t62",
      instance = {
        base = "nodes/parts/crate.lua",
        changes = {
          ["cr4t00"] = {
            posX = 300,
            posY = 60,
            rot = 0.5,
          },
        },
      },
    },
    {
      id = "c4rt06",
      name = "Cart",
      posX = 100,
      posY = 280,
      components = {
        onlr = {
          paint = {
            color = { 0.35, 0.7, 0.45, 1 },
          },
          shape = {
            height = 14,
            origin = { x = 30, y = 7 },
            width = 60,
          },
        },
        physics = {
          body = {},
          collider = {},
        },
      },
      -- each axle holds a wheel to the cart, on a spring along the cart's own down, and its motor turns the wheel
      children = {
        {
          id = "4x1e06",
          name = "Back axle",
          posX = -22,
          posY = 16,
          components = {
            physics = {
              joint = {
                axis = { x = 0, y = 1 },
                kind = "wheel",
                motor = true,
                motorSpeed = 4,
                motorTorque = 3000,
                other = "wh1l06",
              },
            },
          },
        },
        {
          id = "4x2e06",
          name = "Front axle",
          posX = 22,
          posY = 16,
          components = {
            physics = {
              joint = {
                axis = { x = 0, y = 1 },
                kind = "wheel",
                motor = true,
                motorSpeed = 4,
                motorTorque = 3000,
                other = "wh2l06",
              },
            },
          },
        },
      },
    },
    {
      id = "wh1l06",
      name = "Back wheel",
      posX = 78,
      posY = 296,
      components = {
        onlr = {
          paint = {
            color = { 0.85, 0.85, 0.9, 1 },
          },
          shape = {
            kind = "circle",
            radius = 10,
          },
        },
        physics = {
          body = {},
          collider = {
            friction = 1,
          },
        },
      },
    },
    {
      id = "wh2l06",
      name = "Front wheel",
      posX = 122,
      posY = 296,
      components = {
        onlr = {
          paint = {
            color = { 0.85, 0.85, 0.9, 1 },
          },
          shape = {
            kind = "circle",
            radius = 10,
          },
        },
        physics = {
          body = {},
          collider = {
            friction = 1,
          },
        },
      },
    },
    {
      id = "p1v0t6",
      name = "Pivot",
      posX = 480,
      posY = 80,
      components = {
        onlr = {
          paint = {},
          shape = {
            kind = "circle",
            radius = 4,
          },
        },
        physics = {
          body = {
            type = "static",
          },
          joint = {
            other = "b0b006",
          },
        },
      },
    },
    {
      id = "b0b006",
      name = "Bob",
      posX = 560,
      posY = 80,
      components = {
        onlr = {
          paint = {
            color = {
              0.95,
              0.6,
              0.2,
              1,
            },
          },
          shape = {
            kind = "circle",
            radius = 14,
          },
        },
        physics = {
          body = {},
          collider = {},
        },
      },
    },
  },
}
