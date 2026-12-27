-- The save room's keys: S keeps the game in the save "gallery", L reads it back, and R forgets it and starts the room again. The text
-- that it names says what happened, and is saved too, so a read shows what it said when the save was made.
local onlr = require("onlr")
local save = require("binser.save")

---@class saver : onlr.Component
local Saver = {}

Saver.slot = onlr.property.string("gallery")
Saver.status = onlr.property.component("onlr.text", { description = "The text that says what was saved or read" })

function Saver:keypressed(key)
  if key == "s" then
    save.write(self.slot)
    local info = save.info(self.slot)
    local when = info and os.date("%H:%M:%S", info.time) or ""
    self.status.text = ("Saved (%s): walk away, take coins, then press L"):format(when)
    save.write(self.slot)
  elseif key == "l" then
    if not save.read(self.slot) then
      self.status.text = "Nothing is saved yet: press S"
    end
  elseif key == "r" then
    save.remove(self.slot)
    onlr.tree.loadRoot(onlr.tree.rootFile)
  end
end

return Saver
