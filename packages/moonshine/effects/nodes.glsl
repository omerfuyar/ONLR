// The picture of the nodes as they drew, before the passes changed it (onlr.shader fills nodes): the last pass of a glow, which
// adds them back over the blur with the blend add. It needs Covers set to picture.
extern Image nodes;

// The picture holds colours multiplied by their alpha, which LÖVE's blending multiplies again: so the colour is divided by it.
vec4 straight(vec4 c) {
  return vec4(c.rgb / max(c.a, 0.0001), c.a);
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  return straight(Texel(nodes, uv)) * color;
}
