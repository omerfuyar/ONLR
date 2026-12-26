// Big square pixels, from moonshine's pixelate by Matthias Richter (MIT, library/LICENSE.txt).
extern number dpiscale;
extern vec2 size;        // default 5 5: a pixel's size, across and down
extern number feedback;  // 0 to 1, default 0: how much of the sharp picture shows through

// The mean of colours counts each by its alpha, so what is transparent darkens none: they are multiplied by it, and divided after.
vec4 whole(vec4 c) {
  return vec4(c.rgb * c.a, c.a);
}

vec4 straight(vec4 c) {
  return vec4(c.rgb / max(c.a, 0.0001), c.a);
}

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  vec4 c = whole(Texel(tex, uv));
  vec2 scale = love_ScreenSize.xy / (max(size, vec2(1.0)) * dpiscale);
  vec2 at = floor(uv * scale + vec2(0.5));
  vec4 mean = whole(Texel(tex, at / scale));
  mean += whole(Texel(tex, (at + vec2(1.0, 0.0)) / scale));
  mean += whole(Texel(tex, (at + vec2(-1.0, 0.0)) / scale));
  mean += whole(Texel(tex, (at + vec2(0.0, 1.0)) / scale));
  mean += whole(Texel(tex, (at + vec2(0.0, -1.0)) / scale));
  return color * straight(mix(0.2 * mean, c, feedback));
}
