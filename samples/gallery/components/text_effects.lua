-- Registers the gallery's custom rich-text marks ([ghost] and [pop]) for both the game and the editor preview (DESIGN 10.1).
local onlr = require("onlr")

---@class gallery.text_effects : onlr.Component
local TextEffects = {}

TextEffects.description = "Registers the gallery's custom [ghost] and [pop] rich-text marks."

local function register()
  onlr.richtext.register("ghost", {
    main = "height",
    values = { height = 5, speed = 1.5 },
    apply = function(letter, values, time)
      local t = time * values.speed - letter.index * 0.4
      letter.y = letter.y + math.sin(t) * values.height
      letter.rot = letter.rot + math.sin(t * 0.7) * 0.15
      letter.a = letter.a * (0.55 + 0.35 * math.cos(t))
    end,
  })
  onlr.richtext.register("pop", {
    main = "time",
    values = { time = 0.3, size = 1.8 },
    apply = function(letter, values)
      local t = math.min(letter.age / values.time, 1)
      -- from nothing up to size at a half of the time, then down to 1
      local size = t < 0.5 and t * 2 * values.size or values.size + (1 - values.size) * (t * 2 - 1)
      letter.sclX, letter.sclY = letter.sclX * size, letter.sclY * size
    end,
  })
end

function TextEffects:load()
  register()
end

function TextEffects:loadEditor()
  register()
end

return TextEffects
