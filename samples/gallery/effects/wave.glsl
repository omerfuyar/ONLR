// Bends the picture in waves that move with the engine's time: each row of pixels moves sideways by its own amount.
extern number time;
extern number dpiscale; // the engine's too: the screen's pixels in each of the game's, 2 or 3 on a phone, so a wave is as large there
extern number height; // 0 to 20, default 6: how far a wave moves a row, in pixels

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  float shift = sin(screen.y / dpiscale / 12.0 + time * 4.0) * height;
  return Texel(tex, uv + vec2(shift * dpiscale / love_ScreenSize.x, 0.0)) * color;
}
