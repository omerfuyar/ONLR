// Shakes each pixel a little, as a pencil sketch, from moonshine's sketch by Matthias Richter (MIT, library/LICENSE.txt).
extern number amount; // 0 to 0.01, default 0.0007: how far a pixel moves, a part of the picture
extern vec2 center;   // default 0 0: moves the pattern of shakes

vec2 noise(vec2 at) {
  vec2 cell = floor(fract(at) * 256.0);
  return fract(sin(vec2(dot(cell, vec2(127.1, 311.7)), dot(cell, vec2(269.5, 183.3)))) * 43758.5453);
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  vec2 d = noise(uv + center) * 2.0 - vec2(1.0);
  if (dot(d, d) > 0.0) {
    uv += normalize(d) * amount;
  }
  return Texel(tex, uv) * color;
}
