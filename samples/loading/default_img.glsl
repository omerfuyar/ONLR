extern Image tex; // default images/two.png
vec4 effect(vec4 color, Image img, vec2 uv, vec2 screen) {
  return Texel(img, uv) * Texel(tex, uv) * color;
}
