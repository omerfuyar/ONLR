# ONLR's copy of SUIT

These are the files of [SUIT](https://github.com/vrld/suit), at its last commit, `1767782`, with its licence. Two files are
changed, so that a text field cuts its text where it is drawn, as ONLR draws each widget at its node, keeps all that is typed
in a frame and shows no cursor that is none, and so that keys and a gamepad can choose a widget (DESIGN.md, sections 11.2 and 11.13).
ONLR maintains them.

Each change is marked with a comment that starts with `ONLR:`. To take a newer version, copy its files here and make the
same changes:

1. In `theme.lua`, `theme.Input` cuts its text to the field with a scissor, which LÖVE takes in the pixels of what it draws
   into, not in the drawing's space. The field's box is turned into those pixels with `love.graphics.transformPoint`, from
   its corners `x-1, y` and `x+w+1, y+h`, and the scissor is `love.graphics.intersectScissor` of that box, so it also keeps a
   scissor set around the field, such as `onlr.screen`'s. It replaces the line `love.graphics.setScissor(x-1,y,w+2,h)`.
   SUIT draws in the window's space when it is used alone, where the box does not change.

2. In `core.lua`, `suit:textinput` adds each text to those of the frame, `self.textchar = (self.textchar or "") .. char`,
   in place of `self.textchar = char`, which kept only the last. LÖVE gives a text of each key that is typed, so two keys
   typed in one frame, as when a phone's frame is slow, lost the first. A text field inserts the frame's text whole, as it
   did one character.

3. In `core.lua`, `suit:setHovered(id)` sets the widget that is hovered, `self.hovered = id`. It compared the two and returned
   that, and set nothing. `suit.focus` gives it the widget that the keys chose, so each widget draws it as hovered.

4. In `core.lua`, `suit:releaseKeyboardFocus()` is new, after `suit:hasKeyboardFocus`: it takes the keyboard from the text field
   that has it, and hides a phone's keyboard, as a press of the mouse beside the field does. `suit.focus` calls it when the keys
   leave a field.

5. In `theme.lua`, `theme.Input` draws the box around a candidate text, which an input method offers while one types, only while
   there is one, `if ctw > 0 then`. Without one its box had no width, and was a line after the text of every field, like a cursor.

6. In `core.lua`, `suit:setActive(id)` sets the widget that the pointer holds, `self.active = id`. It returned whether there was one,
   and set nothing. A `suit.layout` that scrolls takes the pointer from a button or a slider with it, once a press becomes a drag.

Then run the `interface` sample's test.
