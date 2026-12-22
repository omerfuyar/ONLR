// Gives the picture of the nodes as they drew, before the passes shaded it: a pass of onlr.shader fills nodes (DESIGN 10).
extern Image nodes;

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  return Texel(nodes, uv) * color;
}
