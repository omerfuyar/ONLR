// Takes the colour away, toward a tint, from moonshine's desaturate by Matthias Richter (MIT, library/LICENSE.txt).
extern vec4 tint;        // color, default 1 1 1 1: the colour of the greys
extern number strength;  // 0 to 1, default 0.5: how much colour goes

// The picture holds colours multiplied by their alpha, which LÖVE's blending multiplies again: so the colour is divided by it.
vec4 straight(vec4 c) {
  return vec4(c.rgb / max(c.a, 0.0001), c.a);
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  vec4 c = straight(Texel(tex, uv));
  float luma = dot(vec3(0.299, 0.587, 0.114), c.rgb);
  return vec4(mix(c.rgb, tint.rgb * luma, strength), c.a) * color;
}
