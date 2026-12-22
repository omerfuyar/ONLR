// Grain that moves at each frame, as on film, from moonshine's filmgrain by Matthias Richter (MIT, library/LICENSE.txt).
extern number time;
extern number opacity; // 0 to 1, default 0.3: how strong the grain is
extern number size;    // 1 to 8, default 1: the grain's size, in pixels

// The picture holds colours multiplied by their alpha, which LÖVE's blending multiplies again: so the colour is divided by it.
vec4 straight(vec4 c) {
  return vec4(c.rgb / max(c.a, 0.0001), c.a);
}

float grain(vec2 at) {
  return fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453);
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  vec2 cell = floor(screen / max(size, 1.0));
  float g = grain(cell + vec2(floor(time * 60.0) * 0.37, floor(time * 60.0) * 0.11));
  return color * straight(Texel(tex, uv)) * mix(1.0, g, opacity);
}
