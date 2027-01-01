-- What a phone hides of its screen (DESIGN 14.3), at the sizes that the Game bar's list names as a phone's (DESIGN 12.1): a notch or a camera's
-- hole, the round corners and the bar at the bottom; and the part that it leaves free, as love.window.getSafeArea gives it on that phone. The
-- game that plays at such a size draws it over its window, the Screens panel's pictures over theirs, and a node view over its frame.
-- The runner and the editor both load this file, as sizes.lua, and it requires nothing.

---@class onlr.phones
local phones = {}

---A phone: its screen held upright, in LÖVE's units, and what hides some of it.
---@class onlr.Phone
---@field width number
---@field height number
---@field radius number how round the screen's corners are
---@field upright number[] how much is hidden at the left, the top, the right and the bottom, as the system tells LÖVE
---@field turned number[] the same on its side, with its top at the left
---@field notch number[]? a notch in the middle of its top: how wide and how high it is, and how round
---@field hole number[]? a camera's hole in the middle of its top: how far down its middle is, and its radius
---@field bar number[]? the bar that the system draws at the bottom: how long it is upright and on its side, how high, and how far from the edge

---@type onlr.Phone[]
local PHONES = {
  -- with a notch, as an iPhone 14, which counts its round corners and its bar among what it hides
  {
    width = 390, height = 844, radius = 47, upright = { 0, 47, 0, 34 }, turned = { 47, 0, 47, 21 },
    notch = { 162, 33, 20 }, bar = { 139, 234, 5, 8 },
  },
  -- with a camera's hole, as most Android phones; Android tells LÖVE of the hole alone, not of the round corners
  { width = 360, height = 800, radius = 28, upright = { 0, 32, 0, 0 }, turned = { 32, 0, 0, 0 }, hole = { 17, 10 } },
}

---What a phone hides of a screen: a rounded rectangle, which may reach past the screen's edge; bar for the system's bar, which lets what is
---under it through.
---@class onlr.PhonePart
---@field x number from the screen's left
---@field y number
---@field width number
---@field height number
---@field radius number
---@field bar boolean?

---The phone whose screen has a size, upright or on its side; nil for a size that is no phone's.
---@param width number
---@param height number
---@return onlr.Phone?
function phones.of(width, height)
  for _, phone in ipairs(PHONES) do
    if width == phone.width and height == phone.height or width == phone.height and height == phone.width then
      return phone
    end
  end
end

---How much a phone hides at the left, the top, the right and the bottom of a screen, which is on its side when it is wider than it is high.
---@param phone onlr.Phone
---@param width number
---@param height number
---@return number left, number top, number right, number bottom
function phones.insets(phone, width, height)
  local hidden = width > height and phone.turned or phone.upright
  return hidden[1], hidden[2], hidden[3], hidden[4]
end

---What a phone hides of a screen, but for its round corners.
---@param phone onlr.Phone
---@param width number the screen's
---@param height number
---@return onlr.PhonePart[]
function phones.parts(phone, width, height)
  local parts, turned = {}, width > height
  -- what is in the middle of the phone's top, which is at the left when it is on its side
  local function atTop(across, from, to, radius)
    if turned then
      parts[#parts + 1] = { x = from, y = (height - across) / 2, width = to - from, height = across, radius = radius }
    else
      parts[#parts + 1] = { x = (width - across) / 2, y = from, width = across, height = to - from, radius = radius }
    end
  end
  local notch, hole, bar = phone.notch, phone.hole, phone.bar
  if notch then
    -- its outer corners are past the edge, so only the inner ones show round
    atTop(notch[1], -notch[3], notch[2], notch[3])
  end
  if hole then
    atTop(2 * hole[2], hole[1] - hole[2], hole[1] + hole[2], hole[2])
  end
  if bar then
    local long = turned and bar[2] or bar[1]
    parts[#parts + 1] = { x = (width - long) / 2, y = height - bar[4] - bar[3], width = long, height = bar[3], radius = bar[3] / 2, bar = true }
  end
  return parts
end

return phones
