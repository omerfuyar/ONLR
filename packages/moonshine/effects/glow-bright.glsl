// The first pass of a glow: keeps only what is bright of the nodes, from moonshine's glow by Matthias Richter (MIT,
// library/LICENSE.txt). Two passes of blur.glsl then spread it, and a pass of nodes.glsl with the blend add puts the nodes back
// over it. onlr.shader draws the nodes into a picture automatically whenever a pass reads nodes.
extern Image nodes;
extern number threshold; // 0 to 1, default 0.7: how bright a pixel must be to glow

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  vec4 c = Texel(nodes, uv);
  float luma = dot(vec3(0.299, 0.587, 0.114), c.rgb);
  return c * step(threshold, luma) * color;
}
