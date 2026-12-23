// Takes the colour away, toward a tint, from moonshine's desaturate by Matthias Richter (MIT, library/LICENSE.txt).
extern vec4 tint;        // color, default 1 1 1 1: the colour of the greys
extern number strength;  // 0 to 1, default 0.5: how much colour goes

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  vec4 c = Texel(tex, uv);
  float luma = dot(vec3(0.299, 0.587, 0.114), c.rgb);
  return vec4(mix(c.rgb, tint.rgb * luma, strength), c.a) * color;
}
