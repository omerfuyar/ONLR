---@type onlr.Graph
return {
  format = 1,
  properties = {
    {
      default = { 3, 4 },
      kind = "vector",
      name = "move",
    },
    {
      default = true,
      kind = "bool",
      name = "held",
    },
    {
      kind = "number",
      name = "length",
    },
    {
      kind = "vector",
      name = "unit",
    },
    {
      kind = "number",
      name = "angle",
    },
    {
      kind = "vector",
      name = "turned",
    },
    {
      kind = "number",
      name = "dotted",
    },
    {
      kind = "number",
      name = "far",
    },
    {
      kind = "number",
      name = "smooth",
    },
    {
      kind = "number",
      name = "mixed",
    },
    {
      kind = "number",
      name = "stepped",
    },
    {
      kind = "number",
      name = "fracted",
    },
    {
      kind = "vector",
      name = "combined",
    },
    {
      kind = "number",
      name = "counted",
    },
    {
      kind = "vector",
      name = "idle",
    },
    {
      kind = "number",
      name = "dotNumbers",
    },
    {
      kind = "number",
      name = "lengthNumber",
    },
    {
      kind = "number",
      name = "apart",
    },
  },
  blocks = {
    {
      id = "gm0000",
      type = "property.get",
      x = 0,
      y = 0,
      values = {
        name = "move",
      },
    },
    {
      id = "gh0000",
      type = "property.get",
      x = 240,
      y = 0,
      values = {
        name = "held",
      },
    },
    {
      id = "le0000",
      type = "math.length",
      x = 480,
      y = 0,
      inputs = {
        value = "gm0000.value",
      },
    },
    {
      id = "no0000",
      type = "math.normalize",
      x = 720,
      y = 0,
      inputs = {
        value = "gm0000.value",
      },
    },
    {
      id = "an0000",
      type = "math.angle",
      x = 960,
      y = 0,
      inputs = {
        value = "no0000.result",
      },
    },
    {
      id = "ro0000",
      type = "math.rotate",
      x = 1200,
      y = 0,
      inputs = {
        value = "gm0000.value",
      },
      values = {
        angle = 1.5707963267949,
      },
    },
    {
      id = "do0000",
      type = "math.dot",
      x = 0,
      y = 140,
      inputs = {
        a = "gm0000.value",
        b = "no0000.result",
      },
    },
    {
      id = "di0000",
      type = "math.distance",
      x = 240,
      y = 140,
      inputs = {
        a = "gm0000.value",
        b = "ro0000.result",
      },
    },
    {
      id = "ss0000",
      type = "math.smoothstep",
      x = 480,
      y = 140,
      values = {
        high = 1,
        low = 0,
        value = 0.5,
      },
    },
    {
      id = "mx0000",
      type = "math.mix",
      x = 720,
      y = 140,
      values = {
        a = 0,
        b = 10,
        t = 0.25,
      },
    },
    {
      id = "sp0000",
      type = "math.step",
      x = 960,
      y = 140,
      inputs = {
        value = "gh0000.value",
      },
      values = {
        edge = 0.5,
      },
    },
    {
      id = "fr0000",
      type = "math.fract",
      x = 1200,
      y = 140,
      values = {
        value = 2.75,
      },
    },
    {
      id = "sl0000",
      type = "math.split",
      x = 0,
      y = 280,
      inputs = {
        value = "gm0000.value",
      },
    },
    {
      id = "co0000",
      type = "math.combine",
      x = 240,
      y = 280,
      inputs = {
        x = "sl0000.y",
        y = "sl0000.x",
      },
    },
    {
      id = "ad0000",
      type = "math.add",
      x = 480,
      y = 280,
      inputs = {
        a = "gh0000.value",
      },
      values = {
        b = 2,
      },
    },
    {
      id = "nz0000",
      type = "math.normalize",
      x = 720,
      y = 280,
      inputs = {
        value = "mu0000.result",
      },
    },
    {
      id = "mu0000",
      type = "math.multiply",
      x = 960,
      y = 280,
      inputs = {
        a = "gm0000.value",
      },
      values = {
        b = 0,
      },
    },
    {
      id = "ld0000",
      type = "event.load",
      x = 1200,
      y = 280,
      flow = {
        out = "s00000",
      },
    },
    {
      id = "s00000",
      type = "property.set",
      x = 0,
      y = 420,
      inputs = {
        value = "le0000.result",
      },
      flow = {
        out = "s00001",
      },
      values = {
        name = "length",
      },
    },
    {
      id = "s00001",
      type = "property.set",
      x = 240,
      y = 420,
      inputs = {
        value = "no0000.result",
      },
      flow = {
        out = "s00002",
      },
      values = {
        name = "unit",
      },
    },
    {
      id = "s00002",
      type = "property.set",
      x = 480,
      y = 420,
      inputs = {
        value = "an0000.result",
      },
      flow = {
        out = "s00003",
      },
      values = {
        name = "angle",
      },
    },
    {
      id = "s00003",
      type = "property.set",
      x = 720,
      y = 420,
      inputs = {
        value = "ro0000.result",
      },
      flow = {
        out = "s00004",
      },
      values = {
        name = "turned",
      },
    },
    {
      id = "s00004",
      type = "property.set",
      x = 960,
      y = 420,
      inputs = {
        value = "do0000.result",
      },
      flow = {
        out = "s00005",
      },
      values = {
        name = "dotted",
      },
    },
    {
      id = "s00005",
      type = "property.set",
      x = 1200,
      y = 420,
      inputs = {
        value = "di0000.result",
      },
      flow = {
        out = "s00006",
      },
      values = {
        name = "far",
      },
    },
    {
      id = "s00006",
      type = "property.set",
      x = 0,
      y = 560,
      inputs = {
        value = "ss0000.result",
      },
      flow = {
        out = "s00007",
      },
      values = {
        name = "smooth",
      },
    },
    {
      id = "s00007",
      type = "property.set",
      x = 240,
      y = 560,
      inputs = {
        value = "mx0000.result",
      },
      flow = {
        out = "s00008",
      },
      values = {
        name = "mixed",
      },
    },
    {
      id = "s00008",
      type = "property.set",
      x = 480,
      y = 560,
      inputs = {
        value = "sp0000.result",
      },
      flow = {
        out = "s00009",
      },
      values = {
        name = "stepped",
      },
    },
    {
      id = "s00009",
      type = "property.set",
      x = 720,
      y = 560,
      inputs = {
        value = "fr0000.result",
      },
      flow = {
        out = "s00010",
      },
      values = {
        name = "fracted",
      },
    },
    {
      id = "s00010",
      type = "property.set",
      x = 960,
      y = 560,
      inputs = {
        value = "co0000.xy",
      },
      flow = {
        out = "s00011",
      },
      values = {
        name = "combined",
      },
    },
    {
      id = "s00011",
      type = "property.set",
      x = 1200,
      y = 560,
      inputs = {
        value = "ad0000.result",
      },
      flow = {
        out = "s00012",
      },
      values = {
        name = "counted",
      },
    },
    {
      id = "s00012",
      type = "property.set",
      x = 0,
      y = 700,
      inputs = {
        value = "nz0000.result",
      },
      flow = {
        out = "s00013",
      },
      values = {
        name = "idle",
      },
    },
    {
      id = "dn0000",
      type = "math.dot",
      x = 0,
      y = 840,
      values = {
        a = 2,
        b = 3,
      },
    },
    {
      id = "ln0000",
      type = "math.length",
      x = 240,
      y = 840,
      values = {
        value = -3,
      },
    },
    {
      id = "dd0000",
      type = "math.distance",
      x = 480,
      y = 840,
      values = {
        a = 1,
        b = 4,
      },
    },
    {
      id = "s00013",
      type = "property.set",
      x = 720,
      y = 840,
      inputs = {
        value = "dn0000.result",
      },
      flow = {
        out = "s00014",
      },
      values = {
        name = "dotNumbers",
      },
    },
    {
      id = "s00014",
      type = "property.set",
      x = 960,
      y = 840,
      inputs = {
        value = "ln0000.result",
      },
      flow = {
        out = "s00015",
      },
      values = {
        name = "lengthNumber",
      },
    },
    {
      id = "s00015",
      type = "property.set",
      x = 1200,
      y = 840,
      inputs = {
        value = "dd0000.result",
      },
      values = {
        name = "apart",
      },
    },
  },
}
