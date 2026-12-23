// The picture of the nodes as they drew, before the passes changed it (onlr.shader fills nodes): the last pass of a glow, which
// adds them back over the blur with the blend add. It needs Covers set to picture.
extern Image nodes;

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  return Texel(nodes, uv) * color;
}
