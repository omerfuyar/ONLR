// Multiplies each colour, from moonshine's colorgradesimple by Matthias Richter (MIT, library/LICENSE.txt).
extern vec3 factors; // color, default 1 1 1: what red, green and blue are multiplied by

// The picture holds colours multiplied by their alpha, which LÖVE's blending multiplies again: so the colour is divided by it.
vec4 straight(vec4 c) {
  return vec4(c.rgb / max(c.a, 0.0001), c.a);
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  return vec4(factors, 1.0) * straight(Texel(tex, uv)) * color;
}
