// a shader for the test
vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  return Texel(tex, uv) * color;
}
