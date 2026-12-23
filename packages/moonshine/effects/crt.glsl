// Bends the picture as an old curved screen does, from moonshine's crt by Matthias Richter (MIT, library/LICENSE.txt).
extern vec2 distortion; // default 1.06 1.065: how much it bends, across and down
extern vec2 scale;      // default 1 1: the picture's size inside the bend
extern number feather;  // 0 to 1, default 0.02: how softly the edges fade

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen) {
  uv = uv * 2.0 - vec2(1.0);
  uv *= scale;
  uv += (uv.yx * uv.yx) * uv * (distortion - 1.0);
  float mask = (1.0 - smoothstep(1.0 - feather, 1.0, abs(uv.x))) * (1.0 - smoothstep(1.0 - feather, 1.0, abs(uv.y)));
  uv = (uv + vec2(1.0)) / 2.0;
  return color * Texel(tex, uv) * mask;
}
