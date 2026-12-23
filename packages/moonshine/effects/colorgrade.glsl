// Multiplies each colour, from moonshine's colorgradesimple by Matthias Richter (MIT, library/LICENSE.txt).
extern vec3 factors; // color, default 1 1 1: what red, green and blue are multiplied by

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  return vec4(factors, 1.0) * Texel(tex, uv) * color;
}
