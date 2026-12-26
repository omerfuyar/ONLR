// Splits red and blue apart, as a cheap lens does, from moonshine's chromasep by Matthias Richter (MIT, library/LICENSE.txt).
extern number dpiscale;
extern number angle;  // default 0: the way the colours split, in radians
extern number radius; // 0 to 20, default 2: how far apart, in pixels

// The mean of colours counts each by its alpha, so what is transparent darkens none: they are multiplied by it, and divided after.
vec4 whole(vec4 c) {
  return vec4(c.rgb * c.a, c.a);
}

vec4 straight(vec4 c) {
  return vec4(c.rgb / max(c.a, 0.0001), c.a);
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  vec2 d = vec2(cos(angle), sin(angle)) * radius * dpiscale / love_ScreenSize.xy;
  vec4 c = whole(Texel(tex, uv));
  return color * straight(vec4(whole(Texel(tex, uv - d)).r, c.g, whole(Texel(tex, uv + d)).b, c.a));
}
