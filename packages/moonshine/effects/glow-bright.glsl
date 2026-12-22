// The first pass of a glow: keeps only what is bright of the nodes, from moonshine's glow by Matthias Richter (MIT,
// library/LICENSE.txt). Two passes of blur.glsl then spread it, and a pass of nodes.glsl with the blend add puts the nodes back
// over it. It reads nodes, so it needs Covers set to picture.
extern Image nodes;
extern number threshold; // 0 to 1, default 0.7: how bright a pixel must be to glow

// The picture holds colours multiplied by their alpha, which LÖVE's blending multiplies again: so the colour is divided by it.
vec4 straight(vec4 c) {
  return vec4(c.rgb / max(c.a, 0.0001), c.a);
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  vec4 c = straight(Texel(nodes, uv));
  float luma = dot(vec3(0.299, 0.587, 0.114), c.rgb);
  return c * step(threshold, luma) * color;
}
