// A box blur along one direction, from moonshine's boxblur by Matthias Richter (MIT, library/LICENSE.txt): each pixel the mean of
// those around it. A blur is two passes of it: one across, direction 1 0, and one down, direction 0 1.
extern number dpiscale;
extern vec2 direction; // default 1 0: the way it blurs, in pixels a step
extern number radius;  // 0 to 20, default 3: how many pixels on each side

// The mean of colours counts each by its alpha, so what is transparent darkens none: they are multiplied by it, and divided after.
vec4 whole(vec4 c) {
  return vec4(c.rgb * c.a, c.a);
}

vec4 straight(vec4 c) {
  return vec4(c.rgb / max(c.a, 0.0001), c.a);
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  float r = floor(radius + 0.5);
  vec2 d = direction * dpiscale / love_ScreenSize.xy;
  vec4 c = vec4(0.0);
  for (int i = -20; i <= 20; i++) {
    float f = float(i);
    if (abs(f) <= r) {
      c += whole(Texel(tex, uv + f * d));
    }
  }
  return straight(c / (2.0 * r + 1.0)) * color;
}
