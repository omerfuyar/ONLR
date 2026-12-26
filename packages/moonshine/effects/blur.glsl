// A gaussian blur along one direction, from moonshine's gaussianblur by Matthias Richter (MIT, library/LICENSE.txt). A blur is
// two passes of it: one across, direction 1 0, and one down, direction 0 1.
extern number dpiscale;
extern vec2 direction; // default 1 0: the way it blurs, in pixels a step
extern number sigma;   // 0 to 10, default 1: how far it blurs

// The mean of colours counts each by its alpha, so what is transparent darkens none: they are multiplied by it, and divided after.
vec4 whole(vec4 c) {
  return vec4(c.rgb * c.a, c.a);
}

vec4 straight(vec4 c) {
  return vec4(c.rgb / max(c.a, 0.0001), c.a);
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  if (sigma <= 0.0) {
    return Texel(tex, uv) * color;
  }
  float support = max(1.0, floor(3.0 * sigma + 0.5));
  vec2 d = direction * dpiscale / love_ScreenSize.xy;
  vec4 c = vec4(0.0);
  float norm = 0.0;
  for (int i = -30; i <= 30; i++) {
    float f = float(i);
    if (abs(f) <= support) {
      float w = exp(-0.5 * f * f / (sigma * sigma));
      c += w * whole(Texel(tex, uv + f * d));
      norm += w;
    }
  }
  return straight(c / norm) * color;
}
