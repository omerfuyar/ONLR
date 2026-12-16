# ONLR's copy of SUIT

These are the files of [SUIT](https://github.com/vrld/suit), at its last commit, `1767782`, with its licence. Two files are
changed, so that a text field cuts its text where it is drawn, and keeps all that is typed in a frame, as ONLR draws each widget at its node (DESIGN.md, sections
11.2 and 11.13). ONLR maintains them.

Each change is marked with a comment that starts with `ONLR:`. To take a newer version, copy its files here and make the
same changes:

1. In `theme.lua`, `theme.Input` cuts its text to the field with a scissor, which LÖVE takes in the pixels of what it draws
   into, not in the drawing's space. The field's box is turned into those pixels with `love.graphics.transformPoint`, from
   its corners `x-1, y` and `x+w+1, y+h`, and the scissor is `love.graphics.intersectScissor` of that box, so it also keeps a
   scissor set around the field, such as `push.screen`'s. It replaces the line `love.graphics.setScissor(x-1,y,w+2,h)`.
   SUIT draws in the window's space when it is used alone, where the box does not change.

2. In `core.lua`, `suit:textinput` adds each text to those of the frame, `self.textchar = (self.textchar or "") .. char`,
   in place of `self.textchar = char`, which kept only the last. LÖVE gives a text of each key that is typed, so two keys
   typed in one frame, as when a phone's frame is slow, lost the first. A text field inserts the frame's text whole, as it
   did one character.

Then run the `interface` sample's test.
