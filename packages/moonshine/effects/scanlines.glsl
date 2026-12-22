// Dark lines across, as an old screen shows, from moonshine's scanlines by Matthias Richter (MIT, library/LICENSE.txt).
extern number width;     // 1 to 16, default 2: the lines' height, in pixels
extern number phase;     // default 0: moves the lines down
extern number thickness; // 0 to 4, default 1: how thick the dark part is
extern number opacity;   // 0 to 1, default 1: how dark the lines are
extern vec3 tint;        // color, default 0 0 0: the lines' colour

// The picture holds colours multiplied by their alpha, which LÖVE's blending multiplies again: so the colour is divided by it.
vec4 straight(vec4 c) {
  return vec4(c.rgb / max(c.a, 0.0001), c.a);
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  float v = 0.5 * (sin(uv.y * 3.14159 / width * love_ScreenSize.y + phase) + 1.0);
  vec4 c = straight(Texel(tex, uv));
  c.rgb -= (tint - c.rgb) * (pow(v, thickness) - 1.0) * opacity;
  return c * color;
}
