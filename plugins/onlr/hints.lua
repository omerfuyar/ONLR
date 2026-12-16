-- Hints for errors: what an error of Lua or LÖVE often means in a game, in plain words, and what to try.
-- Each hint has a pattern that the error's text matches, and a text; what the pattern captures fills the text's %s.

local hints = {}

local HINTS = {
  { "attempt to index local 'self' %(a (%w+) value%)",
    "self is a %s here, not the component. Call methods with a colon (thing:move(1)) instead of a dot." },
  { "attempt to call method '([%w_]+)' %(a nil value%)",
    "Method %s does not exist on this value. Check the spelling and verify the target object." },
  { "attempt to call field '([%w_]+)' %(a nil value%)",
    "Function %s does not exist in this table. Check the spelling and make sure the module is required." },
  { "attempt to index field 'components' %(a nil value%)",
    "Expected a node here (such as self.node), got a component or nil instead." },
  { "attempt to index field '([%w_]+)' %(a nil value%)",
    "%s is nil. If it is a component, add it to the node or declare it in needs; if it is a node, it may be missing or destroyed." },
  { "attempt to index local '([%w_]+)' %(a nil value%)",
    "%s is nil. Check where it is assigned (lookup functions return nil when nothing matches)." },
  { "attempt to index global '([%w_]+)' %(a nil value%)",
    "Global %s is undefined. Check spelling, or require/pass it from the file where it is defined." },
  { "attempt to call global '([%w_]+)' %(a nil value%)",
    "Function %s is undefined. Check spelling, order of local definitions, or missing require." },
  { "attempt to perform arithmetic on [%a ]-'([%w_]+)' %(a nil value%)",
    "%s is nil in arithmetic. Check that the property has a default and the name is spelled right." },
  { "attempt to compare (%w+) with (%w+)",
    "Cannot compare %s with %s. One side is likely nil or the wrong type." },
  { "attempt to concatenate [%a ]-'([%w_]+)' %(a (%w+) value%)",
    "Cannot concatenate %s (%s) with ..; wrap with tostring() if needed." },
  { "module '([^']+)' not found",
    "No file answers to require(\"%s\"). The name is a path from the project's folder or from packages/, with dots for slashes and without .lua." },
  { "stack overflow", "A function calls itself without end. Look at the functions that the stack repeats." },
  { "'end' expected", "A block is not closed. Every function, if, for and while needs its end." },
  { "'=' expected near", "Lua read a name and expected an assignment. A call may lack its brackets, or a keyword is misspelled." },
  { "unexpected symbol near", "The text here is not Lua. Look for a missing comma, bracket or quote just before it." },
  { "'<eof>' expected near 'end'", "There is one end too many." },
  { "Could not open file ([^%s%.]+%.%w+)",
    "File %s was not found in the project. Check the path from the project root and exact casing." },
  -- LÖVE's own errors, before the general ones that would match them too.
  { "bad argument #1 to 'draw' %(Drawable expected, got nil%)",
    "love.graphics.draw received nil instead of an image. Make sure the image loaded properly before drawing." },
  { "Shader uniform '([^']+)' does not exist",
    "Shader has no uniform %s (unused uniforms are stripped on compile; use it in the shader or check shader:hasUniform)." },
  { "Cannot use object after it has been released",
    "Object was used after calling :release()." },
  { "[Cc]ould not decode",
    "LÖVE could not decode the file. Check that it is valid and uses a supported format (PNG/JPG/TGA/BMP for images, OGG/WAV/MP3/FLAC for audio)." },
  { "changes nothing in the node view",
    "Tree changes do nothing in Node view previews; run them in start or update instead of drawEditor." },
  { "bad argument #(%d+) to '([%w_]+)' %(([^)]+)%)",
    "Invalid argument %s passed to %s: %s." },
}

---Gives a hint for an error's text, or nil when no pattern matches.
---@param message string
---@return string?
function hints.of(message)
  for _, hint in ipairs(HINTS) do
    local captures = { message:match(hint[1]) }
    if #captures > 0 then
      local ok, text = pcall(string.format, hint[2], table.unpack(captures))
      return ok and text or hint[2]
    end
  end
  return nil
end

return hints
