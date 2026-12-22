// Big square pixels, from moonshine's pixelate by Matthias Richter (MIT, library/LICENSE.txt).
extern vec2 size;        // default 5 5: a pixel's size, across and down
extern number feedback;  // 0 to 1, default 0: how much of the sharp picture shows through

// The picture holds colours multiplied by their alpha, which LÖVE's blending multiplies again: so the colour is divided by it.
vec4 straight(vec4 c) {
  return vec4(c.rgb / max(c.a, 0.0001), c.a);
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  vec4 c = Texel(tex, uv);
  vec2 scale = love_ScreenSize.xy / max(size, vec2(1.0));
  vec2 at = floor(uv * scale + vec2(0.5));
  vec4 mean = Texel(tex, at / scale);
  mean += Texel(tex, (at + vec2(1.0, 0.0)) / scale);
  mean += Texel(tex, (at + vec2(-1.0, 0.0)) / scale);
  mean += Texel(tex, (at + vec2(0.0, 1.0)) / scale);
  mean += Texel(tex, (at + vec2(0.0, -1.0)) / scale);
  return color * straight(mix(0.2 * mean, c, feedback));
}
